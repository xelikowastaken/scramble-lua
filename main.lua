#version 2
#include "scripts/interaction.lua"
#include "scripts/threat_warning.lua"
#include "scripts/config.lua"
#include "scripts/utility.lua"
#include "scripts/keybinds.lua"
#include "scripts/settings_ui.lua"

local spawn_recorded = false
local nearby_prompt = 0
local next_prompt_check = 0
local settings_open = false

local function set_settings_open(open)
    settings_open = open
    if not open then settings_cancel() end
    SetBool("level.mod.ava.settings_open", open)
end

function client.init()
    settings_init()
    SetBool("level.mod.ava.settings_open", false)
end

function client.tick(dt)
    if PauseMenuButton("SCRAMBLE Settings") then
        set_settings_open(true)
    end
    if settings_open then
        local cancel = InputPressed("pause") or InputPressed("menu_cancel") or InputPressed("esc") or string.lower(InputLastPressedKey() or "") == "esc"
        local player = GetLocalPlayer()
        if not IsPlayerValid(player) or GetPlayerHealth(player) <= 0 then
            set_settings_open(false)
        elseif cancel and settings_capturing() then
            settings_cancel()
        elseif cancel then
            set_settings_open(false)
            SetPaused(false)
        else
            settings_tick()
        end
    end

    draw_flare_effects(dt)
    threat_tick(dt)
    local player = GetLocalPlayer()
    local interactive = GetBool("game.player.interactive") and IsPlayerValid(player) and GetPlayerHealth(player) > 0
    if not interactive or not can_use_nearby_aircraft_interaction(player) then
        nearby_prompt = 0
        next_prompt_check = 0
    elseif GetTime() >= next_prompt_check then
        nearby_prompt = nearby_aircraft_interaction(player)
        next_prompt_check = GetTime() + 0.08
    end

    if spawn_recorded or not interactive then return end

    local start = GetPlayerTransform(player).pos
    local spawn = start
    local nearest_distance = math.huge
    for _, location in ipairs(FindLocations("playerspawn", true)) do
        local position = GetLocationTransform(location).pos
        local distance = VecLength(VecSub(position, start))
        if distance < nearest_distance then
            spawn = position
            nearest_distance = distance
        end
    end

    SetString("level.mod.ava.compass_spawn", string.format("%.4f %.4f", spawn[1], spawn[3]))
    spawn_recorded = true
end

local function draw_settings()
    UiMakeInteractive()
    SetBool("game.disablepause", true)
    UiPush()
        UiColor(0, 0, 0, 0.8)
        UiRect(UiWidth(), UiHeight())
    UiPop()
    settings_draw(function() set_settings_open(false) end, IsMultiplayer() and not IsPlayerHost())
end

function client.draw()
    threat_draw()
    if settings_open then
        draw_settings()
        return
    end
    if nearby_prompt == 0 or not IsHandleValid(nearby_prompt) or not HasTag(nearby_prompt, "ava_near_interact") then return end
    local action = GetTagValue(nearby_prompt, "interact")
    if action == "" then return end
    if string.sub(action, 1, 4) == "loc@" then action = GetTranslatedStringByKey(string.sub(action, 5), action) end

    UiPush()
        UiTranslate(UiCenter(), UiMiddle() + 42)
        UiAlign("center middle")
        UiFont("regular.ttf", 22)
        UiTextShadow(0, 0, 0, 0.85, 2, 1)
        UiText("[[menu:interact;iconsize=24,24]]  " .. action)
    UiPop()
end

function client.handleCommand(cmd)
    if cmd == "quickload" then
        spawn_recorded = HasKey("level.mod.ava.compass_spawn")
        nearby_prompt = 0
        next_prompt_check = 0
    end
end
