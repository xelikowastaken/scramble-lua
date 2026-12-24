local control_names = {
    "yawleft_key", "yawright_key", "pitchforward_key", "pitchbackward_key",
    "rollleft_key", "rollright_key", "throttle_key", "throttledown_key",
    "brake_key", "start_key", "landing_gear_key", "ramp_key", "hover_key",
    "vtol_key", "hook_key", "auto_pilot_key", "landinglight_key",
    "interiorlight_key", "navigationlight_key", "switch_weapon_key",
    "fire_key", "flare_key", "stop_key",
}

local controls = {held = 0, pressed = 0}
local frame_pressed = 0
local last_mask = -1
local sent_turret_view
local received_turret_view
local was_local_pilot = false
local autopilot_request
local send_timer = 0
local queued_loops
local queued_gunfire
local gunfire_until = 0
local interactions = {}
local loaded_sounds = {}
local loaded_loops = {}

local gamepad_device = 2

local gamepad_actions = {
    throttle_key = "up", throttledown_key = "down",
    rollleft_key = "left", rollright_key = "right",
    yawleft_key = "vehiclelower", yawright_key = "vehicleraise",
    brake_key = "handbrake", start_key = "vehicleaction", stop_key = "vehicleaction", fire_key = "extra6",
    switch_weapon_key = "extra4", hover_key = "extra5", auto_pilot_key = "extra0",
    landinglight_key = "extra1", navigationlight_key = "extra1", interiorlight_key = "extra1",
    vtol_key = "extra2", hook_key = "extra3", flare_key = "flashlight",
}
local gamepad_wheel = {landing_gear_key = 1, ramp_key = -1}
local gamepad_pitch = {pitchforward_key = 1, pitchbackward_key = -1}
local gamepad_pitch_min_rate = 1.5
local gamepad_pitch_full_rate = gamepad_pitch_min_rate
local last_pitch_axis = 0

local function has_control(mask, index)
    return type(index) == "number" and math.floor(mask / 2 ^ (index - 1)) % 2 == 1
end

function gamepad_active()
    return LastInputDevice() == gamepad_device
end

local function gamepad_pitch_axis(look, dt)
    if not dt or dt <= 0 then return 0 end
    local rate = -look / dt
    local decayed = gamepad_pitch_full_rate * math.exp(-dt * 0.3)
    gamepad_pitch_full_rate = math.max(gamepad_pitch_min_rate, decayed, math.abs(rate))
    local axis = clamp(rate / gamepad_pitch_full_rate, -1, 1)
    if math.abs(axis) < 0.05 then return 0 end
    return math.floor(axis * 20 + 0.5) / 20
end

local function gamepad_control(name, wheel, pitch_axis)
    local action = gamepad_actions[name]
    if action then return InputDown(action), InputPressed(action) end
    local direction = gamepad_wheel[name]
    if direction then
        local hit = wheel * direction > 0
        return hit, hit
    end
    direction = gamepad_pitch[name]
    if direction then return pitch_axis * direction > 0, false end
    return false, false
end

function pilot_pitch_strength()
    local axis = controls.player == pilot and controls.pitchAxis
    if not axis or axis == 0 then return 1 end
    return math.abs(axis)
end

function initialise_server_controls()
    for index, name in ipairs(control_names) do
        _G[name] = index
    end
end

function pilot_flight_input_ready()
    return controls.player == pilot
end

function pilot_input_down(key)
    if not pilot or not key then return false end
    return controls.player == pilot and has_control(controls.held, key)
end

function pilot_input_pressed(key)
    if not pilot or not key then return false end
    if key == "interact" then return InputPressed(key, pilot) end
    return has_control(frame_pressed, key)
end

function player_interacted_with(shape)
    return interactions[shape]
end

function has_pending_interactions()
    return next(interactions) ~= nil
end

local function valid_mask(value)
    return type(value) == "number" and value >= 0 and value < 2 ^ #control_names and value % 1 == 0
end

local function valid_view_vector(vector, limit)
    if type(vector) ~= "table" then return false end
    for index = 1, 3 do
        local axis = vector[index]
        if type(axis) ~= "number" or not (math.abs(axis) < limit) then return false end
    end
    return true
