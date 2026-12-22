local function physics_step()
    return math.max(delta, 1 / 60)
end

function plane_flight_init()
    local wings = FindShapes("surface")
    local wingOrder = {"left", "right", "vertical", "horizontal"}

    stream = FindLights("stream")
    exhaust_nozzle = FindBodies("nozzle")

    accelerationDelta = 0
    vtolTransitionPlane = 1
    taxing = false
    taxing_speed = 30
    taxing_acceleration_trigger = 0.3

    wing_list = {}
    liftDelta = 1
    wing_factor = {left = 1, right = 1, vertical = 1, horizontal = 1}

    for i=1, #exhaust_nozzle do
        local shapes = GetBodyShapes(exhaust_nozzle[i])

        for k=1, #shapes do
            local s = shapes[k]
            set_collision_filter(s, 2, 255-2)
        end
    end

    for i=1, #wingOrder do
        local order = wingOrder[i]
        local l = {}
        local sum = 0
        
        for j=1, #wings do
            local shape = wings[j]
            local tag = GetTagValue(wings[j], "surface")
            if tag == order then
                sum = sum + GetShapeVoxelCount(shape)
                table.insert(l, shape)
            end
        end

        table.insert(wing_list, {position = order, shapes = l, voxInit = sum, health = 1, type = order, destroyed = false})
    end
end

wing_factor = {left = 1, right = 1, vertical = 1, horizontal = 1}

function wing_tick()
    for i=1, #wing_list do
        local wing = wing_list[i]
        local shapes = wing.shapes
        local sum = 0

        for j=1, #shapes do
            local s = shapes[j]
            sum = sum + GetShapeVoxelCount(s)
            set_collision_filter(s, 2, 255-2)
        end

        wing.health = wing.voxInit > 0 and sum / wing.voxInit or 1

        if wing.health < 0.6 then
            wing.destroyed = true
        end

        wing_factor[wing.position] = wing.destroyed and 0 or clamp((wing.health - 0.6) / 0.4, 0, 1) * 0.5 + 0.5
    end

    local left, right = wing_factor.left, wing_factor.right
    local vertical, horizontal = wing_factor.vertical, wing_factor.horizontal
    liftDelta = (left + right) / 2

    if aircraft.grounded then return end

    local speed = velocity_normalised * vtolTransitionPlane
    local time = GetTime()
    local roll = param.controls.roll * 2 * (right - left) * speed
    local yaw = 0.008 * (1 - vertical) * speed * math.sin(time * 1.7)
    local pitch = -0.01 * (1 - horizontal) * speed * (1 + 0.6 * math.sin(time * 2.3))
    aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(pitch, yaw, roll)))
end

function wind_tip_effect()
    if #stream == 0 then return end
    local effect = velocity_normalised * clamp(math.abs(local_angular[1]), 0, 1)
    wing_stream_effect = math.max(wing_stream_effect or 0, math.floor(effect * 50 + 0.5) / 50)
end

function draw_wind_tip_effect(lights, transform, effect)
    if not effect or effect <= 0 then return end
    local velocity = TransformToParentVec(transform, Vec(0, 0, -10 * effect))
    ParticleReset()
    for i=1, #lights do
        local str = lights[i]
        if IsHandleValid(str) then
            local pos = GetLightTransform(str).pos
            ParticleTile(1)
            ParticleRadius(0.5, 0)
            ParticleColor(1, 1, 1)
            ParticleEmissive(0, 0)
            ParticleAlpha(0.5 * effect * 5, 0)
            ParticleCollide(0)
            SpawnParticle(pos, velocity, 10 * effect)
        end
    end
end

