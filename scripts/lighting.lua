local beacon_intensity = 4

function lighting_init()
    lightsFound = FindBodies("light")
    lightArray = {}

    navigation_state = true
    landing_state = false
    interior_state = true
    startupOnce = false

    navigationBlinkDelayOn = 1
    navigationBlinkDelayOff = 0.1

    landingLightsJoints = {}

    local greenColour = Vec(0, 1, 0)
    local redColour = Vec(1, 0, 0)
    local whiteColour = Vec(1.0, 1.0, 0.73)
    local orangeColour = Vec(1.0, 0.84, 0.45)

    timeSin = 0
    landingOrder = 0
    landingStageBool = false

    nav_selected = 1

    for i=1, #lightsFound do
        local light = lightsFound[i]
        local shape = GetBodyShapes(light)[1]
        local l = GetShapeLights(shape)
        local joi = GetShapeJoints(shape)[1]
        local typ = GetTagValue(light, "light") 
        local blinkDelay = navigationBlinkDelayOn
        local blinkOff = navigationBlinkDelayOff
        local shapes = GetBodyShapes(light)

        for j=1, #l do
            local lit = l[j]
            if HasTag(light, "red") then
                SetLightColor(lit, redColour[1], redColour[2], redColour[3])    
            end
            if HasTag(light, "green") then
                SetLightColor(lit, greenColour[1], greenColour[2], greenColour[3])    
            end
            if HasTag(light, "white") then
                SetLightColor(lit, whiteColour[1], whiteColour[2], whiteColour[3])    
            end
            if HasTag(light, "orange") then
                SetLightColor(lit, orangeColour[1], orangeColour[2], orangeColour[3])    
            end
        end    
        if (typ == "navigation") then
            hasNavigationLights = true
        end
        if (typ == "interior") then
            hasInteriorLights = true
        end
        if (typ == "interior") then
            SetTag(light, "static")
            SetProperty(joi, "rotstrength", 1000)

            for j=1, #l do
                local lit = l[j]
                set_light_intensity(lit, 0.2)
            end
        end

        if (typ == "landing") then
            local min, max = GetJointLimits(joi)

            if not (min == 0 and max == 0) then
                table.insert(landingLightsJoints, joi)
                landingStageBool = true
            end

            SetTag(light, "static")
            hasLandingLights = true
        end
        
        if (typ == "strobe") or (typ == "navigation") then
            for j=1, #l do
                set_light_intensity(l[j], beacon_intensity)
            end
            SetTag(light, "blink")
            if HasTag(light, "blink") then
                local tag =  GetTagValue(light, "blink")
                if not (tag == "") then
                    blinkDelay = tonumber(tag)
                end
            end 
       
            if HasTag(light, "pulse") then
                local tag =  GetTagValue(light, "pulse")
                if not (tag == "") then
                    blinkDelay = tonumber(tag)
                end
            end
            SetProperty(joi, "rotstrength", 1000)
        end
        lightArray[#lightArray+1] = {body = light, type = typ, handles = l, blinkDelay = blinkDelay, blinkTimer = 0, blinkOff = blinkOff, on = false, blinkAmount = 0, shapes = GetBodyShapes(light)}
    end
end

local beacon_colours = {
    red = {1, 0.08, 0.05},
    green = {0.1, 1, 0.15},
    white = {1, 1, 0.8},
}
local beacons

local function find_beacons()
    beacons = {}
    for _, body in ipairs(FindBodies("light")) do
        local kind = GetTagValue(body, "light")
        if kind == "navigation" or kind == "strobe" then
            local colour = HasTag(body, "red") and "red" or HasTag(body, "green") and "green" or "white"
            for _, shape in ipairs(GetBodyShapes(body)) do
                for _, light in ipairs(GetShapeLights(shape)) do
                    beacons[#beacons + 1] = {light = light, colour = beacon_colours[colour]}
                end
            end
        end
    end
end

function draw_beacon_glow()
    if not beacons then find_beacons() end
    local camera = GetCameraTransform().pos
    for i=1, #beacons do
        local beacon = beacons[i]
        if IsHandleValid(beacon.light) and IsLightActive(beacon.light) then
            local position = GetLightTransform(beacon.light).pos
            local radius = clamp(VecLength(VecSub(camera, position)) * 0.003, 0.08, 0.9)
            local colour = beacon.colour
            ParticleReset()
            ParticleTile(5)
            ParticleColor(colour[1], colour[2], colour[3])
            ParticleRadius(radius)
            ParticleAlpha(0.6, 0)
            ParticleEmissive(4, 0)
            ParticleCollide(0)
            SpawnParticle(position, Vec(), 0.05)
        end
    end
end

local typed_lights = {navigation = true, strobe = true, landing = true, interior = true}

function lighting_tick()
    if (aircraft.inside) then

        if pilot_input_pressed(navigationlight_key) and hasNavigationLights then
            if nav_selected < 3 then
                nav_selected = nav_selected + 1
            else
                nav_selected = 1
            end

            for i=1, #lightArray do
                local light = lightArray[i]
                if light.type == "navigation" and nav_selected == 2 then
                    RemoveTag(light.body, "blink")
                    SetTag(light.body, "static")
                end

                if light.type == "navigation" and nav_selected == 1 then
                    RemoveTag(light.body, "static")
                    SetTag(light.body, "blink")
                end
            end

            if nav_selected == 3 then
                navigation_state = false
            else
                navigation_state = true
            end
            
        end

        if pilot_input_pressed(landinglight_key) and hasLandingLights and aircraft.startup then
            if landingStageBool then
                if landingOrder < 2 then
                    landingOrder = landingOrder + 1
                else
                    landingOrder = 0
                end
                landing_state = not (landingOrder == 0)
            else
                landing_state = not landing_state
            end
        end

        if pilot_input_pressed(interiorlight_key) and hasInteriorLights then
            interior_state = not interior_state
        end
    end

    for i=1, #landingLightsJoints do
        local joint = landingLightsJoints[i]

        if landingOrder < 2 then
            SetJointMotor(joint, 1)
        else
            SetJointMotor(joint, -1)
        end
    end

    for i=1, #lightArray do
        local light = lightArray[i] 

        for i=1, #light.shapes do
            local s = light.shapes[i]
            set_collision_filter(s, 4, 4)
        end
        
        if(aircraft.engines.working > 0 and not aircraft.crashed) then
            if not startupOnce then
                interior_state = true
                startupOnce = true
            end
            if HasTag(light.body, "blink") then
                if not light.on then
                    if light.blinkTimer < light.blinkDelay then
                        light.blinkTimer = light.blinkTimer + delta
                    else
                        light.blinkTimer = 0
                        light.on = true
                    end
                else
                    if light.blinkTimer < navigationBlinkDelayOff then
                        light.blinkTimer = light.blinkTimer + delta
                    else
                        light.blinkTimer = 0
                        light.on = false
                    end
                end
            end
            if HasTag(light.body, "pulse") then
                timeSin = timeSin + delta
                light.on = true
                for i=1, #light.handles do
                    local h = light.handles[i]
                    set_light_intensity(h, math.sin(timeSin) * 0.8)
                end
            end
            if HasTag(light.body, "static") then
                light.on = true
                if not typed_lights[light.type] then
                    for i=1, #light.handles do
                        local h = light.handles[i]
                        set_light_enabled(h, (aircraft.engines.working > 0))
                    end
                end
            end
            if (light.type == "navigation" or light.type == "strobe") then
                for i=1, #light.handles do
                    local h = light.handles[i]
                    set_light_enabled(h, light.on and navigation_state)
                end
            end
            if (light.type == "landing") then
                for i=1, #light.handles do
                    local h = light.handles[i]
                    set_light_enabled(h, light.on and landing_state)
                end
            end
            if (light.type == "interior") then
                for i=1, #light.handles do
                    local h = light.handles[i]
                    if light.on and interior_state then
                        set_light_enabled(h, true)
                        set_light_intensity(h, aircraft.engines.working)
                    else
                        set_light_enabled(h, false)
                    end
                end
            end
        else    
            for i=1, #light.handles do
                local h = light.handles[i]
                set_light_enabled(h, false)
            end
        end
    end
end
