#version 2
#include "config.lua"
#include "vehicle.lua"
#include "plane.lua"
#include "helicopter.lua"
#include "lighting.lua"
#include "landing.lua"
#include "ui.lua"
#include "hud.lua"
#include "surfaces.lua"
#include "cockpit.lua"
#include "panels.lua"
#include "weapons.lua"
#include "ramp.lua"
#include "vtol.lua"
#include "hook.lua"
#include "utility.lua"
#include "particles.lua"
#include "interaction.lua"
#include "flight_network.lua"
#include "cabin.lua"
#include "flares.lua"
#include "rearm.lua"
#include "sound.lua"
#include "impact.lua"
#include "interior.lua"

local initialised = false
local crash_controls_released = false
local client_vehicle = 0
local client_active = false
local control_hints
local control_hints_armed
local control_hints_pad
local client_stream_lights
local client_vtol_lights

local idle_wake_time = 3
local idle_tick_interval = 0.25
local idle_awake_until = 0
local idle_next_tick = 0
local idle_vehicle_health

local parked_quiet
local parked_quiet_reach = 0.5
local parked_check_interval = 0.25
local parked_sample
local parked_wait = 0
local parked_attempts = 0
local parked_settle_time = 1
local parked_hull_slack = 0.3
local parked_hull_slack_max = 1
local parked_part_attempts = 8
local parked_part_slack = 0.05

local flight_step_done = false

local crash_glide_authority = 0.6
local crash_glide_steer = 5
local crash_glide_max_time = 20

local function publish_aircraft_features()
    shared.features = {
        airbrakes = hasAirBrakes == true, gear = hasLandingGear == true,
        navigation = hasNavigationLights == true, interior = hasInteriorLights == true,
        landing = hasLandingLights == true, vtol = hasVTOL == true,
        ramp = hasRamp == true, hook = hasHook == true, engineCount = #engine_list,
        altitudeShape = ground[1] or 0, flares = flare_capacity > 0,
    }
    local exhausts = {}
    for i = 1, #engine_list do
        exhausts[i] = engine_list[i].exhaust
    end
    shared.exhausts = exhausts
    local engine_shapes = {}
    for i = 1, #engine_list do
        engine_shapes[i] = engine_list[i].shapes
    end
    shared.engineShapes = engine_shapes
    local rotors = {}
    for i = 1, #propeller_list do
        local propeller = propeller_list[i]
        local position = Vec(0, 1.5, 0)
        if propeller.body and IsHandleValid(propeller.body) then
            local center = TransformToParentPoint(GetBodyTransform(propeller.body), GetBodyCenterOfMass(propeller.body))
            position = TransformToLocalPoint(GetBodyTransform(aircraft.body), center)
        end
        rotors[i] = {axis = propeller.axis, position = position}
    end
    shared.rotors = rotors
end

function server.init()
    folder = GetStringParam("name", "")
    debug_mode = GetBoolParam("debug", false) and not IsMultiplayer()
    param = aircraft_config[folder]
    if not param or FindVehicle() == 0 then return end

    config_init()
    vehicle_init()
    interior_details_init()
    plane_flight_init()
    helicopter_flight_init()
    surfaces_init()
    lighting_init()
    local managed_lights = {}
    for _, light in ipairs(lightArray) do
        for _, handle in ipairs(light.handles) do managed_lights[handle] = true end
    end
    for _, engine in ipairs(engine_list) do
        for _, handle in ipairs(engine.exhaust or {}) do managed_lights[handle] = true end
    end
    for _, light in ipairs(FindLights("ava_restore_light_on_spawn")) do
        if not managed_lights[light] then SetLightEnabled(light, true) end
    end
    landing_init()
    cockpit_init()
    interact_init()
    ramp_init()
    vtol_init()
    hook_init()
    flares_init()
    impact_init()
    initialise_server_controls()

    if param.type == "helicopter" then
        SetVehicleParam(aircraft.vehicle, "spring", 0)
    end

    publish_aircraft_features()
    idle_awake_until = GetTime() + idle_wake_time
    initialised = true
