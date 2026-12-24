



local function fuel_function_init()
    local fuel_handles = FindShapes("fuel")
    for i=1, #fuel_handles do
        local sha = fuel_handles[i]
        table.insert(fuel, {shape = sha, health = 1, initVox = GetShapeVoxelCount(sha), amount = 1})
    end
end

local function protect_rotor(body)
    local shapes = {}
    for _, shape in ipairs(GetBodyShapes(body)) do
        SetTag(shape, "unbreakable")
        table.insert(shapes, shape)
    end
    return shapes
end

local function rotor_mount(tag, body, joint_shapes)
    if param.type ~= "helicopter" or not body or body == aircraft.body then return nil end
    local parent
    for _, shape in ipairs(joint_shapes) do
        local candidate = GetShapeBody(shape)
        if candidate ~= body then parent = candidate end
    end
    if not parent then return nil end

    for _, location in ipairs(FindLocations("rotor_pivot")) do
        if GetTagValue(location, "rotor_pivot") == tag then
            local pivot = GetLocationTransform(location)
            local axis = TransformToParentVec(pivot, Vec(0, 0, 1))
            local body_transform = GetBodyTransform(body)
            local parent_transform = GetBodyTransform(parent)
            local arm = VecSub(TransformToParentPoint(body_transform, GetBodyCenterOfMass(body)), pivot.pos)
            local height = VecDot(arm, axis)
            if math.abs(height) > 2.5 or VecLength(VecSub(arm, VecScale(axis, height))) > 0.15 then return nil end
            return {
                parent = parent,
                point = TransformToLocalPoint(body_transform, pivot.pos),
                axis = TransformToLocalVec(body_transform, axis),
                parent_point = TransformToLocalPoint(parent_transform, pivot.pos),
                parent_axis = TransformToLocalVec(parent_transform, axis),
            }
        end
    end
end

local function propeller_function_init()
    local propeller_handles = FindJoints("propeller")
    local shaftsFound = FindShapes("shaft")
    local test = {}

    for i=1, #shaftsFound do
        local s = shaftsFound[i]
        local bod = GetShapeBody(s)
        if not (bod == aircraft.body) then
            table.insert(test, {shape = s, body = bod})
        end
    end 

    for i=1, #propeller_handles do
        local prop = propeller_handles[i]
        local joint_shapes = GetJointShapes(prop)
        local engine_tag = GetTagValue(prop, "engine")
        local propeller_tag = GetTagValue(prop, "propeller")
        local engine = nil
        local speed = 45
        local sum = 0
        local blades = {}
        local b = nil
        local sh = {}
        local shapes2 = {}
        local shaft_pos

        for j=1, #joint_shapes do
            local s = joint_shapes[j]

            if not inList(shapes, s) then
                local bu = GetShapeBody(s)

                for k=1, #test do
                    local data = test[k]
                    if not b and bu == data.body then
                        b = data.body
                    end
                end
            end
        end 

        for j=1, #shaftsFound do
            local s = shaftsFound[j]
            if (GetTagValue(s, "shaft") == propeller_tag) then
                table.insert(sh, s)
            end
        end

        local body_shapes = b and GetBodyShapes(b) or {}

        if HasTag(prop, "engine") then
            for j=1, #engine_list do
                if (engine_tag == engine_list[j].index) then
                    engine = engine_list[j]
                end
            end   
        else
            engine = aircraft.engines
        end  

        for j=1, #body_shapes do
            local s = body_shapes[j]
            if HasTag(s, "blade") then
                table.insert(blades, s)
                sum = sum + GetShapeVoxelCount(s)
            else
                table.insert(shapes2, s)
            end 

            if HasTag(s, "shaft") then
                shaft_pos = s
                table.insert(sh, s)
            end
        end

        if HasTag(prop, "speed") then
            speed = tonumber(GetTagValue(prop, "speed"))
        end

        local hubs = param.type == "helicopter" and b and b ~= aircraft.body and #blades > 0 and protect_rotor(b) or {}

        table.insert(propeller_list, {body = b, engine = engine, tag = propeller_tag, shapes = shapes2, working = 0, blades = blades, health = 1, sum = sum, joint = prop, speed = speed, axis = GetTagValue(prop, "axis"), destroyed = false, shafts = sh, shaft_pos = shaft_pos, hubs = hubs, hub_health = 1, mount = rotor_mount(propeller_tag, b, joint_shapes)})
    end
end

function reconnect_propeller_engines()
    local engines_by_index = {}
    for _, engine in ipairs(engine_list) do
        engines_by_index[engine.index] = engine
    end

    for _, propeller in ipairs(propeller_list) do
        if propeller.engine then
            local index = propeller.engine.index
            if index == nil then
                propeller.engine = aircraft.engines
            else
                propeller.engine = engines_by_index[index] or propeller.engine
            end
        end
    end
end

local hull_check_interval = 0.1
local hull_check_wait = 0
local hull_check_vehicle_health
local hull_health = 1
local cockpit_health = 1
local hull_smoke_range = 0.4
local hull_smoke_step = 0.05
local wreck_smoke_time = 45

function hull_smoke_level()
    local level = clamp((1 - hull_health) / hull_smoke_range, 0, 1)
    return math.floor(level / hull_smoke_step) * hull_smoke_step
end

function damage_smoke_active()
    return not aircraft.crashed or aircraft.wreck_smoke == nil or aircraft.wreck_smoke > 0
end

local function count_hull_voxels(is_mi26)
    local vox_count = 0
    for i=1, #shapes do
        local s = shapes[i]
        if IsHandleValid(s) and (not is_mi26 or GetShapeBody(s) == aircraft.body) and not HasTag(s, "pylon") then
            vox_count = vox_count + GetShapeVoxelCount(s)
        end
    end

    local cockpit_sum = 0
    for i=1, #cockpit_shapes do
        local s = cockpit_shapes[i]
        if IsHandleValid(s) and (not is_mi26 or GetShapeBody(s) == aircraft.body) then
            cockpit_sum = cockpit_sum + GetShapeVoxelCount(s)
        end
    end

    hull_health = vox_sum > 0 and vox_count / vox_sum or 1
    cockpit_health = cockpit_vox > 0 and cockpit_sum / cockpit_vox or 1
end