function controls_tick_PLANE()
    local decreaser = (clamp(velocity_normalised, 0, 0.8) / 0.8) * vtolTransitionPlane
    local pitch = param.controls.pitch
    local yaw = param.controls.yaw 
    local roll = param.controls.roll

    if hasVTOL and vtolMode then
        pitch = param.vtol_controls.pitch
        yaw = param.vtol_controls.yaw
        roll = param.vtol_controls.roll
    end

    if hasAirBrakes then
        if pilot_input_down(brake_key) then
            if aircraft.speed > 1 then
                aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, 0, math.min(15 * physics_step(), aircraft.speed) * spoilerData.health * decreaser)))
            end
        end
    end

    if pilot_input_down(rollleft_key) then
        aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, roll * decreaser * aileronData.health * liftDelta)))
    end
    if pilot_input_down(rollright_key) then
        aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, -roll * decreaser * aileronData.health * liftDelta)))
    end

    if not aircraft.grounded then
        if pilot_input_down(yawleft_key) and local_angular[2] < 0.1 then
            aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, yaw * decreaser * rudderData.health * wing_factor.vertical, 0)))
        end
        if pilot_input_down(yawright_key) and local_angular[2] > -0.1 then
            aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, -yaw * decreaser * rudderData.health * wing_factor.vertical, 0)))
        end
    else
        if param.type == "plane" then
            local spd = 0

            if accelerationDelta < taxing_acceleration_trigger then
                spd = clamp(accelerationDelta, 0, taxing_acceleration_trigger) / taxing_acceleration_trigger
            else
                spd = 1 - (clamp((accelerationDelta - taxing_acceleration_trigger) / taxing_acceleration_trigger * 2, 0, 0.95))
            end 
            
            if pilot_input_down(yawleft_key) and aircraft.angular[2] < 0.1 then
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, param.controls.ground_yaw * spd, 0)))
            end
            if pilot_input_down(yawright_key) and aircraft.angular[2] > -0.1 then
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, -param.controls.ground_yaw * spd, 0)))
            end
        end
    end

    local max_angular = 0.35

    if hasAirBrakes then
        if pilot_input_down(brake_key) then
            max_angular = 0.6
        end
    end

    local pitch_strength = pilot_pitch_strength()
    local pitch_limit = max_angular * pitch_strength
    if pilot_input_down(pitchforward_key) and local_angular[1] > -pitch_limit then
        aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(-pitch * decreaser * elevatorData.health * wing_factor.horizontal * pitch_strength, 0, 0)))
    end
    if pilot_input_down(pitchbackward_key) and local_angular[1] < pitch_limit then
        aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(pitch * decreaser * elevatorData.health * wing_factor.horizontal * pitch_strength, 0, 0)))
    end
end

function plane_stabilisation()
    local force = param.flight.stabilisation * velocity_normalised * vtolTransitionPlane
    local max_angular = 0.002
    local pitch_force = force * wing_factor.horizontal
    local roll_force = force * math.min(wing_factor.left, wing_factor.right)
    local yaw_force = force * wing_factor.vertical

    if not (pilot_input_down(pitchforward_key) or pilot_input_down(pitchbackward_key)) then
        if (local_angular[1] > max_angular) then
            aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(-pitch_force, 0, 0)))
        end
        if (local_angular[1] < -max_angular) then
            aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(pitch_force, 0, 0)))
        end
    end

    if not (pilot_input_down(rollleft_key) or pilot_input_down(rollright_key)) then
        if (local_angular[3] > max_angular) then
            aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, -roll_force)))
        end
        if (local_angular[3] < -max_angular) then
            aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, roll_force)))
        end
    end

    if not (pilot_input_down(yawleft_key) or pilot_input_down(yawright_key)) then
        if (local_angular[2] > max_angular) then
            aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, -yaw_force, 0)))
        end
        if (local_angular[2] < -max_angular) then
            aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, yaw_force, 0)))
        end
    end

    if (local_angular[3] > 5) then
        aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, -0.2)))
    end
    if (local_angular[3] < -5) then
        aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, 0.2)))
    end
end

function velocity_constraint()
    local force = 0.5 * vtolTransitionPlane
    local lift = 0.4 * vtolTransitionPlane

    if aircraft.grounded then
        local p = clamp(velocity_normalised, 0, 0.5) 
        if local_velocity[2] > 1 then
            aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, -lift * p, 0)))
        end
        if local_velocity[2] < -1 then
            aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, lift * p, 0)))
        end
    else
        local wing_lift = 0.5 * vtolTransitionPlane * velocity_normalised * liftDelta
        if local_velocity[2] > 0 then
            aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, -wing_lift, 0)))
        end
        if local_velocity[2] < 0 then
            aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, wing_lift, 0)))
        end
    end

    if not aircraft.grounded then
        if hasVTOL then
            if vtolMode then
                if local_velocity[3] > param.flight.max_speed then
                    aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, 0, -force)))
                end
                if local_velocity[3] < -param.flight.max_speed * accelerationDelta then
                    aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, 0, force)))
                end
            end
        else
            if local_velocity[3] > param.flight.max_speed then
                aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, 0, -force)))
            end
            if param.flight.thrust ~= nil then
                local forward = -local_velocity[3]
                if forward > 0 then
                    local drag = param.flight.thrust * (forward / param.flight.max_speed) ^ 2 * physics_step()
                    aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, 0, math.min(drag, forward))))
                end
            elseif local_velocity[3] < -param.flight.max_speed * accelerationDelta then
                aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, 0, force)))
            end
        end

        local side_force = force * (0.4 + 0.6 * wing_factor.vertical)
        if local_velocity[1] > 2 then
            aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(-side_force, 0, 0)))
        end
        if local_velocity[1] < -2 then
            aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(side_force, 0, 0)))
        end
    else
        if param.type == "plane" and taxing then
            if local_velocity[3] < -(taxing_speed / 3.6) * (accelerationDelta / taxing_acceleration_trigger) then
                aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, 0, force * 0.5)))
            end
        end
    end
