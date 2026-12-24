#version 2

local crate_tag = "ava_ammo_crate"
local crate_settle_time = 1
local crate_blast_size = 3.5
local crate_pops = 5
local crate_pop_time = 2
local crate_pop_reach = 2.5

local crate_body = 0
local crate_shape
local crate_voxels
local crate_age = 0
local crate_center
local pending_pops = {}

local hint_distance = 6
local letter_gap = 1
local space_width = 9
local line_height = 24
local orange = {1, 0.72, 0.2}
local white = {1, 1, 1}
local red = {1, 0.3, 0.2}

local crate = 0
local hint_position
local letter_widths = {}

local function body_center(body)
    return TransformToParentPoint(GetBodyTransform(body), GetBodyCenterOfMass(body))
end

local function crate_damaged()
    if not IsHandleValid(crate_body) or not IsHandleValid(crate_shape) then return true end
    return GetShapeVoxelCount(crate_shape) < crate_voxels
end

local function blow_up_crate()
    for _, body in ipairs(FindBodies(crate_tag)) do RemoveTag(body, crate_tag) end
    crate_body = 0
    Explosion(crate_center, crate_blast_size)
    for index = 1, crate_pops do
        local angle = math.random() * 2 * math.pi
        local reach = math.random() * crate_pop_reach
        pending_pops[index] = {
            wait = (index - 0.5 + math.random() * 0.5) * crate_pop_time / crate_pops,
            position = VecAdd(crate_center, Vec(math.cos(angle) * reach, math.random() * 0.8, math.sin(angle) * reach)),
            size = 0.8 + math.random() * 0.8,
        }
    end
end

function server.init()
    crate_body = FindBody(crate_tag)
end

function server.tick(dt)
    for index = #pending_pops, 1, -1 do
        local pop = pending_pops[index]
        pop.wait = pop.wait - dt
        if pop.wait <= 0 then
            table.remove(pending_pops, index)
            Explosion(pop.position, pop.size)
        end
    end
    if crate_body <= 0 then return end

    if crate_voxels then
        if crate_damaged() then
            if IsHandleValid(crate_body) then crate_center = body_center(crate_body) end
            blow_up_crate()
            return
        end
    elseif not IsHandleValid(crate_body) then
        crate_body = 0
        return
    else
        crate_age = crate_age + dt
        if crate_age >= crate_settle_time then
            crate_shape = GetBodyShapes(crate_body)[1]
            crate_voxels = crate_shape and GetShapeVoxelCount(crate_shape)
        end
    end
    crate_center = body_center(crate_body)
end

function server.handleCommand(cmd)
    if cmd ~= "quickload" then return end

    crate_body = FindBody(crate_tag)
    crate_voxels = nil
    crate_age = 0
    pending_pops = {}
end

local function letter_width(letter)
    if letter == " " then return space_width end
    if not letter_widths[letter] then
        letter_widths[letter] = UiGetImageSize("MOD/ui/font/" .. letter:byte() .. ".png") + letter_gap
    end
    return letter_widths[letter]
end

local function draw_line(text, color)
    text = string.upper(text):gsub("[^%w ,%.%-]", "-")
    local width = -letter_gap
    for index = 1, #text do width = width + letter_width(text:sub(index, index)) end

    UiPush()
        UiTranslate(-width / 2, 0)
        UiAlign("left top")
        UiColor(color[1], color[2], color[3], 0.95)
        for index = 1, #text do
            local letter = text:sub(index, index)
            if letter ~= " " then UiImage("MOD/ui/font/" .. letter:byte() .. ".png") end
            UiTranslate(letter_width(letter), 0)
        end
    UiPop()
    UiTranslate(0, line_height)
end

local function rearm_hint()
    local key = GetString("savegame.mod.ava.keys.stop")
    if LastInputDevice() == 2 then key = "Y" end
    return "Park next to it, " .. (key ~= "" and "press " .. key .. " to " or "") .. "stop engine and rearm"
end

function client.tick()
    hint_position = nil
    if crate == 0 then crate = FindBody(crate_tag) end
    if crate <= 0 or not IsHandleValid(crate) or not HasTag(crate, crate_tag) then return end

    local player = GetLocalPlayer()
    if not IsPlayerValid(player) or GetPlayerHealth(player) <= 0 or GetPlayerVehicle(player) ~= 0 then return end
    local position = body_center(crate)
    if VecLength(VecSub(GetPlayerTransform(player).pos, position)) > hint_distance then return end
    hint_position = VecAdd(position, Vec(0, 1.7, 0))
end

function client.draw()
    if not hint_position or GetBool("level.mod.ava.settings_open") then return end
    local x, y, distance = UiWorldToPixel(hint_position)
    if distance <= 0 then return end

    UiPush()
        UiTranslate(x, y)
        draw_line("Ammo crate", orange)
        draw_line(rearm_hint(), white)
        draw_line("Explosive - do not damage", red)
    UiPop()
end

function client.handleCommand(cmd)
    if cmd == "quickload" then crate = 0 end
end
