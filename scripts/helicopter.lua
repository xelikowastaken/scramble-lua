#include "utility.lua"

local hit_bullet_push = 0.2
local hit_blast_push = 1.1
local hit_push_limit = 4
local hit_spin_limit = 0.9
local hit_inertia = {14, 14, 2}

local hover_return_gain = 0.5
local hover_return_speed = 2.5
local hover_brake_gain = 1.3
local hover_accel_limit = 2.4
local hover_lean_limit = 0.16
local hover_drift_gain = 3.4
local hover_leash = 10
local speed_limit_gain = 0.25
local level_gain = 0.9
local level_speed = 0.3
local level_capture = 0.2
local level_leash = 1.5

function helicopter_flight_init()
    rollAdd1 = 0
    rollAdd2 = 0
    vtolTransitionHelicopter = 1
end

local function tail_yaw_authority()
    local authority = aircraft.tail_authority or 1
    if aircraft.tail_lost then return math.max(authority, 0.3) end
    return authority
end

local function helicopter_control_axis(positive, negative)
    return (pilot_input_down(positive) and 1 or 0) - (pilot_input_down(negative) and 1 or 0)
end

function controlsFUNC()
    local move = param.flight.acceleration
    local brake = param.flight.brake or move
    local controls = param.controls
    local authority = aircraft.engines.working * vtolTransitionHelicopter

    if hasVTOL and vtolMode then
        controls = param.vtol_controls
        move = param.vtol_acceleration
        brake = move
    end

    if not aircraft.grounded then
        local pitch = helicopter_control_axis(pitchforward_key, pitchbackward_key) * pilot_pitch_strength()
        local roll = helicopter_control_axis(rollleft_key, rollright_key)
        local yaw = helicopter_control_axis(yawleft_key, yawright_key)
        local speed_fade = 1 - 0.45 * clamp(math.abs(local_velocity[3]) / 45, 0, 1)
        local yaw_room = math.max(0, 0.5 * speed_fade - local_angular[2] * yaw)
        local yaw_step = yaw * math.min(controls.yaw * 0.9 * authority * tail_yaw_authority() * speed_fade, yaw_room)
        local rotation = Vec(-pitch * controls.pitch * authority, yaw_step, roll * controls.roll * authority)
        aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, rotation))

        local response = move * authority * 0.92
        local longitudinal = pitch * local_velocity[3] > 0 and brake * authority * 0.92 or response
        local direction = Vec(-roll * response * 0.5, 0, -pitch * longitudinal)
        aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, direction))
    end

    local target = helicopter_control_axis(throttle_key, throttledown_key)
    if aircraft.grounded then target = math.max(0, target) end
    local collective = aircraft.collective or 0
    if aircraft.grounded then collective = math.max(0, collective) end
    local step = delta / (target == 0 and 0.48 or 0.72)
    collective = collective + clamp(target - collective, -step, step)
    aircraft.collective = collective

    local vertical_speed = aircraft.velocity[2]
    local headroom = clamp((5 - (collective >= 0 and vertical_speed or -vertical_speed)) / 1.5, 0, 1)
    local lift = 0.06 * collective * authority * headroom * (aircraft.tail_lost and collective > 0 and 0.3 or 1)
    aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, Vec(0, lift, 0)))
end

function hoverMode()
    if aircraft.startup and aircraft.inside and (param.type == "helicopter" or hasVTOL) then
        if pilot_input_pressed(hover_key) then
            if hasVTOL and vtolMode then
                aircraft.hover = false
            else
                aircraft.hover = not aircraft.hover
            end
        end
    end
end

local function stabilise_hover()
    if aircraft.hover_target then return end

    local step = clamp(math.max(delta, 1 / 60) * aircraft.engines.working * vtolTransitionHelicopter, 0, 0.05)
    local up = TransformToParentVec(aircraft.transform, Vec(0, 1, 0))
    local correction = VecCross(up, Vec(0, 1, 0))
    aircraft.angular = VecLerp(aircraft.angular, VecScale(correction, 0.7), step * 2.8)

    if not aircraft.damaged then
        local velocity = aircraft.velocity
        local horizontal = 1 - step * 1.4
        aircraft.velocity = Vec(velocity[1] * horizontal, velocity[2] * (1 - step * 0.6), velocity[3] * horizontal)
    end