end

local function leave_parked_quiet()
    parked_quiet = nil
    parked_sample = nil
end

function server.handleCommand(cmd)
    if cmd ~= "quickload" or not aircraft or not param or not engine_list or not propeller_list then return end

    initialise_server_controls()
    initialised = true
    idle_awake_until = GetTime() + idle_wake_time
    idle_vehicle_health = nil
    leave_parked_quiet()
    crash_controls_released = aircraft.crashed == true
    if aircraft.hull_exploded == nil then
        aircraft.hull_exploded = aircraft.crashed and (aircraft.critical_damage or aircraft.health < 0.6)
    end
    if not IsHandleValid(aircraft.vehicle) or not IsHandleValid(aircraft.body) then return end

    reconnect_propeller_engines()
    flares_restore()
    if hasVTOL and not aircraft.crashed then restore_vtol_after_quickload() end
    update_variables()
    if auto_pilot_mode and not aircraft.autopilot_target then
        auto_pilot_mode = autopilot_capture()
    end
    publish_aircraft_features()
end

local function release_crash_controls()
    if crash_controls_released then return end
    crash_controls_released = true
    release_rotor_hubs()
    if IsHandleValid(aircraft.body) then
        start_aircraft_wreck_wake(TransformToParentPoint(GetBodyTransform(aircraft.body), GetBodyCenterOfMass(aircraft.body)))
    end

    for _, light in ipairs(lightArray) do
        for _, handle in ipairs(light.handles) do
            if IsHandleValid(handle) then SetLightEnabled(handle, false) end
        end
    end
    if hasRamp then ramp_tick() end

    for _, joint in ipairs(FindJoints()) do
        if IsHandleValid(joint) and not IsJointBroken(joint) and not is_wreck_joint(joint) then
            local joint_type = GetJointType(joint)
            if joint_type == "hinge" or joint_type == "prismatic" then
                SetJointMotor(joint, 0, 0)
            end
        end
    end
    if hasHook then release_hook() end
end

local function player_aboard()
    for _, player in ipairs(GetAllPlayers()) do
        if GetPlayerVehicle(player) == aircraft.vehicle then return true end
    end
    return false
end

local function parked_idle()
    if pilot or aircraft.startup or auto_pilot_mode or aircraft.hover or player_aboard() then return false end
    if (aircraft.engines.working or 0) > 0 or has_pending_interactions() or weapons_busy() or #active_flares > 0 then return false end
    if HasTag(aircraft.vehicle, "spawning") or HasTag(aircraft.vehicle, "weapon") then return false end
    local body = aircraft.body
    if VecLength(GetBodyVelocity(body)) > 0.3 or VecLength(GetBodyAngularVelocity(body)) > 0.3 then return false end
    local health = GetVehicleHealth(aircraft.vehicle)
    local unchanged = health == idle_vehicle_health
    idle_vehicle_health = health
    return unchanged
end

local function skip_idle_tick()
    local now = GetTime()
    if not parked_idle() then
        idle_awake_until = now + idle_wake_time
        return false
    end
    if now < idle_awake_until or now >= idle_next_tick then
        idle_next_tick = now + idle_tick_interval
        return false
    end
    return true
end

local function parked_undisturbed()
    if pilot or aircraft.crashed or aircraft.startup or auto_pilot_mode or aircraft.hover or player_aboard() then return false end
    if aircraft.engines.working > 0 or has_pending_interactions() or weapons_busy() or #active_flares > 0 then return false end
    return not hook_active and not HasTag(aircraft.vehicle, "spawning") and not HasTag(aircraft.vehicle, "weapon")
end

