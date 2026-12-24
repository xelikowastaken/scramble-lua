local launch_sounds = {
    rocket = {path = "tools/launcher0.ogg", volume = 3},
    salvo = {path = "tools/launcher0.ogg", volume = 2.2},
    missile = {path = "tools/launcher0.ogg", volume = 3},
    bomb = {path = "tools/launcher0.ogg", volume = 1},
}

pylons_list = {}
turret_list = {}
cannon_list = {}

projectile_doors = {}
bullet_projectile_list = {}

weapons_order = {}
weapons_data = {}
active_projectiles = {}
weapon_selected = ""
weapon_type = ""
weapon_reticle_positions = Vec(0, 0, 0)

weapon_index = 1

local tracer_interval = 0.05

function gun_trigger(gun)
    gun.tracer_cooldown = math.max(0, (gun.tracer_cooldown or 0) - delta)
    gun.firing = false

    if not pilot_input_down(fire_key) or not (infinite_ammo or gun.ammo > 0) then
        gun.spin = math.max(0, (gun.spin or 0) - delta)
        gun.cycle = gun.delay
        return false
    end

    gun.spin = math.min((gun.spin or 0) + delta, gun.spinup or 0)
    gun.firing = true
    if gun.spin < (gun.spinup or 0) then
        return false
    end

    gun.cycle = (gun.cycle or gun.delay) + delta
    local rounds = math.floor(gun.cycle / gun.delay)
    gun.cycle = gun.cycle - rounds * gun.delay
    if rounds == 0 then
        return false
    end
    if not infinite_ammo then
        rounds = math.min(rounds, gun.ammo)
        gun.ammo = gun.ammo - rounds
    end

    if gun.tracer_cooldown > 0 then
        return false
    end
    gun.tracer_cooldown = math.max(gun.delay, tracer_interval) - delta * (gun.delay >= tracer_interval and 1.5 or 0.5)
    return true
end

infinite_ammo = GetBool("savegame.mod.ava.keys.infinite_ammo")


hasTurret = false
hasCannon = false
hasWeapons = false
hasPylons = false

weapons_spawned = false