end

function nozzle_vectoring()
    for i=1, #exhaust_nozzle do
        local body = exhaust_nozzle[i]
        local knozle_trans = GetBodyTransform(body)
        local q = QuatRotateQuat(aircraft.transform.rot, QuatEuler(0, 90, 0))

        local rot_query = {x = 0, y = 0, z = 0}

        if aircraft.inside then
            if pilot_input_down(pitchforward_key) then
                rot_query.z = 20
            end
            if pilot_input_down(pitchbackward_key) then
                rot_query.z = -20
            end
            if pilot_input_down(rollleft_key) then
                if HasTag(body, "invert") then
                    rot_query.z = 20
                else
                    rot_query.z = -20
                end
            end
            if pilot_input_down(rollright_key) then
                if HasTag(body, "invert") then
                    rot_query.z = -20
                else
                    rot_query.z = 20
                end
            end
            if pilot_input_down(yawleft_key) then
                rot_query.y = -15
            end
            if pilot_input_down(yawright_key) then
                rot_query.y = 15
            end
        end
        ConstrainOrientation(body, 0, knozle_trans.rot, QuatRotateQuat(q, QuatEuler(rot_query.x, rot_query.y, rot_query.z)), 1.5)
    end
end

local function engine_push(output, count)
    if param.flight.thrust ~= nil then
        return param.flight.thrust * output / math.max(count, 1) * accelerationDelta * vtolTransitionPlane * physics_step()
    end
    return param.flight.acceleration * output * accelerationDelta * vtolTransitionPlane
end