local function parked_pose()
    local hull = GetBodyTransform(aircraft.body)
    local pose = {hull = hull.pos, parts = {}}
    for _, body in ipairs(GetJointedBodies(aircraft.body)) do
        if body ~= aircraft.body and IsHandleValid(body) and IsBodyDynamic(body)
            and not HasTag(body, "turret") and not HasTag(body, "turret_yaw") then
            local transform = GetBodyTransform(body)
            local center = GetBodyCenterOfMass(body)
            pose.parts[body] = {
                TransformToLocalPoint(hull, TransformToParentPoint(transform, VecAdd(center, Vec(1, 0, 0)))),
                TransformToLocalPoint(hull, TransformToParentPoint(transform, VecAdd(center, Vec(0, 0, 1)))),
            }
        end
    end
    return pose
end

local function parked_calm(before, now, attempts)
    local hull_slack = math.min(parked_hull_slack + 0.1 * attempts, parked_hull_slack_max)
    if VecLength(VecSub(now.hull, before.hull)) > hull_slack then return false end
    if attempts >= parked_part_attempts then return true end
    local slack = math.min(parked_part_slack * (1 + attempts), parked_hull_slack)
    for body, points in pairs(now.parts) do
        local old = before.parts[body]
        if not old then return false end
        for index, point in ipairs(points) do
            if VecLength(VecSub(point, old[index])) > slack then return false end
        end
    end
    return true
end

local function parked_mass()
    local mass = 0
    for _, body in ipairs(GetJointedBodies(aircraft.body)) do
        if IsHandleValid(body) then mass = mass + GetBodyMass(body) end
    end
    return mass
end

local function parked_quiet_tick(dt)
    if not parked_undisturbed() then
        leave_parked_quiet()
        return false
    end

    local body = aircraft.body
    local active = IsBodyActive(body)
    if parked_quiet then
        local moved = VecLength(VecSub(GetBodyTransform(body).pos, parked_quiet.position)) > parked_quiet_reach
        local woken = active and not parked_quiet.active
        local damaged = GetVehicleHealth(aircraft.vehicle) ~= parked_quiet.health
        parked_quiet.wait = parked_quiet.wait + dt
        if parked_quiet.wait >= parked_check_interval then
            parked_quiet.wait = 0
            damaged = damaged or math.abs(parked_mass() - parked_quiet.mass) > 0.01
        end
        if moved or woken or damaged then
            leave_parked_quiet()
            return false
        end
        parked_quiet.active = active
        if active then DriveVehicle(aircraft.vehicle, 0, 0, true) end
        return true
    end

    DriveVehicle(aircraft.vehicle, 0, 0, true)
    if not parked_sample then
        parked_sample = parked_pose()
        parked_wait = 0
        parked_attempts = 0
        return false
    end
    parked_wait = parked_wait + dt
    if parked_wait < parked_settle_time then return false end

    local pose = parked_pose()
    if parked_attempts > 1 and parked_calm(parked_sample, pose, parked_attempts) then
        parked_quiet = {position = pose.hull, health = GetVehicleHealth(aircraft.vehicle), active = active,
            mass = parked_mass(), wait = 0}
        return true
    end
    parked_sample = pose
    parked_wait = 0
    parked_attempts = parked_attempts + 1
    return false
end

local function crash_glide_active()
    local glide = aircraft.crash_glide
    if not glide or glide.done then return false end
    local now = GetTime()
    if not pilot or aircraft.hull_exploded or aircraft.grounded or now - glide.start > crash_glide_max_time
        or (now - glide.start > 1 and VecLength(GetBodyVelocity(aircraft.body)) < 1.5) then
        glide.done = true
        return false
    end
    return true
end

local function crash_glide_axis(positive, negative)
    return (pilot_input_down(positive) and 1 or 0) - (pilot_input_down(negative) and 1 or 0)
end

