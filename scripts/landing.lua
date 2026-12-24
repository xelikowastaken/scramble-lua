local belly_lift = 1.5
local belly_lift_speed = 0.5
local gear_locked_until = 0

function landing_init()
    local landingBodies = FindBodies("landing")
    gearSound = aircraft_load_loop("MOD/sounds/heavy_motor.ogg")
    gear_list = {}
    stageArrayBool = param.landing_order_bool
    
    gear_sequence = {up = {}, down = {}}
    landingGearUP = false
    gear_animation_playing = false
    gear_up = false
    gear_step_time = 0
    gear_ghost = false

    if not debug_mode then
        for i=1, #ground do
            SetTag(ground[i], "invisible")
        end
    end

    for i=1, #landingBodies do 
        local bod = landingBodies[i]
        local shape = GetBodyShapes(bod)
        local joint = nil
        local openSpeed = param.landing_speed
        local endSpeed = param.landing_speed
        local stage = nil

        local hull_joint = nil
        for j=1, #shape do
            local sha = shape[j]
            SetTag(sha, "nocull")
            set_collision_filter(sha, 2, 255-2)
            local shape_joints = GetShapeJoints(sha)
            if #shape_joints > 0 then joint = shape_joints[1] end
            for _, candidate in ipairs(shape_joints) do
                if not hull_joint and GetShapeBody(GetJointOtherShape(candidate, sha)) == aircraft.body then
                    hull_joint = candidate
                end
            end
        end
        joint = hull_joint or joint

        if HasTag(bod, "open") then
            openSpeed  = GetTagValue(bod, "open")
        end

        if HasTag(bod, "close") then
            endSpeed  = GetTagValue(bod, "close")
        end

        stage = GetTagValue(bod, "landing")
        
        hasLandingGear = true

        table.insert(gear_list, {destroyed = false, stage = tonumber(GetTagValue(bod, "landing")), body = bod, shapes = shape, joint = joint, speed0 = tonumber(openSpeed) or param.landing_speed, speed1 = tonumber(endSpeed) or param.landing_speed, active = false})
    end

    local count = #stageArrayBool
    for i = 1, count do
        table.insert(gear_sequence.up, {stage = param.landing_order_index[i], active = stageArrayBool[i] and true or false})
        local index = count + 1 - i
        table.insert(gear_sequence.down, {stage = param.landing_order_index[index], active = not stageArrayBool[index]})
    end
    gear_step = count + 1
end

local function gear_joint_usable(land)
    return land.joint ~= nil and IsHandleValid(land.joint)
end

local function gear_joint_range(land)
    local min, max = GetJointLimits(land.joint)
    return math.floor(min), math.ceil(max)
end

local function gear_stage_finished(entry)
    local timeout = 1
    local finished = true
    for _, land in ipairs(gear_list) do
        if land.stage == entry.stage and gear_joint_usable(land) then
            local min, max = gear_joint_range(land)
            local speed = math.abs(entry.active and land.speed0 or land.speed1)
            if speed > 0 then timeout = math.max(timeout, (max - min) / math.deg(speed) * 3 + 2) end
            local mov = GetJointMovement(land.joint)
            if entry.active and mov < max - 5 or not entry.active and mov > min + 5 then finished = false end
        end
    end
    return finished or gear_step_time > timeout
end

local function toggle_landing_gear()
    local count = #gear_sequence.up
    local current = math.min(gear_step, count)
    landingGearUP = not landingGearUP
    gear_step = count + 1 - current
    gear_step_time = 0
end

local function belly_lift_tick()
    local lift = aircraft.gear_lift or 0
    local target = gear_up and belly_lift or not landingGearUP and 0 or lift
    if lift == target then return end
    local step = belly_lift_speed * (delta or 0)
    aircraft.gear_lift = target > lift and math.min(lift + step, target) or math.max(lift - step, target)
    apply_wheel_travel()
end

function landing_tick()
    if not hasLandingGear then return end
    local sequence = gear_sequence[landingGearUP and "up" or "down"]
    local count = #sequence

    if (aircraft.startup and aircraft.inside or debug_mode) and pilot_input_pressed(landing_gear_key) then
        if not landingGearUP and aircraft.grounded and not debug_mode then
            gear_locked_until = GetTime() + 2
        else
            toggle_landing_gear()
            sequence = gear_sequence[landingGearUP and "up" or "down"]
        end
    end
    share("gearLocked", GetTime() < gear_locked_until or nil)

    while gear_step <= count do
        local entry = sequence[gear_step]
        for _, land in ipairs(gear_list) do
            if land.stage == entry.stage then land.active = entry.active end
        end
        if not gear_stage_finished(entry) then break end
        gear_step = gear_step + 1
        gear_step_time = 0
    end
    gear_step_time = gear_step_time + (delta or 0)
    gear_animation_playing = gear_step <= count
    gear_up = landingGearUP and not gear_animation_playing
    gear_ghost = landingGearUP or gear_animation_playing
    belly_lift_tick()

    for _, land in ipairs(gear_list) do
        for _, shape in ipairs(land.shapes) do
            if not HasTag(shape, "landinggear") and not HasTag(shape, "wheel") then
                set_collision_filter(shape, 2, gear_ghost and 0 or 255-2)
            end
        end
    end

    local moving_position
    for _, land in ipairs(gear_list) do
        if land.stage == nil then land.active = landingGearUP end
        if gear_joint_usable(land) then
            local joint = land.joint
            if land.active then
                SetJointMotor(joint, -land.speed0)
            else
                SetJointMotorTarget(joint, 0, land.speed1)
            end

            if gear_animation_playing then
                local min, max = gear_joint_range(land)
                local mov = GetJointMovement(joint)
                if mov > min + 5 and mov < max - 5 then moving_position = GetBodyTransform(land.body).pos end
            end
        end
    end
    if moving_position then aircraft_play_loop(gearSound, moving_position, 7, "mechanisms") end
end
