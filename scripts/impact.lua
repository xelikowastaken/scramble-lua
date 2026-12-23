local impact_min_speed = 9
local impact_full_speed = 25
local impact_max_slab = 0.9
local impact_probes = {1.2, 0.6}
local impact_light_mass = 400
local impact_margin = 0.15
local impact_cooldown = 0
local impact_step = 1 / 60
local impact_wait = 0
local ram_min_speed = 55
local ram_stop_fraction = 0.5
local ram_last_velocity

local function grow(low, high, p)
    if not low then return p, p end
    return Vec(math.min(low[1], p[1]), math.min(low[2], p[2]), math.min(low[3], p[3])),
        Vec(math.max(high[1], p[1]), math.max(high[2], p[2]), math.max(high[3], p[3]))
end

local function corner(low, high, i)
    return Vec(i % 2 == 0 and low[1] or high[1], i % 4 < 2 and low[2] or high[2], i < 4 and low[3] or high[3])
end

local function body_box(body)
    local low, high
    local solid = 0
    for _, shape in ipairs(GetBodyShapes(body)) do
        local x, y, z, scale = GetShapeSize(shape)
        local t = GetShapeLocalTransform(shape)
        local size = Vec(x * scale, y * scale, z * scale)
        for i = 0, 7 do low, high = grow(low, high, TransformToParentPoint(t, corner(Vec(), size, i))) end
        solid = solid + GetShapeVoxelCount(shape) * scale * scale * scale
    end
    return low, high, solid
end

local function rotor_bodies()
    local rotors = {}
    for _, propeller in ipairs(propeller_list or {}) do
        if propeller.body then rotors[propeller.body] = true end
    end
    return rotors
end