local function steer_crash_glide()
    if GetMaxPlayers() == 1 then SetBool("game.vehicle.interactive", false) end
    local body = aircraft.body
    local transform = GetBodyTransform(body)
    local controls = param.controls
    local pitch = crash_glide_axis(pitchforward_key, pitchbackward_key) * pilot_pitch_strength()
    local roll = crash_glide_axis(rollleft_key, rollright_key)
    local yaw = crash_glide_axis(yawleft_key, yawright_key)
    local turn = Vec(-pitch * controls.pitch, yaw * controls.yaw * 0.9, roll * controls.roll)
    SetBodyAngularVelocity(body, VecAdd(GetBodyAngularVelocity(body), TransformToParentVec(transform, VecScale(turn, crash_glide_authority))))

    local up = TransformToParentVec(transform, Vec(0, 1, 0))
    local drift = VecScale(Vec(up[1], 0, up[3]), crash_glide_steer * delta * (aircraft.rotor_lift or 1))
    SetBodyVelocity(body, VecAdd(GetBodyVelocity(body), drift))
end

function server.tick(dt)
    if not initialised then return end
    advance_part_checks(dt)
    nozzle_active = false
    update_aircraft_wreck_scatter(dt)
    update_aircraft_wreck_wake(dt)
    if aircraft.crashed and aircraft.transform then start_aircraft_debris_cleanup(aircraft.transform.pos) end
    update_aircraft_debris_cleanup(dt)
    update_interior_details(dt)
    if not IsHandleValid(aircraft.vehicle) or not IsHandleValid(aircraft.body) then
        if not aircraft.crashed and aircraft.transform then start_aircraft_wreck_wake(aircraft.transform.pos) end
        aircraft.crashed = true
        aircraft.startup = false
        aircraft.damage_blasts = nil
        release_crash_controls()
        delta = dt
        if weapons_spawned then weapons_tick() end
        share("loops", nil)
        share("gunfire", nil)
        share("crashed", 2)
        share("projectileTrails", weapons_spawned and projectile_trails_frame or nil)
        interact_tick()
        flares_tick(dt)
        return
    end

    delta = dt
    update_flight_controls()
    rearm_tick(dt)
    if not aircraft.crashed and parked_quiet_tick(dt) then return end
    if not aircraft.crashed and skip_idle_tick() then return end
    if not aircraft.wreck_detached then impact_tick(dt) end
    update_variables()
    local was_started = aircraft.startup
    vehicle_tick()
    update_autopilot(was_started)
    interact_tick()
    flares_tick(dt)

    if param.type == "helicopter" and aircraft.grounded then
        DriveVehicle(aircraft.vehicle, 0, 0, true)
        if not pilot then
            aircraft.velocity = Vec(aircraft.velocity[1] * 0.9, aircraft.velocity[2], aircraft.velocity[3] * 0.9)
        end
    end

    if aircraft.crashed then
        if not aircraft.crash_glide then
            aircraft.crash_glide = {
                start = GetTime(),
                done = param.type ~= "helicopter" or not pilot or aircraft.grounded
                    or aircraft.critical_damage or aircraft.severe_hull_loss,
            }
        end
        release_crash_controls()
        if crash_glide_active() then
            steer_crash_glide()
        else
            if not HasTag(aircraft.vehicle, "nodrive") then SetTag(aircraft.vehicle, "nodrive") end
            if pilot then SetPlayerVehicle(0, pilot) end
        end
        if weapons_spawned then weapons_tick() end
        finish_flight_frame()
        if (aircraft.critical_damage or aircraft.severe_hull_loss) and not aircraft.hull_exploded
            and IsHandleValid(aircraft.body) then
            aircraft.hull_exploded = true
            queue_hull_blast()
        end
        update_aircraft_damage_blasts(dt)
        detach_wreck_from_vehicle(dt)
        return
    end

    lighting_tick()
    cockpit_tick()
    landing_tick()

    if hasHook then hook_tick() end
    if hasRamp then ramp_tick() end
    if hasVTOL then vtol_tick() end
    if hasFlaps then surfaces_tick() end
    if param.loadout ~= nil or param.weapons ~= nil then
        weapons_tick()
    elseif HasTag(aircraft.vehicle, "weapon") then
        RemoveTag(aircraft.vehicle, "weapon")
    end

    if param.type == "helicopter" then
        if not hasVTOL then
            helicopter_flight_tick(1)
        else
            helicopter_flight_tick(1 - vtolDone)
            plane_flight_tick(vtolDone)
        end
    elseif not hasVTOL then
        plane_flight_tick(1)
    else
        plane_flight_tick(1 - vtolDone)
        helicopter_flight_tick(vtolDone)
    end
    flight_step_done = false

    finish_flight_frame()
    update_aircraft_damage_blasts(dt)