local function load_pod(pylon, spec)
    local slots = #pylon.projectiles
    local capacity = spec.pods and spec.pods[slots]
    if not capacity then return end
    for i = 1, capacity - slots do
        local slot = pylon.projectiles[#pylon.projectiles - slots + 1 + (i - 1) % slots]
        table.insert(pylon.projectiles, i, {shapes = slot.shapes, spawn_handle = slot.spawn_handle, keep = true})
    end
end

function attachment_init()
    local spawn_attachments = 0
    local pylon_shapes_raw = FindShapes("pylon")
    local pylon_lights = FindLights("pylon")
    local door_handles = FindBodies("projectile_door")
    local pylon_data = {}

    if param.static_loadout then
        for i=1, #param.loadout do
            table.insert(pylon_data, 2)
        end
    else
        pylon_data = read_aircraft_loadout(folder)
    end

    local dynamic_pyl_found = false
    for i=1, #pylon_shapes_raw do
        local s = pylon_shapes_raw[i]
        if not dynamic_pyl_found and (GetTagValue(s, "pylon") == "") then
            dynamic_pyl_found = true
        end
    end

    local count = 0
    for i=1, #pylon_data do
        if pylon_data[i] == 1 then
            count = count + 1
        end
    end

    if (count == #pylon_data and dynamic_pyl_found) or (spawn_attachments ~= 0 and dynamic_pyl_found) and not param.static_loadout then
        for i=1, #pylon_shapes_raw do
            Delete(pylon_shapes_raw[i])
        end
        for i=1, #pylon_lights do
            Delete(pylon_lights[i])
        end
    else
        hasPylons = true

        if spawn_attachments == 0 then
            for i=1, #pylon_lights do
                local loc = pylon_lights[i]
                local l = {
                    shapes = {},
                    joint_handles = {},
                    projectile_shapes = {},
                    handles = {},
                    projectiles_save = {},
                    projectiles = {},
                    destroyed = false,
                    guided = false,
                    local_trans = GetLightTransform(loc),
                    name = "",
                    colour_handle = GetLightShape(loc),
                    type = "",
                    tag = tonumber(GetTagValue(loc, "pylon")),
                    delay = 0
                }
            
                if HasTag(loc, "delay") then
                    l.delay = tonumber(GetTagValue(loc, "delay"))
                end

                pylons_list[l.tag] = l
                Delete(loc)
            end

            for i=1, #pylon_data do
                local py = pylons_list[i]
                local options = param.loadout[i]
                local name = py and options and options[(pylon_data[i] or 1) - 1]

                if name then
                    local trans = Transform(py.local_trans.pos, py.local_trans.rot)
                    local index = string.find(name, "_")
                    local n = string.sub(name, 1, index-1)
                    local handles = Spawn(string.format("MOD/attachments/%s/%s.xml", n, name), trans, false, true)
        
                    py.handles = handles
                    py.name = n
                    py.type = projectile_list[n].type
        
                    if not inList(weapons_order, n) then
                        table.insert(weapons_order, n)
                        weapons_data[n] = {title = projectile_list[n].title, type = projectile_list[n].type, ammo = 0, guided = false} 
                    end
                end
            end
        
            for i=1, #pylons_list do
                local pylon = pylons_list[i]
                local trigger_handles = {}
                local shape_handles = {}
                local handles = pylon.handles
        
                local pylon_shapes = {}
                local attach_shapes = {}
        
                for j=1, #pylon_shapes_raw do
                    local s = pylon_shapes_raw[j]
                    if (pylon.tag == tonumber(GetTagValue(s, "pylon"))) then
                        table.insert(pylon_shapes, s)
                    end
                end
        
                for i=1, #handles do
                    local h = handles[i]
                    local t = GetEntityType(h)
        
                    if (t == "trigger") then
                        table.insert(trigger_handles, h)
                    end
                    if (t == "shape") then
                        table.insert(shape_handles, h)
                    end
                    if (t == "joint") then
                        table.insert(pylon.joint_handles, h)
                    end
                end
        
                if #trigger_handles > 0 then
                    for j=1, #shape_handles do
                        local shape = shape_handles[j]
                        
                        if not HasTag(shape, "projectile") then
                            table.insert(attach_shapes, shape)
                        else
                            table.insert(pylon.projectile_shapes, shape)
                        end

                        set_collision_filter(shape, 2, 255-2)
                    end
        
                    for i=1, #trigger_handles do
                        local trigger = trigger_handles[i]
                        local shapes = {}
                        local light = nil
        
                        for j=1, #shape_handles do
                            local shape = shape_handles[j]
        
                            if HasTag(shape, "projectile") and IsShapeInTrigger(trigger, shape) then
                                local lights = GetShapeLights(shape)
        
                                if light == nil and #lights > 0 then
                                    light = lights[1]
                                end
                                table.insert(shapes, shape)
                            end
                        end
        
                        Delete(trigger)
                        table.insert(pylon.projectiles, {shapes = shapes, spawn_handle = light})
                    end
                else
                    for j=1, #shape_handles do
                        local shape = shape_handles[j]
                        local light = nil
                        set_collision_filter(shape, 2, 255-2)
        
                        if HasTag(shape, "projectile") then
                            local lights = GetShapeLights(shape)
        
                            if light == nil and #lights > 0 then
                                light = lights[1]
                            end
    
                            table.insert(pylon.projectiles, {shapes = {shape}, spawn_handle = light})
                        else
                            table.insert(attach_shapes, shape)
                        end
                    end
                end
        
                for j=1, #attach_shapes do
                    local s = attach_shapes[j]
                    if not HasTag(s, "ignore_paint") then
                        CopyShapePalette(pylon.colour_handle, s)
                    end
                end
        
                if projectile_list[pylon.name] then
                    load_pod(pylon, projectile_list[pylon.name])
                end

                local projectiles = pylon.projectiles
        
                for j=1, #projectiles do
                    local p = projectiles[j]
                    table.insert(pylon.projectiles_save, p)
                end
                for j=1, #attach_shapes do
                    table.insert(pylon.shapes, attach_shapes[j])
                end
                for j=1, #pylon_shapes do
                    table.insert(pylon.shapes, pylon_shapes[j])
                end
            end
        end
    end


    for i=1, #door_handles do
        local body = door_handles[i]
        local shapes = GetBodyShapes(body)

        local d = {
            shapes = shapes,
            voxels = {},
            joints = {},
            projectiles = {},
            open = false,
            destroyed = false,
            open_speed = 1,
            close_speed = 1,
        }

        local names = GetTagValue(body, "projectile_door")
        local length = string.len(names)
        local buf = ""
        
        for j=1, length do
            local c = string.sub(names, j, j)
            if not (j == length) then
                if c ~= ',' then
                    buf = buf .. c
                else
                    table.insert(d.projectiles, buf)
                    buf = ""
                end
            else
                local s = buf .. string.sub(names, j, length)
                table.insert(d.projectiles, s)
            end
        end
    
        for j=1, #shapes do
            local s = shapes[j]
            local joints = GetShapeJoints(s)
            set_collision_filter(s, 2, 255-2)
            d.voxels[j] = GetShapeVoxelCount(s)
            if #joints > 0 then
                table.insert(d.joints, joints[1])
            end
        end 
        table.insert(projectile_doors, d)
    end
end

local gravity = Vec(0, -9.8, 0)
local projectile_physics = {
    rocket = {burn = 0.8, thrust = 320, drag = 0.0003, ttl = 6, weathervane = 0.03},
    missile = {burn = 2.5, thrust = 140, drag = 0.00015, ttl = 12, weathervane = 0.03, turn_accel = 300, turn_rate = 4, fuse = 4},
    bomb = {burn = 0, thrust = 0, drag = 0.00008, ttl = 20, weathervane = 0.02},
}
local default_lock = {range = 800, min = 5, cone = 15}
local default_bullet_speed = 400
local projectile_floor = -250

local function weapon_physics(name, kind)
    local spec = projectile_list[name] or {}
    local phys = {}
    for key, value in pairs(projectile_physics[kind]) do
        phys[key] = spec[key] or value
    end
    return phys
end

local function scatter(direction, spread)
    if not spread then return direction end
    local angle = math.random() * 2 * math.pi
    local radius = math.sqrt(math.random()) * spread / 1000
    local side = VecNormalize(VecCross(direction, math.abs(direction[2]) < 0.9 and Vec(0, 1, 0) or Vec(1, 0, 0)))
    local up = VecCross(side, direction)
    local offset = VecAdd(VecScale(side, math.cos(angle) * radius), VecScale(up, math.sin(angle) * radius))
    return VecNormalize(VecAdd(direction, offset))
end

local function explosion_size(mass)
    return clamp(4 + math.log(mass / 227) / math.log(10), 0.5, 4)
end
missile_lock_target = nil
missile_lock_hud = nil
missile_lock_distance = nil
missile_seek_target = nil
missile_seek_progress = 0
missile_seek_hud = nil

local seek_time = 2.2
local seek_ideal = 0.2
local seek_hold = 0.3
local seek_grip = 3
local seek_lost = 0
local seek_weapon

local weather_interval = 1
local weather_seek = 0.3
local weather_range = 0.4
local weather_accuracy = 0.25
local wind_accuracy = 0.1
local wind_spread = 0.6
local lowest_accuracy = 0.35
local weather_time
local weather_haze = 0
local weather_wind = 0

local function environment_number(name)
    return tonumber((GetEnvironmentProperty(name))) or 0
end

local function fog_density()
    local start, finish, amount = GetEnvironmentProperty("fogParams")
    start, finish, amount = tonumber(start) or 0, tonumber(finish) or 0, tonumber(amount) or 1
    if finish <= 0 then return 0 end
    local density = finish < start and 0.9 or clamp((120 - finish) / 80, 0, 1)
    return density * clamp(amount, 0, 1)
end

local function update_weather()
    local now = GetTime()
    if weather_time and now >= weather_time and now - weather_time < weather_interval then return end
    weather_time = now

    local rain = clamp(environment_number("rain"), 0, 1)
    local snow = clamp(environment_number("snowamount") * 2.5, 0, 1)
    weather_haze = clamp(0.8 * fog_density() + 0.5 * rain + snow, 0, 1)

    local x, y, z = GetEnvironmentProperty("wind")
    local wind = VecLength(Vec(tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0))
    weather_wind = clamp(wind / 12, 0, 1)
end

local function missile_haze(spec)
    return weather_haze * (spec and spec.weather or 1)
end

local function missile_accuracy(spec)
    local accuracy = spec.accuracy - weather_accuracy * missile_haze(spec) - wind_accuracy * weather_wind
    return math.max(accuracy, math.min(spec.accuracy, lowest_accuracy))
end

local function own_bodies()
    if aircraft.body and IsHandleValid(aircraft.body) and IsBodyDynamic(aircraft.body) then
        return GetJointedBodies(aircraft.body)
    end
    return {}
end

local function shot_reject_bodies()
    local bodies = {}
    for _, body in ipairs(own_bodies()) do bodies[#bodies + 1] = body end
    for _, projectile in ipairs(active_projectiles) do
        if IsHandleValid(projectile.body) then bodies[#bodies + 1] = projectile.body end
    end
    return bodies
end

local function forget_rejected(bodies, body)
    for index = #bodies, 1, -1 do
        if bodies[index] == body then table.remove(bodies, index) end
    end
end

local function reject_own(bodies)
    if aircraft.vehicle and IsHandleValid(aircraft.vehicle) then
        QueryRejectVehicle(aircraft.vehicle)
    end
    QueryRejectBodies(bodies)
end

local function projectile_rotation(direction)
    return QuatRotateQuat(QuatLookAt(Vec(), direction), QuatEuler(0, 90, 0))
end

local function align_axis(rotation, axis, direction)
    local current = QuatRotateVec(rotation, axis)
    local cross = VecCross(current, direction)
    local length = VecLength(cross)
    local dot = VecDot(current, direction)
    if length < 0.000001 then
        if dot > 0 then return rotation end
        local side = math.abs(current[2]) < 0.9 and Vec(0, 1, 0) or Vec(1, 0, 0)
        return QuatRotateQuat(QuatAxisAngle(VecNormalize(VecCross(current, side)), 180), rotation)
    end
    local angle = math.deg(math.acos(clamp(dot, -1, 1)))
    return QuatRotateQuat(QuatAxisAngle(VecScale(cross, 1 / length), angle), rotation)
end

local function same_shape_size(a, b)
    local ax, ay, az = GetShapeSize(a)
    local bx, by, bz = GetShapeSize(b)
    return ax == bx and ay == by and az == bz
end

local function shape_center(shape)
    local x, y, z, scale = GetShapeSize(shape)
    scale = scale or 0.1
    return TransformToParentPoint(GetShapeWorldTransform(shape), Vec(x * scale * 0.5, y * scale * 0.5, z * scale * 0.5))
end

local function place_projectile(body, handles, lights, loaded_shape)
    local spawned = GetBodyTransform(body)
    local main = nil
    if lights[1] then
        local light_shape = GetLightShape(lights[1])
        if light_shape ~= 0 and IsHandleValid(loaded_shape) and same_shape_size(light_shape, loaded_shape) then main = light_shape end
    end
    if not main and IsHandleValid(loaded_shape) then
        for _, h in ipairs(handles) do
            if GetEntityType(h) == "shape" and same_shape_size(h, loaded_shape) then
                main = h
                break
            end
        end
    end

    local axis, center
    if lights[1] and lights[2] then
        local front = TransformToLocalPoint(spawned, GetLightTransform(lights[1]).pos)
        local back = TransformToLocalPoint(spawned, GetLightTransform(lights[2]).pos)
        axis = VecNormalize(VecSub(front, back))
        center = VecLerp(front, back, 0.5)
    else
        axis = Vec(1, 0, 0)
        local reference = main
        if not reference then
            for _, h in ipairs(handles) do
                if GetEntityType(h) == "shape" then reference = h break end
            end
        end
        center = reference and TransformToLocalPoint(spawned, shape_center(reference)) or Vec()
    end

    if main then
        local target = GetShapeWorldTransform(loaded_shape)
        local placement = TransformToParentTransform(target, TransformToLocalTransform(GetShapeLocalTransform(main), Transform()))
        SetBodyTransform(body, placement)
        spawned = placement
    end
    return axis, center, TransformToParentPoint(spawned, center)
end

local function rotate_towards(current, target, max_angle)
    local angle = math.acos(clamp(VecDot(current, target), -1, 1))
    if angle <= max_angle then
        return target
    end
    local s = math.sin(angle)
    if s < 0.001 then
        return current
    end
    local t = max_angle / angle
    return VecNormalize(VecAdd(VecScale(current, math.sin((1 - t) * angle) / s), VecScale(target, math.sin(t * angle) / s)))
end

local function step_projectile(state, phys, dt)
    local speed = VecLength(state.vel)
    if not state.guided and speed > 0.1 then
        state.dir = VecNormalize(VecLerp(state.dir, VecScale(state.vel, 1 / speed), math.min(1, speed * phys.weathervane * dt)))
    end
    local accel = VecAdd(gravity, VecScale(state.vel, -phys.drag * speed))
    if state.time >= state.delay and state.time < state.delay + phys.burn then
        accel = VecAdd(accel, VecScale(state.dir, phys.thrust))
    end
    state.vel = VecAdd(state.vel, VecScale(accel, dt))
    state.time = state.time + dt
end

local function release_state(position, kind, delay)
    local velocity = Vec()
    if aircraft.body and IsHandleValid(aircraft.body) then
        velocity = GetBodyVelocityAtPos(aircraft.body, position)
    end
    if kind == "bomb" or delay > 0 then
        velocity = VecAdd(velocity, TransformToParentVec(aircraft.transform, Vec(0, -5, 0)))
    end
    return {vel = velocity, dir = TransformToParentVec(aircraft.transform, Vec(0, 0, -1)), time = 0, delay = delay}
end

local function predict_impact(position, name, kind, delay)
    local phys = weapon_physics(name, kind)
    local state = release_state(position, kind, delay)
    local bodies = own_bodies()
    local step = kind == "bomb" and 0.1 or 0.05
    local pos = position
    while state.time < phys.ttl do
        step_projectile(state, phys, step)
        local travel = VecScale(state.vel, step)
        local length = VecLength(travel)
        if length > 0 then
            reject_own(bodies)
            local hit, dist = QueryRaycast(pos, VecScale(travel, 1 / length), length)
            if hit then
                return VecAdd(pos, VecScale(travel, dist / length))
            end
        end
        pos = VecAdd(pos, travel)
        if pos[2] < projectile_floor or IsPointInWater(pos) then
            return pos
        end
    end
    return pos
end

function target_point(vehicle)
    local body = GetVehicleBody(vehicle)
    return TransformToParentPoint(GetBodyTransform(body), GetBodyCenterOfMass(body)), body
end

local ccip_interval = 0.045
local ccip_time = -1
local ccip_spawn
local ccip_point

function return_aim_pos(pylon)
    local projectile = pylon.projectiles[1]
    local loaded_shape = GetLightShape(projectile.spawn_handle)
    local position = loaded_shape ~= 0 and IsHandleValid(loaded_shape) and shape_center(loaded_shape) or GetLightTransform(projectile.spawn_handle).pos

    if pylon.type == "missile" then
        local dir = TransformToParentVec(aircraft.transform, Vec(0, 0, -1))
        return VecAdd(position, VecScale(dir, 400))
    end
    local now = GetTime()
    if ccip_spawn ~= projectile.spawn_handle or now < ccip_time or now - ccip_time >= ccip_interval then
        ccip_time = now
        ccip_spawn = projectile.spawn_handle
        ccip_point = TransformToLocalPoint(aircraft.transform, predict_impact(position, pylon.name, pylon.type, pylon.type == "bomb" and 0 or pylon.delay))
    end
    return TransformToParentPoint(aircraft.transform, ccip_point)
end

local rocket_time = -1
launch_cooldown = {}
launch_last = {}
launch_requested = false

function weapon_in_flight(name)
    for _, projectile in ipairs(active_projectiles) do
        if projectile.name == name and IsHandleValid(projectile.body) then
            return true
        end
    end
    return false
end

local function pylon_holder_body(pylon)
    for _, shape in ipairs(pylon.shapes) do
        if IsHandleValid(shape) and not HasTag(shape, "pylon") and #GetShapeJoints(shape) > 0 then
            local body = GetShapeBody(shape)
            if body ~= aircraft.body then return body end
        end
    end
end

local function keep_projectiles_on_pylon(pylon)
    if not pylon.shape_home then
        pylon.shape_home = {}
        local holder = pylon_holder_body(pylon)
        if not holder or not IsHandleValid(holder) then return end
        local holder_transform = GetBodyTransform(holder)
        for _, projectile in ipairs(pylon.projectiles_save) do
            for _, shape in ipairs(projectile.shapes) do
                if IsHandleValid(shape) and #GetShapeJoints(shape) == 0 then
                    pylon.shape_home[shape] = {body = holder, transform = TransformToLocalTransform(holder_transform, GetShapeWorldTransform(shape))}
                end
            end
        end
    end
    for shape, home in pairs(pylon.shape_home) do
        if IsHandleValid(shape) and IsHandleValid(home.body) then
            local body = GetShapeBody(shape)
            if body ~= home.body then
                SetShapeBody(shape, home.body, home.transform)
                if IsHandleValid(body) and #GetBodyShapes(body) == 0 then Delete(body) end
            end
        end
    end
end

function attachment_tick()
    local ammo_sum = {}
    local ready_pylon_found = false

    local door_move = 0
    local door_max = 0

    for i=1, #projectile_doors do
        local door = projectile_doors[i]
        local joints = door.joints
        local shapes = door.shapes

        for k=1, #shapes do
            local s = shapes[k]
            if part_voxels(s) < math.max(1, door.voxels[k] * 0.5) then
                door.destroyed = true
            end
        end

        if not door.destroyed then
            if inList(door.projectiles, weapon_selected) then
                for k=1, #joints do
                    local j = joints[k]
                    local min, max = GetJointLimits(joints[k])
                    SetJointMotor(j, -door.open_speed)
                    door_max = door_max + max
                    door_move = door_move + GetJointMovement(j)
                end
            else
                for k=1, #joints do
                    local j = joints[k]
                    SetJointMotor(j, door.close_speed)
                end
            end
        else
            for k=1, #joints do
                Delete(joints[k])
            end
        end

        door_move = math.ceil(door_move)
        door_max = math.ceil(door_max)
    end

    local doors_open = clamp(door_move, 0, door_max) == door_max

    for i=1, #pylons_list do
        local pylon = pylons_list[i]
        local name = pylon.name

        if not pylon.destroyed then
            local shapes = pylon.shapes
            pylon.shape_voxels = pylon.shape_voxels or {}

            for k=1, #shapes do
                local s = shapes[k]
                local count = part_voxels(s)
                pylon.shape_voxels[s] = pylon.shape_voxels[s] or count
                if count == 0 or count < pylon.shape_voxels[s] * 0.5 then
                    pylon.destroyed = true
                end
            end

            if not pylon.destroyed then
                keep_projectiles_on_pylon(pylon)
            end

            if pylon.destroyed then
                local joints = pylon.joint_handles
                for k=1, #joints do
                    local h = joints[k]
                    Delete(h)
                end
                pylon.projectiles = {}
            end
        end

        if weapon_selected == pylon.name and not pylon.destroyed and #pylon.projectiles > 0 then
            if doors_open and (ready_pylon_found == false or (i > (launch_last[name] or 0) and ready_pylon_found <= (launch_last[name] or 0))) then
                ready_pylon_found = i
            end

            weapon_type = weapons_data[pylon.name].type
        end

        if pylon.name ~= "" then
            ammo_sum[pylon.name] = (ammo_sum[pylon.name] or 0) + #pylon.projectiles
        end
    end

    for name, count in pairs(ammo_sum) do
        weapons_data[name].ammo = count
    end

    for name, cooldown in pairs(launch_cooldown) do
        launch_cooldown[name] = math.max(0, cooldown - delta)
    end

    if pilot_input_pressed(fire_key) then
        launch_requested = true
    end
    if not pilot_input_down(fire_key) then
        launch_requested = false
    end

    if ready_pylon_found then
        local pylon = pylons_list[ready_pylon_found]
        local spec = projectile_list[pylon.name]
        weapon_reticle_positions = return_aim_pos(pylon)

        if (launch_requested or spec.hold and pilot_input_down(fire_key))
            and (launch_cooldown[pylon.name] or 0) == 0
            and not (spec.single and weapon_in_flight(pylon.name)) then
            fire_projectile_attachment(pylon)
            launch_last[pylon.name] = ready_pylon_found
            launch_cooldown[pylon.name] = spec.interval or 1
            launch_requested = false
        end
    end

    for i=1, #pylons_list do
        local pylon = pylons_list[i]
        if pylon.name ~= "" and not pylon.destroyed and weapon_selected == pylon.name and infinite_ammo and weapons_data[pylon.name].ammo == 0 then
            reset_pylon(pylon)
        end
    end
end

local function in_line_of_sight(bodies, origin, vehicle, point, distance)
    reject_own(bodies)
    QueryRequire("physical")
    local hit, dist, _, shape = QueryRaycast(origin, VecScale(VecSub(point, origin), 1 / distance), distance)
    return not hit or dist > distance - 6 or GetBodyVehicle(GetShapeBody(shape)) == vehicle
end

local function find_missile_lock()
    if pilot == nil then
        return nil
    end

    local origin = aircraft.transform.pos
    local forward = TransformToParentVec(aircraft.transform, Vec(0, 0, -1))
    local best_vehicle, best_difficulty
    local spec = projectile_list[weapon_selected]
    local lock = spec and spec.lock or default_lock
    local haze = missile_haze(spec)
    local range = lock.range * (1 - weather_range * haze)
    local best_angle = lock.cone
    local bodies = shot_reject_bodies()
    for _, vehicle in ipairs(FindVehicles("", true)) do
        if vehicle ~= aircraft.vehicle and GetVehicleHealth(vehicle) > 0 then
            local point = target_point(vehicle)
            local offset = VecSub(point, origin)
            local distance = VecLength(offset)
            if distance > lock.min and distance < range then
                local angle = math.deg(math.acos(clamp(VecDot(offset, forward) / distance, -1, 1)))
                local rank = vehicle == missile_seek_target and angle - seek_grip or angle
                if angle < lock.cone and rank < best_angle and in_line_of_sight(bodies, origin, vehicle, point, distance) then
                    best_vehicle = vehicle
                    best_angle = rank
                    best_difficulty = 0.55 * angle / lock.cone + 0.45 * distance / lock.range + weather_seek * haze
                end
            end
        end
    end
    return best_vehicle, best_difficulty
end

local seek_scan_interval = 1 / 15
local seek_scan_time
local seek_scan_target
local seek_scan_difficulty

local function scan_missile_lock()
    local now = GetTime()
    local fresh = seek_scan_time and now >= seek_scan_time and now - seek_scan_time < seek_scan_interval
    if fresh and seek_scan_target then
        fresh = IsHandleValid(seek_scan_target) and GetVehicleHealth(seek_scan_target) > 0
    end
    if not fresh then
        seek_scan_time = now
        seek_scan_target, seek_scan_difficulty = find_missile_lock()
    end
    return seek_scan_target, seek_scan_difficulty
end

local function reset_missile_seek()
    missile_seek_target = nil
    missile_seek_progress = 0
    seek_lost = 0
end

local function update_missile_seek()
    if weapon_type ~= "missile" or pilot == nil or seek_weapon ~= weapon_selected then
        seek_weapon = weapon_selected
        seek_scan_time = nil
        reset_missile_seek()
    end
    if weapon_type ~= "missile" then return nil end

    local target, difficulty = scan_missile_lock()
    if not target then
        seek_lost = seek_lost + delta
        if not missile_seek_target or seek_lost > seek_hold or not IsHandleValid(missile_seek_target)
            or GetVehicleHealth(missile_seek_target) <= 0 then
            reset_missile_seek()
        end
    else
        seek_lost = 0
        if target ~= missile_seek_target then
            missile_seek_target = target
            missile_seek_progress = 0
        end
        local duration = seek_time * (difficulty - seek_ideal) / (1 - seek_ideal)
        missile_seek_progress = duration <= delta and 1 or math.min(missile_seek_progress + delta / duration, 1)
    end
    return missile_seek_progress >= 1 and missile_seek_target or nil
end

local lock_warning_target
local flare_decoy_radius = 80
local flare_decoy_chance = 0.12
local flare_scan_interval = 0.05
local flare_scan_time
local flare_bodies = {}

local function flying_flares()
    local now = GetTime()
    if not flare_scan_time or now < flare_scan_time or now - flare_scan_time >= flare_scan_interval then
        flare_scan_time = now
        flare_bodies = FindBodies("ava_flare", true)
    end
    return flare_bodies
end

local function owns_tag(handle, tag, value)
    return handle and IsHandleValid(handle) and HasTag(handle, tag) and GetTagValue(handle, tag) == value
end

local function threat_holder_distance(tag, holder, point)
    if not holder or not IsHandleValid(holder) then return nil end
    if tag == "ava_missile" then
        if VecLength(GetBodyVelocity(holder)) < 10 then return nil end
        return VecLength(VecSub(GetBodyTransform(holder).pos, point))
    end
    return VecLength(VecSub(GetVehicleTransform(holder).pos, point))
end

local function claim_threat_tag(target, tag, value, point, distance)
    local current = GetTagValue(target, tag)
    if current == value then return end
    local held = threat_holder_distance(tag, tonumber(current), point)
    if held and held <= distance then return end
    SetTag(target, tag, value)
end

function set_lock_warning(target)
    local owner = tostring(aircraft.vehicle)
    if lock_warning_target ~= target and owns_tag(lock_warning_target, "ava_lock", owner) then
        RemoveTag(lock_warning_target, "ava_lock")
    end
    lock_warning_target = target
    if target and IsHandleValid(target) then
        local point = target_point(target)
        claim_threat_tag(target, "ava_lock", owner, point, VecLength(VecSub(point, aircraft.transform.pos)))
    end
end

function clear_missile_warning(projectile)
    if owns_tag(projectile.lock, "ava_missile", tostring(projectile.body)) then
        RemoveTag(projectile.lock, "ava_missile")
    end
end

local function try_flare_decoy(projectile)
    local target = target_point(projectile.lock)
    projectile.flares_seen = projectile.flares_seen or {}
    for _, flare in ipairs(flying_flares()) do
        if not projectile.flares_seen[flare] and IsHandleValid(flare) then
            projectile.flares_seen[flare] = true
            if GetTagValue(flare, "ava_flare") ~= projectile.owner
                and VecLength(VecSub(GetBodyTransform(flare).pos, target)) < flare_decoy_radius
                and math.random() < flare_decoy_chance then
                clear_missile_warning(projectile)
                projectile.lock = nil
                projectile.decoy = flare
                projectile.min_distance = nil
                return
            end
        end
    end
end

local function missile_target(projectile, position)
    if projectile.lock and IsHandleValid(projectile.lock) then
        try_flare_decoy(projectile)
    end
    if projectile.lock and IsHandleValid(projectile.lock) then
        local point, body = target_point(projectile.lock)
        claim_threat_tag(projectile.lock, "ava_missile", tostring(projectile.body), point, VecLength(VecSub(point, position)))
        return VecAdd(point, projectile.miss or Vec()), GetBodyVelocity(body), body
    end
    if projectile.decoy and IsHandleValid(projectile.decoy) then
        return GetBodyTransform(projectile.decoy).pos, GetBodyVelocity(projectile.decoy), projectile.decoy
    end
end

local function lead_point(origin, speed, point, velocity)
    local aim = point
    speed = math.max(speed, 150)
    for _ = 1, 3 do
        local t = math.min(VecLength(VecSub(aim, origin)) / speed, 4)
        aim = VecAdd(point, VecScale(velocity, t))
    end
    return aim
end

local function missile_ray(projectile, bodies, origin, direction, length)
    reject_own(bodies)
    QueryRequire("physical")
    local hit, dist, _, shape = QueryRaycast(origin, direction, length)
    return hit, dist, shape
end

local function blocks_target(shape, dist, target_body, target_distance)
    if dist > target_distance - 6 then return false end
    return not (shape and GetShapeBody(shape) == target_body)
end

local function guide_missile(projectile, position, bodies)
    local point, velocity, target_body = missile_target(projectile, position)
    if not point then
        return false
    end

    local phys = projectile.phys
    local distance = VecLength(VecSub(point, position))
    local closest = projectile.min_distance
    if distance < phys.fuse or (closest and closest < phys.fuse * 4 and distance > closest + 1) then
        return true
    end
    projectile.min_distance = math.min(closest or distance, distance)

    local speed = VecLength(projectile.vel)
    if speed > 1 then
        local up = Vec(0, 1, 0)
        local aim = lead_point(position, speed, point, velocity)
        if projectile.loft then
            local time_to_go = distance / math.max(speed, 150)
            local fade = clamp((time_to_go - 1) / 2, 0, 1)
            aim = VecAdd(aim, VecScale(up, math.min(distance * 0.18, 90) * fade))
        end
        local desired = VecNormalize(VecSub(aim, position))
        local heading = VecScale(projectile.vel, 1 / speed)

        local look = math.min(math.max(40, speed * 0.9), distance)
        local hit, dist, shape = missile_ray(projectile, bodies, position, heading, look)
        if hit and blocks_target(shape, dist, target_body, distance) then
            local urgency = 1 - dist / look
            desired = VecNormalize(VecAdd(desired, VecScale(up, 0.8 + 2.5 * urgency)))
        elseif distance > 60 then
            local to_target = VecScale(VecSub(point, position), 1 / distance)
            local blocked, block_dist, block_shape = missile_ray(projectile, bodies, position, to_target, distance)
            if blocked and blocks_target(block_shape, block_dist, target_body, distance) then
                desired = VecNormalize(VecAdd(desired, VecScale(up, 0.6)))
            end
        end

        local max_angle = math.min(phys.turn_rate, phys.turn_accel / speed) * delta
        local direction = rotate_towards(heading, desired, max_angle)
        projectile.vel = VecScale(direction, speed)
        projectile.dir = direction
        projectile.guided = true
    end
    return false
end

function fire_projectile_attachment(pylon)
    local projectile = pylon.projectiles[1]
    local shapes = projectile.shapes
    local spawn_trans = GetLightTransform(projectile.spawn_handle)

    local handles = Spawn(string.format("MOD/attachments/%s/%s.xml", pylon.name, pylon.name .. "_projectile"), spawn_trans)
    local body = nil
    local lights = {}

    for i=1, #handles do
        local h = handles[i]
        local t = GetEntityType(h) 

        if (t == "body") then
            body = h
        end
        if (t == "light") then
            table.insert(lights, h)
        end
        if (t == "shape") then
            SetShapeCollisionFilter(h, 8, 0)
        end
    end

    if body == nil or (pylon.type ~= "bomb" and #lights < 2) then
        if body ~= nil then Delete(body) end
        return
    end

    local loaded_shape = GetLightShape(projectile.spawn_handle)
    local axis, center, launch_position = place_projectile(body, handles, lights, loaded_shape)

    if not projectile.keep then
        for k=1, #shapes do
            SetTag(shapes[k], "invisible")
            set_collision_filter(shapes[k], 4, 4)
        end
    end
    SetTag(body, "ava_projectile")
    local launch = launch_sounds[pylon.type] or launch_sounds.rocket
    if pylon.type == "rocket" then
        if GetTime() - rocket_time < 0.4 then launch = launch_sounds.salvo end
        rocket_time = GetTime()
    end
    aircraft_play_sound(launch.path, launch_position, launch.volume, "missiles")

    local state = release_state(launch_position, pylon.type, pylon.type == "bomb" and 0 or pylon.delay)
    state.body = body
    state.axis = axis
    state.center = center
    state.type = pylon.type
    state.name = pylon.name
    state.phys = weapon_physics(pylon.name, pylon.type)
    local spec = projectile_list[pylon.name]
    if pylon.type == "rocket" then
        state.dir = scatter(state.dir, spec.spread and spec.spread * (1 + wind_spread * weather_wind))
    elseif pylon.type == "bomb" and spec.spread then
        state.vel = VecAdd(state.vel, Vec((math.random() - 0.5) * spec.spread * 0.4, 0, (math.random() - 0.5) * spec.spread * 0.4))
    end
    state.explosion = explosion_size(projectile_list[pylon.name].warhead or 227)
    state.blast = projectile_list[pylon.name].blast
    state.owner = tostring(aircraft.vehicle)
    state.loft = projectile_list[pylon.name].loft == true
    if pylon.type ~= "bomb" then
        state.front = lights[1]
        state.back = lights[2]
    end
    if pylon.type == "missile" and missile_lock_target and IsHandleValid(missile_lock_target) then
        state.lock = missile_lock_target
        if spec.accuracy and math.random() > missile_accuracy(spec) then
            local angle = math.random() * 2 * math.pi
            local radius = 7 + math.random() * 7
            state.miss = Vec(math.cos(angle) * radius, math.random() * 4, math.sin(angle) * radius)
        end
    end
    SetBodyVelocity(body, state.vel)
    table.insert(active_projectiles, state)

    table.remove(pylon.projectiles, 1)
end

local trail_last = {}
local trail_max_puffs = 40
local trail_max_lights = 4

local function render_projectile_trail(trail, to, crowd, lit)
    local from = trail.position
    local distance = VecLength(VecSub(to, from))
    local spacing = 0.6 + crowd
    local along = math.max(0, spacing - trail.carry)

    if along <= distance then
        ParticleReset()
        ParticleType("smoke")
        ParticleColor(0.9, 0.9, 0.88, 0.65, 0.65, 0.65)
        ParticleRadius(0.18 + 0.17 * crowd, 1.4)
        ParticleAlpha(0.55, 0)
        ParticleGravity(0.4)
        ParticleCollide(0)
        local puffs = 0
        while along <= distance and puffs < trail_max_puffs do
            local position = distance > 0 and VecLerp(from, to, along / distance) or to
            local drift = Vec((math.random() - 0.5) * 0.4, (math.random() - 0.5) * 0.4, (math.random() - 0.5) * 0.4)
            SpawnParticle(position, drift, (2.5 + math.random() * 1.5) * (1 - 0.5 * crowd))
            along = along + spacing
            puffs = puffs + 1
        end
        trail.carry = clamp(distance - along + spacing, 0, spacing)
    else
        trail.carry = trail.carry + distance
    end

    ParticleReset()
    ParticleTile(5)
    ParticleColor(1, 0.85, 0.45, 1, 0.4, 0.05)
    ParticleRadius(0.35, 0.05)
    ParticleAlpha(1, 0)
    ParticleEmissive(8, 0)
    ParticleCollide(0)
    SpawnParticle(to, Vec(), 0.06)
    if lit then PointLight(to, 1, 0.6, 0.25, 2 + math.random() * 2) end
end

function play_weapon_projectile_trails()
    local entries = shared.projectileTrails
    if not entries and not next(trail_last) then return end
    entries = entries or {}
    local seen = {}
    local burning_count = 0
    for _, entry in ipairs(entries) do
        if entry[2] then burning_count = burning_count + 1 end
    end
    local crowd = clamp((burning_count - 2) / 6, 0, 1)
    local lights = 0
    for _, entry in ipairs(entries) do
        local light, burning = entry[1], entry[2]
        if light and IsHandleValid(light) then
            local position = GetLightTransform(light).pos
            local trail = trail_last[light]
            if not trail then
                trail = {position = position, carry = 2}
                trail_last[light] = trail
            end
            if burning then
                lights = lights + 1
                render_projectile_trail(trail, position, crowd, lights <= trail_max_lights)
            end
            trail.position = position
            seen[light] = true
        end
    end
    for light in pairs(trail_last) do
        if not seen[light] then trail_last[light] = nil end
    end
end

local pending_blasts = {}

function weapons_busy()
    return #active_projectiles > 0 or #bullet_projectile_list > 0 or #pending_blasts > 0 or projectile_trails_frame ~= nil
end

local function queue_blast_ring(center, ring)
    local phase = math.random() * 2 * math.pi
    for k = 0, ring.count - 1 do
        local angle = phase + k * 2 * math.pi / ring.count
        local offset = Vec(math.cos(angle) * ring.radius, 0, math.sin(angle) * ring.radius)
        pending_blasts[#pending_blasts + 1] = {position = VecAdd(center, offset), size = ring.size}
    end
end

local function detonate_pending_blast()
    local pending = table.remove(pending_blasts, 1)
    if pending then Explosion(pending.position, pending.size) end
end

function fire_projectile_post()
    detonate_pending_blast()
    if #active_projectiles == 0 then
        projectile_trails_frame = nil
        return
    end
    local trails = {}
    local bodies = shot_reject_bodies()
    for i=#active_projectiles, 1, -1 do
        local projectile = active_projectiles[i]
        local projectile_body = projectile.body

        if not IsHandleValid(projectile_body) then
            clear_missile_warning(projectile)
            table.remove(active_projectiles, i)
        else
            local body_transform = GetBodyTransform(projectile_body)
            local position = TransformToParentPoint(body_transform, projectile.center or Vec())
            local phys = projectile.phys
            local detonate = false
            local blast = position

            projectile.guided = false
            if projectile.type == "missile" and projectile.time >= projectile.delay then
                detonate = guide_missile(projectile, position, bodies)
            end
            step_projectile(projectile, phys, delta)

            local speed = VecLength(projectile.vel)
            if not detonate and speed > 0 then
                local direction = VecScale(projectile.vel, 1 / speed)
                local range = speed * math.max(delta, 1 / 60) * 1.5 + 1
                reject_own(bodies)
                local hit, dist = QueryRaycast(position, direction, range)
                if hit then
                    detonate = true
                    blast = VecAdd(position, VecScale(direction, dist))
                end

                if debug_mode then
                    DebugLine(position, VecAdd(position, VecScale(direction, range)), 1, 0, 0)
                end
            end

            if detonate or projectile.time >= phys.ttl or IsPointInWater(position) or position[2] < projectile_floor then
                clear_missile_warning(projectile)
                forget_rejected(bodies, projectile_body)
                Delete(projectile_body)
                Explosion(blast, projectile.explosion)
                if projectile.blast then queue_blast_ring(blast, projectile.blast) end
                table.remove(active_projectiles, i)
            else
                if projectile.axis then
                    local rotation = align_axis(body_transform.rot, projectile.axis, projectile.dir)
                    SetBodyTransform(projectile_body, Transform(VecSub(position, QuatRotateVec(rotation, projectile.center)), rotation))
                else
                    SetBodyTransform(projectile_body, Transform(position, projectile_rotation(projectile.dir)))
                end
                SetBodyVelocity(projectile_body, projectile.vel)
                SetBodyAngularVelocity(projectile_body, Vec(0, 0, 0))

                if projectile.back ~= nil and projectile.time >= projectile.delay then
                    local burning = projectile.time < projectile.delay + phys.burn
                    if burning ~= projectile.light_burning then
                        projectile.light_burning = burning
                        if burning then SetLightColor(projectile.back, 0.96, 0.91, 0.35) end
                        SetLightIntensity(projectile.back, burning and 11 or 0)
                    end
                    trails[#trails + 1] = {projectile.back, burning, projectile.type == "missile"}
                end
            end
        end
    end
    projectile_trails_frame = #trails > 0 and trails or nil
end

function turret_init()
    local turret_bodies = FindBodies("turret")
    local yaw_body = FindBody("turret_yaw")

    for i=1, #turret_bodies do
        local body_1 = turret_bodies[i]
        local tag = GetTagValue(body_1, "turret")
        local name = "turret" .. tag
        local turret_config = param.weapons[name]

        local t = {
            name = name, 
            body = body_1,
            yaw_body = yaw_body ~= 0 and yaw_body or nil,
            shapes = {},
            barrels = {},
            ejections = {},
            sound = turret_config.sound,
            title = turret_config.title, 
            ammo = turret_config.ammo, 
            delay = turret_config.delay,
            explosion = turret_config.shell and explosion_size(turret_config.shell),
            speed = turret_config.speed,
            spread = turret_config.spread,
            tracer = turret_config.tracer,
            spinup = turret_config.spinup or 0,
            idle_orientation = turret_config.idle, 
            destroyed = false,
        }

        local shapes = GetBodyShapes(body_1)
        local second_body = nil

        for j=1, #shapes do
            local s = shapes[j]
            local joints = GetShapeJoints(s)
            local lights = GetShapeLights(s)

            if #lights > 0 then
                for p=1, #lights do
                    local l = lights[p] 
                    if HasTag(l, "barrel") then
                        table.insert(t.barrels, l)
                    end

                    if HasTag(l, "ejection") then
                        table.insert(t.ejections, l)
                    end
                end
            end
            
            if #joints > 0 then
                local j = GetJointShapes(joints[1])

                if (j[1] == s) then
                    second_body = GetShapeBody(j[2])
                else
                    second_body = GetShapeBody(j[1])
                end
            end
        end

        t.shapes = shapes
        
        if second_body ~= nil and second_body ~= aircraft.body then
            local shapes = GetBodyShapes(second_body)
            for j=1, #shapes do
                local s = shapes[j]
                table.insert(t.shapes, s)
            end
        end

        table.insert(weapons_order, name)
        table.insert(turret_list, t)
 
        weapons_data[name] = {title = turret_config.title, type = "turret", ammo = 0}
    end 
end

function turret_tick()
    for i=1, #turret_list do
        local turret = turret_list[i]
        local shapes = turret.shapes
        local body = turret.body
        turret.aim_point = nil
        turret.aim_direction = nil

        for k=1, #shapes do
            local s = shapes[k]
            if IsHandleValid(s) then
                turret.destroyed = turret.destroyed or IsShapeBroken(s)
                set_collision_filter(s, 2, 255-2)
            end
        end

        if pilot ~= nil and turret.name == weapon_selected and IsHandleValid(body)
            and #turret.barrels > 0 and IsHandleValid(turret.barrels[1]) then
            local barrels = turret.barrels
            local barrel_trans = GetLightTransform(barrels[1])

            local origin, direction = pilot_weapon_view()
            turret.aim_direction = direction
            QueryRejectVehicle(aircraft.vehicle)
            QueryRejectBody(body)
            if turret.yaw_body and IsHandleValid(turret.yaw_body) then
                QueryRejectBody(turret.yaw_body)
            end
            local hit, dist = QueryRaycast(origin, direction, 250)
            turret.aim_point = VecAdd(origin, VecScale(direction, hit and dist or 250))

            if gun_trigger(turret) then
                for j=1, #barrels do
                    if IsHandleValid(barrels[j]) then
                        spawn_bullet(GetLightTransform(barrels[j]), turret.ejections, turret)
                    end
                end
            end
            if turret.firing and turret.spin >= turret.spinup then
                aircraft_gunfire(turret.sound, barrel_trans.pos)
            end

            QueryRejectVehicle(aircraft.vehicle)
            QueryRejectBody(body)

            weapon_reticle_positions = bullet_aim_point(barrel_trans, turret.speed)
            weapons_data[turret.name].ammo = turret.ammo
            weapon_type = "turret"
        end
    end
end

local function apply_turret_mount(turret, airframe, barrel)
    local mount = GetBodyTransform(turret.yaw_body)
    local muzzle = GetLightTransform(barrel)
    local yaw, pitch = 0, 0

    if turret.aim_direction then
        local aim = TransformToLocalVec(airframe, turret.aim_direction)
        yaw = clamp(math.atan2(-aim[1], -aim[3]), -math.pi / 2, math.pi / 2)
        local target = TransformToLocalVec(airframe, VecSub(turret.aim_point, muzzle.pos))
        local horizontal = math.sqrt(target[1]^2 + target[3]^2)
        pitch = math.atan2(target[2], horizontal)
    end

    local mount_forward = TransformToLocalVec(airframe, TransformToParentVec(mount, Vec(0, 0, 1)))
    local current_yaw = math.atan2(-mount_forward[1], -mount_forward[3])
    local yaw_axis = TransformToParentVec(airframe, Vec(0, 1, 0))
    local yaw_speed = clamp((yaw - current_yaw) * 8, -3, 3)
    ConstrainAngularVelocity(turret.yaw_body, aircraft.body, yaw_axis, yaw_speed)

    local barrel_forward = TransformToLocalVec(mount, TransformToParentVec(muzzle, Vec(0, 0, -1)))
    local current_pitch = math.atan2(barrel_forward[2], barrel_forward[3])
    local pitch_axis = TransformToParentVec(mount, Vec(-1, 0, 0))
    local pitch_speed = clamp((pitch - current_pitch) * 8, -3, 3)
    ConstrainAngularVelocity(turret.body, turret.yaw_body, pitch_axis, pitch_speed)
end

local function apply_single_body_turret(turret, aircraft_rotation)
    local body = turret.body
    local transform = GetBodyTransform(body)
    local target = nil
    local speed = 2

    if turret.aim_point and IsHandleValid(turret.barrels[1]) then
        local muzzle = GetLightTransform(turret.barrels[1])
        if VecLength(VecSub(turret.aim_point, muzzle.pos)) > 0.01 then
            local muzzle_to_body = TransformToLocalTransform(muzzle, transform).rot
            local look = QuatLookAt(muzzle.pos, turret.aim_point)
            target = QuatRotateQuat(look, muzzle_to_body)
        end
    end

    if not target then
        local idle = turret.idle_orientation
        target = QuatRotateQuat(aircraft_rotation, QuatEuler(idle[1], idle[2], idle[3]))
        speed = 0.5
    end
    ConstrainOrientation(body, 0, transform.rot, target, speed)
end

function apply_turret_orientation()
    local airframe = GetBodyTransform(aircraft.body)
    for _, turret in ipairs(turret_list) do
        local barrel = turret.barrels[1]
        if IsHandleValid(turret.body) then
            if turret.yaw_body and IsHandleValid(turret.yaw_body) and barrel and IsHandleValid(barrel) then
                apply_turret_mount(turret, airframe, barrel)
            else
                apply_single_body_turret(turret, airframe.rot)
            end
        end
    end
end

local function turret_grabbed()
    for _, player in ipairs(GetAllPlayers()) do
        local grabbed = GetPlayerGrabBody(player)
        if grabbed ~= 0 then
            for _, turret in ipairs(turret_list) do
                if grabbed == turret.body or grabbed == turret.yaw_body then return true end
            end
        end
    end
    return false
end

function hold_parked_turrets()
    if hasTurret and not turret_grabbed() then apply_turret_orientation() end
end

function cannon_init()
    local cannon_barrels = FindLights("cannon")
    local cannon_shapes = FindShapes("cannon")

    local cannon_tag_found = {}

    for i=1, #cannon_barrels do
        local light = cannon_barrels[i]
        local tag = GetTagValue(light, "cannon")

        if not inList(cannon_tag_found, tag) then
            table.insert(cannon_tag_found, tag)
        end
    end 

    for i=1, #cannon_tag_found do
        local tag = cannon_tag_found[i]
        local cannon_config = param.weapons["cannon" .. tag]
        
        local t = {
            name = "cannon" .. tag, 
            shapes = {},
            barrels = {},
            ejection = nil,
            sound = cannon_config.sound,
            title = cannon_config.title, 
            ammo = cannon_config.ammo, 
            delay = cannon_config.delay,
            explosion = cannon_config.shell and explosion_size(cannon_config.shell),
            speed = cannon_config.speed,
            spread = cannon_config.spread,
            tracer = cannon_config.tracer,
            spinup = cannon_config.spinup or 0,
            destroyed = false,
        }

        for k=1, #cannon_shapes do
            local s = cannon_shapes[k]
            if (tag == GetTagValue(s, "cannon")) then
                local lights = GetShapeLights(s)

                if #lights > 0 then
                    local l = lights[1]

                    if not HasTag(l, "ejection") then
                        table.insert(t.barrels, l)
                    else    
                        t.ejection = l
                    end
                end
                table.insert(t.shapes, s)
            end
        end

        weapons_data[t.name] = {title = t.title, type = "cannon", ammo = t.ammo}

        table.insert(weapons_order, t.name)
        table.insert(cannon_list, t)
    end
end

function cannon_tick()
    for i=1, #cannon_list do
        local cannon = cannon_list[i]

        if not cannon.destroyed then
            local shapes = cannon.shapes

            for j=1, #shapes do
                local s = shapes[j]
                if IsShapeBroken(s) then
                    cannon.destroyed = true
                end
            end

            local barrels = cannon.barrels
            if not cannon.destroyed and cannon.name == weapon_selected and #barrels > 0 then
                local bar_trans = GetLightTransform(barrels[1])

                if gun_trigger(cannon) then
                    for j=1, #barrels do
                        spawn_bullet(GetLightTransform(barrels[j]), {cannon.ejection}, cannon)
                    end
                end
                if cannon.firing and cannon.spin >= cannon.spinup then
                    aircraft_gunfire(cannon.sound, bar_trans.pos)
                end

                QueryRejectVehicle(aircraft.vehicle)
                for j=1, #shapes do
                    QueryRejectShape(shapes[j])
                end

                weapon_reticle_positions = bullet_aim_point(bar_trans, cannon.speed)
                weapons_data[cannon.name].ammo = cannon.ammo
                weapon_type = "cannon"
            end
        else
            cannon.ammo = 0
            weapons_data[cannon.name].ammo = 0
        end
    end
end

local client_tracers = {}
local tracer_sprite
local tracer_ttl = 3
local tracer_length = 14
local tracer_colours = {
    red = {1, 0.36, 0.1},
    green = {0.35, 1, 0.3},
}

local function draw_tracer(tail, head, colour, fade)
    local span = VecSub(head, tail)
    local length = VecLength(span)
    if length < 0.1 then return end

    local camera = GetCameraTransform().pos
    local direction = VecScale(span, 1 / length)
    local along = clamp(VecDot(VecSub(camera, tail), direction), 0, length)
    local nearest = VecAdd(tail, VecScale(direction, along))
    local facing = VecSub(camera, nearest)
    local distance = VecLength(facing)

    local width = clamp(distance * 0.0012, 0.05, 0.5)
    if VecLength(VecCross(direction, facing)) > 0.01 then
        tracer_sprite = tracer_sprite or LoadSprite("gfx/laser.png")
        local transform = Transform(VecLerp(tail, head, 0.5), QuatAlignXZ(direction, VecNormalize(facing)))
        DrawSprite(tracer_sprite, transform, length, width * 6, colour[1] * 2, colour[2] * 2, colour[3] * 2, fade, true, true)
        DrawSprite(tracer_sprite, transform, length, width * 2, 6, 6, 5, fade, true, true)
    end

    ParticleReset()
    ParticleTile(5)
    ParticleColor(colour[1], colour[2], colour[3])
    ParticleRadius(width * 1.5)
    ParticleAlpha(fade, 0)
    ParticleEmissive(10, 0)
    ParticleCollide(0)
    SpawnParticle(head, Vec(), 0.03)
end

local function draw_casing(transform)
    ParticleReset()
    ParticleColor(0.78, 0.6, 0.25)
    ParticleRadius(0.035)
    ParticleGravity(-10)
    ParticleCollide(1)
    local side = TransformToParentVec(transform, Vec((math.random() - 0.5) * 2, 1 + math.random(), 0.5))
    SpawnParticle(transform.pos, VecScale(side, 2.5), 1.5)
end

function client.fire_tracer(transform, velocity, speed, ejections, tracer)
    cannon_fire_particle(transform, speed)
    client_tracers[#client_tracers + 1] = {position = transform.pos, velocity = velocity, time = 0, travelled = 0, colour = tracer_colours[tracer] or tracer_colours.red}
    for _, ejection in ipairs(ejections or {}) do
        draw_casing(ejection)
    end
end

function play_client_tracers(dt, vehicle)
    for i=#client_tracers, 1, -1 do
        local tracer = client_tracers[i]
        local travel = VecScale(tracer.velocity, dt)
        local distance = VecLength(travel)
        local stop = tracer.time >= tracer_ttl or distance <= 0
        local target = VecAdd(tracer.position, travel)
        if not stop then
            if vehicle and vehicle ~= 0 and IsHandleValid(vehicle) then QueryRejectVehicle(vehicle) end
            QueryRequire("physical")
            local hit, dist = QueryRaycast(tracer.position, VecScale(travel, 1 / distance), distance)
            if hit then
                target = VecAdd(tracer.position, VecScale(travel, dist / distance))
                distance = dist
                stop = true
            end

            tracer.travelled = tracer.travelled + distance
            local length = math.min(tracer_length, tracer.travelled)
            local tail = VecSub(target, VecScale(VecNormalize(travel), length))
            draw_tracer(tail, target, tracer.colour, clamp((tracer_ttl - tracer.time) / 0.8, 0, 1))
        end

        if stop then
            table.remove(client_tracers, i)
        else
            tracer.position = target
            tracer.time = tracer.time + dt
        end
    end
end

local function bullet_velocity(transform, muzzle_speed, spread)
    local direction = scatter(TransformToParentVec(transform, Vec(0, 0, -1)), spread)
    local velocity = VecScale(direction, muzzle_speed or default_bullet_speed)
    if aircraft.body and IsHandleValid(aircraft.body) then
        velocity = VecAdd(velocity, GetBodyVelocityAtPos(aircraft.body, transform.pos))
    end
    return velocity
end

function bullet_aim_point(transform, muzzle_speed)
    local velocity = bullet_velocity(transform, muzzle_speed)
    local speed = VecLength(velocity)
    local direction = VecScale(velocity, 1 / math.max(speed, 0.001))
    local range = math.min(speed * 3, 600)
    local hit, dist = QueryRaycast(transform.pos, direction, range)
    return VecAdd(transform.pos, VecScale(direction, hit and dist or range))
end

function spawn_bullet(transform, ejections, gun)
    local velocity = bullet_velocity(transform, gun.speed, gun.spread)
    table.insert(bullet_projectile_list, {position = transform.pos, velocity = velocity, time = 0, explosion = gun.explosion})

    local casings = {}
    for _, light in ipairs(ejections or {}) do
        if light and IsHandleValid(light) then
            casings[#casings + 1] = GetLightTransform(light)
        end
    end
    ClientCall(0, "client.fire_tracer", transform, velocity, aircraft.speed, casings, gun.tracer)
    return true
end

function bullet_handler()
    local bullet_ttl = 3
    local own_bodies
    if #bullet_projectile_list > 0 and aircraft.body and IsHandleValid(aircraft.body)
        and IsBodyDynamic(aircraft.body) then
        own_bodies = GetJointedBodies(aircraft.body)
    end

    for i=#bullet_projectile_list, 1, -1 do
        local bullet = bullet_projectile_list[i]
        local origin = bullet.position
        local travel = VecScale(bullet.velocity, delta)
        local distance = VecLength(travel)
        local in_water = IsPointInWater(origin)
        local impact_position = nil
        local impact_shape = 0
        local impact_direction

        if not in_water and distance > 0 then
            local direction = VecScale(travel, 1 / distance)
            local hit_water, water_distance = QueryRaycastWater(origin, direction, distance)
            local hit_distance = hit_water and water_distance or distance

            if aircraft.vehicle and IsHandleValid(aircraft.vehicle) then
                QueryRejectVehicle(aircraft.vehicle)
            end
            if own_bodies then
                QueryRejectBodies(own_bodies)
            elseif aircraft.body and IsHandleValid(aircraft.body) then
                QueryRejectBody(aircraft.body)
            end
            QueryRequire("physical")
            local hit, dist, _, shape = QueryRaycast(origin, direction, hit_distance)
            if hit and (not hit_water or dist < water_distance) then
                impact_position = VecAdd(origin, VecScale(direction, dist))
                impact_shape = shape
                impact_direction = direction
            end
            in_water = hit_water
        end

        if impact_position then
            if bullet.explosion then
                Explosion(impact_position, bullet.explosion)
            else
                if impact_shape ~= 0 and IsBodyDynamic(GetShapeBody(impact_shape)) then
                    PostEvent("ava_round_hit", impact_shape, impact_position, impact_direction)
                end
                MakeHole(impact_position, 0.2, 0.1, 0.05)
            end
        end

        if impact_position or in_water or bullet.time >= bullet_ttl then
            table.remove(bullet_projectile_list, i)
        else
            bullet.position = VecAdd(origin, travel)
            bullet.time = bullet.time + delta
        end
    end
end

local function show_projectile(projectile)
    for _, shape in ipairs(projectile.shapes) do
        if IsHandleValid(shape) and HasTag(shape, "invisible") then
            RemoveTag(shape, "invisible")
            set_collision_filter(shape, 2, 255-2)
        end
    end
end

function restore_pylon_projectile(pylon)
    local projectile = pylon.projectiles_save[#pylon.projectiles_save - #pylon.projectiles]
    if not projectile then return end
    table.insert(pylon.projectiles, 1, projectile)
    show_projectile(projectile)
end

function reset_pylon(pylon)
    local new_list = {}
    local save = pylon.projectiles_save
    
    for i=1, #save do
        local p = save[i]
        table.insert(new_list, p)
    end

    pylon.projectiles = new_list

    for k=1, #pylon.projectiles do
        local p = pylon.projectiles[k]
        local shapes = p.shapes

        for j=1, #shapes do
            local s = shapes[j]

            if HasTag(s, "invisible") then
                RemoveTag(s, "invisible")
                set_collision_filter(s, 2, 255-2)
            end
        end
    end
end

function aircraft_weapon_hud_state()
    if hasWeapons then
        return {
            selected = weapon_selected,
            weapon = weapons_data[weapon_selected],
            type = weapon_type,
            reticle = weapon_reticle_positions,
            infinite_ammo = infinite_ammo,
            flares = flare_capacity > 0 and (infinite_ammo and -1 or flare_count) or nil,
            lock = missile_lock_target,
            lock_distance = missile_lock_distance,
            seek = not missile_lock_target and missile_seek_target or nil,
            seek_progress = not missile_lock_target and missile_seek_target and math.floor(missile_seek_progress * 20) / 20 or nil,
        }
    end
    if flare_capacity > 0 then
        return {flares_only = true, flares = infinite_ammo and -1 or flare_count}
    end
end

function apply_aircraft_weapon_hud_state(state)
    if state == nil then
        hasWeapons = false
        flare_hud = nil
        return
    end
    flare_hud = state.flares
    if state.flares_only then
        hasWeapons = false
        return
    end

    hasWeapons = true
    weapon_selected = state.selected or ""
    weapons_data[weapon_selected] = state.weapon
    weapon_type = state.type
    weapon_reticle_positions = state.reticle and aircraft.transform and TransformToParentPoint(aircraft.transform, state.reticle) or weapon_reticle_positions
    infinite_ammo = state.infinite_ammo
    missile_lock_hud = state.lock
    missile_lock_distance = state.lock_distance
    missile_seek_hud = state.seek
    missile_seek_progress = state.seek_progress or 0
end

function weapon_init()
    table.insert(weapons_order, "none")

    cannon_init()
    if param.loadout ~= nil then
        attachment_init()
    end
    turret_init()

    hasTurret = (#turret_list > 0)
    hasCannon = (#cannon_list > 0)
    hasWeapons = (#weapons_order-1 > 0)
end

function weapon_cycle()
    if aircraft.startup and aircraft.inside then
        if pilot_input_pressed(switch_weapon_key) then
            if weapon_index < #weapons_order then
                weapon_index = weapon_index + 1
            else
                weapon_index = 1
            end
        end
        weapon_selected = weapons_order[weapon_index]
    else
        weapon_selected = ""
        weapon_index = 1
    end
end

local dry_fire_weapon
local dry_fire_ammo = 0

local function dry_fire_tick()
    local weapon = weapons_data[weapon_selected]
    if not weapon or infinite_ammo or not aircraft.inside then
        dry_fire_weapon = nil
        return
    end

    local ran_out = dry_fire_weapon == weapon_selected and dry_fire_ammo > 0 and weapon.ammo <= 0
        and (weapon.type == "cannon" or weapon.type == "turret") and pilot_input_down(fire_key)
    if ran_out or weapon.ammo <= 0 and pilot_input_pressed(fire_key) then
        pilot_play_sound("tools/dryfire0.ogg", 1, "guns")
    end
    dry_fire_weapon = weapon_selected
    dry_fire_ammo = weapon.ammo
end

function weapons_tick()
    infinite_ammo = GetBool("savegame.mod.ava.keys.infinite_ammo")
    weapon_type = "none"

    if aircraft.crashed then
        missile_lock_target = nil
        missile_lock_distance = nil
        reset_missile_seek()
        set_lock_warning(nil)
        fire_projectile_post()
        bullet_handler()
        return
    end

    if not weapons_spawned and (HasTag(aircraft.vehicle, "weapon") and (param.loadout ~= nil or param.weapons ~= nil) or (not HasTag(aircraft.vehicle, "spawning") and (param.loadout ~= nil or param.weapons ~= nil))) then
        weapon_init()

        RemoveTag(aircraft.vehicle, "weapon")
        RemoveTag(aircraft.vehicle, "spawning")
        weapons_spawned = true
    end

    if hasPylons then
        attachment_tick()
    end
    update_weather()
    missile_lock_target = update_missile_seek()
    missile_lock_distance = missile_lock_target and VecLength(VecSub(target_point(missile_lock_target), aircraft.transform.pos)) or nil
    set_lock_warning(missile_lock_target)

    if hasTurret then
        turret_tick()
    end

    if hasCannon then
        cannon_tick()
    end

    if hasWeapons then
        dry_fire_tick()
        fire_projectile_post()
        bullet_handler()
        weapon_cycle()
    end
end
