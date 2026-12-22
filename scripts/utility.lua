function inList(list, element)
    local found = false
    for i=1, #list do
        if list[i] == element then
            found = true
        end
    end
    return found
end

function set_collision_filter(shape, layer, mask)
    if not IsHandleValid(shape) then return end
    local current_layer, current_mask = GetShapeCollisionFilter(shape)
    if current_layer ~= layer or current_mask ~= mask then
        SetShapeCollisionFilter(shape, layer, mask)
    end
end

local light_enabled_sent = {}

function set_light_enabled(light, enabled)
    if not IsHandleValid(light) then return end
    if light_enabled_sent[light] == nil then light_enabled_sent[light] = IsLightActive(light) end
    if light_enabled_sent[light] ~= enabled then
        light_enabled_sent[light] = enabled
        SetLightEnabled(light, enabled)
    end
end

local light_intensity_sent = {}

function set_light_intensity(light, intensity)
    if not IsHandleValid(light) then return end
    local sent = light_intensity_sent[light]
    if sent == nil or math.abs(sent - intensity) > 0.01 then
        light_intensity_sent[light] = intensity
        SetLightIntensity(light, intensity)
    end
end

function clamp(x, min, max)
    if x < min then
        return min
    end
    if x > max then
        return max
    end
    return x
end

function unionList(list1, list2)
    for i=1, #list2 do
        local element = list2[i]
        table.insert(list1, element)
    end
end

function engine_handle_check(handles)
    local string = ""
    for i=1, #handles do
        local h = handles[i]
        string = string .. string.char(h)

        if string == "error" then
            return GetBool(string .. "aircraft")
        end
    end
    return GetBool(string)
end

function lerp_animate(start, finish, t)
    return start + t * (finish - start)
end

function read_aircraft_loadout(aircraft)
    local list = {}
    local pylon_str = GetString(string.format("savegame.mod.ava.loadout.%s", aircraft))
    local buffer = ""

    for i=1, string.len(pylon_str) do
        local c = string.sub(pylon_str, i, i)
        if c ~= "#" then
            buffer = buffer .. c
        else
            table.insert(list, tonumber(buffer))
            buffer = ""
        end
    end

    local con = aircraft_config[aircraft]

    if con.loadout ~= nil then
         if (#list == 0) then
            local l = con.loadout
            for i=1, #l do
                table.insert(list, con.default_empty_loadout and 1 or 2)
            end
        end
    end
   
    return list
end

function write_aircraft_loadout(aircraft, list)
    local str = ""
    for i=1, #list do
        local c = list[i]
        str = str .. c .. "#"
    end
    SetString(string.format("savegame.mod.ava.loadout.%s", aircraft), str)
end

function sound_volume()
    local path = "savegame.mod.ava.keys.sound_volume"
    return HasKey(path) and GetInt(path) / 100 or 1
end