end

local function repeat_flight_step()
    local frame = delta
    delta = 0
    update_variables()
    if param.type == "helicopter" then
        helicopter_flight_step()
        if hasVTOL then plane_flight_step() end
    else
        plane_flight_step()
        if hasVTOL then helicopter_flight_step() end
    end
    delta = frame
end

function server.update()
    if not initialised or aircraft.crashed or not IsHandleValid(aircraft.vehicle)
        or not IsHandleValid(aircraft.body) or HasTag(aircraft.vehicle, "spawning") then
        return
    end

    if nozzle_active then nozzle_vectoring() end
    if not aircraft.inside and not aircraft.startup and aircraft.engines.working <= 0 then
        if IsBodyActive(aircraft.body) then
            cockpit_update()
            hold_parked_turrets()
            hold_parking_spot()
        end
        fit_gear_height(GetTimeStep())
        return
    end

    if flight_step_done then repeat_flight_step() end
    flight_step_done = true
    helicopter_hover_update()
    SetBodyAngularVelocity(aircraft.body, aircraft.angular)
    SetBodyVelocity(aircraft.body, aircraft.velocity)
    hold_parking_spot()
    fit_gear_height(GetTimeStep())
    if hasHook then hook_update() end
    cockpit_update()
    if hasTurret then apply_turret_orientation() end
end

function server.postUpdate()
    if initialised then update_cabin_exit() end
end

function client.init()
    folder = GetStringParam("name", "")
    param = aircraft_config[folder]
    if not param then return end
    config_init()
    keys_init()
    aircraft_sound_init()
    metric = GetString("savegame.mod.ava.keys.ui_flight_unit") == "metric"
end

function client.handleCommand(cmd)
    if cmd ~= "quickload" then return end

    client_vehicle = 0
    client_active = false
    control_hints = nil
    control_hints_armed = nil
    client_stream_lights = nil
    client_vtol_lights = nil
    if param then
        keys_init()
        aircraft_sound_init()
    else
        client.init()
    end
end

local exhaust_effects = {
    jet = jet_particle,
    turbine = turbine_particle,
    turbofan = turbofan_particle,
    piston = piston_particle,
}