end

local function update_hover_gust(hover, dt)
    hover.gust_remaining = (hover.gust_remaining or 0) - dt
    if hover.gust_remaining <= 0 then
        hover.gust_remaining = 1.6 + math.random() * 2.4
        hover.gust_side = hover.gust_side and -hover.gust_side or (math.random(0, 1) * 2 - 1)
        hover.gust_target = Vec(
            hover.gust_side * (0.25 + math.random() * 0.75),
            math.random() * 2 - 1,
            math.random() * 2 - 1
        )
    end
    hover.gust = VecLerp(hover.gust or Vec(0, 0, 0), hover.gust_target, 1 - math.exp(-dt * 1.7))
    return hover.gust
end

local function limit_length(vector, limit)
    local length = VecLength(vector)
    if length <= limit then return vector end
    return VecScale(vector, limit / length)
end

local function airframe_weight()
    return clamp(math.sqrt((vox_sum or 0) / 30000), 0.55, 2.2)
end

local function push_airframe(center, point, push)
    local load = aircraft.hit_load or 0
    local share = 1 / (airframe_weight() * (1 + load))
    local torque = TransformToLocalVec(aircraft.transform, VecCross(VecSub(point, center), push))
    local spin = Vec(torque[1] / hit_inertia[1], torque[2] / hit_inertia[2], torque[3] / hit_inertia[3])
    spin = TransformToParentVec(aircraft.transform, spin)
    aircraft.hit_push = limit_length(VecAdd(aircraft.hit_push or Vec(), VecScale(push, share)), hit_push_limit)
    aircraft.hit_spin = limit_length(VecAdd(aircraft.hit_spin or Vec(), VecScale(spin, share)), hit_spin_limit)
    aircraft.hit_load = math.min(load + VecLength(push) * 1.2, 8)
end

local function airframe_hit_tick(airborne)
    aircraft.hit_load = (aircraft.hit_load or 0) * math.exp(-delta / 0.6)
    if not airborne then
        aircraft.hit_push = nil
        aircraft.hit_spin = nil
        return
    end

    local shots = GetEventCount("projectilehit")
    local rounds = GetEventCount("ava_round_hit")
    local blasts = GetEventCount("explosion")
    if shots + rounds + blasts == 0 then return end

    local center = TransformToParentPoint(aircraft.transform, GetBodyCenterOfMass(aircraft.body))
    if shots + rounds > 0 then
        local attached = {[aircraft.body] = true}
        for _, body in ipairs(GetJointedBodies(aircraft.body)) do
            attached[body] = true
        end
        for i = 1, shots + rounds do
            local shape, point, direction
            if i <= shots then
                shape, point, direction = GetEvent("projectilehit", i)
            else
                shape, point, direction = GetEvent("ava_round_hit", i - shots)
            end
            if shape and point and IsHandleValid(shape) and attached[GetShapeBody(shape)] then
                direction = direction or VecSub(center, point)
                if VecLength(direction) > 0.01 then
                    push_airframe(center, point, VecScale(VecNormalize(direction), hit_bullet_push))
                end
            end
        end
    end

    for i = 1, blasts do
        local point, size = GetEvent("explosion", i)
        if point and size then
            local reach = 1 + 3 * size
            local near, contact = GetBodyClosestPoint(aircraft.body, point)
            local distance = near and VecLength(VecSub(contact, point)) or reach
            local direction = TransformToLocalVec(aircraft.transform, VecSub(center, point))
            direction[3] = direction[3] * 0.25
            direction = TransformToParentVec(aircraft.transform, direction)
            if distance < reach and VecLength(direction) > 0.01 then
                local strength = hit_blast_push * size * (1 - distance / reach)^2
                push_airframe(center, contact, VecScale(VecNormalize(direction), strength))
            end
        end
    end
end