end

function server.receive_turret_view(player, origin, direction)
    if not aircraft or not aircraft.transform or type(player) ~= "number" or player <= 0 or player % 1 ~= 0
        or not IsPlayerValid(player) or not IsPlayerVehicleDriver(aircraft.vehicle, player)
        or not valid_view_vector(origin, math.huge) or not valid_view_vector(direction, 1.001)
        or VecLength(VecSub(origin, aircraft.transform.pos)) > 128 then
        return
    end
    local length = VecLength(direction)
    if length < 0.99 or length > 1.01 then return end

    received_turret_view = {player = player, origin = origin, direction = VecScale(direction, 1 / length), time = GetTime()}
end

function pilot_weapon_view()
    local view = received_turret_view
    if view and view.player == pilot and GetTime() - view.time <= 0.45 then
        return view.origin, view.direction
    end
    local camera = GetPlayerCameraTransform(pilot)
    return camera.pos, TransformToParentVec(camera, Vec(0, 0, -1))
end

function server.receive_flight_controls(player, held, pressed, pitch_axis)
    if not aircraft or type(player) ~= "number" or player <= 0 or player % 1 ~= 0
        or not IsPlayerValid(player)
        or not valid_mask(held) or not valid_mask(pressed) then
        return
    end

    local driving = IsPlayerVehicleDriver(aircraft.vehicle, player)
    if has_control(pressed, auto_pilot_key) and (driving or can_finish_autopilot_request(player)) then
        autopilot_request = {player = player, time = GetTime()}
    end
    if not driving then return end

    if controls.player ~= player then
        controls = {player = player, held = 0, pressed = 0}
    end
    controls.held = held
    controls.received = GetTime()
    if type(pitch_axis) == "number" and pitch_axis == pitch_axis then
        controls.pitchAxis = clamp(pitch_axis, -1, 1)
    else
        controls.pitchAxis = nil
    end
    for index = 1, #control_names do
        if has_control(pressed, index) and not has_control(controls.pressed, index) then
            controls.pressed = controls.pressed + 2 ^ (index - 1)
        end
    end
end

function consume_autopilot_request(player)
    if not autopilot_request or autopilot_request.player ~= player then return false end

    local requested_at = autopilot_request.time
    autopilot_request = nil
    return GetTime() - requested_at <= 0.4
end

function update_flight_controls()
    pilot = nil
    for shape in pairs(interactions) do
        interactions[shape] = nil
    end
    for _, player in ipairs(GetAllPlayers()) do
        if not pilot and IsPlayerVehicleDriver(aircraft.vehicle, player) then
            pilot = player
        end
        if InputPressed("interact", player) then
            local shape = GetPlayerInteractShape(player)
            if not shape or shape == 0 then shape = nearby_aircraft_interaction(player) end
            if shape and shape ~= 0 and not interactions[shape] then
                interactions[shape] = player
            end
        end
    end

    if controls.player and (controls.player ~= pilot or GetTime() - controls.received > 0.6) then
        controls = {held = 0, pressed = 0}
    end
    if received_turret_view and received_turret_view.player ~= pilot then
        received_turret_view = nil
    end
    frame_pressed = controls.pressed
    controls.pressed = 0
end

