vtolMode = false
vtol_request = false
vtol_move_reverse = false

local vtolSequence = {}
local vtolSequenceInvert = {}
local vtolPanelArray = {}
local vtolSequenceGroups = {}

local sequenceIndex = 1
vtolDone = 0
local vtolMaxFinished = 0

function vtol_init()
    vtolPanelSound = aircraft_load_loop("MOD/sounds/heavy_motor.ogg")
    vtolJoints = FindJoints("vtol")
    vtolParticles = FindLights("vtol")

    for i=1, #vtolJoints do
        local pa = vtolJoints[i]
        local ind = tonumber(GetTagValue(pa, "vtol"))
        local open = param.vtol_speed_change
        local close = param.vtol_speed_change
        local shapes = GetJointShapes(pa)
        local b = nil

        for k=1, #shapes do
            local s = shapes[k]
            local p = GetShapeBody(s)
            if not (p == aircraft.body) then
                b = p
            end
        end

        if HasTag(pa, "open") then
            open = tonumber(GetTagValue(pa, "open"))
        end
        if HasTag(pa, "close") then
            close = tonumber(GetTagValue(pa, "close"))
        end

        if not inList(vtolSequence, ind) then
            table.insert(vtolSequence, ind)
        end

        table.insert(vtolPanelArray, {joint = pa, index = ind, active = false, open = open, close = close, dynamic = HasTag(pa, "input"), connect_body = b})

        hasVTOL = true
    end

    if hasVTOL then
        constantTerminal = param.flight.terminal_velocity
        terminalDif = param.vtol_terminal_velocity - param.flight.terminal_velocity
        constantMaxSpeed = constantMaxSpeed or param.flight.max_speed
        maxSpeedDif = param.vtol_max_speed - constantMaxSpeed
    end
    
    for i=1, #vtolSequence do
        table.insert(vtolSequenceInvert, vtolSequence[#vtolSequence+1 - i])
    end

    for i=1, #vtolSequence do
        local index = vtolSequence[i]
        local group = {}
        local maxJointMovement = 0
        local maxJoint = 0
        
        for j=1, #vtolPanelArray do
            local panel = vtolPanelArray[j]
            if panel.index == index then
                group[#group+1] = panel

                local min, max = GetJointLimits(panel.joint)

                if max > maxJointMovement then
                    maxJointMovement = max
                    maxJoint = panel.joint 
                end
            end
        end

        table.insert(vtolSequenceGroups,  {index = index, group = group, max_joint = math.ceil(maxJointMovement) - 0.5, master = maxJoint})
    end

    for i=1, #vtolSequenceGroups do
        local group = vtolSequenceGroups[i]
        vtolMaxFinished = vtolMaxFinished + group.max_joint
    end 
end 

function restore_vtol_after_quickload()
    if #vtolPanelArray > 0 then return end

    local saved_terminal_velocity = param.flight.terminal_velocity
    param.flight.terminal_velocity = constantTerminal or saved_terminal_velocity
    vtol_init()
    param.flight.terminal_velocity = saved_terminal_velocity

    if vtolMaxFinished <= 0 then
        vtol_request = false
        return
    end
    for _, panel in ipairs(vtolPanelArray) do
        panel.active = vtolDone == 1 or (vtol_request and GetJointMovement(panel.joint) > 0.5)
    end
end

function vtol_particles()
    if vtolDone > 0.7 and #vtolParticles > 0 then
        vtol_downwash = {math.floor(vtolDone * 20 + 0.5) / 20, math.floor(aircraft.engines.working * 20 + 0.5) / 20}
    end
end

function draw_vtol_particles(lights, downwash)
    if not downwash then return end
    local done, working = downwash[1], downwash[2]
    ParticleReset()
    for i=1, #lights do
        local light = lights[i]
        if IsHandleValid(light) then
            local trans = GetLightTransform(light)
            local initStart = 0.5

            if HasTag(light, "init_scale") then
                initStart = tonumber(GetTagValue(light, "init_scale")) or initStart
            end

            ParticleTile(0)
            ParticleEmissive(0, 0)
            ParticleColor(1, 1, 1)
            ParticleRadius(initStart, 0.2)
            ParticleAlpha(0.1 * done, 0.0)
            ParticleCollide(0)
            SpawnParticle(trans.pos, TransformToParentVec(trans, Vec(0, -50 * working, 0)), 0.15)
        end
    end
end

local vtol_low_until = 0

local function ground_within(point, distance)
    QueryRejectVehicle(aircraft.vehicle)
    for _, body in ipairs(GetJointedBodies(aircraft.body)) do
        if IsHandleValid(body) then QueryRejectBody(body) end
    end
    QueryRequire("physical")
    local hit = QueryRaycast(point, Vec(0, -1, 0), distance)
    return hit
end

local function rotors_clear(clearance)
    if not clearance then return true end
    local points = {}
    local lowest = aircraft.transform.pos[2]
    for _, wheel in ipairs(wheels_shapes_pos) do
        local point = TransformToParentPoint(aircraft.transform, wheel.point)
        lowest = math.min(lowest, point[2])
        points[#points + 1] = VecAdd(point, Vec(0, 0.3, 0))
    end
    for _, prop in ipairs(propeller_list) do
        if IsHandleValid(prop.body) then
            points[#points + 1] = TransformToParentPoint(GetBodyTransform(prop.body), GetBodyCenterOfMass(prop.body))
        end
    end
    for _, point in ipairs(points) do
        if ground_within(point, math.max(0.1, point[2] - lowest + clearance)) then return false end
    end
    return true
end

function vtol_tick()
    if not vtol_request and pilot_input_pressed(vtol_key) and aircraft.inside and aircraft.startup then
        if vtolDone == 0 and not rotors_clear(param.vtol_clearance) then
            vtol_low_until = GetTime() + 2
        else
            vtol_request = true
            vtol_move_reverse = (vtolDone == 0)
            sequenceIndex = 1
        end
    elseif vtol_request and vtol_move_reverse and param.vtol_clearance and not rotors_clear(param.vtol_clearance * 0.7) then
        vtol_low_until = GetTime() + 2
        vtol_move_reverse = false
        sequenceIndex = 1
    end
    share("vtolLow", GetTime() < vtol_low_until or nil)
    
    if vtol_request then
        local sumMove = 0

        for i=1, #vtolSequenceGroups do
            local group = vtolSequenceGroups[i]
            local move = GetJointMovement(group.master)
            sumMove = sumMove + move
        end

        vtolDone = (sumMove / vtolMaxFinished)
        
        if vtolDone < 0.005 then
            vtolDone = 0
        end
        if vtolDone > 0.94 then
            vtolDone = 1
        end 

        if vtol_move_reverse then 
            for i=1, #vtolSequenceGroups do
                local group = vtolSequenceGroups[i]

                if (group.index == vtolSequence[sequenceIndex]) then
                    local master = group.master
                    local panels = group.group
        
                    for k=1, #panels do
                        local pan = panels[k]
                        local joint = pan.joint
                        local move = GetJointMovement(joint)

                        pan.active = true

                        if (move > group.max_joint) then
                            if (sequenceIndex < #vtolSequence) then
                                sequenceIndex = sequenceIndex + 1
                            end
                        end
                    end
                end
            end

            vtol_request = not (vtolDone == 1)
        else
            for i=1, #vtolSequenceGroups do
                local group = vtolSequenceGroups[i]
    
                if (group.index == vtolSequenceInvert[sequenceIndex]) then
                    local panels = group.group
    
                    for k=1, #panels do
                        local pan = panels[k]
                        local joint = pan.joint
                        local move = GetJointMovement(joint)
    
                        pan.active = false
    
                        if move < 0.5 then
                            if (sequenceIndex < #vtolSequenceGroups) then
                                sequenceIndex = sequenceIndex + 1
                            end
                        end
                    end
                end
            end
            vtol_request = not (vtolDone == 0)
        end
    end

    vtolMode = (vtolDone == 1)
    
    if vtolMode then
        param.flight.terminal_velocity = constantTerminal + (terminalDif * vtolDone)
        param.flight.max_speed = constantMaxSpeed + (maxSpeedDif * vtolDone)
    else
        param.flight.terminal_velocity = constantTerminal
        param.flight.max_speed = constantMaxSpeed
    end

    vtol_particles()

    local moving_position
    for i=1, #vtolPanelArray do
        local panel = vtolPanelArray[i]
        local joint = panel.joint
        local min, max = GetJointLimits(joint)
        local move = GetJointMovement(joint)
        local shapes = GetJointShapes(joint)
        local bod_cot = panel.connect_body
        local bod_shapes = GetBodyShapes(bod_cot)

        for k=1, #shapes do
            local s = shapes[k]
            set_collision_filter(s, 2, 255-2)
        end

        for k=1, #bod_shapes do
            local s = bod_shapes[k]
            set_collision_filter(s, 2, 255-2)
        end
        
        if panel.active then
            SetJointMotor(joint, -panel.open)
        else
            SetJointMotorTarget(joint, 0, panel.close)
        end

        if not panel.active and panel.dynamic and aircraft.inside and not aircraft.hover and aircraft.startup then
            if pilot_input_down(pitchforward_key) then
                SetJointMotorTarget(joint, 15, panel.close)
            else
                SetJointMotorTarget(joint, 0, panel.close)
            end
        end

        local turning = math.abs(move - (panel.last_move or move)) > 0.02
        panel.last_move = move
        if turning and move > min + 0.5 and move < max - 0.5 then
            moving_position = GetShapeWorldTransform(shapes[1]).pos
        end
    end
    if moving_position then aircraft_play_loop(vtolPanelSound, moving_position, 1, "mechanisms") end
end