function client.tick(dt)
    client_active = false
    if not param then return end
    if client_vehicle == 0 then client_vehicle = FindVehicle() end
    if client_vehicle == 0 or not IsHandleValid(client_vehicle) then return end

    local settings_rev = GetInt("savegame.mod.ava.settings_rev")
    if settings_rev ~= client_settings_rev then
        client_settings_rev = settings_rev
        keys_init()
        metric = GetString("savegame.mod.ava.keys.ui_flight_unit") == "metric"
        control_hints = nil
    end

    delta = dt
    accelerationDelta = shared.throttle or 0
    local local_pilot = IsPlayerVehicleDriver(client_vehicle)
    send_flight_controls(local_pilot, dt)
    send_turret_view(local_pilot)
    local client_body = GetVehicleBody(client_vehicle)
    play_aircraft_loops(client_body ~= 0 and IsHandleValid(client_body) and GetBodyTransform(client_body) or nil)
    aircraft_sound_tick(dt, client_body)
    play_weapon_projectile_trails()
    play_client_tracers(dt, client_vehicle)
    draw_beacon_glow()

    local effect = exhaust_effects[param.exhaust.type]
    local exhausts = shared.exhausts
    local powers = shared.enginePowers
    if effect and exhausts and powers then
        local carry = client_body ~= 0 and IsHandleValid(client_body) and GetBodyVelocity(client_body) or Vec(0, 0, 0)
        for i = 1, #exhausts do
            local power = powers[i] or 0
            if power > 0 then
                for j = 1, #exhausts[i] do
                    local exhaust = exhausts[i][j]
                    if IsHandleValid(exhaust) then
                        effect(GetLightTransform(exhaust), {working = power, velocity = carry, dt = dt})
                    end
                end
            end
        end
    end

    if shared.wingStream then
        local body = GetVehicleBody(client_vehicle)
        if body ~= 0 and IsHandleValid(body) then
            client_stream_lights = client_stream_lights or FindLights("stream")
            draw_wind_tip_effect(client_stream_lights, GetBodyTransform(body), shared.wingStream)
        end
    end
    if shared.vtolDownwash then
        client_vtol_lights = client_vtol_lights or FindLights("vtol")
        draw_vtol_particles(client_vtol_lights, shared.vtolDownwash)
    end
    if shared.engineDamage and shared.engineShapes then
        draw_engine_damage(shared.engineShapes, shared.engineDamage, shared.hullDamage or 0, dt)
    end

    client_active = local_pilot and shared.pilot == GetLocalPlayer() and shared.flight ~= nil
    if client_active then
        draw_hook_target(client_vehicle)
        aircraft_hud_tick()
        controls_ui_tick()
    end
    target_lock_sound_tick(dt, client_active)
end

function client.draw()
    local features = shared.features
    if not client_active or not features or not shared.flight or not IsHandleValid(client_vehicle) then return end

    local body = GetVehicleBody(client_vehicle)
    if body == 0 or not IsHandleValid(body) then return end

    local flight = shared.flight
    aircraft = {
        inside = true, vehicle = client_vehicle, body = body,
        euler = {}, startup = flight.startup, grounded = flight.grounded,
        hover = flight.hover, health = flight.health, autopilot = flight.autopilot, fuel = flight.fuel,
    }
    update_variables()
    local altitude_shape = features.altitudeShape
    if altitude_shape and altitude_shape ~= 0 and IsHandleValid(altitude_shape) then
        aircraft.altitude = GetShapeWorldTransform(altitude_shape).pos[2]
    else
        aircraft.altitude = aircraft.transform.pos[2]
    end
    hasAirBrakes = features.airbrakes
    hasLandingGear = features.gear
    hasNavigationLights = features.navigation
    hasInteriorLights = features.interior
    hasLandingLights = features.landing
    hasVTOL = features.vtol
    hasRamp = features.ramp
    hasHook = features.hook
    hasFlares = features.flares
    gear_up = flight.gearUp
    vtolDone = flight.vtol
    apply_aircraft_weapon_hud_state(shared.weaponHud)

    UiPush()
    SetBool("game.vehicle.interactive", false)
    if GetBool("savegame.mod.ava.keys.ui_controls") then
        if aircraft.startup then
            local pad = gamepad_active()
            if not control_hints or control_hints_armed ~= hasWeapons or control_hints_pad ~= pad then
                control_hints = create_controls_ui_groups()
                control_hints_armed = hasWeapons
                control_hints_pad = pad
            end
            aircraft_hints_ui(control_hints)
        else
            local label = features.engineCount > 1 and "Start Engines" or "Start Engine"
            local start_controls = {{control_label("start_key"), label}}
            aircraft_hints_ui({start_controls})
        end
    end

    if aircraft.startup and GetBool("savegame.mod.ava.keys.ui_flight_display") then
        emergency_handler()
    end

    aircraft_rearm_ui(shared.rearm)
    if aircraft_hud_visible() then
        if hasWeapons then aircraft_weapon_ui() end
        aircraft_hud_ui()
    end
    UiPop()
end
