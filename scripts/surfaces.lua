function surfaces_init()
    surface_joint_handles = FindJoints("surface")
    surfaceArray = {}
    surface_speed = 1.5
    spoiler_speed = 2

    aileronData = {working = 0, health = 1, count = 0}
    rudderData = {working = 0, health = 1, count = 0}
    elevatorData = {working = 0, health = 1, count = 0}
    spoilerData = {working = 0, health = 1, count = 0}
    flapData = {working = 0, health = 1, count = 0}

    for i=1, #surface_joint_handles do
        local joint = surface_joint_handles[i]
        local shapes = GetJointShapes(joint)
        local bo = nil
        local sum = 0

        hasFlaps = true

        for k=1, #shapes do 
            local k = shapes[k]
            local b = GetShapeBody(k)
            if (b ~= aircraft.body) then
                bo = b
            end
        end

        local typ = GetTagValue(joint, "surface")
        local min, max = GetJointLimits(joint)
        local invert = HasTag(joint, "invert")
        local body_shapes = GetBodyShapes(bo)
        
        for j=1, #body_shapes do
            local sha = body_shapes[j]
            sum = sum + GetShapeVoxelCount(sha)
            set_collision_filter(sha, 2, 255-2)
        end

        if (typ == "rudder") then
            rudderData.count = rudderData.count + 1
        end
        if (typ == "elevator") then
            elevatorData.count = elevatorData.count + 1
        end
        if (typ == "aileron") or (typ == "hybrid") then
            aileronData.count = aileronData.count + 1
        end
        if (typ == "leading") then
            aileronData.count = aileronData.count + 1
        end
        if (typ == "spoiler") then
            spoilerData.count = spoilerData.count + 1
            hasAirBrakes = true
        end
        if (typ == "flap") then
            flapData.count = flapData.count + 1
        end
        
        table.insert(surfaceArray, {body = bo, shapes = body_shapes, broken = false, joint = joint, type= typ, invert = invert, working = 0, limit = math.ceil(max), count = sum, health = 0})
    end    
end

function calculateHealth(shapes, count)
    local sum = 0
    for i=1, #shapes do
        local s = shapes[i]
        sum = sum + GetShapeVoxelCount(s)
    end
    return count > 0 and sum / count or 0
end

