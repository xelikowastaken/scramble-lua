local exhaust_duration = 0.15

function cannon_fire_particle(trans, speed)
    ParticleReset()
    ParticleTile(5)
    ParticleRadius(0.1, 0.3)
    ParticleColor(1.0, 0.62, 0.0)

    for i=1, 5 do
        SpawnParticle(trans.pos, TransformToParentVec(trans, VecScale(Vec(0, 0, -1), 10 + speed)), 0.2 * math.random())
    end
end

local function mix_colour(a, b, t)
    return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
end

local flame_core = {1, 0.93, 0.75}
local flame_mid = {1, 0.55, 0.15}
local flame_tail = {0.85, 0.22, 0.05}

function jet_particle(trans, engine)
    local power = engine.working
    local throttle = clamp(accelerationDelta or 0, 0, 1)
    local carry = engine.velocity or Vec(0, 0, 0)
    local back = TransformToParentVec(trans, Vec(0, 0, 1))
    local life = clamp((engine.dt or 0.016) * 1.6, 0.02, 0.06)
    local radius = param.exhaust.init
    local burner = clamp((throttle - 0.8) / 0.2, 0, 1) * power
    local length = ((0.3 + 0.9 * throttle) * power + 2.6 * burner) * (0.9 + 0.2 * math.random())

    ParticleReset()
    ParticleTile(5)
    ParticleColor(1, 0.55, 0.2, 0.9, 0.3, 0.05)
    ParticleRadius(radius * 0.8, radius * 0.7)
    ParticleAlpha((0.35 + 0.5 * throttle) * power, 0.2)
    ParticleEmissive(2 + 6 * throttle, 1)
    ParticleCollide(0)
    SpawnParticle(VecAdd(trans.pos, VecScale(back, 0.1)), carry, life)

    local steps = 8
    for i = 0, steps - 1 do
        local t = (i + math.random() * 0.5) / steps
        local r, g, b
        if t < 0.35 then
            r, g, b = mix_colour(flame_core, flame_mid, t / 0.35)
        else
            r, g, b = mix_colour(flame_mid, flame_tail, (t - 0.35) / 0.65)
        end
        local size = radius * (1 - 0.75 * t) * (0.85 + 0.3 * burner)
        local alpha = (0.25 + 0.6 * burner) * (1 - t) ^ 0.7 * power
        local glow = (3 + 9 * burner) * (1 - 0.6 * t)
        ParticleReset()
        ParticleTile(5)
        ParticleColor(r, g, b)
        ParticleRadius(size, size * 0.8)
        ParticleAlpha(alpha, 0)
        ParticleEmissive(glow, glow * 0.5)
        ParticleCollide(0)
        SpawnParticle(VecAdd(trans.pos, VecScale(back, t * length)), VecAdd(carry, VecScale(back, 2)), life)
    end

    if burner > 0.05 then
        for k = 1, 3 do
            local distance = 0.55 * k
            if distance < length * 0.8 then
                local size = radius * 0.45 * (1 - 0.15 * k)
                ParticleReset()
                ParticleTile(5)
                ParticleColor(1, 0.95, 0.8)
                ParticleRadius(size, size * 0.9)
                ParticleAlpha(0.6 * burner, 0.2 * burner)
                ParticleEmissive(14 * burner, 6 * burner)
                ParticleCollide(0)
                SpawnParticle(VecAdd(trans.pos, VecScale(back, distance)), carry, life)
            end
        end
    end

    if power > 0 and math.random() < 0.5 then
        ParticleReset()
        ParticleTile(0)
        ParticleColor(0.6, 0.6, 0.6)
        ParticleRadius(radius, radius * 3)
        ParticleAlpha(0.04 + 0.06 * throttle, 0)
        ParticleCollide(0)
        SpawnParticle(VecAdd(trans.pos, VecScale(back, length)), VecAdd(VecScale(carry, 0.6), VecScale(back, 5)), 0.6)
    end
end

function turbofan_particle(trans, engine)
    ParticleReset()
    local duration = 0.1
    ParticleTile(0)
    ParticleRadius(param.exhaust.init, param.exhaust.final)
    ParticleAlpha(0.8 * engine.working, 0)
    ParticleColor(0.5, 0.5, 0.5)
    ParticleCollide(0)

    SpawnParticle(trans.pos, VecScale(TransformToParentVec(trans, Vec(0, 0, 1)),  (param.exhaust.force * engine.working)), duration)
