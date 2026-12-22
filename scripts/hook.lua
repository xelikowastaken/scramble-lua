hook_handles = {}
local max_hook_detect_dist = 15
local heavy_load_ratio = 0.02
local max_carried_ratio = 0.2
local max_assist_speed = 0.5
local reticle1, reticle2, reticle3

function hook_init()
    hook_joints = FindJoints("hook")
    hook_lights = FindLights("hook")
    hook_cast = FindLight("hook_cast")

    hook_active = false
    valid_lift_target = false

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

function draw_hook_target()
    local target = shared.hookTarget
    if not target then return end
    hook_sight(target.position)
    if target.body and IsHandleValid(target.body) then
        DrawBodyOutline(target.body, 0, 1, 0, 1)
    end
    for _, line in ipairs(target.lines or {}) do
        DrawLine(line[1], line[2], 0, 1, 0)
    end
end

function release_hook()
    hook_active = false
    share("hookTarget", nil)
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

    if aircraft.inside and aircraft.startup and hook_cast ~= 0 and #hook_lights > 0 then
        if pilot_input_pressed(hook_key) then
            hook_active = not hook_active
        end
        if not hook_active and #hook_handles > 0 then
            release_hook()
        end

        QueryRejectVehicle(aircraft.vehicle)
        local trans = GetLightTransform(hook_cast)
        local middle_hook_pos = trans.pos
        local hit, dist, normal, shape = QueryRaycast(middle_hook_pos, Vec(0, -1, 0), max_hook_detect_dist)
        local pos = VecAdd(middle_hook_pos, VecScale(Vec(0, -1, 0), dist))
        if not hit then return end
        if #hook_handles > 0 then return end
        local body, shape = lift_target(shape)
        valid_lift_target = body or 0
        if not body then return {position = pos} end
        local trans = GetShapeWorldTransform(shape)

        local x, y, z, scale = GetShapeSize(shape)
        local p1 = TransformToParentPoint(trans, Vec(-1, -1, z * scale + 1))
        local p2 = TransformToParentPoint(trans, Vec(x * scale + 1, -1, z * scale + 1))
        local p3 = TransformToParentPoint(trans, Vec(x * scale + 1, y * scale + 1, z * scale + 1))
        local p4 = TransformToParentPoint(trans, Vec(-1, y * scale + 1, z * scale + 1))

        local hit1, c1 = GetShapeClosestPoint(shape, p1)
        local hit2, c2 = GetShapeClosestPoint(shape, p2)
        local hit3, c3 = GetShapeClosestPoint(shape, p3)
        local hit4, c4 = GetShapeClosestPoint(shape, p4)

        local lines = {}
        if #hook_lights == 2 then
            for i=1, #hook_lights do
                local light = hook_lights[i]
                local shape = GetLightShape(light)

                if not IsShapeBroken(shape) then
                    local pos = GetLightTransform(light).pos
                    local tag = tonumber(GetTagValue(light, "hook"))

                    if tag == 1 then
                        table.insert(lines, {pos, c1})
                        table.insert(lines, {pos, c2})
                    end

                    if tag == 2 then
                        table.insert(lines, {pos, c3})
                        table.insert(lines, {pos, c4})
                    end
                end
            end
        else
            local light = hook_lights[1]
            local pos = GetLightTransform(light).pos
            local shape = GetLightShape(light)

            if not IsShapeBroken(shape) then
                table.insert(lines, {pos, c1})
                table.insert(lines, {pos, c2})
                table.insert(lines, {pos, c3})
                table.insert(lines, {pos, c4})
            end
        end
        local target = {position = pos, body = body, lines = lines}
        if hook_active then
            if valid_lift_target ~= 0 and #hook_handles == 0 then
                capture_heavy_load(body)
                if #hook_lights == 2 then
                    for i=1, #hook_lights do
                        local light = hook_lights[i]
                        local shape = GetLightShape(light)
    
                        if not IsShapeBroken(shape) then
                            local pos = GetLightTransform(light).pos
                            local tag = tonumber(GetTagValue(light, "hook"))
                        
                            if tag == 1 then
                                unionList(hook_handles, spawn_rope(pos, c1))
                                unionList(hook_handles, spawn_rope(pos, c2))
                            end
                
                            if tag == 2 then
                                unionList(hook_handles, spawn_rope(pos, c3))
                                unionList(hook_handles, spawn_rope(pos, c4))
                            end
                        end
                    end
                else
                    local light = hook_lights[1]
                    local pos = GetLightTransform(light).pos
                    local shape = GetLightShape(light)

                    if not IsShapeBroken(shape) then
                        unionList(hook_handles, spawn_rope(pos, c1))
                        unionList(hook_handles, spawn_rope(pos, c2))
                        unionList(hook_handles, spawn_rope(pos, c3))
                        unionList(hook_handles, spawn_rope(pos, c4))
                    end
                end
            end
        end
        return target
    end
end

function hook_tick()
    share("hookTarget", update_hook())
end