local function take_airframe_hits()
    local push, spin = aircraft.hit_push or Vec(), aircraft.hit_spin or Vec()
    aircraft.hit_push = nil
    aircraft.hit_spin = nil
    return push, spin
end

local function settle_flight_hits(push, spin)
    aircraft.velocity = VecAdd(aircraft.velocity, VecScale(push, 0.6))
    local recovery = VecAdd(aircraft.hit_recovery or Vec(), VecScale(spin, 0.6))
    if VecLength(recovery) < 0.0001 then
        aircraft.hit_recovery = nil
        return
    end
    local release = VecScale(recovery, 1 - math.exp(-GetTimeStep() / 0.4))
    aircraft.angular = VecSub(VecAdd(aircraft.angular, VecScale(spin, 0.6)), release)
    aircraft.hit_recovery = VecSub(recovery, release)
end

local function hover_acceleration(hover, position, velocity, dt)
    local flat = Vec(velocity[1], 0, velocity[3])
    local speed = VecLength(flat)
    local goal = Vec()
    if hover.anchor then
        local offset = VecSub(hover.anchor, position)
        offset[2] = 0
        offset = VecScale(limit_length(offset, hover_leash), math.exp(-dt * 0.04))
        hover.anchor = VecAdd(position, offset)
        goal = limit_length(VecScale(offset, hover_return_gain), hover_return_speed)
    elseif speed < 1 then
        hover.anchor = VecCopy(position)
    end
    return limit_length(VecScale(VecSub(goal, flat), hover_brake_gain), math.max(hover_accel_limit, speed * 1.4))
end

function helicopter_hover_update()
    local hover = aircraft.hover_target
    local push, spin = take_airframe_hits()
    if not hover then
        settle_flight_hits(push, spin)
        return
    end
    aircraft.hit_recovery = nil

    local body = aircraft.body
    local transform = GetBodyTransform(body)
    local center = TransformToParentPoint(transform, GetBodyCenterOfMass(body))
    local dt = GetTimeStep()
    local velocity = VecAdd(GetBodyVelocity(body), Vec(push[1], 0, push[3]))
    local acceleration = hover_acceleration(hover, center, velocity, dt)
    local lean = limit_length(VecScale(acceleration, 0.06), hover_lean_limit)
    local up = TransformToParentVec(transform, Vec(0, 1, 0))
    local target_up = VecNormalize(VecAdd(Vec(0, 1, 0), lean))
    local yaw_error = 0
    local gust = Vec(0, 0, 0)
    if param.type == "helicopter" then
        gust = update_hover_gust(hover, dt)
        local right = TransformToParentVec(transform, Vec(1, 0, 0))
        local forward = TransformToParentVec(transform, Vec(0, 0, -1))
        if forward[1]^2 + forward[3]^2 > 0.04 then
            local heading = math.atan2(-forward[1], -forward[3])
            hover.heading = hover.heading or heading
            local difference = (hover.heading - heading + math.pi) % (2 * math.pi) - math.pi
            yaw_error = clamp(difference, -0.45, 0.45)
        end
        local breeze = VecAdd(VecScale(right, gust[1] * 0.035), VecScale(forward, gust[3] * 0.023))
        target_up = VecNormalize(VecAdd(target_up, Vec(breeze[1], 0, breeze[3])))
    end

    local load = aircraft.hit_load or 0
    local authority = clamp(aircraft.engines.working * vtolTransitionHelicopter, 0, 1)
    local grip = authority / (1 + 0.15 * load)
    local correction = VecCross(up, target_up)
    correction[2] = yaw_error
    local trim = hover.trim or Vec(0, 0, 0)
    if up[2] > 0.94 and load < 0.5 then
        trim = VecAdd(trim, VecScale(correction, dt * 0.55 * authority))
        local trim_length = VecLength(trim)
        if trim_length > 0.15 then trim = VecScale(trim, 0.15 / trim_length) end
        hover.trim = trim
    end
    local desired_angular = VecAdd(VecScale(correction, 1.6), trim)
    local response = 3 * grip / math.sqrt(airframe_weight())
    aircraft.angular = VecLerp(VecAdd(GetBodyAngularVelocity(body), spin), desired_angular, 1 - math.exp(-dt * response))

    local drift = VecScale(VecSub(Vec(up[1], 0, up[3]), lean), hover_drift_gain)
    local thrust = VecScale(VecAdd(VecScale(acceleration, grip), VecScale(drift, authority)), dt)
    aircraft.velocity = Vec(velocity[1] + thrust[1], aircraft.velocity[2], velocity[3] + thrust[3])

    local sink = (1 - up[2]) * 4
    local desired_speed = clamp((hover.altitude - transform.pos[2]) * 0.9 + gust[2] * 0.17, -2, 2) - sink
    local climb = clamp((desired_speed - hover.speed) * 3, -5, 5) * dt
    hover.speed = clamp(hover.speed + push[2] - 0.35 * VecLength(push) + climb, -6, 6)
    ConstrainVelocity(body, 0, center, Vec(0, 1, 0), hover.speed)
