local stick_hold_strength = 1000

local function hold_control_sticks(hold)
    if control_sticks_held == hold then return end
    control_sticks_held = hold
    for _, stick in ipairs(control_sticks or {}) do
        if IsHandleValid(stick.joint) then
            SetProperty(stick.joint, "rotstrength", hold and stick_hold_strength or 0)
        end
    end
end

function cockpit_init()
    jointsCockpit = FindJoints("cockpit")

    pedalsArray = {}
    yokeArray = {}
    columnArray = {}
    control_sticks = {}
    collectiveArray = {}

    for i=1, #jointsCockpit do
        local con = jointsCockpit[i]
        local typ = GetTagValue(con, "cockpit")

        if (typ == "pedal") then
            pedalsArray[#pedalsArray+1] = {joint = con, inverse = HasTag(con, "inverse")}
        end
        
        if (typ == "yoke") then
            yokeArray[#yokeArray+1] = {joint = con}
        end

        if (typ == "stick" or typ == "cyclic") then
            local shapes = GetJointShapes(con)
            local bo = nil

            for k=1, #shapes do
                local s = shapes[k]
                local b = GetShapeBody(s)
                if b ~= aircraft.body then
                    bo = b
                end
            end
            if bo then control_sticks[#control_sticks+1] = {body = bo, joint = con} end
        end

        if (typ == "column") then
            columnArray[#columnArray+1] = {joint = con}
        end
        if (typ == "collective") then
            local shapes = GetJointShapes(con)
            local bo = nil

            for k=1, #shapes do
                local s = shapes[k]
                local b = GetShapeBody(s)
                if b ~= aircraft.body then
                    bo = b
                end
            end

            local shapes2 = GetBodyShapes(bo)
            for k=1, #shapes2 do
                local s = shapes2[k]
                set_collision_filter(s, 4, 4)
            end
            collectiveArray[#collectiveArray+1] = con
        end
    end

    control_sticks_held = nil
    hold_control_sticks(true)
end

function cockpit_tick()
    hold_control_sticks(not aircraft.inside)

    if aircraft.inside then
        for i=1, #columnArray do
            local column = columnArray[i]
            local joint = column.joint
            local speed = 0.5
        
            if pilot_input_down(pitchforward_key) then
               SetJointMotor(joint, speed)
            elseif pilot_input_down(pitchbackward_key) then
                SetJointMotor(joint, -speed)
            else
                SetJointMotorTarget(joint, 0, speed)
            end
        end

        for i=1, #collectiveArray do
            local joint = collectiveArray[i]
            local speed = 0.5
        
            if pilot_input_down(throttle_key) then
               SetJointMotor(joint, -speed)
            elseif pilot_input_down(throttledown_key) then
                SetJointMotor(joint, speed)
            else
                SetJointMotorTarget(joint, 0, speed)
            end
        end
    
        for i=1, #yokeArray do
            local yoke = yokeArray[i]
            local joint = yoke.joint
            local speed = 0.5

            if pilot_input_down(rollleft_key) then
               SetJointMotor(joint, speed)
            elseif pilot_input_down(rollright_key) then
                SetJointMotor(joint, -speed)
            else
                SetJointMotorTarget(joint, 0, speed)
            end
        end
    end

    for i=1, #pedalsArray do
        local pd = pedalsArray[i]
        local joint = pd.joint

        if not pd.inverse then
            if pilot_input_down(yawleft_key) then
                SetJointMotorTarget(joint, -25, 1.5)
            elseif pilot_input_down(yawright_key) then
                SetJointMotorTarget(joint, 25, 1.5)
            else
                SetJointMotorTarget(joint, 0, 1.5)
            end
        else
            if pilot_input_down(yawright_key) then
                SetJointMotorTarget(joint, -25, 1.5)
            elseif pilot_input_down(yawleft_key) then
                SetJointMotorTarget(joint, 25, 1.5)
            else
                SetJointMotorTarget(joint, 0, 1.5)
            end
        end
    end
end

function cockpit_update()
    if control_sticks_held or not aircraft.inside then return end

    local pitch, roll = 0, 0
    if not aircraft.hover then
        if pilot_input_down(pitchforward_key) then pitch = -10 end
        if pilot_input_down(pitchbackward_key) then pitch = 10 end
        if pilot_input_down(rollleft_key) then roll = 10 end
        if pilot_input_down(rollright_key) then roll = -10 end
    end

    local target = QuatRotateQuat(GetBodyTransform(aircraft.body).rot, QuatEuler(pitch, 0, roll))
    for _, stick in ipairs(control_sticks or {}) do
        if IsHandleValid(stick.body) then
            ConstrainOrientation(stick.body, 0, GetBodyTransform(stick.body).rot, target, 5)
        end
    end
end