end

function piston_particle(trans, engine)
    ParticleReset()
    ParticleTile(0)
    ParticleRadius(param.exhaust.init, param.exhaust.final)
    ParticleAlpha(0.8 * engine.working, 0)
    ParticleColor(0.5, 0.5, 0.5)
    ParticleCollide(0)
    
    if math.random(5) == 1 then
        SpawnParticle(trans.pos, VecScale(TransformToParentVec(trans, Vec(0, 0, 1)),  (param.exhaust.force * engine.working + (math.random(1) * 0.05))), exhaust_duration + (math.random(1) * 0.05))
    end
end

function turbine_particle(trans, engine)
    ParticleReset()
    ParticleTile(0)
    ParticleRadius(param.exhaust.init, param.exhaust.final)
    ParticleAlpha(0.8 * engine.working, 0)
    ParticleColor(0.5, 0.5, 0.5)
    ParticleCollide(0)
    
    SpawnParticle(trans.pos, VecScale(TransformToParentVec(trans, Vec(0, 0, 1)),  (param.exhaust.force * engine.working)), exhaust_duration)
end

local engine_fire_started = {}
local engine_smoke_wait = {}
local smoke_rate_min = 8
local smoke_rate_max = 40
local smoke_burst_limit = 4

local function engine_damage_center(shapes)
    for _, shape in ipairs(shapes or {}) do
        if IsHandleValid(shape) and GetShapeVoxelCount(shape) > 0 then
            local minimum, maximum = GetShapeBounds(shape)
            return VecLerp(minimum, maximum, 0.5)
        end
    end
end

local function engine_smoke(index, center, amount, dt)
    local wait = (engine_smoke_wait[index] or 0) - dt
    local interval = 1 / (smoke_rate_min + (smoke_rate_max - smoke_rate_min) * amount)
    local shade = 0.42 - 0.32 * amount
    local spawned = 0
    while wait <= 0 and spawned < smoke_burst_limit do
        ParticleReset()
        ParticleType("smoke")
        ParticleColor(shade, shade * 0.97, shade * 0.94, shade * 0.6, shade * 0.6, shade * 0.6)
        ParticleRadius(0.3 + 0.3 * amount, 1.5 + 1.7 * amount)
        ParticleAlpha(0.3 + 0.45 * amount, 0)
        ParticleGravity(1 + amount)
        ParticleCollide(0)
        local spread = Vec((math.random() - 0.5) * 0.6, 0.8 + math.random() * 0.6, (math.random() - 0.5) * 0.6)
        SpawnParticle(center, spread, 2 + 2.5 * amount)
        wait = wait + interval
        spawned = spawned + 1
    end
    engine_smoke_wait[index] = math.max(wait, 0)
end

local function engine_fire(center)
    ParticleReset()
    ParticleTile(5)
    ParticleColor(1, 0.65, 0.2, 1, 0.2, 0)
    ParticleRadius(0.25 + math.random() * 0.15, 0.05)
    ParticleAlpha(1, 0)
    ParticleEmissive(6, 0)
    ParticleGravity(2)
    ParticleCollide(0)
    for i=1, 2 do
        local offset = Vec((math.random() - 0.5) * 0.5, (math.random() - 0.5) * 0.3, (math.random() - 0.5) * 0.5)
        SpawnParticle(VecAdd(center, offset), Vec(0, 1.5, 0), 0.3 + math.random() * 0.2)
    end
    PointLight(center, 1, 0.45, 0.1, 2 + math.random())
end

function draw_engine_damage(shapes_by_engine, damage, hull, dt)
    local now = GetTime()
    for index, value in ipairs(damage) do
        local burning = false
        local amount = hull
        if value >= 1 then
            engine_fire_started[index] = engine_fire_started[index] or now
            local age = now - engine_fire_started[index]
            if age < 20 then
                burning = true
                amount = 1
            elseif age < 45 then
                amount = math.max(amount, 0.5)
            end
        else
            engine_fire_started[index] = nil
            amount = math.max(amount, value)
        end
        if amount > 0 then
            local center = engine_damage_center(shapes_by_engine[index])
            if center then
                if burning then engine_fire(center) end
                engine_smoke(index, center, amount, dt)
            end
        end
    end
end
