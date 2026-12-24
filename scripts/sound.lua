local speed_of_sound = 340
local near_range = {helicopter = {45, 170}}

local helicopters = {
    ["206"] = {engine = "a250", rpm = 394, blade = "light", beats = 2, slap = 0.22, tail = true},
    mh6 = {engine = "a250", rpm = 492, blade = "light", beats = 2, slap = 0.08, tail = true},
    uh1 = {engine = "t53", rpm = 324, blade = "medium", beats = 2, slap = 0.32, tail = true},
    uh60 = {engine = "t700", rpm = 258, blade = "medium", beats = 4, slap = 0.1, tail = true},
    ah64 = {engine = "t700", rpm = 289, blade = "medium", beats = 4, slap = 0.12, tail = true},
    ah1z = {engine = "t700", rpm = 303, blade = "medium", beats = 4, slap = 0.14, tail = true},
    ka50 = {engine = "tv3", rpm = 300, blade = "medium", beats = 3, slap = 0.1},
    ka52 = {engine = "tv3", rpm = 296, blade = "medium", beats = 3, slap = 0.1},
    mi24 = {engine = "tv3", rpm = 240, blade = "medium", beats = 5, slap = 0.12, tail = true},
    mi8 = {engine = "tv3", rpm = 192, blade = "heavy", beats = 5, slap = 0.1, tail = true},
    ch47 = {engine = "t55", rpm = 225, blade = "heavy", beats = 3, slap = 0.35},
    mh53 = {engine = "t64", rpm = 185, blade = "heavy", beats = 6, slap = 0.1, tail = true},
    v22 = {engine = "t406", rpm = 397, blade = "medium", beats = 3, slap = 0.2},
    mi26 = {engine = "d136", rpm = 132, blade = "heavy", beats = 8, slap = 0.08, tail = true},
}
local pistons = {["172"] = true, lancaster = true}
local jets = {f16 = true, f4 = true, su27 = true, su25 = true}

local lock_hold = 0.4

local handles = {}
local layers = {}
local state = {}

local function smooth(from, to, value)
    local t = clamp((value - from) / (to - from), 0, 1)
    return t * t * (3 - 2 * t)
end

local function follow(value, target, rate, dt)
    return value + (target - value) * (1 - math.exp(-rate * dt))
end

local function loop_handle(path)
    if not handles[path] then handles[path] = LoadLoop(path:find("%.ogg$") and path or "MOD/sounds/" .. path .. ".ogg") end
    return handles[path]
end

local function play_layer(kind, path, position, volume, pitch, register)
    volume = volume * sound_volume(kind)
    if volume < 0.01 then
        layers[path] = nil
        return false
    end
    layers[path] = (layers[path] or 0) + 1
    PlayLoop(loop_handle(path), position, volume, register == true, clamp(pitch or 1, 0.1, 2))
    return true
end

function aircraft_sound_init()
    handles = {}
    layers = {}
    state = {
        rotor = 0, share = 1, throttle = 0, load = 0.5, slap = 0, vtol = 0,
        rate = 0, doppler = 1, front = 0, distance = nil, alive = 1, blade = 0.9,
    }

    handles.target_lock = LoadSound("MOD/sounds/system/target_lock.ogg")
    handles.target_seek = LoadSound("MOD/sounds/system/target_seek.ogg")
    loop_handle("system/target_tone")
    if helicopters[folder] then
        loop_handle("chopper-loop.ogg")
    elseif pistons[folder] then
        loop_handle("propeller_plane")
    elseif jets[folder] then
        loop_handle("jet_loop")
        loop_handle("afterburner")
    end
    for _, weapon in pairs(param.weapons or {}) do
        if weapon.sound then loop_handle("cannon/" .. weapon.sound) end
    end
end

local function update_listener(dt, transform)
    local offset = VecSub(GetCameraTransform().pos, transform.pos)
    local distance = VecLength(offset)
    local rate = state.distance and dt > 0 and (distance - state.distance) / dt or 0
    if math.abs(rate) > 250 then rate = state.rate end
    state.rate = follow(state.rate, rate, 6, dt)
    state.doppler = clamp(speed_of_sound / (speed_of_sound + state.rate), 0.6, 1.7)
    state.distance = distance
    state.front = distance > 1 and VecDot(offset, TransformToParentVec(transform, Vec(0, 0, -1))) / distance or 0

    local crashed = shared.crashed
    state.alive = crashed and follow(state.alive, 0, crashed > 1 and 5 or 0.6, dt) or 1
end

local function near_share(kind)
    return 1 - smooth(near_range[kind][1], near_range[kind][2], state.distance)
end

