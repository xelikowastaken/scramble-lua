local degree = 17
local cell = 4
local ladder_limit = 105
local compass_reach = 120
local compass_names = {[0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW"}

local white = {1, 1, 1}
local orange = {1, 0.72, 0.2}
local red = {1, 0.25, 0.15}

local nose_mark = {
    "###.....###",
    "...##.##...",
    ".....#.....",
}
local climb_mark = {
    "..#..",
    ".###.",
    "#####",
}
local sink_mark = {
    "#####",
    ".###.",
    "..#..",
}
local gun_cue = {
    ".....#.....",
    ".....#.....",
    ".....#.....",
    "...........",
    "...........",
    "###..#..###",
    "...........",
    "...........",
    ".....#.....",
    ".....#.....",
    ".....#.....",
}
local rocket_cue = {
    "...#####...",
    ".##.....##.",
    ".#.......#.",
    "#.........#",
    "#.........#",
    "#....#....#",
    "#.........#",
    "#.........#",
    ".#.......#.",
    ".##.....##.",
    "...#####...",
}
local seeker_cue = {
    "####.....####",
    "#...........#",
    "#...........#",
    "#...........#",
    ".............",
    ".............",
    "......#......",
    ".............",
    ".............",
    "#...........#",
    "#...........#",
    "#...........#",
    "####.....####",
}
local lock_cue = {
    "###...###",
    "#.......#",
    "#.......#",
    ".........",
    "....#....",
    ".........",
    "#.......#",
    "#.......#",
    "###...###",
}

local corner_cues = {
    {-1, -1, {"###", "#..", "#.."}},
    {1, -1, {"###", "..#", "..#"}},
    {-1, 1, {"#..", "#..", "###"}},
    {1, 1, {"..#", "..#", "###"}},
}

local glyphs = {
    ["0"] = {"###", "#.#", "#.#", "#.#", "###"},
    ["1"] = {".#.", "##.", ".#.", ".#.", "###"},
    ["2"] = {"###", "..#", "###", "#..", "###"},
    ["3"] = {"###", "..#", ".##", "..#", "###"},
    ["4"] = {"#.#", "#.#", "###", "..#", "..#"},
    ["5"] = {"###", "#..", "###", "..#", "###"},
    ["6"] = {"###", "#..", "###", "#.#", "###"},
    ["7"] = {"###", "..#", "..#", ".#.", ".#."},
    ["8"] = {"###", "#.#", "###", "#.#", "###"},
    ["9"] = {"###", "#.#", "###", "..#", "###"},
    ["-"] = {"...", "...", "###", "...", "..."},
    ["/"] = {"..#", "..#", ".#.", "#..", "#.."},
    [" "] = {"..", "..", "..", "..", ".."},
    ["K"] = {"#.#", "#.#", "##.", "#.#", "#.#"},
    ["M"] = {"#...#", "##.##", "#.#.#", "#...#", "#...#"},
    ["H"] = {"#.#", "#.#", "###", "#.#", "#.#"},
    ["P"] = {"###", "#.#", "###", "#..", "#.."},
    ["F"] = {"###", "#..", "##.", "#..", "#.."},
    ["T"] = {"###", ".#.", ".#.", ".#.", ".#."},
    ["A"] = {".#.", "#.#", "###", "#.#", "#.#"},
    ["C"] = {"###", "#..", "#..", "#..", "###"},
    ["D"] = {"##.", "#.#", "#.#", "#.#", "##."},
    ["E"] = {"###", "#..", "##.", "#..", "###"},
    ["G"] = {"###", "#..", "#.#", "#.#", "###"},
    ["I"] = {"###", ".#.", ".#.", ".#.", "###"},
    ["L"] = {"#..", "#..", "#..", "#..", "###"},
    ["N"] = {"#..#", "##.#", "#.##", "#..#", "#..#"},
    ["O"] = {"###", "#.#", "#.#", "#.#", "###"},
    ["R"] = {"##.", "#.#", "##.", "#.#", "#.#"},
    ["S"] = {"###", "#..", "###", "..#", "###"},
    ["U"] = {"#.#", "#.#", "#.#", "#.#", "###"},
    ["V"] = {"#.#", "#.#", "#.#", "#.#", ".#."},
    ["W"] = {"#...#", "#...#", "#.#.#", "##.##", "#...#"},
    ["%"] = {"#.#", "..#", ".#.", "#..", "#.#"},
    ["<"] = {"..#", ".#.", "#..", ".#.", "..#"},
    [">"] = {"#..", ".#.", "..#", ".#.", "#.."},
    ["B"] = {"##.", "#.#", "##.", "#.#", "##."},
    ["J"] = {"..#", "..#", "..#", "#.#", "###"},
    ["Q"] = {"###", "#.#", "#.#", "###", "..#"},
    ["X"] = {"#.#", "#.#", ".#.", "#.#", "#.#"},
    ["Y"] = {"#.#", "#.#", ".#.", ".#.", ".#."},
    ["Z"] = {"###", "..#", ".#.", "#..", "###"},
    ["+"] = {"...", ".#.", "###", ".#.", "..."},
    ["."] = {".", ".", ".", ".", "#"},
    [","] = {"..", "..", "..", ".#", "#."},
    ["'"] = {"#", "#", ".", ".", "."},
    [";"] = {".#", "..", ".#", ".#", "#."},
    ["="] = {"...", "###", "...", "###", "..."},
    ["["] = {"##", "#.", "#.", "#.", "##"},
    ["]"] = {"##", ".#", ".#", ".#", "##"},
    ["`"] = {"#.", ".#", "..", "..", ".."},
}

local hud_setting = "savegame.mod.ava.keys.cockpit_hud"
local hint_cell = 3
local fade = 1
local facing_nose = true

local function draw_blocks(column, row, count, color)
    UiPush()
        UiAlign("left top")
        UiTranslate(column * cell, row * cell)
        UiPush()
            UiTranslate(2, 2)
            UiColor(0, 0, 0, 0.35 * fade)
            UiRect(count * cell, cell)
        UiPop()
        UiColor(color[1], color[2], color[3], 0.95 * fade)
        UiRect(count * cell, cell)
    UiPop()
end

local function draw_sprite(rows, color)
    for index, row in ipairs(rows) do
        local from = 1
        while true do
            local first, last = row:find("#+", from)
            if not first then break end
            draw_blocks(first - 1 - #row / 2, index - 1 - #rows / 2, last - first + 1, color)
            from = last + 1
        end
    end
end

local function draw_stairs(x1, y1, x2, y2)
    local steps = math.max(math.floor(math.max(math.abs(x2 - x1), math.abs(y2 - y1)) / cell + 0.5), 1)
    local start, row, count
    for index = 0, steps do
        local column = math.floor((x1 + (x2 - x1) * index / steps) / cell + 0.5)
        local line = math.floor((y1 + (y2 - y1) * index / steps) / cell + 0.5)
        if line == row and column == start + count then
            count = count + 1
        elseif line ~= row or column ~= start + count - 1 then
            if row then draw_blocks(start, row, count, white) end
            start, row, count = column, line, 1
        end
    end
    draw_blocks(start, row, count, white)
end

local function draw_digits(text, scale, color)
    local rows = {"", "", "", "", ""}
    for index = 1, #text do
        local glyph = glyphs[text:sub(index, index)]
        for line = 1, #rows do
            rows[line] = rows[line] .. (index > 1 and "." or "") .. glyph[line]
        end
    end
    UiPush()
        UiScale(scale)
        draw_sprite(rows, color)
    UiPop()
end

local function hud_point(direction)
    local view = TransformToLocalVec(aircraft.transform, direction)
    if view[3] > -0.2 then return end
    return math.deg(math.atan2(view[1], -view[3])) * degree, -math.deg(math.atan2(view[2], -view[3])) * degree
end

local function draw_horizon(nose)
    local heading = math.atan2(nose[1], -nose[3])
    local pitch = math.deg(math.asin(clamp(nose[2], -1, 1)))
    if math.abs(pitch) > 70 then return end

    local nearest = math.floor(pitch / 10 + 0.5) * 10
    for angle = nearest - 10, nearest + 10, 10 do
        local elevation = math.rad(angle)
        local width = math.rad(angle == 0 and 5.5 or 3)
        local points = {}
        for index, side in ipairs({-1, 1}) do
            local bearing = heading + side * width
            local x, y = hud_point(Vec(math.sin(bearing) * math.cos(elevation), math.sin(elevation), -math.cos(bearing) * math.cos(elevation)))
            if x then points[index] = {x, y} end
        end
        local left, right = points[1], points[2]
        if left and right and math.max(math.abs(left[2]), math.abs(right[2])) < ladder_limit then
            local share = angle == 0 and 0.32 or 0.2
            local dx, dy = (right[1] - left[1]) * share, (right[2] - left[2]) * share
            draw_stairs(left[1], left[2], left[1] + dx, left[2] + dy)
            draw_stairs(right[1] - dx, right[2] - dy, right[1], right[2])
        end
    end
end

local function draw_flight_data(span)
    local speed = math.floor(aircraft.speed * (metric and 3.6 or 2.237) + 0.5)
    local altitude = math.floor(aircraft.altitude / (metric and 1 or 0.3048) + 0.5)
    local climb = aircraft.velocity[2]

    UiPush()
        UiTranslate(-span, 0)
        draw_digits(tostring(speed), 1, white)
        UiTranslate(0, 20)
        draw_digits(metric and "KM/H" or "MPH", 0.5, white)
    UiPop()
    UiPush()
        UiTranslate(span, 0)
        draw_digits(tostring(altitude), 1, white)
        if climb > 1 then
            UiTranslate(0, -24)
            draw_sprite(climb_mark, white)
            UiTranslate(0, 24)
        end
        UiTranslate(0, 20)
        draw_digits(metric and "M" or "FT", 0.5, white)
        if climb < -1 then
            UiTranslate(0, 16)
            draw_sprite(sink_mark, climb < -6 and red or white)
        end
    UiPop()
end

local function draw_compass()
    local yaw = aircraft.euler[2]
    for bearing = 0, 350, 5 do
        local offset = ((bearing + yaw + 180) % 360 - 180) * 4
        if math.abs(offset) <= compass_reach and (compass_names[bearing] or bearing % 10 == 0 and bearing % 45 ~= 5 and bearing % 45 ~= 40) then
            UiPush()
                UiTranslate(offset, -150)
                if compass_names[bearing] then
                    draw_digits(compass_names[bearing], 0.75, white)
                else
                    draw_sprite({"#"}, white)
                end
            UiPop()
        end
    end
    UiPush()
        UiTranslate(0, -133)
        UiScale(0.5)
        draw_sprite(climb_mark, white)
    UiPop()

    if aircraft.hover then
        UiPush()
            UiTranslate(0, -114)
            draw_digits("HOVER", 0.5, orange)
        UiPop()
    end

    local spawn = spawn_direction(yaw)
    if not spawn then return end
    local label = "SPAWN"
    if math.abs(spawn * 4) > compass_reach then label = spawn < 0 and "< SPAWN" or "SPAWN >" end
    UiPush()
        UiTranslate(clamp(spawn * 4, -compass_reach, compass_reach), -168)
        draw_digits(label, 0.5, orange)
    UiPop()
end

local function draw_reading(x, y, value, label, warning)
    UiPush()
        UiTranslate(x, y)
        draw_digits(value, 0.75, warning and red or white)
        UiTranslate(0, 16)
        draw_digits(label, 0.5, white)
    UiPop()
end

local function draw_systems(x, y, gear_x, gear_y)
    local fuel = aircraft.fuel or 1
    local throttle_x, throttle_y = x + gear_x, y + gear_y
    draw_reading(-x, y, math.ceil(fuel * 100) .. "%", "FUEL", fuel < 0.15)
    if flare_hud then
        draw_reading(x, y, flare_hud < 0 and "INF" or string.format("%.0f", flare_hud), "FLARES", flare_hud == 0)
    end
    if hasLandingGear then
        if flare_hud then x, y = x + gear_x, y + gear_y end
        draw_reading(x, y, gear_up and "UP" or "DOWN", "GEAR")
    end
    if param.type == "plane" or hasVTOL and vtolDone ~= 0 then
        draw_reading(-throttle_x, throttle_y, math.ceil((accelerationDelta or 0) * 100) .. "%", "THROTTLE")
    end
end

local function draw_flight_hud(camera, nose)
    local facing = VecDot(TransformToParentVec(camera, Vec(0, 0, -1)), nose)
    fade = clamp((facing - 0.64) / 0.2, 0, 1)
    if fade <= 0 then return end

    local tilt = math.rad(4)
    local above = TransformToParentVec(aircraft.transform, Vec(0, math.sin(tilt), -math.cos(tilt)))
    local x, y, distance = UiWorldToPixel(VecAdd(camera.pos, VecScale(nose, 500)))
    local above_x, above_y, above_distance = UiWorldToPixel(VecAdd(camera.pos, VecScale(above, 500)))
    if distance <= 0 or above_distance <= 0 then return end

    local dx, dy = above_x - x, above_y - y
    UiPush()
        UiTranslate(x, y)
        UiRotate(math.deg(math.atan2(-dx, -dy)))
        UiScale(clamp(math.sqrt(dx * dx + dy * dy) / (4 * degree), 0.5, 3))
        draw_horizon(nose)
        if weapon_type == "none" or not hasWeapons then draw_sprite(nose_mark, white) end
        draw_flight_data(138)
        draw_systems(138, 60, 0, 40)
        draw_compass()
    UiPop()
end

local function draw_flight_strip()
    fade = 1
    UiPush()
        UiTranslate(UiCenter(), 44)
        draw_flight_data(190)
        draw_systems(280, 4, 80, 0)
        UiTranslate(0, 150)
        draw_compass()
    UiPop()
end

local function draw_seek_cue()
    local x, y, distance = UiWorldToPixel(target_point(missile_seek_hud))
    if distance <= 0 then return end

    fade = 1
    local spread = 12 + 28 * (1 - missile_seek_progress)
    UiPush()
        UiTranslate(x, y)
        for _, corner in ipairs(corner_cues) do
            UiPush()
                UiTranslate(corner[1] * spread, corner[2] * spread)
                draw_sprite(corner[3], orange)
            UiPop()
        end
    UiPop()
end

local function draw_weapon_cue()
    local locked = weapon_type == "missile" and missile_lock_hud and IsHandleValid(missile_lock_hud)
    if weapon_type == "missile" and not locked and missile_seek_hud and IsHandleValid(missile_seek_hud) then
        draw_seek_cue()
        return
    end

    local cue = locked and lock_cue or weapon_type == "missile" and seeker_cue
        or (weapon_type == "rocket" or weapon_type == "bomb") and rocket_cue
        or (weapon_type == "cannon" or weapon_type == "turret") and gun_cue
    if not cue then return end

    fade = 1
    local x, y, distance = UiWorldToPixel(locked and target_point(missile_lock_hud) or weapon_reticle_positions)
    if distance <= 0 then return end

    UiPush()
        UiTranslate(x, y)
        draw_sprite(cue, locked and red or orange)
        if locked and missile_lock_distance then
            UiTranslate(0, 32)
            draw_digits(math.floor(missile_lock_distance / (metric and 1 or 0.3048)) .. (metric and " M" or " FT"), 0.75, white)
        end
    UiPop()
end

local cabin_view_distance = 3

local function outside_view()
    local driver = TransformToParentPoint(GetVehicleTransform(aircraft.vehicle), GetVehicleDriverPos(aircraft.vehicle))
    return VecLength(VecSub(GetCameraTransform().pos, driver)) > cabin_view_distance
end

function aircraft_hud_tick()
    if not hud_key or hud_key == "" or not InputPressed(hud_key) then return end
    if GetBool("level.mod.ava.settings_open") then return end
    if not shared.flight.startup then return end
    SetBool(hud_setting, not GetBool(hud_setting))
end

function aircraft_hud_visible()
    return aircraft.startup and GetBool(hud_setting)
end

local function hint_width(text)
    local width = 0
    for index = 1, #text do
        local glyph = glyphs[text:sub(index, index)] or glyphs["-"]
        width = width + (#glyph[1] + 1) * hint_cell
    end
    return width - hint_cell
end

local function draw_hint(text, color)
    UiPush()
        UiAlign("left top")
        UiColor(color[1], color[2], color[3], 0.95)
        for index = 1, #text do
            local letter = text:sub(index, index)
            if not glyphs[letter] then letter = "-" end
            if letter ~= " " then UiImage("MOD/ui/font/" .. letter:byte() .. ".png") end
            UiTranslate((#glyphs[letter][1] + 1) * hint_cell, 0)
        end
    UiPop()
end

function aircraft_weapon_ui()
    local weapon = weapons_data[weapon_selected]
    local title
    if weapon then
        title = string.upper(weapon.title)
    elseif aircraft.startup and (weapon_selected == "none" or weapon_selected == "") then
        title = "WEAPONS SAFE - " .. control_label("switch_weapon_key")
    else
        return
    end

    fade = 1
    UiPush()
        UiTranslate(UiCenter(), UiHeight() - 48)
        UiPush()
            UiTranslate(-hint_width(title) / 2, 0)
            draw_hint(title, white)
        UiPop()
        if weapon then
            UiTranslate(0, -20)
            draw_digits(infinite_ammo and "INF" or string.format("%.0f", weapon.ammo), 1, not infinite_ammo and weapon.ammo <= 0 and red or orange)
        end
    UiPop()
end

local rearm_labels = {full = "AMMO FULL", wait = "REARM - ENGINE STOPPING"}

function aircraft_rearm_ui(state)
    if not state or not GetBool(hud_setting) then return end
    local text = rearm_labels[state]
    if state == "engine" then text = "PRESS " .. control_label("stop_key") .. " TO STOP ENGINE AND REARM" end
    text = text or string.format("REARM %d%%", state)
    fade = 1
    UiPush()
        UiTranslate(UiCenter() - hint_width(text) / 2, UiHeight() - 108)
        draw_hint(text, state == "full" and white or orange)
    UiPop()
end

function aircraft_hints_ui(groups)
    local row_height, group_gap, column_gap, margin = 23, 12, 14, 24
    local label_width, rows, gaps = 0, 0, -1
    for _, group in ipairs(groups) do
        if #group > 0 then gaps = gaps + 1 end
        for _, row in ipairs(group) do
            label_width = math.max(label_width, hint_width(string.upper(row[2])))
            rows = rows + 1
        end
    end
    if rows == 0 then return end

    UiPush()
        UiTranslate(UiWidth() - margin, UiHeight() - margin)
        if outside_view() then UiScale(0.85) end
        UiTranslate(-label_width, -rows * row_height - gaps * group_gap)
        for _, group in ipairs(groups) do
            for _, row in ipairs(group) do
                UiPush()
                    UiTranslate(-column_gap - hint_width(row[1]), 0)
                    draw_hint(row[1], orange)
                UiPop()
                draw_hint(string.upper(row[2]), white)
                UiTranslate(0, row_height)
            end
            if #group > 0 then UiTranslate(0, group_gap) end
        end
    UiPop()
end

local function looking_ahead()
    if outside_view() then return false end
    local view = TransformToParentVec(GetCameraTransform(), Vec(0, 0, -1))
    local facing = VecDot(view, TransformToParentVec(aircraft.transform, Vec(0, 0, -1)))
    facing_nose = facing > (facing_nose and 0.7 or 0.78)
    return facing_nose
end

function aircraft_hud_ui()
    if not outside_view() then
        draw_flight_hud(GetCameraTransform(), TransformToParentVec(aircraft.transform, Vec(0, 0, -1)))
    end
    if not looking_ahead() and GetBool("savegame.mod.ava.keys.ui_flight_display") then draw_flight_strip() end
    if hasWeapons then draw_weapon_cue() end
end

function aircraft_warnings_ui(warnings)
    fade = 1
    UiPush()
        UiTranslate(UiCenter(), 116)
        for _, warning in ipairs(warnings) do
            local lit = warning.text == "autopilot" or GetTime() % 0.5 < 0.3
            draw_digits(string.upper(warning.text), 0.9, lit and warning.colour or white)
            UiTranslate(0, 28)
        end
    UiPop()
end
