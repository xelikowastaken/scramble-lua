function inList(list, element)
    local found = false
    for i=1, #list do
        if list[i] == element then
            found = true
        end
    end
    return found
end

local part_clock = 0
local filter_recheck = 0.25
local voxel_recheck = 0.1
local filter_sent = {}
local voxel_counts = {}

function advance_part_checks(dt)
    part_clock = part_clock + dt
end

local function next_part_check(shape, interval)
    return part_clock + interval * (0.6 + shape % 8 / 10)
end

function set_collision_filter(shape, layer, mask)
    local sent = filter_sent[shape]
    if sent and sent.layer == layer and sent.mask == mask and part_clock < sent.recheck then return end
    if not IsHandleValid(shape) then
        filter_sent[shape] = nil
        return
    end
    local current_layer, current_mask = GetShapeCollisionFilter(shape)
    if current_layer ~= layer or current_mask ~= mask then
        SetShapeCollisionFilter(shape, layer, mask)
    end
    if not sent then
        sent = {}
        filter_sent[shape] = sent
    end
    sent.layer, sent.mask, sent.recheck = layer, mask, next_part_check(shape, filter_recheck)
end

function part_voxels(shape)
    local known = voxel_counts[shape]
    if known and part_clock < known.recheck then return known.count end
    if not known then
        known = {}
        voxel_counts[shape] = known
    end
    known.count = IsHandleValid(shape) and GetShapeVoxelCount(shape) or 0
    known.recheck = next_part_check(shape, voxel_recheck)
    return known.count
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

local function volume_setting(code)
    local path = "savegame.mod.ava.keys." .. code
    return HasKey(path) and GetInt(path) / 100 or 1
end

function sound_volume(kind)
    return volume_setting("sound_volume") * volume_setting("sound_" .. kind)
end