end

function verticalThrust()
    local altitude_hold = aircraft.hover_target ~= nil
    local lifting = not aircraft.grounded or helicopter_control_axis(throttle_key, throttledown_key) > 0
    local lift_axis = Vec(0, 1, 0)
    if not aircraft.grounded and aircraft.inside and not aircraft.hover and not aircraft.damaged
        and param.type == "helicopter" then
        local rotor_up = TransformToParentVec(aircraft.transform, lift_axis)
        lift_axis = VecLerp(lift_axis, rotor_up, 0.18)
    end

    if not hasVTOL or (hasVTOL and not vtolMode and #propeller_list > 0) then
        local count = 0

        for i=1, #propeller_list do
            local prop = propeller_list[i]
            if prop.axis == "Y" then
                count = count + 1
            end
        end

        for i=1, #propeller_list do
            local prop = propeller_list[i]
            local engine = prop.engine

            if not prop.destroyed then
                if prop.axis == "X" then
                    aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, (param.counter_rotation or 0) * prop.working * vtolTransitionHelicopter, 0)))
                end
                if prop.axis == "Y" and not altitude_hold and lifting then
                    local multi = ((aircraft.tail_lost and 0.104 or 0.19) * prop.working * heli_vtol_base * prop.factor * (aircraft.engines.power or 1)) / count
                    aircraft.velocity = VecAdd(aircraft.velocity, VecScale(lift_axis, multi))
                end
            elseif prop.axis == "Y" and count > 1 and IsHandleValid(prop.body) then
                local offset = VecSub(GetBodyTransform(prop.body).pos, aircraft.transform.pos)
                local up = TransformToParentVec(aircraft.transform, Vec(0, 1, 0))
                offset = VecSub(offset, VecScale(up, VecDot(offset, up)))
                local length = VecLength(offset)
                if length > 0.5 then
                    local tilt = VecScale(VecCross(up, VecScale(offset, 1 / length)), 0.03 * aircraft.engines.working * heli_vtol_base)
                    aircraft.angular = VecAdd(aircraft.angular, tilt)
                end
            elseif prop.axis == "X" then
                local main_power = aircraft.engines.working * heli_vtol_base * (aircraft.rotor_lift or 1)
                local weathervane = clamp(math.abs(local_velocity[3]) / 40, 0, 0.8)
                local torque = 0.02 * main_power * (0.1 + 0.9 * math.max(0, aircraft.collective or 0)) * (1 - weathervane)
                local direction = (param.counter_rotation or 0) > 0 and -1 or 1
                if local_angular[2] * direction < 1.8 then
                    aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, direction * torque, 0)))
                end
                local spin_damping = -local_angular[2] * 0.02 * weathervane
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, spin_damping, 0)))
            end
        end
    elseif not altitude_hold and lifting then
        local multi = 0.19 * aircraft.engines.working * vtolTransitionHelicopter
        aircraft.velocity = VecAdd(aircraft.velocity, VecScale(lift_axis, multi))
    end
end

