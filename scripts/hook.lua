hook_handles = {}
local max_hook_detect_dist = 15
local heavy_load_ratio = 0.02
local max_carried_ratio = 0.2
local max_assist_speed = 0.5
local reticle1, reticle2, reticle3
local hook_view
local hook_view_interval = 1 / 60

function hook_init()
    hook_joints = FindJoints("hook")
    hook_lights = FindLights("hook")
    hook_cast = FindLight("hook_cast")

    hook_active = false

    hasHook = (#hook_joints > 0) or (#hook_lights > 0)
    hook_bodies = {}

    for i=1, #hook_lights do
        local light = hook_lights[i]
        local tag = GetTagValue(light, "hook")
        
        if tag == "" then
            SetTag(light, "hook", i)
        end
    end

    for i=1, #hook_joints do
        local joint = hook_joints[i]
        local shapes = GetJointShapes(joint)
        local bod = 0

        for k=1, #shapes do
            local s = shapes[k]
            local body = GetShapeBody(s)

            if body ~= aircraft.body then
                bod = body
            end
        end
        table.insert(hook_bodies, bod)
    end
end

local function spawn_rope(pos1, pos2)
    local rope_slack = hook_load and 0 or -1
    local rope_strength = hook_load and -1 or 10
    local string = string.format("<rope pos='0.0 0.0 0.0' size='1' slack='%f' strength='%f'> <location pos='%f %f %f' rot='0.0 0.0 0.0'/> <location pos='%f %f %f' rot='0.0 0.0 0.0'/></rope>", rope_slack, rope_strength, pos1[1], pos1[2], pos1[3], pos2[1], pos2[2], pos2[3])
    return Spawn(string, Transform(), false, true)
end

local function hook_sight(pos)
    if not reticle1 then
        reticle1 = LoadSprite("gfx/reticle1.png")
        reticle2 = LoadSprite("gfx/reticle2.png")
        reticle3 = LoadSprite("gfx/reticle3.png")
    end
    local t = Transform(pos, QuatEuler(0, 0, GetTime() * 60))
	local size = 1.2
    
    t.rot = QuatRotateQuat(QuatEuler(90, 0, 0), t.rot)

	DrawSprite(reticle1, t, size, size, .5, 0, 0, 1, false, false)
	DrawSprite(reticle1, t, size, size, .5, 0, 0, 1, true, false)

	local tr = QuatEuler(0, 0, GetTime() * -80)
	t.rot = QuatRotateQuat(t.rot, tr)
	
	DrawSprite(reticle2, t, size, size, .5, 0, 0, 1, false, false)
	DrawSprite(reticle2, t, size, size, .5, 0, 0, 1, true, false)
	
	tr = QuatEuler(0, 0, GetTime() * 100)
	t.rot = QuatRotateQuat(t.rot, tr)

	DrawSprite(reticle3, t, size, size, .5, 0, 0, 1, false, false)
	DrawSprite(reticle3, t, size, size, .5, 0, 0, 1, true, false)
end

function release_hook()
    hook_active = false
    share("hookReady", nil)
    for _, handle in ipairs(hook_handles) do
        if IsHandleValid(handle) then Delete(handle) end
    end
    hook_handles = {}
    hook_load = nil
end

local function capture_heavy_load(body)
    hook_load = nil
    if GetBodyVehicle(body) == 0 then return end
    if GetBodyMass(body) < GetBodyMass(aircraft.body) * heavy_load_ratio then return end
    hook_load = body
    SetBodyActive(body, true)
end

local function rope_attached()
    for _, handle in ipairs(hook_handles) do
        if IsHandleValid(handle) and GetEntityType(handle) == "joint" and not IsJointBroken(handle) then return true end
    end
    return false
end

function hook_update()
    if not hook_load or not IsHandleValid(hook_load) or aircraft.engines.working <= 0 or not rope_attached() then return end
    local mass = GetBodyMass(hook_load)
    local excess = mass - GetBodyMass(aircraft.body) * max_carried_ratio
    if excess <= 0 then return end
    if GetBodyVelocity(hook_load)[2] - GetBodyVelocity(aircraft.body)[2] > max_assist_speed then return end
    local center = TransformToParentPoint(GetBodyTransform(hook_load), GetBodyCenterOfMass(hook_load))
    local support = excess * math.min(aircraft.engines.working, 1) * GetTimeStep()
    ApplyBodyImpulse(hook_load, center, VecScale(GetGravity(), -support))
end

local function lift_target(shape)
    local body = GetShapeBody(shape)
    local vehicle = GetBodyVehicle(body)
    if vehicle ~= 0 then
        local vehicle_body = GetVehicleBody(vehicle)
        local vehicle_shape = GetBodyShapes(vehicle_body)[1]
        if vehicle_shape then return vehicle_body, vehicle_shape end
        return nil
    end
    if IsBodyDynamic(body) and not HasTag(body, "ava_flare") and not HasTag(body, "ava_projectile") then
        return body, shape
    end
end

local function hook_target(vehicle, lights, cast)
    QueryRejectVehicle(vehicle)
    local origin = GetLightTransform(cast).pos
    local hit, dist, _, hit_shape = QueryRaycast(origin, Vec(0, -1, 0), max_hook_detect_dist)
    if not hit then return end
    local target = {position = VecAdd(origin, Vec(0, -dist, 0)), lines = {}}
    local body, shape = lift_target(hit_shape)
    if not body then return target end
    target.body = body

    local transform = GetShapeWorldTransform(shape)
    local x, y, z, scale = GetShapeSize(shape)
    local corners = {
        Vec(-1, -1, z * scale + 1),
        Vec(x * scale + 1, -1, z * scale + 1),
        Vec(x * scale + 1, y * scale + 1, z * scale + 1),
        Vec(-1, y * scale + 1, z * scale + 1),
    }
    for i = 1, 4 do
        local _, point = GetShapeClosestPoint(shape, TransformToParentPoint(transform, corners[i]))
        corners[i] = point
    end

    for i, light in ipairs(lights) do
        if not IsShapeBroken(GetLightShape(light)) then
            local position = GetLightTransform(light).pos
            local first, last = 1, 4
            if #lights == 2 then
                local index = tonumber(GetTagValue(light, "hook")) or i
                first, last = index * 2 - 1, index * 2
            end
            for k = first, last do
                if corners[k] then target.lines[#target.lines + 1] = {position, corners[k]} end
            end
        end
    end
    return target
end

function draw_hook_target(vehicle)
    if not shared.hookReady then
        hook_view = nil
        return
    end
    if not hook_view or not IsHandleValid(hook_view.cast) then
        hook_view = {lights = FindLights("hook"), cast = FindLight("hook_cast"), time = -1}
        if hook_view.cast == 0 then return end
    end

    local now = GetTime()
    if now < hook_view.time or now - hook_view.time >= hook_view_interval then
        hook_view.time = now
        hook_view.target = hook_target(vehicle, hook_view.lights, hook_view.cast)
    end
    local target = hook_view.target
    if not target then return end
    hook_sight(target.position)
    if target.body and IsHandleValid(target.body) then
        DrawBodyOutline(target.body, 0, 1, 0, 1)
    end
    for _, line in ipairs(target.lines) do
        DrawLine(line[1], line[2], 0, 1, 0)
    end
end

local function update_hook()
    for i=1, #hook_joints do
        local joint = hook_joints[i]

        if hook_active then
            SetJointMotor(joint, -2)
        else
            SetJointMotor(joint, 2)
        end
    end

    for i=1, #hook_bodies do
        local body = hook_bodies[i]
        local shapes = GetBodyShapes(body)
        for k=1, #shapes do
            set_collision_filter(shapes[k], 2, 255-2)
        end
    end

    if not (aircraft.inside and aircraft.startup and hook_cast ~= 0 and #hook_lights > 0) then return end
    if pilot_input_pressed(hook_key) then
        hook_active = not hook_active
    end
    if not hook_active and #hook_handles > 0 then
        release_hook()
    end
    if #hook_handles > 0 then return end
    if not hook_active then return true end

    local target = hook_target(aircraft.vehicle, hook_lights, hook_cast)
    if target and target.body then
        capture_heavy_load(target.body)
        for _, line in ipairs(target.lines) do
            unionList(hook_handles, spawn_rope(line[1], line[2]))
        end
    end
    return #hook_handles == 0 or nil
end

function hook_tick()
    share("hookReady", update_hook())
end