function send_flight_controls(local_pilot, dt)
    if not local_pilot then
        local autopilot_pressed = (auto_pilot_key and auto_pilot_key ~= "" and InputPressed(auto_pilot_key))
            or (gamepad_active() and InputPressed(gamepad_actions.auto_pilot_key))
        if was_local_pilot and autopilot_pressed then
            for index, name in ipairs(control_names) do
                if name == "auto_pilot_key" then
                    ServerCall("server.receive_flight_controls", GetLocalPlayer(), 0, 2 ^ (index - 1))
                    break
                end
            end
        end
        was_local_pilot = false
        last_mask = -1
        return
    end
    was_local_pilot = true

    local held = 0
    local pressed = 0
    if GetBool("level.mod.ava.settings_open") then
        if last_mask ~= 0 then
            ServerCall("server.receive_flight_controls", GetLocalPlayer(), 0, 0, 0)
            last_mask = 0
            last_pitch_axis = 0
        end
        return
    end
    local pad = gamepad_active()
    local wheel = pad and InputValue("mousewheel") or 0
    local pitch_axis = pad and gamepad_pitch_axis(InputValue("cameray"), dt) or 0
    for index, name in ipairs(control_names) do
        local key = _G[name]
        local down, hit = false, false
        if key and key ~= "" then
            down, hit = InputDown(key), InputPressed(key)
        end
        if pad then
            local pad_down, pad_hit = gamepad_control(name, wheel, pitch_axis)
            down, hit = down or pad_down, hit or pad_hit
        end
        local bit = 2 ^ (index - 1)
        if down then held = held + bit end
        if hit then pressed = pressed + bit end
    end

    send_timer = send_timer + dt
    if held ~= last_mask or pressed ~= 0 or pitch_axis ~= last_pitch_axis or send_timer >= 0.2 then
        ServerCall("server.receive_flight_controls", GetLocalPlayer(), held, pressed, pitch_axis)
        last_mask = held
        last_pitch_axis = pitch_axis
        send_timer = 0
    end
end

function send_turret_view(local_pilot)
    local hud = shared.weaponHud
    if not local_pilot or not hud or not hud.weapon or hud.weapon.type ~= "turret" then
        sent_turret_view = nil
        return
    end

    local now = GetTime()
    local last = sent_turret_view
    if last and now - last.time < 0.04 then return end

    local camera = GetCameraTransform()
    local direction = TransformToParentVec(camera, Vec(0, 0, -1))
    if last and now - last.time < 0.2 and VecDot(direction, last.direction) >= 0.99999
        and VecLength(VecSub(camera.pos, last.origin)) < 0.1 then
        return
    end

    ServerCall("server.receive_turret_view", GetLocalPlayer(), camera.pos, direction)
    sent_turret_view = {origin = camera.pos, direction = direction, time = now}
end

function aircraft_load_sound(path)
    return path
end

function aircraft_load_loop(path)
    return path
end

function aircraft_play_sound(path, position, volume, kind)
    if path then ClientCall(0, "client.play_aircraft_sound", path, position, volume, kind) end
end

function client.play_aircraft_sound(path, position, volume, kind)
    if not loaded_sounds[path] then loaded_sounds[path] = LoadSound(path) end
    PlaySound(loaded_sounds[path], position, volume * sound_volume(kind))
end

function pilot_play_sound(path, volume, kind)
    if pilot then ClientCall(pilot, "client.play_pilot_sound", path, volume, kind) end
end

function client.play_pilot_sound(path, volume, kind)
    client.play_aircraft_sound(path, GetCameraTransform().pos, volume, kind)
end