function surfaces_tick()
    local aileronHealth = 0
    local rudderHealth = 0
    local elevatorHealth = 0
    local spoilerHealth = 0
    local flapHealth = 0
    local spoilerWorking = 0

    for i=1, #surfaceArray do
        local surfa = surfaceArray[i]
        local typ = surfa.type
        local joint = surfa.joint
        local shapes = surfa.shapes
        local invert = HasTag(joint, "invert")

        surfa.health = calculateHealth(surfa.shapes, surfa.count)
        
        if surfa.health < 0.5 or IsJointBroken(joint) then
            surfa.broken = true
        end

        if hasVTOL then
            if param.type == "helicopter" then
                if typ == "aileron" and not vtolMode then
                    typ = "vtol"
                end
                if typ == "elevator" and not vtolMode then
                    invert = not invert
                end
            end
        end

        for k=1, #shapes do 
            local sha = shapes[k]
            set_collision_filter(sha, 2, 255-2)
        end

        if not surfa.broken then
            surfa.working = GetJointMovement(surfa.joint) / surfa.limit

            if surfa.working > 0.99 then
                surfa.working = 1
            elseif surfa.working < -0.99 then
                surfa.working = -1
            end
            if surfa.working < 0.01 and surfa.working > -0.01 then
                surfa.working = 0
            end

            if (typ == "vtol") then
                if aircraft.inside then
                    if aircraft.speed < 10 then
                        SetJointMotor(joint, surface_speed)
                    else    
                        SetJointMotorTarget(joint, 0, surface_speed)
                    end
                else    
                    SetJointMotor(joint, surface_speed)
                end
            end

            if (typ == "rudder") then
                if aircraft.inside then
                    if pilot_input_down(yawright_key) or (auto_pilot_mode and ai_controls.yaw == 1) then
                        SetJointMotor(joint, -surface_speed)
                    elseif (pilot_input_down(yawleft_key)) or (auto_pilot_mode and ai_controls.yaw == -1) then
                        SetJointMotor(joint, surface_speed)
                    else
                        SetJointMotorTarget(joint, 0, surface_speed)
                    end
                else    
                    SetJointMotorTarget(joint, 0, surface_speed)
                end
                rudderHealth = rudderHealth + surfa.health
            end

            if (typ == "elevator") then
                if param.exhaust.type == "jet" then

                    if aircraft.inside then
                        if pilot_input_down(rollleft_key) or (auto_pilot_mode and ai_controls.roll == -1) then
                            if HasTag(joint, "invert") then
                                SetJointMotor(joint, surface_speed)
                            else
                                SetJointMotor(joint, -surface_speed)
                            end
                        elseif pilot_input_down(rollright_key) or (auto_pilot_mode and ai_controls.roll == 1) then
                            if HasTag(joint, "invert") then
                                SetJointMotor(joint, -surface_speed)
                            else
                                SetJointMotor(joint, surface_speed)
                            end
                        elseif pilot_input_down(pitchbackward_key) or (auto_pilot_mode and ai_controls.pitch == -1) then
                            SetJointMotor(joint, -surface_speed)
                        elseif (pilot_input_down(pitchforward_key)) or (auto_pilot_mode and ai_controls.pitch == 1) then
                            SetJointMotor(joint, surface_speed)
                        else
                            SetJointMotorTarget(joint, 0, surface_speed)
                        end
                    else
                        SetJointMotorTarget(joint, 0, surface_speed)
                    end

                else
                    if aircraft.inside then
                        if pilot_input_down(pitchbackward_key) or (auto_pilot_mode and ai_controls.pitch == -1) then
                            SetJointMotor(joint, -surface_speed)
                        elseif (pilot_input_down(pitchforward_key)) or (auto_pilot_mode and ai_controls.pitch == 1) then
                            SetJointMotor(joint, surface_speed)
                        else
                            SetJointMotorTarget(joint, 0, surface_speed)
                        end
                    else
                        SetJointMotorTarget(joint, 0, surface_speed)
                    end
                end
                elevatorHealth = elevatorHealth + surfa.health
            end

            if (typ == "aileron") then
                if aircraft.inside then
                    if not invert then
                        if pilot_input_down(rollleft_key) or (auto_pilot_mode and ai_controls.roll == -1) then
                            SetJointMotor(joint, -surface_speed)
                        elseif (pilot_input_down(rollright_key)) or (auto_pilot_mode and ai_controls.roll == 1) then
                            SetJointMotor(joint, surface_speed)
                        else
                            SetJointMotorTarget(joint, 0, surface_speed)
                        end                 
                    else
                        if pilot_input_down(rollleft_key) or (auto_pilot_mode and ai_controls.roll == -1) then
                            SetJointMotor(joint, surface_speed)
                        elseif (pilot_input_down(rollright_key)) or (auto_pilot_mode and ai_controls.roll == 1) then
                            SetJointMotor(joint, -surface_speed)
                        else
                            SetJointMotorTarget(joint, 0, surface_speed)
                        end
                    end
                else
                    SetJointMotorTarget(joint, 0, surface_speed)
                end
                aileronHealth = aileronHealth + surfa.health
            end

            if (typ == "leading") then
                if aircraft.inside then
                    if aircraft.grounded then
                        SetJointMotor(joint, surface_speed)
                    else
                        if pilot_input_down(rollleft_key) then
                            if not invert then
                                SetJointMotor(joint, surface_speed)
                            else    
                                SetJointMotor(joint, -surface_speed)
                            end
                        elseif (pilot_input_down(rollright_key)) then
                            if not invert then
                                SetJointMotor(joint, -surface_speed)
                            else    
                                SetJointMotor(joint, surface_speed)
                            end
                        else
                            SetJointMotorTarget(joint, 0, surface_speed)
                        end
                    end
                else
                    SetJointMotorTarget(joint, 0, surface_speed)
                end
                aileronHealth = aileronHealth + surfa.health
            end
            
            if (typ == "spoiler") then
                if aircraft.inside then
                    if pilot_input_down(brake_key) or (auto_pilot_mode and ai_controls.brake == 1) then
                        SetJointMotor(joint, -spoiler_speed)
                    else
                        SetJointMotorTarget(joint, 0, spoiler_speed)
                    end
                else
                    SetJointMotorTarget(joint, 0, spoiler_speed)
                end
                spoilerWorking = spoilerWorking + surfa.working
                spoilerHealth = spoilerHealth + surfa.health
            end
    
            if (typ == "flap") then
                if (param.type == "plane") then
                    if aircraft.grounded or not aircraft.grounded and velocity_normalised < 0.3 then
                        SetJointMotor(joint, -1)
                    else    
                        SetJointMotorTarget(joint, 0, 0.5)
                    end
                end

                if (param.type == "helicopter") then
                    if (aircraft.grounded or aircraft.hover or aircraft.speed < 10) then
                        SetJointMotor(joint, 2)
                    else
                        SetJointMotor(joint, -2)
                    end
                end
                flapHealth = flapHealth + surfa.health
            end
        else
            if IsHandleValid(joint) then Delete(joint) end
            surfa.health = 0
        end
    end

    aileronData.health = aileronData.count > 0 and aileronHealth / aileronData.count or 1
    rudderData.health = rudderData.count > 0 and rudderHealth / rudderData.count or 1
    elevatorData.health = elevatorData.count > 0 and elevatorHealth / elevatorData.count or 1
    spoilerData.health = spoilerData.count > 0 and spoilerHealth / spoilerData.count or 1
    flapData.health = flapData.count > 0 and flapHealth / flapData.count or 1
end