local function highest_power(powers)
    local highest, total = 0, 0
    for index = 1, #powers do
        highest = math.max(highest, powers[index])
        total = total + powers[index]
    end
    return highest, highest > 0 and total / (#powers * highest) or 1
end

local function rotor_center(axis)
    local center, count = Vec(0, 0, 0), 0
    for _, rotor in ipairs(shared.rotors or {}) do
        if (rotor.axis == "X") == (axis == "X") then
            center = VecAdd(center, rotor.position)
            count = count + 1
        end
    end
    return count > 0 and VecScale(center, 1 / count) or center
end

local function rotor_powers(axis)
    local powers = {}
    for index, rotor in ipairs(shared.rotors or {}) do
        if (rotor.axis == "X") == (axis == "X") then
            powers[#powers + 1] = shared.rotorPowers and shared.rotorPowers[index] or 0
        end
    end
    return powers
end

local function update_slap(dt, spec, body)
    local velocity = GetBodyVelocity(body)
    local speed = VecLength(Vec(velocity[1], 0, velocity[3]))
    local descent = smooth(0.5, 5, -velocity[2]) * smooth(4, 14, speed) * (1 - 0.6 * smooth(35, 60, speed))
    local turn = smooth(8, 30, VecLength(GetBodyAngularVelocity(body)) * speed)
    local fast = smooth(45, 75, speed)
    local target = clamp(spec.slap + 0.9 * descent + 0.55 * turn + 0.45 * fast, 0, 1.2)
    state.slap = follow(state.slap, target, 2.5, dt)
    return descent
end

local function helicopter_sound_tick(dt, spec, body, transform)
    local power, share = highest_power(rotor_powers("Y"))
    state.rotor = follow(state.rotor, power, 12, dt)
    state.share = follow(state.share, power > 0 and share or state.share, 6, dt)
    state.load = follow(state.load, shared.rotorLoad or 0.5, 2.5, dt)
    state.vtol = follow(state.vtol, shared.flight and shared.flight.vtol or state.vtol, 3, dt)

    local descent = update_slap(dt, spec, body)
    local spool = state.rotor
    local near = near_share("helicopter")
    local close = clamp(state.distance / 16, 0.55, 1)
    local strength = smooth(0, 0.2, spool) * (0.3 + 0.7 * spool) * (0.85 + 0.25 * state.load) * math.sqrt(state.share) * state.alive
    local pitch = spool * state.doppler * (1 + 0.012 * descent - 0.012 * state.load) * (1 - 0.16 * state.vtol)
    local hub = TransformToParentPoint(transform, rotor_center("Y"))

    local exterior = 2.2 * (math.sqrt(near) + 1.9 * math.sqrt(1 - near)) * close
    play_layer("engines", "chopper-loop.ogg", hub, strength * exterior, pitch, true)
end

local function piston_sound_tick(transform)
    for index, rotor in ipairs(shared.rotors or {}) do
        local power = shared.rotorPowers and shared.rotorPowers[index] or 0
        play_layer("engines", "propeller_plane", TransformToParentPoint(transform, rotor.position), 10 * power * state.alive, 1, true)
    end
end

local function jet_sound_tick(dt)
    state.throttle = follow(state.throttle, clamp(shared.throttle or 0, 0, 1), 1.6, dt)
    for index, lights in ipairs(shared.exhausts or {}) do
        local power = (shared.enginePowers and shared.enginePowers[index] or 0) * state.alive
        for _, light in ipairs(lights) do
            if IsHandleValid(light) then
                local position = GetLightTransform(light).pos
                play_layer("engines", "jet_loop", position, power, 1, true)
                play_layer("engines", "afterburner", position, 3 * power * state.throttle, 1, true)
            end
        end
    end
end

local function gun_sound_tick(transform)
    local fire = shared.gunfire
    if fire then play_layer("guns", "cannon/" .. fire.sound, TransformToParentPoint(transform, fire.position), 10, 1, true) end
end

local function target_seek_sound_tick(dt, hud)
    if not hud or hud.type ~= "missile" or not hud.seek then
        state.seek_wait = 0
        return
    end

    state.seek_wait = (state.seek_wait or 0) - dt
    if state.seek_wait <= 0 then
        state.seek_wait = 0.32 - 0.22 * (hud.seek_progress or 0)
        PlaySound(handles.target_seek, GetCameraTransform().pos, sound_volume("warnings"), false)
    end
end

function target_lock_sound_tick(dt, active)
    local hud = active and shared.weaponHud
    target_seek_sound_tick(dt, hud)
    local target = hud and hud.type == "missile" and hud.lock
    if not target or not IsHandleValid(target) then
        state.lock_lost = (state.lock_lost or 0) + dt
        if not active or state.lock_lost > lock_hold then state.lock_target = nil end
        return
    end

    state.lock_lost = 0
    state.lock_time = (state.lock_time or 0) + dt
    local position = GetCameraTransform().pos
    if state.lock_target ~= target then
        state.lock_target = target
        state.lock_time = 0
        PlaySound(handles.target_lock, position, sound_volume("warnings"), false)
    elseif state.lock_time > lock_hold then
        play_layer("warnings", "system/target_tone", position, 1, 1)
    end
end

function aircraft_sound_tick(dt, body)
    if body == 0 or not IsHandleValid(body) then return end

    local transform = GetBodyTransform(body)
    update_listener(dt, transform)
    gun_sound_tick(transform)
    if state.alive < 0.02 then return end

    if helicopters[folder] then
        helicopter_sound_tick(dt, helicopters[folder], body, transform)
    elseif pistons[folder] then
        piston_sound_tick(transform)
    elseif jets[folder] then
        jet_sound_tick(dt)
    end
end
