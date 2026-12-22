local threat
local beep_timer = 0
local lock_sound
local launch_sound
local marker_radius = 150

local function vehicle_threat(vehicle)
    if HasTag(vehicle, "ava_missile") then
        local missile = tonumber(GetTagValue(vehicle, "ava_missile"))
        if missile and IsHandleValid(missile) then
            return {kind = "missile", source = GetBodyTransform(missile).pos}
        end
    end
    if HasTag(vehicle, "ava_lock") then
        local shooter = tonumber(GetTagValue(vehicle, "ava_lock"))
        if shooter and IsHandleValid(shooter) then
            return {kind = "lock", source = GetVehicleTransform(shooter).pos}
        end
    end
end

function draw_flare_effects()
    local lights = 0
    for _, flare in ipairs(FindBodies("ava_flare", true)) do
        if IsHandleValid(flare) then
            local position = GetBodyTransform(flare).pos
            local velocity = GetBodyVelocity(flare)

            ParticleReset()
            ParticleTile(5)
            ParticleColor(1, 0.95, 0.8, 1, 0.55, 0.15)
            ParticleRadius(0.35, 0.1)
            ParticleAlpha(1, 0)
            ParticleEmissive(12, 2)
            ParticleCollide(0)
            SpawnParticle(position, VecScale(velocity, 0.2), 0.25)

            ParticleReset()
            ParticleType("smoke")
            ParticleColor(0.85, 0.85, 0.85, 0.6, 0.6, 0.6)
            ParticleRadius(0.25, 1.2)
            ParticleAlpha(0.45, 0)
            ParticleGravity(0.5)
            ParticleCollide(0)
            SpawnParticle(position, VecScale(velocity, 0.05), 3.5)

            if lights < 10 then
                lights = lights + 1
                PointLight(position, 1, 0.75, 0.4, 6 + math.random() * 3)
            end
        end
    end
end

function threat_tick(dt)
    threat = nil
    local player = GetLocalPlayer()
    local vehicle = IsPlayerValid(player) and GetPlayerVehicle(player) or 0
    if vehicle ~= 0 and IsHandleValid(vehicle) then
        threat = vehicle_threat(vehicle)
        if threat then
            threat.distance = VecLength(VecSub(threat.source, GetVehicleTransform(vehicle).pos))
        end
    end

    if not threat then
        beep_timer = 0
        return
    end

    beep_timer = beep_timer - (dt or 0)
    if beep_timer <= 0 then
        local missile = threat.kind == "missile"
        lock_sound = lock_sound or LoadSound("MOD/sounds/system/rwr_lock.ogg")
        launch_sound = launch_sound or LoadSound("MOD/sounds/system/rwr_launch.ogg")
        PlaySound(missile and launch_sound or lock_sound, GetCameraTransform().pos, (missile and 0.9 or 0.6) * sound_volume(), false)
        if missile then
            beep_timer = math.max(0.07, math.min(0.25, threat.distance / 1500))
        else
            beep_timer = 0.6
        end
    end
end

local function draw_edges(r, g, b, alpha)
    for _, size in ipairs({28, 12}) do
        local width, height = UiWidth(), UiHeight()
        UiColor(r, g, b, alpha * (size == 12 and 1 or 0.5))
        UiPush() UiRect(width, size) UiPop()
        UiPush() UiTranslate(0, height - size) UiRect(width, size) UiPop()
        UiPush() UiRect(size, height) UiPop()
        UiPush() UiTranslate(width - size, 0) UiRect(size, height) UiPop()
    end
end

function threat_draw()
    if not threat then return end

    local missile = threat.kind == "missile"
    local time = GetTime()
    local pulse = 0.5 + 0.5 * math.sin(time * (missile and 18 or 6))
    local r, g, b = 1, 0.72, 0.2
    if missile then r, g, b = 1, 0.18, 0.12 end

    UiPush()
        if missile then draw_edges(r, g, b, 0.25 * pulse) end

        UiPush()
            UiTranslate(UiCenter(), UiMiddle() - 190)
            UiAlign("center middle")
            UiColor(0, 0, 0, 0.55)
            UiImageBox("ui/common/box-solid-6.png", 260, 64, 6, 6)
            UiColor(r, g, b, 0.45 + 0.55 * pulse)
            UiImageBox("ui/common/box-outline-7.png", 260, 64, 6, 6)
            UiTranslate(0, -9)
            UiFont("bold.ttf", 30)
            UiColor(r, g, b)
            UiText(missile and "MISSILE" or "LOCK")
            UiTranslate(0, 25)
            UiFont("regular.ttf", 16)
            UiColor(1, 1, 1, 0.85)
            if missile then
                UiText(string.format("INCOMING  %d m", math.floor(threat.distance)))
            else
                UiText("RADAR LOCK")
            end
        UiPop()

        UiPush()
            UiTranslate(UiCenter(), UiMiddle())
            UiAlign("center middle")
            for i = 0, 23 do
                local angle = i / 24 * math.pi * 2
                UiPush()
                    UiTranslate(math.sin(angle) * marker_radius, -math.cos(angle) * marker_radius)
                    UiColor(r, g, b, 0.18)
                    UiRect(4, 4)
                UiPop()
            end

            local camera = GetCameraTransform()
            local direction = TransformToLocalPoint(camera, threat.source)
            local angle = math.atan2(direction[1], -direction[3])
            UiTranslate(math.sin(angle) * marker_radius, -math.cos(angle) * marker_radius)
            UiColor(r, g, b, 0.6 + 0.4 * pulse)
            UiImageBox("ui/common/box-solid-6.png", 20, 20, 6, 6)
            UiTranslate(0, 24)
            UiFont("bold.ttf", 14)
            UiText(string.format("%d m", math.floor(threat.distance)))
        UiPop()
    UiPop()
end