function thrust_PLANE()
    if allEnginesOn then
        if pilot_input_down(throttle_key) then
            if accelerationDelta < 1 then
                accelerationDelta = accelerationDelta + (delta / 8) * vtolTransitionPlane
            else    
                accelerationDelta = 1
            end
        end
        if pilot_input_down(throttledown_key) then
            if accelerationDelta > 0 then
                accelerationDelta = accelerationDelta - (delta / 8) * vtolTransitionPlane
            else
                accelerationDelta = 0
            end
        end
    end
    
    if hasVTOL and vtolMode then
        for i=1, #propeller_list do
            local prop = propeller_list[i]
            aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(GetBodyTransform(prop.body), Vec(0, param.vtol_acceleration * prop.engine.working * accelerationDelta, 0)))
        end
    else
        local yaw_moment = 0
        local lever_sum = 0
        local sources = 0

        if #propeller_list > 0 then
            for i=1, #propeller_list do
                local prop = propeller_list[i]
                local output = prop.engine.working * (prop.engine.power or 1) * (prop.factor or 1)

                if IsHandleValid(prop.body) then
                    local trans = GetBodyTransform(prop.body)
                    local global_front_dir = VecNormalize(QuatRotateVec(QuatEuler(0, aircraft.euler[2], 0), Vec(0, 0, -1)))

                    if aircraft.grounded then
                        SetBodyVelocity(prop.body, VecScale(global_front_dir, 200 * output * accelerationDelta * vtolTransitionPlane))
                    else
                        aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(trans, Vec(0, 0, -engine_push(output, #propeller_list))))
                        local lever = TransformToLocalPoint(aircraft.transform, trans.pos)[1]
                        yaw_moment = yaw_moment + lever * output
                        lever_sum = lever_sum + math.abs(lever)
                        sources = sources + 1
                    end
                end
            end 

            if param.type == "plane" then
                local takeoff_s = 0.15
                local multi = (clamp(velocity_normalised, 0, takeoff_s) / takeoff_s) * vtolTransitionPlane
                
                if (not pilot_input_down(pitchbackward_key)) and aircraft.grounded and math.abs(aircraft.euler[1]) > 0 and TransformToLocalVec(aircraft.transform, aircraft.angular)[1] > -0.03 then
                    aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(-0.02 * multi, 0, 0)))
                end
            end
        else
            for i=1, #engine_list do
                local engine = engine_list[i]
                local output = engine.working * (engine.power or 1)

                if aircraft.grounded then
                    local global_front_dir = VecNormalize(QuatRotateVec(QuatEuler(0, aircraft.euler[2], 0), Vec(0, 0, -1)))
                    aircraft.velocity = VecAdd(aircraft.velocity, VecScale(global_front_dir, engine_push(output, #engine_list)))
                else
                    aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, 0, -engine_push(output, #engine_list))))
                    if engine.lever == nil and engine.shapes[1] and IsHandleValid(engine.shapes[1]) then
                        local minimum, maximum = GetShapeBounds(engine.shapes[1])
                        engine.lever = TransformToLocalPoint(aircraft.transform, VecLerp(minimum, maximum, 0.5))[1]
                    end
                    local lever = engine.lever or 0
                    yaw_moment = yaw_moment + lever * output
                    lever_sum = lever_sum + math.abs(lever)
                    sources = sources + 1
                end
            end
        end

        if sources > 1 and lever_sum > 0.5 then
            local yaw = 0.006 * accelerationDelta * vtolTransitionPlane * yaw_moment / lever_sum
            aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, yaw, 0)))
        end
    end
end

function autopilot_can_fly()
    return param.type == "plane" and aircraft.startup and not aircraft.grounded and not aircraft.crashed
        and aircraft.fuel > 0 and aircraft.engines.working > 0.15
        and (not hasVTOL or vtolDone <= 0.01)
end

function autopilot_capture()
    if not autopilot_can_fly() then return false end

    local forward = TransformToParentVec(aircraft.transform, Vec(0, 0, -1))
    local upright = TransformToParentVec(aircraft.transform, Vec(0, 1, 0))
    local horizontal = Vec(forward[1], 0, forward[3])
    if VecLength(horizontal) < 0.35 or upright[2] <= 0 then return false end

    local heading = VecNormalize(horizontal)
    local speed = VecDot(aircraft.velocity, heading)
    if speed < math.max(8, param.flight.terminal_velocity * 0.18) then return false end

    aircraft.autopilot_target = {heading = heading, altitude = aircraft.transform.pos[2], speed = speed}
    ai_controls = {pitch = 0, yaw = 0, roll = 0, brake = 0}
    return true
end

local function autopilot_axis(value)
    if value > 0.03 then return -1 end
    if value < -0.03 then return 1 end
    return 0
end

local function autopilot_tick()
    local dt = physics_step()
    local heading = aircraft.autopilot_target.heading
    local speed = aircraft.autopilot_target.speed
    local altitude_error = aircraft.autopilot_target.altitude - aircraft.transform.pos[2]
    local climb_speed = clamp(altitude_error * 0.8, -8, 8)
    local target_velocity = VecScale(heading, speed)
    target_velocity[2] = climb_speed

    local error = VecSub(target_velocity, aircraft.velocity)
    local gravity = GetGravity()
    local acceleration = Vec(
        clamp(error[1] * 1.6, -8, 8),
        clamp(error[2] * 2.4 - gravity[2], -22, 22),
        clamp(error[3] * 1.6, -8, 8)
    )
    aircraft.velocity = VecAdd(aircraft.velocity, VecScale(acceleration, dt))

    local level_up = Vec(0, 1, 0)
    local settling_cabin = cabin_exit_pending()
    local pitch = settling_cabin and 0 or clamp(climb_speed / speed, -0.2, 0.2)
    local target_forward = VecNormalize(VecAdd(heading, VecScale(level_up, pitch)))
    local target_right = VecNormalize(VecCross(target_forward, level_up))
    local target_up = VecCross(target_right, target_forward)
    local forward = TransformToParentVec(aircraft.transform, Vec(0, 0, -1))
    local up = TransformToParentVec(aircraft.transform, level_up)
    local turn = VecAdd(VecCross(forward, target_forward), VecCross(up, target_up))
    local turn_speed = VecLength(turn)
    local turn_limit = settling_cabin and 0.85 or 0.35
    local response = settling_cabin and 3 or 1
    local target_angular = VecScale(turn, turn_speed > 0 and math.min(response, turn_limit / turn_speed) or response)
    aircraft.angular = VecLerp(aircraft.angular, target_angular, clamp(dt * (settling_cabin and 8 or 4), 0, 1))

    local local_turn = TransformToLocalVec(aircraft.transform, target_angular)
    ai_controls.pitch = autopilot_axis(local_turn[1])
    ai_controls.yaw = autopilot_axis(local_turn[2])
    ai_controls.roll = autopilot_axis(local_turn[3])
    accelerationDelta = clamp((speed + VecDot(error, heading)) / param.flight.max_speed, 0, 1) ^ 2
end

function plane_flight_tick(vtol)
    vtolTransitionPlane = vtol
    taxing = aircraft.grounded and accelerationDelta < taxing_acceleration_trigger

    if auto_pilot_mode and aircraft.autopilot_target and autopilot_can_fly() then
        autopilot_tick()
    else
        thrust_PLANE()

        if aircraft.inside then
            controls_tick_PLANE()
            velocity_constraint()
            plane_stabilisation()
        end
    end

    wing_tick()
    wind_tip_effect()

    if #exhaust_nozzle > 0 then
        nozzle_vectoring()
    end 
end