local function level_flight_speed()
    if aircraft.grounded then
        aircraft.level_altitude = nil
        return 0
    end

    local fall = -GetGravity()[2] / 60
    local altitude = aircraft.transform.pos[2]
    if aircraft.level_altitude and math.abs(aircraft.level_altitude - altitude) > level_leash then
        aircraft.level_altitude = nil
    end
    if not aircraft.level_altitude and math.abs(aircraft.velocity[2] - fall) < level_capture then
        aircraft.level_altitude = altitude
    end
    local offset = (aircraft.level_altitude or altitude) - altitude
    return fall + clamp(offset * level_gain, -level_speed, level_speed)
end

function passiveBrake()
    local authority = aircraft.engines.working * vtolTransitionHelicopter
    local lateral = 0
    local longitudinal = 0
    local velocity = aircraft.velocity
    local horizontal = TransformToLocalVec(aircraft.transform, Vec(velocity[1], 0, velocity[3]))
    local horizontal_brake = 0.02 * authority

    if aircraft.hover or not (pilot_input_down(rollleft_key) or pilot_input_down(rollright_key)) then
        lateral = -clamp(horizontal[1], -horizontal_brake, horizontal_brake)
    end
    if aircraft.hover or not (pilot_input_down(pitchforward_key) or pilot_input_down(pitchbackward_key)) then
        longitudinal = -clamp(horizontal[3], -horizontal_brake, horizontal_brake)
    end
    local correction = TransformToParentVec(aircraft.transform, Vec(lateral, 0, longitudinal))
    aircraft.velocity = VecAdd(aircraft.velocity, Vec(correction[1], 0, correction[3]))

    if aircraft.hover or not (pilot_input_down(throttle_key) or pilot_input_down(throttledown_key)) then
        local vertical_brake = 0.03 * authority
        local vertical = clamp(level_flight_speed() - aircraft.velocity[2], -vertical_brake, vertical_brake)
        aircraft.velocity = VecAdd(aircraft.velocity, Vec(0, vertical, 0))
    else
        aircraft.level_altitude = nil
    end
end

local function speed_limit_step(speed, low, high, limit)
    local excess = speed - clamp(speed, low, high)
    return -clamp(excess * speed_limit_gain, -limit, limit)
end

function velocityConstraintFUNC()
    local autoStab = 0.2 * vtolTransitionHelicopter * aircraft.engines.working
    local autoStabAlitude = 0.15 * vtolTransitionHelicopter * aircraft.engines.working

    if not aircraft.grounded then
        local sink_limit = aircraft.tail_lost and -12 or -5
        local correction = Vec(
            speed_limit_step(local_velocity[1], -10, 10, autoStab),
            speed_limit_step(local_velocity[2], sink_limit, 5, autoStabAlitude),
            speed_limit_step(local_velocity[3], -param.flight.max_speed, param.flight.max_speed, autoStab)
        )
        aircraft.velocity = VecAdd(aircraft.velocity, TransformToParentVec(aircraft.transform, correction))
        local yaw_brake = 0.001 * vtolTransitionHelicopter * aircraft.engines.working * tail_yaw_authority()
        local yaw_correction = -clamp(local_angular[2], -yaw_brake, yaw_brake)
        aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, yaw_correction, 0)))
    end
end