function aircraft_play_loop(path, position, volume, kind)
    if path and volume > 0 then
        queued_loops = queued_loops or {}
        queued_loops[#queued_loops + 1] = {path, position, volume, kind}
    end
end

function aircraft_gunfire(sound, position)
    queued_gunfire = {sound = sound, position = position}
    gunfire_until = GetTime() + 0.08
end

function play_aircraft_loops(transform)
    local loops = shared.loops
    if not loops or not transform then return end
    for index = 1, #loops do
        local path, position, volume, kind = unpack(loops[index])
        if not loaded_loops[path] then loaded_loops[path] = LoadLoop(path) end
        PlayLoop(loaded_loops[path], TransformToParentPoint(transform, position), volume * sound_volume(kind), true, 1)
    end
end

local sent_shared = {}
local hud_sent_time = 0
local hud_interval = 0.05

local function quantize(value, step)
    return math.floor(value / step + 0.5) * step
end

local function same_value(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for key, value in pairs(a) do
        if not same_value(value, b[key]) then return false end
    end
    for key in pairs(b) do
        if a[key] == nil then return false end
    end
    return true
end

local function copy_value(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy_value(item) end
    return result
end

function share(key, value)
    if not same_value(sent_shared[key], value) then
        sent_shared[key] = copy_value(value)
        shared[key] = copy_value(value)
    end
end

local function local_loops()
    if not queued_loops or not aircraft.transform then return nil end
    local loops = {}
    for index, loop in ipairs(queued_loops) do
        local position = TransformToLocalPoint(aircraft.transform, loop[2])
        loops[index] = {
            loop[1],
            Vec(quantize(position[1], 0.25), quantize(position[2], 0.25), quantize(position[3], 0.25)),
            quantize(loop[3], 0.05),
            loop[4],
        }
    end
    return loops
end

local function local_gunfire()
    if not queued_gunfire or not aircraft.transform or GetTime() > gunfire_until then return nil end
    local position = TransformToLocalPoint(aircraft.transform, queued_gunfire.position)
    return {
        sound = queued_gunfire.sound,
        position = Vec(quantize(position[1], 0.25), quantize(position[2], 0.25), quantize(position[3], 0.25)),
    }
end

local function share_engine_sound()
    local rotors = {}
    for index = 1, #propeller_list do
        local propeller = propeller_list[index]
        rotors[index] = propeller.destroyed and 0 or quantize(propeller.working or 0, 0.05)
    end
    share("rotorPowers", rotors)
    share("crashed", aircraft.crashed and (aircraft.hull_exploded and 2 or 1) or nil)
    share("gunfire", local_gunfire())
    if param.type == "helicopter" then
        local load = (aircraft.grounded and 0.15 or 0.5) + math.max(0, aircraft.collective or 0) * 0.4
        share("rotorLoad", quantize(clamp(load, 0, 1), 0.1))
    end
end

local function share_weapon_hud()
    local hud = not aircraft.crashed and aircraft_weapon_hud_state() or nil
    if hud and hud.reticle and aircraft.transform then
        local reticle = TransformToLocalPoint(aircraft.transform, hud.reticle)
        hud.reticle = Vec(quantize(reticle[1], 0.25), quantize(reticle[2], 0.25), quantize(reticle[3], 0.25))
        if hud.lock_distance then hud.lock_distance = quantize(hud.lock_distance, 1) end
    end

    local previous = sent_shared.weaponHud
    if hud and previous then
        local reticle_only = true
        for key, value in pairs(hud) do
            if key ~= "reticle" and not same_value(value, previous[key]) then reticle_only = false end
        end
        for key in pairs(previous) do
            if hud[key] == nil then reticle_only = false end
        end
        if reticle_only and GetTime() - hud_sent_time < hud_interval then return end
    end
    if not same_value(previous, hud) then hud_sent_time = GetTime() end
    share("weaponHud", hud)
end

function finish_flight_frame()
    share("projectileTrails", projectile_trails_frame)
    share("loops", local_loops())
    queued_loops = nil
    share_engine_sound()

    local stream = (wing_stream_effect or 0) > 0 and wing_stream_effect or nil
    share("wingStream", stream)
    wing_stream_effect = 0
    share("vtolDownwash", vtol_downwash)
    vtol_downwash = nil
    share("throttle", quantize(accelerationDelta or 0, 0.02))
    share("pilot", pilot or 0)

    local powers = {}
    for index = 1, #engine_list do
        powers[index] = quantize(engine_list[index].working, 0.05)
    end
    share("enginePowers", powers)

    local damage = {}
    for index = 1, #engine_list do
        local engine = engine_list[index]
        damage[index] = engine.destroyed and 1 or math.floor(clamp((1 - engine.health) / 0.4, 0, 1) * 10) / 10
    end
    local smoking = damage_smoke_active()
    share("engineDamage", smoking and damage or nil)
    share("hullDamage", smoking and hull_smoke_level() or nil)

    if not pilot then
        share("flight", nil)
        share("weaponHud", nil)
        return
    end

    share("flight", {
        startup = aircraft.startup, grounded = aircraft.grounded,
        hover = aircraft.hover, health = quantize(aircraft.health or 1, 0.01), autopilot = auto_pilot_mode == true,
        gearUp = gear_up, vtol = quantize(vtolDone or 0, 0.02), fuel = quantize(aircraft.fuel or 1, 0.001),
    })
    share_weapon_hud()
end
