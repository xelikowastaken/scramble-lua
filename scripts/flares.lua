local flare_ttl = 4.5
local flare_terminal_speed = 35
local flare_drag = 9.8 / (flare_terminal_speed * flare_terminal_speed)
local flare_xml = "<body dynamic='true' tags='ava_flare=%s'><voxbox tags='invisible nocull' size='1 1 1' material='metal' color='1 0.9 0.7'/></body>"

local default_programs = {
    plane = {size = 10, interval = 0.1, pause = 1.5, dispensers = {{from = "below", z = 0.8, x = 0.1, eject = {10, -22, 2}, pair = true}}},
    helicopter = {size = 8, interval = 0.15, pause = 1.8, dispensers = {{from = "side", z = 0.65, y = 0.45, eject = {18, 9, 4}, pair = true}}},
}

active_flares = {}
flare_cooldown = 0
flare_capacity = 0
flare_count = 0

local flare_program = nil
local flare_dispensers = {}
local flare_series = 0
local flare_next_dispenser = 1
local flare_burst = 1
local hull_box = nil

function flares_restore()
    local config = param.flares
    flare_series = 0
    flare_next_dispenser = 1
    hull_box = nil

    local program = type(config) == "table" and config or {}
    local default = default_programs[param.type] or default_programs.plane
    flare_program = {
        size = program.size or default.size,
        interval = program.interval or default.interval,
        pause = program.pause or default.pause,
    }

    flare_dispensers = {}
    for _, spec in ipairs(program.dispensers or default.dispensers) do
        if spec.pair then
            table.insert(flare_dispensers, {spec = spec, side = -1})
            table.insert(flare_dispensers, {spec = spec, side = 1})
        else
            table.insert(flare_dispensers, {spec = spec, side = spec.side or 1})
        end
    end

    flare_burst = math.min(2, #flare_dispensers)

    flare_sound = aircraft_load_sound("MOD/sounds/projectile/launcher2.ogg")
end

function flares_init()
    local config = param.flares
    flare_capacity = type(config) == "table" and (config.salvos or 0) or (tonumber(config or 0) or 0)
    flare_count = flare_capacity
    flares_restore()
end

local skip_tags = {"pylon", "projectile", "landinggear", "wheel", "blade", "invisible", "ground"}

local function hull_shape(shape, own, allow_pylon)
    if not shape or shape == 0 or not own[GetShapeBody(shape)] then return false end
    for _, tag in ipairs(skip_tags) do
        if HasTag(shape, tag) and not (allow_pylon and tag == "pylon") then return false end
    end
    return true
end

local function own_bodies()
    local own = {}
    for _, body in ipairs(GetJointedBodies(aircraft.body)) do own[body] = true end
    own[aircraft.body] = true
    return own
end

local function measure_hull(own)
    local transform = aircraft.transform
    local low, high = nil, nil
    for body in pairs(own) do
        for _, shape in ipairs(GetBodyShapes(body)) do
            if hull_shape(shape, own, false) then
                local x, y, z, scale = GetShapeSize(shape)
                local size = Vec(x * (scale or 0.1), y * (scale or 0.1), z * (scale or 0.1))
                local world = GetShapeWorldTransform(shape)
                for i = 0, 7 do
                    local corner = Vec(i % 2 * size[1], math.floor(i / 2) % 2 * size[2], math.floor(i / 4) * size[3])
                    local point = TransformToLocalPoint(transform, TransformToParentPoint(world, corner))
                    if not low then
                        low, high = VecCopy(point), VecCopy(point)
                    else
                        for k = 1, 3 do
                            low[k] = math.min(low[k], point[k])
                            high[k] = math.max(high[k], point[k])
                        end
                    end
                end
            end
        end
    end
    if low then return {low = low, high = high} end
end

local function box_point(box, fx, fy, fz)
    local center_x = (box.low[1] + box.high[1]) * 0.5
    local half_x = (box.high[1] - box.low[1]) * 0.5
    return Vec(
        center_x + fx * half_x,
        box.low[2] + fy * (box.high[2] - box.low[2]),
        box.low[3] + fz * (box.high[3] - box.low[3])
    )
end

local jitters = {0, -0.03, 0.03, -0.06, 0.06, -0.1, 0.1}

local function cast(own, spec, origin, direction, distance)
    local transform = aircraft.transform
    local world_origin = TransformToParentPoint(transform, origin)
    local ray = TransformToParentVec(transform, direction)
    QueryRequire("physical dynamic")
    local hit, dist, normal, shape = QueryRaycast(world_origin, ray, distance)
    if hit and hull_shape(shape, own, spec.pylon) then
        local point = VecAdd(VecAdd(world_origin, VecScale(ray, dist)), VecScale(normal, 0.3))
        return TransformToLocalPoint(transform, point)
    end
end

local function find_dispenser(dispenser, own, box)
    local spec = dispenser.spec
    local side = dispenser.side
    local margin = 1
    local width = box.high[1] - box.low[1] + margin * 2
    local height = box.high[2] - box.low[2] + margin * 2
    local best = nil

    for _, dz in ipairs(jitters) do
        for _, dv in ipairs(jitters) do
            local z = spec.z + dz
            local found
            if spec.from == "below" or spec.from == "above" then
                local fx = side * (spec.x or 0) + dv
                local point = box_point(box, fx, 0, z)
                if spec.from == "below" then
                    point[2] = box.low[2] - margin
                    found = cast(own, spec, point, Vec(0, 1, 0), height)
                else
                    point[2] = box.high[2] + margin
                    found = cast(own, spec, point, Vec(0, -1, 0), height)
                end
            else
                local point = box_point(box, 0, (spec.y or 0.5) + dv, z)
                local center = point[1]
                point[1] = side > 0 and box.high[1] + margin or box.low[1] - margin
                found = cast(own, spec, point, Vec(-side, 0, 0), width)
                if found and spec.from == "tip" then
                    if not best or math.abs(found[1] - center) > math.abs(best[1] - center) then best = found end
                    found = nil
                end
            end
            if found then return found end
        end
    end
    return best
end

local function model_dispenser(dispenser, own, box)
    local transform = aircraft.transform
    local center = (box.low[1] + box.high[1]) * 0.5
    for body in pairs(own) do
        for _, shape in ipairs(GetBodyShapes(body)) do
            if HasTag(shape, "ava_dispenser") then
                local x, y, z, scale = GetShapeSize(shape)
                local half = VecScale(Vec(x, y, z), (scale or 0.1) * 0.5)
                local point = TransformToLocalPoint(transform, TransformToParentPoint(GetShapeWorldTransform(shape), half))
                if (point[1] - center) * dispenser.side > 0 then
                    return VecAdd(point, Vec(dispenser.side * 0.4, 0, 0))
                end
            end
        end
    end
end

local function dispenser_position(dispenser)
    if not dispenser.point and IsHandleValid(aircraft.body) and IsBodyDynamic(aircraft.body) then
        local own = own_bodies()
        hull_box = hull_box or measure_hull(own)
        if hull_box then dispenser.point = model_dispenser(dispenser, own, hull_box) or find_dispenser(dispenser, own, hull_box) end
    end
    local fallback = Vec(dispenser.side * 1.2, -0.8, 2)
    return TransformToParentPoint(aircraft.transform, dispenser.point or fallback)
end

local function spawn_flare(dispenser)
    local transform = aircraft.transform
    local origin = dispenser_position(dispenser)
    local eject = dispenser.spec.eject or {10, -22, 2}
    local spread = Vec(
        dispenser.side * eject[1] * (0.7 + math.random() * 0.6),
        eject[2] * (0.7 + math.random() * 0.6) + math.random() * 4 - 2,
        eject[3] + math.random() * 8 - 4
    )
    local velocity = TransformToParentVec(transform, spread)
    for _, handle in ipairs(Spawn(string.format(flare_xml, tostring(aircraft.vehicle)), Transform(origin))) do
        local kind = GetEntityType(handle)
        if kind == "shape" then SetShapeCollisionFilter(handle, 0, 0) end
        if kind == "body" then
            table.insert(active_flares, {body = handle, time = 0, velocity = VecAdd(aircraft.velocity, velocity)})
        end
    end
end

function flares_tick(dt)
    infinite_ammo = GetBool("savegame.mod.ava.keys.infinite_ammo")
    flare_cooldown = math.max(0, flare_cooldown - dt)
    local ready = flare_capacity > 0 and #flare_dispensers > 0 and not aircraft.crashed and aircraft.inside and aircraft.startup
    if not ready then
        flare_series = 0
    elseif flare_series == 0 and flare_cooldown == 0 and (infinite_ammo or flare_count > 0) and pilot_input_down(flare_key) then
        flare_series = flare_program.size
        flare_next_dispenser = 1
        if not infinite_ammo then flare_count = flare_count - 1 end
    elseif flare_series == 0 and not infinite_ammo and flare_count <= 0 and pilot_input_pressed(flare_key) then
        pilot_play_sound("tools/dryfire0.ogg", 1, "flares")
    end

    if flare_series > 0 and flare_cooldown == 0 then
        for _ = 1, math.min(flare_burst, flare_series) do
            spawn_flare(flare_dispensers[flare_next_dispenser])
            flare_next_dispenser = flare_next_dispenser % #flare_dispensers + 1
            flare_series = flare_series - 1
        end
        flare_cooldown = flare_series > 0 and flare_program.interval or flare_program.pause
        aircraft_play_sound(flare_sound, aircraft.transform.pos, 0.8, "flares")
    end

    if #active_flares == 0 then return end
    local bodies = {}
    for _, flare in ipairs(active_flares) do
        if IsHandleValid(flare.body) then bodies[#bodies + 1] = flare.body end
    end

    for i = #active_flares, 1, -1 do
        local flare = active_flares[i]
        flare.time = flare.time + dt
        local position = IsHandleValid(flare.body) and GetBodyTransform(flare.body).pos
        if flare.time >= flare_ttl or not position or IsPointInWater(position) then
            for index = #bodies, 1, -1 do
                if bodies[index] == flare.body then table.remove(bodies, index) end
            end
            if IsHandleValid(flare.body) then Delete(flare.body) end
            table.remove(active_flares, i)
        elseif not flare.landed then
            local speed = VecLength(flare.velocity)
            local drag = math.min(speed, flare_drag * speed * speed * dt)
            if speed > 0 then
                flare.velocity = VecSub(flare.velocity, VecScale(flare.velocity, drag / speed))
            end
            flare.velocity = VecAdd(flare.velocity, Vec(0, -9.8 * dt, 0))

            local step = VecScale(flare.velocity, math.max(dt, 1 / 60))
            local length = VecLength(step)
            local hit, dist, normal = false, 0, Vec(0, 1, 0)
            if length > 0 then
                if IsHandleValid(aircraft.vehicle) then QueryRejectVehicle(aircraft.vehicle) end
                QueryRejectBodies(bodies)
                QueryRequire("physical")
                hit, dist, normal = QueryRaycast(position, VecScale(step, 1 / length), length + 0.1)
            end
            if hit then
                local rest = VecAdd(VecAdd(position, VecScale(step, dist / length)), VecScale(normal, 0.05))
                SetBodyDynamic(flare.body, false)
                SetBodyTransform(flare.body, Transform(rest))
                flare.landed = true
            else
                SetBodyVelocity(flare.body, flare.velocity)
            end
        end
    end
end