function stabilisationFUNC()
    local stabilisationVelocityTrigger = 1
    local stabilisationVelocityStrength = 0.001

    local assistStrengthPitch = 0.1
    local assistAnglePitch = 1

    local rollIncreaseMultiplier = 4
    local rollDecreaseMultiplier = 10

    local pitch = {angle = param.max_pitch_angle, strength = 0.00045}
    local roll = {angle = param.max_roll_angle, strength = 0.0004}

    if pilot_input_down(rollleft_key) then
        if rollAdd1 < roll.angle then
            rollAdd1 = rollAdd1 + rollIncreaseMultiplier
        else
            rollAdd1 = roll.angle
        end
        roll.strength = 0.0002
    else
        if rollAdd1 > 0 then
            rollAdd1 = rollAdd1 - rollDecreaseMultiplier
        else
            rollAdd1 = 0
        end
    end

    if pilot_input_down(rollright_key) then
        if rollAdd2 < roll.angle then
            rollAdd2 = rollAdd2 + rollIncreaseMultiplier
        else
            rollAdd2 = roll.angle
        end
        roll.strength = 0.0002
    else
        if rollAdd2 > 0 then
            rollAdd2 = rollAdd2 - rollDecreaseMultiplier
        else
            rollAdd2 = 0
        end
    end

    if (aircraft.euler[3] > rollAdd1) or (aircraft.euler[3] < -rollAdd2) then
        aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, -roll.strength * aircraft.euler[3] * vtolTransitionHelicopter)))
    end
    
    if (aircraft.euler[3] < 0.5 and aircraft.euler[3] > -0.5) then
        if (aircraft.angular[1] > stabilisationVelocityTrigger or aircraft.angular[1] < -stabilisationVelocityTrigger) then
            if (aircraft.angular[1] > stabilisationVelocityTrigger) then
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, -0.001 * vtolTransitionHelicopter)))
            end
            if (aircraft.angular[1] < -stabilisationVelocityTrigger) then
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, 0.001 * vtolTransitionHelicopter)))
            end
        else
            if (aircraft.angular[1] > 0) then
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, -stabilisationVelocityStrength * vtolTransitionHelicopter)))
            end
            if (aircraft.angular[1] < 0) then
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(0, 0, stabilisationVelocityStrength * vtolTransitionHelicopter)))
            end
        end
    end

    if (aircraft.euler[1] > pitch.angle) or (aircraft.euler[1] < -pitch.angle)then
        aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(-pitch.strength * (aircraft.euler[1] / pitch.angle) * vtolTransitionHelicopter, 0, 0)))
    end

    if (aircraft.euler[1] < assistAnglePitch and aircraft.euler[1] > -assistAnglePitch) then
        if (aircraft.angular[3] > stabilisationVelocityTrigger or aircraft.angular[3] < -stabilisationVelocityTrigger) then
            if (aircraft.angular[3] > stabilisationVelocityTrigger) then
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(assistStrengthPitch * vtolTransitionHelicopter, 0, 0)))
            end

            if (aircraft.angular[3] < -stabilisationVelocityTrigger) then
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(-assistStrengthPitch * vtolTransitionHelicopter, 0, 0)))
            end
        else
            if (aircraft.angular[3] > 0) then
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(stabilisationVelocityStrength * vtolTransitionHelicopter, 0, 0)))
            end
            if (aircraft.angular[3] < 0) then
                aircraft.angular = VecAdd(aircraft.angular, TransformToParentVec(aircraft.transform, Vec(-stabilisationVelocityStrength * vtolTransitionHelicopter, 0, 0)))
            end
        end
    end
end

function helicopter_flight_tick(vtol)
    heli_vtol_base = vtol
    vtolTransitionHelicopter = vtol * (aircraft.rotor_lift or 1) * (aircraft.engines.power or 1)

    airframe_hit_tick(vtol > 0.05 and not aircraft.grounded and aircraft.engines.working > 0.15)
    hoverMode()
    if aircraft.hover and (aircraft.damaged or (aircraft.rotor_lift or 1) < 0.85) then aircraft.hover = false end
    if aircraft.hover and aircraft.startup and not aircraft.grounded and not aircraft.damaged
        and aircraft.engines.working > 0.15 and vtol > 0.95 and (aircraft.rotor_lift or 1) >= 0.85 then
        aircraft.hover_target = aircraft.hover_target or {altitude = aircraft.transform.pos[2], speed = aircraft.velocity[2]}
    else
        aircraft.hover_target = nil
    end

    if aircraft.hover or not aircraft.inside or vtol <= 0 then aircraft.collective = 0 end

    velocityConstraintFUNC()
    verticalThrust()
    
    if not aircraft.hover then
        if aircraft.inside and vtol > 0 then
            controlsFUNC()

            stabilisationFUNC()
            if not aircraft.damaged then
                passiveBrake()
            end
        end
    elseif aircraft.grounded then
        stabilisationFUNC()
        if not aircraft.damaged then
            passiveBrake()
        end
    else
        stabilise_hover()
    end
end