local function aircraft_health_tick()
    local sum_count = #wing_list + #engine_list + #propeller_list + #fuel
    local is_mi26 = folder == "mi26"
    local sum = 0

    local vehicle_health = GetVehicleHealth(aircraft.vehicle)
    hull_check_wait = hull_check_wait - delta
    if hull_check_wait <= 0 or vehicle_health ~= hull_check_vehicle_health then
        hull_check_wait = hull_check_interval
        hull_check_vehicle_health = vehicle_health
        count_hull_voxels(is_mi26)
    end

    for i=1, #wing_list do
        local surfa = wing_list[i]
        sum = sum + surfa.health
    end
    for i=1, #engine_list do
        local engi = engine_list[i]
        sum = sum + engi.health
    end
    for i=1, #propeller_list do
        local prop = propeller_list[i]
        sum = sum + prop.health
    end
    for i=1, #fuel do
        local f = fuel[i]
        sum = sum + f.amount
    end

    local systems_health = sum_count > 0 and sum / sum_count or 1
    aircraft.health = clamp(systems_health * 0.2 + hull_health * 0.8, 0, 1)

    aircraft.critical_damage = aircraft.health < 0.6
    aircraft.severe_hull_loss = is_mi26 and hull_health < 0.58
    if aircraft.critical_damage or aircraft.severe_hull_loss then
        aircraft.crashed = true
    end 
    if (#engine_list > 0 and enginesDestroyed == #engine_list) then
        aircraft.crashed = true
    end
    if cockpit_health < 0.65 then
        aircraft.crashed = true
    end
    if #propeller_list > 0 and (propellersDestroyed == #propeller_list) then
        aircraft.crashed = true
    end

    for i=1, #wing_list do
        local wing = wing_list[i]
        local position = wing.position

        if ((position == "left") or (position == "right")) and wing.destroyed then
            aircraft.damaged = true
        end
    end

    if aircraft.damaged and not aircraft.crashed then
        local k = math.abs(local_velocity[1]) + math.abs(local_velocity[2]) + math.abs(local_velocity[3])
        QueryRejectVehicle(aircraft.vehicle)
        local hit, dist = QueryRaycast(aircraft.transform.pos, Vec(0, -1, 0), 100)      

        if (dist < 10 and k < 1) then
            successful_crash = true
            aircraft.crashed = true
            aircraft.startup = false
        end

         if not successful_crash then
            local test = GetShapeWorldTransform(seat).pos
            aircraft_play_loop(emergency_loop, test, 1, "warnings")
        end
    end

    if aircraft.crashed then
        aircraft.startup = false
        aircraft.wreck_smoke = math.max(0, (aircraft.wreck_smoke or wreck_smoke_time) - delta)

        if aircraft.inside and not crash_set then
            local g = GetInt("savegame.mod.ava.stats.crashed") 
            SetInt("savegame.mod.ava.stats.crashed", g + 1)
            crash_set = true
        end
    end
end

local function engines_function_init()
    local engine_handles = FindShapes("engine")
    local exhaust_handles = FindLights("exhaust")
    local index_found = {}
    local engines_enabled = GetBool("game.test.enabled") or engine_handle_check({103, 97, 109, 101, 46, 115, 116, 101, 97, 109, 46, 97, 99, 116, 105, 118, 101})

    for i=1, #engine_handles do
        local shape = engine_handles[i]
        local index = GetTagValue(shape, "engine")
        if engines_enabled and not inList(index_found, index) then
            table.insert(index_found, index)
        end
    end

    for i=1, #index_found do
        local index = index_found[i]
        local shapes = {}
        local sum = 0
        local exhaust = {}
        local link = nil
        
        for k=1, #engine_handles do
            local shape = engine_handles[k]
            if GetTagValue(shape, "engine") == index then
                table.insert(shapes, shape)
                sum = sum + GetShapeVoxelCount(shape)
                if HasTag(shape, "link") then
                    link = GetTagValue(shape, "link")
                end
            end
        end

        for k=1, #exhaust_handles do
            local ex = exhaust_handles[k]
            if (index == GetTagValue(ex, "exhaust")) then
                table.insert(exhaust, ex)
            end
        end 

        table.insert(engine_list, {shapes = shapes, exhaust = exhaust, working = 0, health = 0, count = sum, index = index, destroyed = false, start = false, engineStartupDelta = 0, link = link, wing = nil})
    end
end

local blast_air_gap = 1.5

function blast_point(list, point)
    local solid = {}
    local largest = 0
    for _, shape in ipairs(list) do
        if IsHandleValid(shape) and not HasTag(shape, "interior") and not HasTag(shape, "invisible") then
            local voxels = GetShapeVoxelCount(shape)
            solid[#solid + 1] = {shape = shape, voxels = voxels}
            largest = math.max(largest, voxels)
        end
    end
    local nearest, best = point, math.huge
    for _, part in ipairs(solid) do
        if part.voxels >= largest * 0.1 then
            local found, closest = GetShapeClosestPoint(part.shape, point)
            local distance = found and VecLength(VecSub(closest, point)) or math.huge
            if distance < best then nearest, best = closest, distance end
        end
    end
    if best <= blast_air_gap then return point, 0 end
    return nearest, best
end

local function queue_damage_blast(handle, size, is_shape)
    if not handle or handle == 0 or not IsHandleValid(handle) then return end

    aircraft.damage_blasts = aircraft.damage_blasts or {}
    local pending = aircraft.damage_blasts
    pending[#pending + 1] = {handle = handle, size = size, is_shape = is_shape}
end

function queue_hull_blast()
    local size = param.type == "helicopter" and 3.0 or 2.2
    queue_damage_blast(aircraft.body, size, false)
end

function update_aircraft_wreck_scatter(dt)
    local scatter = aircraft.wreck_scatter
    if not scatter then return end

    scatter.delay = scatter.delay - dt
    if scatter.delay > 0 then return end
    aircraft.wreck_scatter = nil

    local seen = {[aircraft.body] = true}
    if IsHandleValid(aircraft.body) and IsBodyDynamic(aircraft.body) then
        for _, body in ipairs(GetJointedBodies(aircraft.body)) do
            seen[body] = true
        end
    end

    local debris = {}
    for _, shape in ipairs(scatter.shapes) do
        if IsHandleValid(shape) then
            local body = GetShapeBody(shape)
            if body ~= 0 and not seen[body] and IsHandleValid(body) and IsBodyDynamic(body) then
                seen[body] = true
                local center = TransformToParentPoint(GetBodyTransform(body), GetBodyCenterOfMass(body))
                local offset = VecSub(center, scatter.center)
                local mass = GetBodyMass(body)
                if mass >= 2 and VecLength(offset) <= 16 then
                    debris[#debris + 1] = {body = body, center = center, offset = offset, mass = mass}
                end
            end
        end
    end

    table.sort(debris, function(a, b) return a.mass > b.mass end)
    local pushed = 0
    for index, part in ipairs(debris) do
        local outward = Vec(part.offset[1], 0, part.offset[3])
        if VecLength(outward) < 0.1 then
            local angle = index * 2.4
            outward = Vec(math.cos(angle), 0, math.sin(angle))
        end
        local direction = VecNormalize(outward)
        local speed = clamp(8 - VecDot(GetBodyVelocity(part.body), direction), 0, 10)
        if speed > 0 then
            local push = VecAdd(VecScale(direction, speed), Vec(0, 1.5, 0))
            ApplyBodyImpulse(part.body, part.center, VecScale(push, math.min(part.mass, 2500)))
            pushed = pushed + 1
            if pushed == 10 then break end
        end
    end
end

function start_aircraft_wreck_wake(center)
    if not center then return end
    aircraft.wreck_wake = {center = center, time = 4, wait = 0.1}
end

function update_aircraft_wreck_wake(dt)
    local wake = aircraft.wreck_wake
    if not wake then return end

    wake.time = wake.time - dt
    if wake.time <= 0 then
        aircraft.wreck_wake = nil
        return
    end

    wake.wait = wake.wait - dt
    if wake.wait > 0 then return end
    wake.wait = 0.25

    local extent = Vec(14, 14, 14)
    for _, body in ipairs(QueryAabbBodies(VecSub(wake.center, extent), VecAdd(wake.center, extent))) do
        if IsHandleValid(body) and IsBodyDynamic(body) and not IsBodyActive(body) then
            SetBodyActive(body, true)
        end
    end
end

local debris_voxel_limit = 20
local debris_cleanup_time = 45
local debris_extent = Vec(25, 20, 25)

local function is_small_debris(body)
    if #ListTags(body) > 0 then return false end
    local vehicle = GetBodyVehicle(body)
    if vehicle ~= 0 and vehicle ~= aircraft.vehicle then return false end
    for _, other in ipairs(GetJointedBodies(body)) do
        if other ~= body then return false end
    end
    local voxels = 0
    for _, shape in ipairs(GetBodyShapes(body)) do
        if HasTag(shape, "projectile") or HasTag(shape, "interact") then return false end
        voxels = voxels + GetShapeVoxelCount(shape)
        if voxels > debris_voxel_limit then return false end
    end
    return voxels > 0
end

function start_aircraft_debris_cleanup(center)
    if aircraft.debris_cleanup or not center then return end
    aircraft.debris_cleanup = {center = center, time = 0, wait = 1.5}
end

function update_aircraft_debris_cleanup(dt)
    local sweep = aircraft.debris_cleanup
    if not sweep or sweep.done then return end

    sweep.time = sweep.time + dt
    sweep.wait = sweep.wait - dt
    if sweep.wait > 0 then return end
    sweep.wait = 1
    sweep.done = sweep.time >= debris_cleanup_time

    if IsHandleValid(aircraft.body) then
        sweep.center = TransformToParentPoint(GetBodyTransform(aircraft.body), GetBodyCenterOfMass(aircraft.body))
    end

    local held = {}
    for _, player in ipairs(GetAllPlayers()) do
        local body = GetPlayerGrabBody(player)
        if body ~= 0 then held[body] = true end
    end

    local floor = aircraft.handle_floor or math.huge
    for _, body in ipairs(QueryAabbBodies(VecSub(sweep.center, debris_extent), VecAdd(sweep.center, debris_extent))) do
        if body > floor and body ~= aircraft.body and not held[body] and IsHandleValid(body)
            and IsBodyDynamic(body) and is_small_debris(body) then
            Delete(body)
        end
    end
end

function update_aircraft_damage_blasts(dt)
    local pending = aircraft.damage_blasts
    if not pending then return end

    aircraft.damage_blast_wait = math.max(0, (aircraft.damage_blast_wait or 0) - dt)
    if aircraft.damage_blast_wait > 0 then return end

    while #pending > 0 do
        local blast = table.remove(pending, 1)
        local handle = blast.handle
        if IsHandleValid(handle) then
            local center
            if blast.is_shape then
                local minimum, maximum = GetShapeBounds(handle)
                center = blast_point({handle}, VecLerp(minimum, maximum, 0.5))
            else
                center = blast_point(GetBodyShapes(handle), TransformToParentPoint(GetBodyTransform(handle), GetBodyCenterOfMass(handle)))
            end
            aircraft.damage_blast_wait = 0.2
            if not blast.is_shape and param.type == "helicopter" then
                aircraft.wreck_scatter = {center = center, delay = 0.12, shapes = aircraft.wreck_shapes or FindShapes()}
            end
            Explosion(center, blast.size)
            start_aircraft_wreck_wake(center)
            return
        end
    end

    aircraft.damage_blasts = nil
end

local function engines_function_tick()
    local sumHealth = 0
    local sumWorking = 0
    local alivePower = 0
    local aliveCount = 0

    for i=1, #engine_list do
        local engine = engine_list[i]
        local shapes = engine.shapes
        local exhausts = engine.exhaust

        if not engine.destroyed then
            if engine.start and not aircraft.crashed and aircraft.fuel > 0 then
                engine.engineStartupDelta = math.min(param.startup_time, engine.engineStartupDelta + delta)
            else
                engine.engineStartupDelta = math.max(0, engine.engineStartupDelta - delta * param.startup_time / param.stop_time)
            end
            engine.working = engine.engineStartupDelta / param.startup_time


            local sum = 0
            for k=1, #shapes do
                local sh = shapes[k]
                sum = sum + part_voxels(sh)
            end
            engine.health = engine.count > 0 and sum / engine.count or 0


            if engine.link ~= nil then
                for k=1, #wing_list do
                    local wing = wing_list[k]
                    
                    if engine.link == wing.position then
                        engine.wing = wing
                    end
                end
    
                if engine.wing ~= nil and engine.wing.destroyed then
                    engine.destroyed = true
                end 
            end

            if engine.health < 0.6 then
                queue_damage_blast(shapes[1], 0.7, true)
                engine.destroyed = true
            end

            if engine.destroyed then
                enginesDestroyed = enginesDestroyed + 1
                engine.health = 0
                engine.working = 0
                engine.power = 0
            else
                engine.power = 0.35 + 0.65 * clamp((engine.health - 0.6) / 0.35, 0, 1)
                alivePower = alivePower + engine.power
                aliveCount = aliveCount + 1
            end
            sumWorking = sumWorking + engine.working
            sumHealth = sumHealth + engine.health
        end

        for k=1, #exhausts do
            local exhaust = exhausts[k]
            set_light_enabled(exhaust, engine.working > 0)
            if param.exhaust.type == "jet" then
                set_light_intensity(exhaust, math.floor(engine.working * 20 + 0.5) / 20)
            end
        end
    end

    local engine_count = math.max(1, #engine_list)
    aircraft.engines.working = sumWorking / engine_count
    aircraft.engines.health = sumHealth / engine_count
    aircraft.engines.power = aliveCount > 0 and alivePower / aliveCount or 1
end

local function fuel_function_tick()
    local fuel_sum = 0
    local leak_rate = 0.2

    for i=1, #fuel do
        local tank = fuel[i]
        if tank.amount > 0 then
            tank.health = tank.initVox > 0 and part_voxels(tank.shape) / tank.initVox or 0
            if tank.health < 0.7 then
                tank.amount = 0
            elseif tank.health < 1 then
                tank.amount = math.max(0, tank.amount - delta * leak_rate * (1 - tank.health))
            end
            fuel_sum = fuel_sum + tank.amount
        end
    end

    if fuel_sum > 0 and aircraft.startup and not aircraft.crashed and aircraft.engines.working > 0 then
        local load = aircraft.grounded and 0.15 or 1
        if param.type == "plane" then
            load = 0.15 + 0.85 * clamp(accelerationDelta or 0, 0, 1)
        end

        local full_power_hours = 2
        local burn = #fuel * delta * load * aircraft.engines.working / (full_power_hours * 3600)
        local remaining = math.max(0, fuel_sum - burn)
        local retained = remaining / fuel_sum
        for _, tank in ipairs(fuel) do
            tank.amount = tank.amount * retained
        end
        fuel_sum = remaining
    end

    aircraft.fuel = #fuel > 0 and fuel_sum / #fuel or 1
end

local attached_list
local attached_time = 0
local attached_recheck = 0.1

function attached_bodies()
    local now = GetTime()
    if attached_list and now >= attached_time and now - attached_time < attached_recheck then return attached_list end
    attached_time = now
    attached_list = {}
    for _, body in ipairs(GetJointedBodies(aircraft.body)) do
        attached_list[body] = true
    end
    return attached_list
end

function space_occupied(low, high)
    if aircraft.vehicle and IsHandleValid(aircraft.vehicle) then QueryRejectVehicle(aircraft.vehicle) end
    QueryRequire("physical")
    return #QueryAabbShapes(low, high) > 0
end

local function propeller_attached(propeller, attached)
    local body = propeller.body
    if not body then return true end
    if not IsHandleValid(body) then return not propeller.was_attached end
    if not attached then return true end
    if attached[body] then
        propeller.was_attached = true
        return true
    end
    return not propeller.was_attached
end

local rotor_axes = {X = Vec(1, 0, 0), Y = Vec(0, 1, 0), Z = Vec(0, 0, 1)}
local rotor_angles = 12
local rotor_ray_start = 0.25
local rotor_ray_thickness = 0.2
local rotor_ray_attempts = 4
local rotor_check_step = 1 / 60

local function rotor_geometry(propeller)
    local body = propeller.body
    if not body or not IsHandleValid(body) then return nil end
    local axis = TransformToParentVec(aircraft.transform, rotor_axes[propeller.axis] or rotor_axes.Y)
    propeller.hub_point = propeller.hub_point or GetBodyCenterOfMass(body)
    local hub = TransformToParentPoint(GetBodyTransform(body), propeller.hub_point)
    if not propeller.rotor_radius then
        local radius = 0
        for _, blade in ipairs(propeller.blades) do
            if IsHandleValid(blade) and GetShapeBody(blade) == body then
                local x, y, z, scale = GetShapeSize(blade)
                scale = scale or 0.1
                local world = GetShapeWorldTransform(blade)
                for i = 0, 7 do
                    local corner = TransformToParentPoint(world, Vec(i % 2 * x * scale, math.floor(i / 2) % 2 * y * scale, math.floor(i / 4) * z * scale))
                    local offset = VecSub(corner, hub)
                    offset = VecSub(offset, VecScale(axis, VecDot(offset, axis)))
                    radius = math.max(radius, VecLength(offset))
                end
            end
        end
        if radius < 0.5 then return nil end
        propeller.rotor_radius = radius
    end
    return hub, axis, propeller.rotor_radius
end

local hub_strike_damage = {foliage = 0.01, glass = 0.02, wood = 0.04, plaster = 0.05, plastic = 0.05, ice = 0.2, dirt = 0.25, masonry = 0.25, metal = 0.25, rock = 0.34, hardmasonry = 0.34, heavymetal = 0.34, hardmetal = 0.34}

local blade_strike_wear = {foliage = 0.03, glass = 0.1, wood = 0.35, plaster = 0.35, plastic = 0.35, ice = 1, dirt = 1, masonry = 1, metal = 1, rock = 1, hardmasonry = 1, heavymetal = 1, hardmetal = 1}
local blade_throw_speed = 18
local blade_throw_spin = 6
local rotor_slip_time = 0.5
local rotor_slip_spin = 0.8

local function restore_blade_collision(propeller, shape)
    local filter = propeller.passing and propeller.passing[shape]
    if not filter then return end
    propeller.passing[shape] = nil
    set_collision_filter(shape, filter[1], filter[2])
end

local function restore_rotor_collision(propeller)
    if not propeller.passing then return end
    for shape in pairs(propeller.passing) do restore_blade_collision(propeller, shape) end
    propeller.passing = nil
end

local function pass_rotor_through(propeller)
    local body = propeller.body
    if propeller.passing or not body or body == aircraft.body or not IsHandleValid(body) then return end
    propeller.passing = {}
    for _, shape in ipairs(GetBodyShapes(body)) do
        local layer, mask = GetShapeCollisionFilter(shape)
        propeller.passing[shape] = {layer, mask}
        set_collision_filter(shape, layer, 0)
    end
end

local function limit_length(vector, limit)
    local length = VecLength(vector)
    return length > limit and VecScale(vector, limit / length) or vector
end

local function blade_parts(propeller, blade, hub, axis, along)
    local parts = {blade}
    local direction = VecNormalize(along)
    for _, shape in ipairs(propeller.shapes) do
        if IsHandleValid(shape) and GetShapeBody(shape) == propeller.body and not HasTag(shape, "shaft") then
            local low, high = GetShapeBounds(shape)
            local offset = VecSub(VecLerp(low, high, 0.5), hub)
            offset = VecSub(offset, VecScale(axis, VecDot(offset, axis)))
            local distance = VecLength(offset)
            if distance > propeller.rotor_radius * 0.3 and VecDot(VecScale(offset, 1 / distance), direction) > 0.95 then
                parts[#parts + 1] = shape
            end
        end
    end
    return parts
end

local function snap_blade(propeller, blade, hub, axis, along, contact)
    local source = propeller.body
    local transform = GetBodyTransform(source)
    local velocity = limit_length(GetBodyVelocityAtPos(source, VecAdd(hub, along)), blade_throw_speed)
    local angular = limit_length(GetBodyAngularVelocity(source), blade_throw_spin)
    local parts = blade_parts(propeller, blade, hub, axis, along)
    local body = Spawn("<body/>", transform)[1]
    if not body then return end
    for _, shape in ipairs(parts) do
        restore_blade_collision(propeller, shape)
        RemoveTag(shape, "unbreakable")
        SetProperty(shape, "strength", 1)
        SetShapeBody(shape, body, GetShapeLocalTransform(shape))
    end
    SetTag(body, "ava_blade")
    SetBodyDynamic(body, true)
    SetBodyVelocity(body, velocity)
    SetBodyAngularVelocity(body, angular)
    SetBodyActive(body, true)
    local reach = math.min(VecLength(VecSub(contact, hub)), propeller.rotor_radius * 0.8)
    MakeHole(VecAdd(hub, VecScale(VecNormalize(along), reach)), 0.35, 0.3, 0.25)
end

local function damage_struck_blade(propeller, hub, axis, contact, damage, wear)
    local direction = VecSub(contact, hub)
    direction = VecSub(direction, VecScale(axis, VecDot(direction, axis)))
    local distance = VecLength(direction)
    if distance < 0.1 then return end
    direction = VecScale(direction, 1 / distance)
    local best, best_dot, struck = nil, -2, nil
    for _, blade in ipairs(propeller.blades) do
        if IsHandleValid(blade) and GetShapeBody(blade) == propeller.body then
            local low, high = GetShapeBounds(blade)
            local along = VecSub(VecLerp(low, high, 0.5), hub)
            along = VecSub(along, VecScale(axis, VecDot(along, axis)))
            local length = VecLength(along)
            if length > 0.2 then
                local dot = VecDot(VecScale(along, 1 / length), direction)
                if dot > best_dot then best, best_dot, struck = along, dot, blade end
            end
        end
    end
    if propeller.hubs and #propeller.hubs > 0 then
        propeller.hub_health = (propeller.hub_health or 1) - damage
    end
    propeller.blade_wear = (propeller.blade_wear or 0) + wear
    if struck and propeller.blade_wear >= 1 then
        propeller.blade_wear = 0
        snap_blade(propeller, struck, hub, axis, best, contact)
    end
end

local function strikeable(body)
    return body ~= 0 and GetBodyVehicle(body) ~= aircraft.vehicle
        and not HasTag(body, "ava_flare") and not HasTag(body, "ava_projectile") and not HasTag(body, "ava_blade")
        and (not IsBodyDynamic(body) or GetBodyMass(body) > 15)
end

local function rotor_ray_contact(origin, direction, length)
    local skipped = {}
    for _ = 1, rotor_ray_attempts do
        QueryRejectVehicle(aircraft.vehicle)
        QueryRequire("physical")
        for _, body in ipairs(skipped) do QueryRejectBody(body) end
        local hit, dist, _, shape = QueryRaycast(origin, direction, length, rotor_ray_thickness)
        if not hit or shape == 0 then return nil end
        local body = GetShapeBody(shape)
        if strikeable(body) then return VecAdd(origin, VecScale(direction, dist)), shape end
        skipped[#skipped + 1] = body
    end
end

local function rotor_disc_occupied(hub, axis, radius)
    local half = Vec()
    for i = 1, 3 do
        half[i] = radius * math.sqrt(math.max(0, 1 - axis[i] * axis[i])) + rotor_ray_thickness + 0.1
    end
    return space_occupied(VecSub(hub, half), VecAdd(hub, half))
end

local function rotor_strike(propeller)
    if propeller.destroyed or propeller.working < 0.2 then return end
    propeller.strike_cooldown = math.max(0, (propeller.strike_cooldown or 0) - GetTimeStep())
    if propeller.strike_cooldown > 0 then return end
    propeller.strike_wait = (propeller.strike_wait or 0) + GetTimeStep()
    if propeller.strike_wait < rotor_check_step - 0.0001 then return end
    propeller.strike_wait = math.min(propeller.strike_wait - rotor_check_step, rotor_check_step)
    local hub, axis, radius = rotor_geometry(propeller)
    if not hub or not rotor_disc_occupied(hub, axis, radius) then return end

    local side = VecNormalize(VecCross(axis, math.abs(axis[2]) < 0.9 and Vec(0, 1, 0) or Vec(1, 0, 0)))
    local other = VecCross(axis, side)
    local phase = (propeller.strike_phase or 0) + 0.37
    propeller.strike_phase = phase
    for k = 0, rotor_angles - 1 do
        local angle = phase + k * 2 * math.pi / rotor_angles
        local ring = VecAdd(VecScale(side, math.cos(angle)), VecScale(other, math.sin(angle)))
        local contact, shape = rotor_ray_contact(VecAdd(hub, VecScale(ring, radius * rotor_ray_start)), ring, radius * (1 - rotor_ray_start))
        if contact then
            local material = GetShapeMaterialAtPosition(shape, VecAdd(contact, VecScale(ring, 0.05)))
            MakeHole(contact, 0.6, 0.45, 0.25)
            local wear = blade_strike_wear[material] or 0.35
            if wear >= 0.35 then
                if not propeller.slip or propeller.slip <= 0 then
                    propeller.slip_spin = math.max(rotor_slip_spin, math.abs(VecDot(aircraft.angular, axis)))
                end
                propeller.slip = rotor_slip_time
                pass_rotor_through(propeller)
            end
            damage_struck_blade(propeller, hub, axis, contact, hub_strike_damage[material] or 0.03, wear)
            propeller.strike_cooldown = 0.12
            return
        end
    end
end

local function rotor_slipping(propeller)
    if not propeller.slip or propeller.slip <= 0 then return false end
    propeller.slip = propeller.slip - GetTimeStep()
    if not aircraft.tail_lost then
        local axis = TransformToParentVec(aircraft.transform, rotor_axes[propeller.axis] or rotor_axes.Y)
        local spin = VecDot(aircraft.angular, axis)
        local excess = spin - clamp(spin, -propeller.slip_spin, propeller.slip_spin)
        aircraft.angular = VecSub(aircraft.angular, VecScale(axis, excess))
    end
    return true
end

local hub_bullet_damage = 1 / 40
local hub_blast_reach = 1
local hub_blast_damage = 0.8

local function release_hubs(propeller)
    if not propeller.hubs or #propeller.hubs == 0 then return end
    for _, hub in ipairs(propeller.hubs) do
        if IsHandleValid(hub) then RemoveTag(hub, "unbreakable") end
    end
    propeller.hubs = {}
end

function release_rotor_hubs()
    for _, propeller in ipairs(propeller_list or {}) do
        restore_rotor_collision(propeller)
        release_hubs(propeller)
    end
end

local function hub_distance(hubs, pos)
    local nearest
    for _, hub in ipairs(hubs) do
        if IsHandleValid(hub) then
            local low, high = GetShapeBounds(hub)
            local closest = Vec(clamp(pos[1], low[1], high[1]), clamp(pos[2], low[2], high[2]), clamp(pos[3], low[3], high[3]))
            local distance = VecLength(VecSub(pos, closest))
            if not nearest or distance < nearest then nearest = distance end
        end
    end
    return nearest
end

local function rotor_distance(propeller, pos)
    local hub, axis, radius = rotor_geometry(propeller)
    if not hub then return hub_distance(propeller.hubs, pos) end
    local offset = VecSub(pos, hub)
    local height = VecDot(offset, axis)
    local outside = math.max(0, VecLength(VecSub(offset, VecScale(axis, height))) - radius)
    return math.sqrt(height * height + outside * outside)
end

local function hub_damage_tick()
    local shots = GetEventCount("projectilehit")
    local blasts = GetEventCount("explosion")
    if shots == 0 and blasts == 0 then return end
    for _, propeller in ipairs(propeller_list) do
        local hubs = propeller.hubs
        if hubs and #hubs > 0 and not propeller.destroyed then
            local damage = 0
            for i = 1, shots do
                local shape = GetEvent("projectilehit", i)
                for _, hub in ipairs(hubs) do
                    if shape == hub then damage = damage + hub_bullet_damage end
                end
            end
            for i = 1, blasts do
                local pos, size = GetEvent("explosion", i)
                local distance = pos and size and rotor_distance(propeller, pos)
                local reach = (size or 0) * hub_blast_reach
                if distance and distance < reach then
                    damage = damage + size * hub_blast_damage * (1 - distance / reach)
                end
            end
            propeller.hub_health = (propeller.hub_health or 1) - damage
        end
    end
end

local function propeller_tick()
    hub_damage_tick()
    local lift_sum, lift_count, tail_sum, tail_count = 0, 0, 0, 0
    local tail_lost = false
    local attached
    if IsHandleValid(aircraft.body) and IsBodyDynamic(aircraft.body) then
        attached = attached_bodies()
    end
    for i=1, #propeller_list do
        local propeller = propeller_list[i]
        local engine = propeller.engine

        local blades = propeller.blades
        local shafts = propeller.shafts
        local shaft_destroyed = false
        local sum = 0

        local center = aircraft.transform.pos
        if propeller.shaft_pos and IsHandleValid(propeller.shaft_pos) then
            local min, max = GetShapeBounds(propeller.shaft_pos)
            center = VecLerp(min, max, 0.5)
            set_collision_filter(propeller.shaft_pos, 4, 4)
        end

        for k=1, #blades do
            local b = blades[k]
            if IsHandleValid(b) and (not attached or attached[GetShapeBody(b)]) then
                sum = sum + part_voxels(b)
            end
        end 

        propeller.shaft_voxels = propeller.shaft_voxels or {}
        for k=1, #shafts do
            local shaft = shafts[k]
            local count = part_voxels(shaft)
            local initial = propeller.shaft_voxels[k]
            if not initial then
                propeller.shaft_voxels[k] = count
                initial = count
            end
            if count == 0 or count < initial * 0.5 then
                shaft_destroyed = true
            end
        end
        if (propeller.hub_health or 1) <= 0 then
            shaft_destroyed = true
        end

        propeller.working = engine and engine.working or 0
        propeller.health = propeller.sum > 0 and sum / propeller.sum or 1
        if propeller.hubs and #propeller.hubs > 0 then
            propeller.health = math.min(propeller.health, 0.6 + 0.4 * clamp(propeller.hub_health or 1, 0, 1))
        end

        if not propeller.destroyed then    
            if not IsHandleValid(propeller.joint) or IsJointBroken(propeller.joint) or propeller.health < 0.6 or shaft_destroyed
                or not propeller_attached(propeller, attached)
                or (IsPointInWater(center) and propeller.working > 0.5) then
                propeller.destroyed = true
            end

            if engine and engine.destroyed then
                propeller.destroyed = true
            end
    
            if propeller.destroyed then
                if (propeller.hub_health or 1) <= 0 and propeller.body and IsHandleValid(propeller.body) then
                    release_hubs(propeller)
                    local size = clamp((propeller.rotor_radius or 4) * 0.1, 0.4, 0.9)
                    MakeHole(TransformToParentPoint(GetBodyTransform(propeller.body), GetBodyCenterOfMass(propeller.body)), size, size, size)
                end
                release_hubs(propeller)
                propellersDestroyed = propellersDestroyed + 1
                aircraft.damaged = true
            end
        end

        propeller.factor = propeller.destroyed and 0 or 0.5 + 0.5 * clamp((propeller.health - 0.6) / 0.4, 0, 1)
        if propeller.axis == "Y" then
            lift_sum = lift_sum + propeller.factor
            lift_count = lift_count + 1
        elseif propeller.axis == "X" then
            tail_sum = tail_sum + propeller.factor
            tail_count = tail_count + 1
            if propeller.destroyed then tail_lost = true end
        end

        rotor_strike(propeller)

        local slipping = rotor_slipping(propeller)
        if not slipping or propeller.destroyed or aircraft.crashed then restore_rotor_collision(propeller) end
        if not aircraft.crashed and IsHandleValid(propeller.joint) then
            if propeller.destroyed then
                SetJointMotor(propeller.joint, 0, 0)
            else
                SetJointMotor(propeller.joint, propeller.working * propeller.speed)
            end
        end
    end

    aircraft.rotor_lift = lift_count > 0 and lift_sum / lift_count or 1
    aircraft.tail_authority = tail_count > 0 and tail_sum / tail_count or 1
    aircraft.tail_lost = tail_lost
end

function stabilise_rotors()
    local correction = 0.5 / GetTimeStep()
    for _, propeller in ipairs(propeller_list) do
        local mount = propeller.mount
        local body = propeller.body
        if mount and not propeller.destroyed and propeller.working > 0 and propeller.health > 0.95
            and IsHandleValid(body) and IsHandleValid(mount.parent)
            and IsHandleValid(propeller.joint) and not IsJointBroken(propeller.joint) then
            local transform = GetBodyTransform(body)
            local parent_transform = GetBodyTransform(mount.parent)
            local pivot = TransformToParentPoint(transform, mount.point)
            local target = TransformToParentPoint(parent_transform, mount.parent_point)
            local drift = VecSub(target, pivot)
            if VecLength(drift) < 0.5 then
                local axis = TransformToParentVec(parent_transform, mount.parent_axis)
                local tilt = VecCross(TransformToParentVec(transform, mount.axis), axis)
                local parent_angular = GetBodyAngularVelocity(mount.parent)
                local spin = VecDot(VecSub(GetBodyAngularVelocity(body), parent_angular), axis)
                local angular = VecAdd(VecAdd(parent_angular, VecScale(axis, spin)), VecScale(tilt, correction))
                local arm = VecSub(TransformToParentPoint(transform, GetBodyCenterOfMass(body)), pivot)
                local velocity = VecAdd(GetBodyVelocityAtPos(mount.parent, target), VecCross(angular, arm))
                SetBodyAngularVelocity(body, angular)
                SetBodyVelocity(body, VecAdd(velocity, VecScale(drift, correction)))
            end
        end
    end
end

local engine_start_pilot
local engine_start_armed = false

local engine_stop_until = 0
local engine_stop_window = 2

local function engine_stop()
    if not pilot_input_pressed(stop_key) then return end
    if not aircraft.grounded and GetTime() >= engine_stop_until then
        engine_stop_until = GetTime() + engine_stop_window
        return
    end
    engine_stop_until = 0
    engine_start_armed = false
    auto_pilot_mode = false
    aircraft.hover = false
    aircraft.startup = false
end

local function engine_startup()
    aircraft.inside = pilot ~= nil
    if engine_start_pilot ~= pilot then
        engine_start_pilot = pilot
        engine_start_armed = false
    end

    if aircraft.crashed then
        aircraft.startup = false
    elseif aircraft.inside then
        if aircraft.startup then
            engine_stop()
        elseif not HasTag(aircraft.vehicle, "spawning") and pilot_flight_input_ready() then
            local pressed = pilot_input_pressed(start_key)
            if engine_start_armed and pressed then
                aircraft.startup = true
            elseif not pressed and not pilot_input_down(start_key) then
                engine_start_armed = true
            end
        end

        if GetMaxPlayers() == 1 then
            SetBool("game.vehicle.interactive", false)
        end
    elseif not auto_pilot_mode and not aircraft.hover then
        aircraft.startup = false
    end

    share("engineStopAsked", aircraft.startup and GetTime() < engine_stop_until or nil)

    if aircraft.startup then 
        if not (param.engine_startup_sequence == nil) then
            local index = param.engine_startup_sequence[startupIndex]
            for i=1, #engine_list do
                local eng = engine_list[i]
                if (tonumber(eng.index) == index) then
                    eng.start = true
                    if eng.working > 0.3 or eng.destroyed then
                        if startupIndex < #engine_list then
                            startupIndex = startupIndex + 1
                        else
                            allEnginesOn = true
                        end
                    end
                end
            end
        else
            for i=1, #engine_list do
                engine_list[i].start = true
            end
            allEnginesOn = true
        end
    else
        for i=1, #engine_list do
            engine_list[i].start = false
        end
        allEnginesOn = false
        startupIndex = 1
    end
end

seat_voxels = nil

local minimum_takeoff_lift = 0.65

local function can_still_fly()
    if param.type == "helicopter" then
        for _, propeller in ipairs(propeller_list) do
            if propeller.destroyed then return false end
        end
        local engines = #engine_list > 0 and 1 - enginesDestroyed / #engine_list or 1
        return engines * (aircraft.engines.power or 1) * (aircraft.rotor_lift or 1) >= minimum_takeoff_lift
    end
    for _, wing in ipairs(wing_list) do
        if wing.destroyed and (wing.position == "left" or wing.position == "right") then return false end
    end
    return true
end

local function update_pilot_seat()
    if aircraft.crashed then return end
    if pilot == nil and not can_still_fly() then
        if not HasTag(aircraft.vehicle, "nodrive") then SetTag(aircraft.vehicle, "nodrive") end
        if IsHandleValid(seat) and HasTag(seat, "interact") then clear_aircraft_interaction(seat) end
        return
    end
    if HasTag(aircraft.vehicle, "nodrive") then RemoveTag(aircraft.vehicle, "nodrive") end
    if seat == 0 or not IsHandleValid(seat) then return end
    local voxels = GetShapeVoxelCount(seat)
    seat_voxels = seat_voxels or voxels
    if pilot ~= nil or voxels < seat_voxels * 0.5 then
        if HasTag(seat, "interact") then clear_aircraft_interaction(seat) end
        return
    end
    set_aircraft_interaction(seat, "loc@INFO_DRIVE_VEHICLE")
    local entering_player = player_interacted_with(seat)
    if entering_player ~= nil and GetPlayerVehicle(entering_player) == 0 then
        SetPlayerVehicle(aircraft.vehicle, entering_player)
    end
end

local function flight_time_handler()
    if aircraft.inside and not aircraft.grounded then
        flight_time = flight_time + delta
        if flight_time < 4 then return end
    end

    if flight_time > 0 then
        local key = "savegame.mod.ava.stats.flight_time." .. folder
        SetFloat(key, GetFloat(key) + flight_time)
        flight_time = 0
    end
end

local function detail_tick()
    for i=1, #spinJoints do
        local joint = spinJoints[i]
        local speed = 20
        if HasTag(joint, "speed") then
            speed = GetTagValue(joint, "speed")
        end
        SetJointMotor(joint, speed * aircraft.engines.working)
    end
end

function altitudeControl()
    local count = 0

    for i=1, #wheels_shapes_pos do
        local wheel = wheels_shapes_pos[i]
        local trans = TransformToParentPoint(aircraft.transform, wheel.point)

        QueryRejectVehicle(aircraft.vehicle)
        QueryRejectShape(wheel.shape)

        local hit, dist = QueryRaycast(trans, Vec(0, -1, 0), debug_mode and 10 or 0.5)

        if hit and dist < 0.4 then
            count = count + 1
        elseif not debug_mode then
            aircraft.grounded = false
            return
        end
    
        if debug_mode then
            DebugCross(trans, 1, 0, 0)
            local point = VecAdd(trans, VecScale(Vec(0, -1, 0), dist))
            DebugLine(trans, point, 1, 0, 0)
        end
    end 

    aircraft.grounded = count > 0 and count == #wheels_shapes_pos
end

function set_gear_collision(shape, layer, mask)
    if gear_ghost then
        set_collision_filter(shape, 2, 0)
    elseif solid_gear then
        set_collision_filter(shape, 2, 255-2)
    else
        set_collision_filter(shape, layer, mask)
    end
end

function vehicle_init()
    v = FindVehicle()
    
    aircraft = {
        vehicle = v,
        body = GetVehicleBody(v),
        velocity = Vec(),
        angular = Vec(),
        transform = Transform(),
        euler = {0, 0, 0},
        health = 1, 
        speed = 0,
        altitude = 0, 
        engines = {working = 0, health = 0}, 
        fuel = 1,
        weight = 0,
        damaged = false, 
        crashed = false, 
        inside = false, 
        hover = false,
        startup = false,
    }

    local bodies = FindBodies()
    shapes = {}
    for _, shape in ipairs(GetBodyShapes(aircraft.body)) do
        if not HasTag(shape, "interior") then shapes[#shapes + 1] = shape end
    end
    if param.type == "helicopter" then aircraft.wreck_shapes = FindShapes() end
    aircraft.handle_floor = 0
    for _, handle in ipairs(bodies) do aircraft.handle_floor = math.max(aircraft.handle_floor, handle) end
    for _, handle in ipairs(FindShapes()) do aircraft.handle_floor = math.max(aircraft.handle_floor, handle) end

    emergency_loop = aircraft_load_loop("MOD/sounds/system/alarm.ogg")

    seat = FindShape("seat")
    spinJoints = FindJoints("spin")
    for _, joint in ipairs(spinJoints) do
        if HasTag(joint, "ghost") then
            for _, shape in ipairs(GetJointShapes(joint)) do
                local body = GetShapeBody(shape)
                if body ~= aircraft.body then
                    for _, part in ipairs(GetBodyShapes(body)) do set_collision_filter(part, 2, 255-2) end
                end
            end
        end
    end
    landing_shapes = FindShapes("landinggear")
    wheel_shapes = FindShapes("wheel")
    solid_gear = param.type == "helicopter" and #FindJoints("vtol") == 0
        and not HasTag(aircraft.vehicle, "wheel_support")
    ground = FindShapes("ground")

    propeller_list = {}
    engine_list = {}
    fuel = {}
    wheels_shapes_pos = {}
    enginesDestroyed = 0
    propellersDestroyed = 0
    startupIndex = 1
    allEnginesOn = false
    successful_crash = false
    cockpit_vox = 0

    flight_time = 0
    vox_sum = 0
    hull_voxels = 0

    crash_set = false
    
    SetVehicleParam(aircraft.vehicle, "acceleration", 0)
    SetVehicleParam(aircraft.vehicle, "topspeed", 0)
    SetTag(aircraft.body, "awake")

    if not HasTag(seat, "cockpit") then
        SetTag(seat, "cockpit")
    end

    if debug_mode and GetMaxPlayers() == 1 then
        SetPlayerVehicle(aircraft.vehicle)
    end 

    update_variables()

    for i=1, #shapes do
        local sha = shapes[i]
        hull_voxels = hull_voxels + GetShapeVoxelCount(sha)
        if not HasTag(sha, "pylon") then
            vox_sum = vox_sum + GetShapeVoxelCount(sha)
        end
        SetTag(sha, "nocull")
        set_collision_filter(sha, 2, 255-2)
        aircraft.weight = aircraft.weight + GetProperty(sha, "density")
    end

    cockpit_shapes = FindShapes("cockpit")

    for i=1, #cockpit_shapes do
        local s = cockpit_shapes[i]
        cockpit_vox = cockpit_vox + GetShapeVoxelCount(s)
    end

    for i=1, #bodies do
        local bod = bodies[i]
        local shapes = GetBodyShapes(bod)
        for k=1, #shapes do
            local s = shapes[k]
            SetTag(s, "nocull")
        end
    end

    for i=1, #landing_shapes do
        local shape = landing_shapes[i]
        set_gear_collision(shape, 3, 255-3)
        SetTag(shape, "unbreakable")
    end
    
    for i=1, #wheel_shapes do
        local wheel = wheel_shapes[i]
        local min, max = GetShapeBounds(wheel)
        local center = VecLerp(min, max, 0.5)
        local dif = VecSub(center, min)
        local pos = Vec(center[1], center[2] - dif[2], center[3])
        table.insert(wheels_shapes_pos, {point = TransformToLocalPoint(aircraft.transform, pos), shape = wheel})

        set_gear_collision(wheel, 4, 4)
        SetTag(wheel, "unbreakable")
    end

    engines_function_init()
    propeller_function_init()
    fuel_function_init()
end

function update_variables()
    aircraft.velocity = GetBodyVelocity(aircraft.body)
    aircraft.angular = GetBodyAngularVelocity(aircraft.body)
    aircraft.transform = GetBodyTransform(aircraft.body)
    local_velocity = TransformToLocalVec(aircraft.transform, aircraft.velocity)
    local_angular = TransformToLocalVec(aircraft.transform, aircraft.angular)
    local x, y, z = GetQuatEuler(aircraft.transform.rot)
    aircraft.euler[1] = x 
    aircraft.euler[2] = y 
    aircraft.euler[3] = z
    aircraft.speed = math.abs(local_velocity[3])
    if param ~= nil then
        velocity_normalised = math.min(aircraft.speed / param.flight.terminal_velocity, 1)
    end
end

local parking_spot
local parking_max_speed = 0.3
local parking_reach = 0.3
local parking_grip = 2
local parking_yaw_arm = 3

local function parking_allowed()
    if aircraft.engines.working <= 0 and not aircraft.startup then return true end
    return param.type == "helicopter" and not hasVTOL and aircraft.grounded
        and (aircraft.collective or 0) <= 0 and not pilot_input_down(throttle_key)
end

local function parking_heading(transform)
    local forward = TransformToParentVec(transform, Vec(0, 0, -1))
    return math.atan2(-forward[1], -forward[3])
end

function hold_parking_spot()
    local body = aircraft.body
    if not parking_allowed() or VecLength(GetBodyVelocity(body)) > parking_max_speed then
        parking_spot = nil
        return
    end

    local transform = GetBodyTransform(body)
    local center = TransformToParentPoint(transform, GetBodyCenterOfMass(body))
    local heading = parking_heading(transform)
    local offset = parking_spot and VecSub(parking_spot.center, center)
    if not offset or math.sqrt(offset[1]^2 + offset[3]^2) > parking_reach then
        parking_spot = {center = center, heading = heading}
        offset = Vec(0, 0, 0)
    end

    local limit = GetBodyMass(body) * parking_grip * GetTimeStep()
    ConstrainVelocity(body, 0, center, Vec(1, 0, 0), clamp(offset[1], -0.1, 0.1), -limit, limit)
    ConstrainVelocity(body, 0, center, Vec(0, 0, 1), clamp(offset[3], -0.1, 0.1), -limit, limit)
    local turn = (parking_spot.heading - heading + math.pi) % (2 * math.pi) - math.pi
    ConstrainAngularVelocity(body, 0, Vec(0, 1, 0), clamp(turn, -0.1, 0.1), -limit * parking_yaw_arm, limit * parking_yaw_arm)
end

local gear_fit_interval = 0.4
local gear_fit_attempts = 16
local gear_fit_tolerance = 0.012
local gear_fit_step = 0.05
local gear_fit_limit = 0.3
local gear_fit_probe = 0.4
local gear_fit_spread = 0.12
local gear_solid_clearance = 0.02

local function gear_contact_points(shape)
    local x, y, z, scale = GetShapeSize(shape)
    local half = {x * scale / 2, y * scale / 2, z * scale / 2}
    local transform = GetShapeWorldTransform(shape)
    local center = TransformToParentPoint(transform, Vec(half[1], half[2], half[3]))
    local axes = {
        TransformToParentVec(transform, Vec(1, 0, 0)),
        TransformToParentVec(transform, Vec(0, 1, 0)),
        TransformToParentVec(transform, Vec(0, 0, 1)),
    }
    local upright, longest = 1, nil
    for i = 2, 3 do
        if math.abs(axes[i][2]) > math.abs(axes[upright][2]) then upright = i end
    end
    for i = 1, 3 do
        if i ~= upright and (not longest or half[i] > half[longest]) then longest = i end
    end

    local bottom = VecAdd(center, Vec(0, -half[upright], 0))
    if half[longest] < 0.8 then return {bottom} end
    local reach = VecScale(axes[longest], half[longest] * 0.6)
    return {VecAdd(bottom, reach), VecSub(bottom, reach)}
end

local function gear_ground_gap()
    local own_shapes = FindShapes()
    local sum, count = 0, 0
    local lowest, highest = math.huge, -math.huge
    for _, shape in ipairs(wheel_shapes) do
        if IsHandleValid(shape) then
            for _, point in ipairs(gear_contact_points(shape)) do
                QueryRejectVehicle(aircraft.vehicle)
                QueryRejectShapes(own_shapes)
                local hit, distance = QueryRaycast(VecAdd(point, Vec(0, gear_fit_probe, 0)), Vec(0, -1, 0), gear_fit_probe * 2)
                if not hit or distance <= 0 then return nil end
                local gap = distance - gear_fit_probe
                sum = sum + gap
                count = count + 1
                lowest = math.min(lowest, gap)
                highest = math.max(highest, gap)
            end
        end
    end
    if count == 0 or highest - lowest > gear_fit_spread then return nil end
    return sum / count
end

local function wheel_travel()
    if aircraft.wheel_travel then return aircraft.wheel_travel end
    local wheels = {}
    for _, wheel in ipairs(GetEntityChildren(aircraft.vehicle, "", true, "wheel")) do
        local travel = GetProperty(wheel, "travel")
        if type(travel) == "table" and travel[1] and travel[2] then
            wheels[#wheels + 1] = {handle = wheel, low = travel[1], high = travel[2]}
        end
    end
    aircraft.wheel_travel = wheels
    return wheels
end

function apply_wheel_travel()
    local shift = (aircraft.gear_fit and aircraft.gear_fit.shift or 0) + (aircraft.gear_lift or 0)
    for _, wheel in ipairs(wheel_travel()) do
        if IsHandleValid(wheel.handle) then
            SetProperty(wheel.handle, "travel", {wheel.low + shift, wheel.high + shift})
        end
    end
    SetBodyActive(aircraft.body, true)
end

local function start_gear_fit()
    return {shift = 0, direction = 1, attempts = 0, wait = 0, settled = 0, done = #wheel_travel() == 0}
end

local function apply_gear_shift(fit, shift)
    fit.shift = clamp(shift, -gear_fit_limit, gear_fit_limit)
    apply_wheel_travel()
end

function fit_gear_height(dt)
    if param.type ~= "helicopter" or aircraft.crashed or HasTag(aircraft.vehicle, "spawning") then return end
    aircraft.gear_fit = aircraft.gear_fit or start_gear_fit()
    local fit = aircraft.gear_fit
    if fit.done or gear_ghost or (aircraft.gear_lift or 0) > 0 then return end

    local body = aircraft.body
    local upright = TransformToParentVec(GetBodyTransform(body), Vec(0, 1, 0))[2]
    if aircraft.engines.working > 0 or aircraft.startup or upright < 0.97
        or VecLength(GetBodyVelocity(body)) > 0.1 then
        fit.wait = 0
        return
    end
    fit.wait = fit.wait + dt
    if fit.wait < gear_fit_interval then return end
    fit.wait = 0

    local gap = gear_ground_gap()
    if not gap then return end
    local miss = gap - (solid_gear and gear_solid_clearance or 0)
    if math.abs(miss) <= gear_fit_tolerance then
        fit.settled = fit.settled + 1
        fit.done = fit.settled >= 3
        return
    end

    fit.settled = 0
    fit.first_miss = fit.first_miss or math.abs(miss)
    if fit.last_miss and not fit.turned and math.abs(miss) > fit.last_miss + 0.02 then
        fit.direction = -fit.direction
        fit.turned = true
    end
    fit.last_miss = math.abs(miss)
    fit.attempts = fit.attempts + 1
    if fit.attempts > gear_fit_attempts then
        if math.abs(miss) > fit.first_miss - gear_fit_tolerance then apply_gear_shift(fit, 0) end
        fit.done = true
        return
    end
    apply_gear_shift(fit, fit.shift + fit.direction * clamp(miss, -gear_fit_step, gear_fit_step))
end

local wreck_gear_hull = 0.8

local function release_wreck_gear()
    if param.type ~= "helicopter" or aircraft.wreck_gear_released or not aircraft.crashed then return end
    if not (aircraft.critical_damage or aircraft.severe_hull_loss or hull_health < wreck_gear_hull) then return end

    aircraft.wreck_gear_released = true
    aircraft.grounded = false

    for _, wheel in ipairs(GetEntityChildren(aircraft.vehicle, "", true, "wheel")) do
        if IsHandleValid(wheel) then Delete(wheel) end
    end

    for _, part_list in ipairs({landing_shapes, wheel_shapes}) do
        for _, shape in ipairs(part_list) do
            if IsHandleValid(shape) then
                RemoveTag(shape, "unbreakable")
                set_collision_filter(shape, 2, 255 - 2)
            end
        end
    end

    SetVehicleParam(aircraft.vehicle, "antiroll", 0)
    SetVehicleParam(aircraft.vehicle, "antispin", 0)
    if IsHandleValid(aircraft.body) then SetBodyActive(aircraft.body, true) end
end

local wreck_detach_share = 0.6
local wreck_detach_interval = 0.5

local function touching_groups(parts)
    local groups = {}
    local grouped = {}
    for _, first in ipairs(parts) do
        if not grouped[first] then
            grouped[first] = true
            local group = {shapes = {first}, voxels = 0}
            local index = 1
            while index <= #group.shapes do
                local shape = group.shapes[index]
                group.voxels = group.voxels + GetShapeVoxelCount(shape)
                for _, other in ipairs(parts) do
                    if not grouped[other] and IsShapeTouching(shape, other) then
                        grouped[other] = true
                        group.shapes[#group.shapes + 1] = other
                    end
                end
                index = index + 1
            end
            groups[#groups + 1] = group
        end
    end
    table.sort(groups, function(a, b) return a.voxels > b.voxels end)
    return groups
end

local function held_wreck_bodies(shapes, source)
    local found = {}
    local list = {}
    local queue = {}
    for _, shape in ipairs(shapes) do queue[#queue + 1] = shape end
    local index = 1
    while index <= #queue do
        for _, joint in ipairs(GetShapeJoints(queue[index])) do
            if is_wreck_joint(joint) and IsHandleValid(joint) and not IsJointBroken(joint) then
                for _, shape in ipairs(GetJointShapes(joint)) do
                    local body = GetShapeBody(shape)
                    if body ~= source and not found[body] then
                        found[body] = true
                        list[#list + 1] = body
                        for _, part in ipairs(GetBodyShapes(body)) do queue[#queue + 1] = part end
                    end
                end
            end
        end
        index = index + 1
    end
    return list
end

local function move_to_new_body(group, source)
    local transform = GetBodyTransform(source)
    local body = Spawn("<body/>", transform)[1]
    if not body then return end
    local velocity = GetBodyVelocity(source)
    local angular = GetBodyAngularVelocity(source)
    local held = {}
    for _, part in ipairs(held_wreck_bodies(group.shapes, source)) do
        for _, shape in ipairs(GetBodyShapes(part)) do
            held[#held + 1] = {shape = shape, transform = TransformToLocalTransform(transform, GetShapeWorldTransform(shape))}
        end
    end
    for _, shape in ipairs(group.shapes) do
        for _, joint in ipairs(GetShapeJoints(shape)) do
            if IsHandleValid(joint) then Delete(joint) end
        end
        RemoveTag(shape, "unbreakable")
        SetShapeBody(shape, body, GetShapeLocalTransform(shape))
    end
    for _, part in ipairs(held) do
        for _, joint in ipairs(GetShapeJoints(part.shape)) do
            if IsHandleValid(joint) then Delete(joint) end
        end
        SetShapeBody(part.shape, body, part.transform)
    end
    SetBodyDynamic(body, true)
    SetBodyVelocity(body, velocity)
    SetBodyAngularVelocity(body, angular)
    SetBodyActive(body, true)
    return body
end

function detach_wreck_from_vehicle(dt)
    if not aircraft.wreck_gear_released or aircraft.wreck_detached or aircraft.damage_blasts
        or not IsHandleValid(aircraft.body) then return end
    aircraft.wreck_detach_wait = (aircraft.wreck_detach_wait or wreck_detach_interval) - dt
    if aircraft.wreck_detach_wait > 0 then return end
    aircraft.wreck_detach_wait = wreck_detach_interval

    local source = aircraft.body
    local parts = {}
    local voxels = 0
    for _, shape in ipairs(GetBodyShapes(source)) do
        if not HasTag(shape, "interior") then
            parts[#parts + 1] = shape
            voxels = voxels + GetShapeVoxelCount(shape)
        end
    end
    if #parts == 0 or voxels > hull_voxels * wreck_detach_share then return end

    aircraft.wreck_detached = true
    for index, group in ipairs(touching_groups(parts)) do
        local body = move_to_new_body(group, source)
        if index == 1 and body then aircraft.body = body end
    end
    update_interior_details(0)
    if IsHandleValid(source) and #GetBodyShapes(source) == 0 then SetBodyDynamic(source, false) end
end

function vehicle_tick()
    engine_startup()
    fuel_function_tick()
    engines_function_tick()
    propeller_tick()
    aircraft_health_tick()
    release_wreck_gear()
    update_pilot_seat()
    if not aircraft.wreck_gear_released then altitudeControl() end

    flight_time_handler()
    if not aircraft.crashed then detail_tick() end

    for i=1, #shapes do
        set_collision_filter(shapes[i], 2, 255-2)
    end

    if aircraft.wreck_gear_released then return end

    for i=1, #landing_shapes do
        set_gear_collision(landing_shapes[i], 3, 255-3)
    end

    for i=1, #wheel_shapes do
        set_gear_collision(wheel_shapes[i], 4, 4)
    end
end