function impact_init()
    impact_hull = nil
    impact_parts = {}
    if not IsHandleValid(aircraft.vehicle) or not IsHandleValid(aircraft.body) then return end
    local rotors = rotor_bodies()
    local frame = GetBodyTransform(aircraft.body)
    local low, high
    local solid = 0
    for _, body in ipairs(GetVehicleBodies(aircraft.vehicle)) do
        local a, b, amount = body_box(body)
        if a then
            impact_parts[#impact_parts + 1] = {body = body, center = VecLerp(a, b, 0.5), half = VecScale(VecSub(b, a), 0.5)}
            if not rotors[body] then
                local t = GetBodyTransform(body)
                for i = 0, 7 do low, high = grow(low, high, TransformToLocalPoint(frame, TransformToParentPoint(t, corner(a, b, i)))) end
                solid = solid + amount
            end
        end
    end
    if not low then return end
    impact_hull = {center = VecLerp(low, high, 0.5), half = VecScale(VecSub(high, low), 0.5), heavy = clamp((math.log(math.max(solid, 1)) / math.log(10) - 1.1) / 1.1, 0, 1)}
end

local function slab_thickness(contact, direction)
    for _, depth in ipairs(impact_probes) do
        QueryRejectVehicle(aircraft.vehicle)
        QueryRequire("physical")
        local hit, back = QueryRaycast(VecAdd(contact, VecScale(direction, depth)), VecScale(direction, -1), depth - 0.05)
        if hit and back >= 0.05 then
            if depth - back <= impact_max_slab then return depth - back end
            return nil
        end
    end
    return nil
end

local function occupied(contact, direction, reach, rotors)
    QueryRequire("physical dynamic")
    local hit, _, _, shape = QueryRaycast(VecSub(contact, VecScale(direction, 0.05)), VecScale(direction, -1), reach)
    return hit and not rotors[GetShapeBody(shape)]
end

local function part_frames()
    local frames = {}
    for i, part in ipairs(impact_parts) do
        if IsHandleValid(part.body) then
            local t = GetBodyTransform(part.body)
            frames[i] = {t = t, center = TransformToParentPoint(t, part.center), reach = VecLength(part.half)}
        end
    end
    return frames
end

local function clearance(point, frames)
    local best = math.huge
    for i, part in ipairs(impact_parts) do
        local frame = frames[i]
        if frame and VecLength(VecSub(point, frame.center)) - frame.reach < best then
            local q = VecSub(TransformToLocalPoint(frame.t, point), part.center)
            local x = math.max(math.abs(q[1]) - part.half[1], 0)
            local y = math.max(math.abs(q[2]) - part.half[2], 0)
            local z = math.max(math.abs(q[3]) - part.half[3], 0)
            best = math.min(best, math.sqrt(x * x + y * y + z * z))
        end
    end
    return best
end

local function slow_down(keep)
    for _, part in ipairs(impact_parts) do
        if IsHandleValid(part.body) and IsBodyDynamic(part.body) then
            SetBodyVelocity(part.body, VecScale(GetBodyVelocity(part.body), keep))
        end
    end
end

local function ram_crash(body)
    local velocity = GetBodyVelocity(body)
    local last = ram_last_velocity
    ram_last_velocity = velocity
    if aircraft.crashed or not last then return end
    local last_speed = VecLength(last)
    if last_speed < ram_min_speed then return end
    if VecLength(VecSub(velocity, last)) < last_speed * ram_stop_fraction then return end
    if not impact_hull then impact_init() end
    if not impact_hull then return end
    aircraft.crashed = true
    aircraft.damaged = true
    local t = GetBodyTransform(body)
    local size = clamp(2 + (last_speed - ram_min_speed) / 40, 2, 4)
    local reach = impact_hull.half[3] * 0.6
    local list = GetBodyShapes(body)
    local points = {}
    for _, z in ipairs({0, -reach, reach}) do
        local point, gap = blast_point(list, TransformToParentPoint(t, VecAdd(impact_hull.center, Vec(0, 0, z))))
        if z == 0 or gap <= reach * 0.5 then points[#points + 1] = point end
    end
    for _, point in ipairs(points) do Explosion(point, size) end
end

function impact_tick(dt)
    local body = aircraft.body
    if not IsBodyDynamic(body) then
        ram_last_velocity = nil
        return
    end
    ram_crash(body)
    impact_cooldown = math.max(0, impact_cooldown - dt)
    impact_wait = impact_wait + dt
    if impact_wait < impact_step - 0.0001 then return end
    impact_wait = math.min(impact_wait - impact_step, impact_step)
    local velocity = GetBodyVelocity(body)
    local speed = VecLength(velocity)
    if speed < impact_min_speed then return end
    local powered = not aircraft.crashed and (aircraft.startup or aircraft.engines.working > 0)
    if powered and not aircraft.damaged then return end
    local direction = VecScale(velocity, 1 / speed)
    if powered and direction[2] > -0.6 then return end
    if not impact_hull then impact_init() end
    if not impact_hull then return end

    local t = GetBodyTransform(body)
    local half = impact_hull.half
    local axes = {TransformToParentVec(t, Vec(1, 0, 0)), TransformToParentVec(t, Vec(0, 1, 0)), TransformToParentVec(t, Vec(0, 0, 1))}
    local function extent(n)
        return half[1] * math.abs(VecDot(axes[1], n)) + half[2] * math.abs(VecDot(axes[2], n)) + half[3] * math.abs(VecDot(axes[3], n))
    end
    local side, widest = axes[1], -1
    for i = 1, 3 do
        local flat = VecSub(axes[i], VecScale(direction, VecDot(axes[i], direction)))
        local width = VecLength(flat) * half[i]
        if width > widest then side, widest = flat, width end
    end
    side = VecNormalize(side)
    local across = VecCross(direction, side)
    local span_side, span_across = extent(side), extent(across)
    local radius = clamp(math.min(span_side, span_across) * 0.8, 0.6, 1.6)
    local count_side = clamp(math.ceil(2 * span_side / (radius * 1.25)), 1, 16)
    local count_across = clamp(math.ceil(2 * span_across / (radius * 1.25)), 1, 12)
    local cell_side, cell_across = 2 * span_side / count_side, 2 * span_across / count_across
    radius = math.max(radius, 0.5 * math.sqrt(cell_side * cell_side + cell_across * cell_across))
    local power = clamp((speed - impact_min_speed) / (impact_full_speed - impact_min_speed), 0, 1)
    local heavy = impact_hull.heavy
    local medium = math.min(0.65 + 0.45 * power + 0.3 * heavy, 1)
    local hard = 0.6 * power * heavy
    local depth = extent(direction)
    local look = depth + radius + speed * math.max(dt, 1 / 60) * 2 + impact_margin
    local center = TransformToParentPoint(t, impact_hull.center)
    local reach = Vec()
    for i = 1, 3 do
        reach[i] = span_side * math.abs(side[i]) + span_across * math.abs(across[i]) + radius
    end
    local finish = VecAdd(center, VecScale(direction, look))
    local low, high = grow(nil, nil, center)
    low, high = grow(low, high, finish)
    if not space_occupied(VecSub(low, reach), VecAdd(high, reach)) then return end

    local rotors = rotor_bodies()
    local frames
    local removed, holes = 0, 0
    for i = 1, count_side do
        local u = (i - 0.5) * cell_side - span_side
        for j = 1, count_across do
            local v = (j - 0.5) * cell_across - span_across
            local origin = VecAdd(center, VecAdd(VecScale(side, u), VecScale(across, v)))
            QueryRejectVehicle(aircraft.vehicle)
            QueryRequire("physical")
            local hit, dist, _, shape = QueryRaycast(origin, direction, look)
            if hit and shape ~= 0 then
                local struck = GetShapeBody(shape)
                local contact = VecAdd(origin, VecScale(direction, dist))
                if not (IsBodyDynamic(struck) and GetBodyMass(struck) < impact_light_mass)
                    and occupied(contact, direction, dist + depth, rotors) then
                    local thickness = slab_thickness(contact, direction)
                    if thickness then
                        local point = VecAdd(contact, VecScale(direction, thickness * 0.5))
                        frames = frames or part_frames()
                        local room = clearance(point, frames) - impact_margin
                        if room > 0.25 then
                            local r0 = math.min(radius, room)
                            local r1 = math.min(radius * medium, r0)
                            removed = removed + MakeHole(point, r0, r1, math.min(radius * hard, r1), holes > 0)
                            holes = holes + 1
                        end
                    end
                end
            end
        end
    end
    if removed > 0 and impact_cooldown <= 0 then
        impact_cooldown = 0.2
        slow_down(0.8 + 0.12 * heavy)
    end
end
