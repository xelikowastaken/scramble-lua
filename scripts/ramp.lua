local ramp_sound_interval = 0.1

local function valid_ramp_handle(handle)
    return handle and handle ~= 0 and IsHandleValid(handle)
end

local function initialise_ramp_parts(ramp)
    ramp.parts = {}
    ramp.controls = {}
    if valid_ramp_handle(ramp.trigger) then
        ramp.controls[ramp.trigger] = true
    end

    for _, entry in ipairs(ramp.joints) do
        entry.bodies = {}
        if valid_ramp_handle(entry.joint) and not IsJointBroken(entry.joint) then
            for _, shape in ipairs(GetJointShapes(entry.joint)) do
                if valid_ramp_handle(shape) then
                    local body = GetShapeBody(shape)
                    if valid_ramp_handle(body) then
                        entry.bodies[#entry.bodies + 1] = body
                        if body ~= aircraft.body then ramp.parts[body] = true end
                    end
                end
            end
        end
    end
end

local function refresh_ramp_controls(ramp, attached)
    local selected
    local priority = 0
    for body in pairs(ramp.parts) do
        if attached[body] and valid_ramp_handle(body) then
            for _, shape in ipairs(GetBodyShapes(body)) do
                if valid_ramp_handle(shape) then
                    set_collision_filter(shape, 2, 255 - 2)
                    if not HasTag(shape, "nocull") then SetTag(shape, "nocull") end
                    if not IsShapeBroken(shape) and not HasTag(shape, "invisible") then
                        local rank = (shape == ramp.trigger or HasTag(shape, "trigger")) and 2 or 1
                        if rank > priority or (rank == priority and shape < selected) then
                            selected, priority = shape, rank
                        end
                    end
                end
            end
        end
    end
    for shape in pairs(ramp.controls) do
        if shape ~= selected then clear_aircraft_interaction(shape) end
    end
    ramp.controls = selected and {[selected] = true} or {}
    return selected and player_interacted_with(selected)
end

local function set_ramp_labels(ramp)
    local label = ramp.active and "Close Cargo Door" or "Open Cargo Door"
    for shape in pairs(ramp.controls) do
        set_aircraft_interaction(shape, label)
    end
end

local function ramp_sound_tick(ramp, joint, entry)
    local now = GetTime()
    if now >= (ramp.sound_until or 0) then
        entry.movement = nil
        entry.moving = false
        return nil
    end
    if not entry.movement or now < entry.movement_time then
        entry.movement = GetJointMovement(joint)
        entry.movement_time = now
    elseif now - entry.movement_time >= ramp_sound_interval then
        local movement = GetJointMovement(joint)
        local speed = math.abs(movement - entry.movement) / (now - entry.movement_time)
        entry.moving = speed > (GetJointType(joint) == "hinge" and 3 or 0.05)
        entry.movement = movement
        entry.movement_time = now
    end
    local position = aircraft.transform.pos
    for _, body in ipairs(entry.bodies) do
        if body ~= aircraft.body and IsHandleValid(body) then position = GetBodyTransform(body).pos end
    end
    return entry.moving and position or nil
end

function ramp_init()
    ramp_motor_sound = aircraft_load_loop("vehicle/hydraulic-loop.ogg")
    ramp_list = {}
    local by_id = {}
    for _, joint in ipairs(FindJoints("ramp")) do
        local id = GetTagValue(joint, "ramp")
        local ramp = by_id[id]
        if not ramp then
            ramp = {joints = {}, active = false}
            by_id[id] = ramp
            ramp_list[#ramp_list + 1] = ramp
        end
        ramp.joints[#ramp.joints + 1] = {
            joint = joint,
            open = tonumber(GetTagValue(joint, "open")) or 1,
            close = tonumber(GetTagValue(joint, "close")) or 1,
            ground = HasTag(joint, "ground"),
        }
    end

    hasRamp = #ramp_list > 0
    if hasRamp then
        for _, shape in ipairs(FindShapes("ramp_clear")) do
            set_collision_filter(shape, 2, 255 - 2)
        end
        local attached = attached_bodies()
        for _, ramp in ipairs(ramp_list) do
            initialise_ramp_parts(ramp)
            refresh_ramp_controls(ramp, attached)
            set_ramp_labels(ramp)
        end
    end
end

function ramp_tick()
    if aircraft.crashed then
        for _, ramp in ipairs(ramp_list) do
            clear_aircraft_interaction(ramp.trigger)
            for shape in pairs(ramp.controls or {}) do
                clear_aircraft_interaction(shape)
            end
            ramp.controls = {}
            for _, entry in ipairs(ramp.joints) do
                if valid_ramp_handle(entry.joint) and not IsJointBroken(entry.joint) then
                    local parts = {}
                    for _, shape in ipairs(GetJointShapes(entry.joint)) do
                        if GetShapeBody(shape) ~= aircraft.body then parts[#parts + 1] = shape end
                    end
                    add_wreck_part(parts, entry.joint)
                end
            end
        end
        return
    end

    local attached = attached_bodies()
    local pilot_pressed = aircraft.startup and aircraft.inside and pilot_input_pressed(ramp_key)
    for _, ramp in ipairs(ramp_list) do
        if not ramp.parts then initialise_ramp_parts(ramp) end
        if refresh_ramp_controls(ramp, attached) or pilot_pressed then
            ramp.active = not ramp.active
            ramp.sound_until = GetTime() + 8
        end
        set_ramp_labels(ramp)

        local moving_position
        for _, entry in ipairs(ramp.joints) do
            local joint = entry.joint
            if valid_ramp_handle(joint) and not IsJointBroken(joint) then
                moving_position = ramp_sound_tick(ramp, joint, entry) or moving_position
                if not attached[entry.bodies[1]] or not attached[entry.bodies[2]] then
                    hold_joint(joint)
                elseif entry.ground then
                    local _, maximum = GetJointLimits(joint)
                    if ramp.active and aircraft.grounded then
                        SetJointMotorTarget(joint, maximum, -entry.open)
                    else
                        SetJointMotorTarget(joint, 0, entry.close)
                    end
                elseif ramp.active then
                    SetJointMotor(joint, -entry.open)
                else
                    SetJointMotorTarget(joint, 0, entry.close)
                end
            end
        end
        if moving_position then aircraft_play_loop(ramp_motor_sound, moving_position, 2, "mechanisms") end
    end
end
