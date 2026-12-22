local tabs = {}
local tab_index = 1
local capture
local loadout_aircraft = {}
local host_locked = false

local panel_width = 760
local row_height = 46
local pylon_width = 130
local pylon_gap = 8

local function key_path(code)
	return "savegame.mod.ava.keys." .. code
end

function settings_changed()
	SetInt("savegame.mod.ava.settings_rev", GetInt("savegame.mod.ava.settings_rev") + 1)
end

local function attachment_label(name)
	local short, count = name:match("^([^_]+)_(%d+)")
	if not short then return string.upper(name) end
	return string.upper(short) .. " x" .. count
end

local function aircraft_title(name)
	local info = aircraft_config[name].info
	if info then return info.maker .. " " .. info.title end
	return string.upper(name)
end

local function current_loadout(name)
	local options = aircraft_config[name].loadout
	local list = read_aircraft_loadout(name)
	for i=1, #options do
		local value = list[i]
		if not value or value < 1 or value > #options[i] + 1 then list[i] = aircraft_config[name].default_empty_loadout and 1 or 2 end
	end
	for i=#list, #options + 1, -1 do
		list[i] = nil
	end
	return list
end

local function fill_loadout(name, value)
	local list = {}
	for i=1, #aircraft_config[name].loadout do
		list[i] = value
	end
	write_aircraft_loadout(name, list)
end

local function reset_group(group)
	for _, row in ipairs(group.data) do
		if not (row.host and host_locked) then
			if row.type == "bind" then SetString(key_path(row.code), row.reset) end
			if row.type == "toggle" then SetBool(key_path(row.code), row.reset) end
			if row.type == "multi" then SetString(key_path(row.code), row.choises[row.reset]) end
			if row.type == "range" then SetInt(key_path(row.code), row.reset) end
		end
	end
	settings_changed()
end

function settings_init()
	check_null_keybinds()
	for _, group in ipairs(get_keybind_groups()) do
		table.insert(tabs, group)
	end
	table.insert(tabs, {title = "Loadouts"})

	for _, name in ipairs(aircraft_order) do
		local config = aircraft_config[name]
		if config and config.loadout and not config.static_loadout then
			table.insert(loadout_aircraft, name)
		end
	end
end

function settings_capturing()
	return capture ~= nil
end

function settings_cancel()
	capture = nil
end

local mouse_buttons = {"lmb", "rmb", "mmb"}
local swallow_clicks = false

local function mouse_down()
	for _, name in ipairs(mouse_buttons) do
		if InputDown(name) then return true end
	end
	return false
end

local function bind_capture(key)
	SetString(key_path(capture.code), key)
	capture = nil
	swallow_clicks = true
	settings_changed()
end

local function button(clicked)
	if clicked and capture and capture.armed then
		bind_capture("lmb")
		return false
	end
	return clicked and not capture and not swallow_clicks
end

function settings_tick()
	if not capture then return end
	if capture.skip then
		capture.skip = false
		return
	end

	local key = string.lower(InputLastPressedKey() or "")
	if key == "esc" then
		capture = nil
		return
	end
	if key == "" and capture.armed then
		for _, name in ipairs(mouse_buttons) do
			if InputPressed(name) then key = name end
		end
	end
	if key ~= "" then
		bind_capture(key)
	end
end

local function capture_mouse()
	if swallow_clicks and not mouse_down() then
		swallow_clicks = false
	end
	if not capture then return end
	if not capture.armed then
		if not mouse_down() then capture.armed = true end
		return
	end
	for _, name in ipairs(mouse_buttons) do
		if InputPressed(name) then
			bind_capture(name)
			return
		end
	end
end

local function draw_header()
	UiPush()
		UiTranslate(UiCenter(), 80)
		UiAlign("center middle")
		UiFont("bold.ttf", 44)
		UiText("SCRAMBLE")
		UiTranslate(0, 42)
		UiFont("regular.ttf", 22)
		UiColor(1, 1, 1, 0.7)
		UiText("Multiplayer Combat Aircraft settings")
	UiPop()
end

local function draw_tabs()
	local width = 160
	local gap = 10
	local total = #tabs * width + (#tabs - 1) * gap

	UiPush()
		UiTranslate(UiCenter() - total / 2, 190)
		UiAlign("left middle")
		UiFont("bold.ttf", 22)
		for index, tab in ipairs(tabs) do
			UiPush()
				if index == tab_index then
					UiColor(1, 1, 0.5)
					UiButtonImageBox("ui/common/box-outline-fill-6.png", 6, 6, 1, 1, 0.5, 0.25)
				end
				if button(UiTextButton(tab.title, width, 44)) then
					tab_index = index
					capture = nil
				end
			UiPop()
			UiTranslate(width + gap, 0)
		end
	UiPop()
end

local function draw_hint(text)
	UiPush()
		UiTranslate(UiCenter(), 250)
		UiAlign("center middle")
		UiFont("regular.ttf", 20)
		UiColor(1, 1, 1, 0.6)
		UiText(text)
	UiPop()
end

local function control_value(row)
	if row.type == "bind" then
		if capture and capture.code == row.code then return "PRESS A KEY..." end
		return string.upper(GetString(key_path(row.code)))
	end
	if row.type == "toggle" then
		return GetBool(key_path(row.code)) and "ON" or "OFF"
	end
	return string.upper(GetString(key_path(row.code)))
end

local function activate_control(row)
	if row.type == "bind" then
		capture = {code = row.code, skip = true}
		return
	elseif row.type == "toggle" then
		SetBool(key_path(row.code), not GetBool(key_path(row.code)))
	elseif row.type == "multi" then
		local value = GetString(key_path(row.code))
		local next_index = 1
		for index, choice in ipairs(row.choises) do
			if choice == value then next_index = index % #row.choises + 1 end
		end
		SetString(key_path(row.code), row.choises[next_index])
	end
	settings_changed()
end

local function draw_range(row)
	local value = GetInt(key_path(row.code))
	local target = value
	if button(UiTextButton("-", 50, row_height - 12)) then target = value - row.step end
	UiPush()
		UiTranslate(110, (row_height - 12) / 2)
		UiAlign("center middle")
		UiText(value .. "%")
	UiPop()
	UiTranslate(170, 0)
	if button(UiTextButton("+", 50, row_height - 12)) then target = value + row.step end
	target = clamp(target, row.min, row.max)
	if target ~= value then
		SetInt(key_path(row.code), target)
		settings_changed()
	end
end

local function draw_controls(group)
	draw_hint(group.hint or "Click a control and press a new key. Esc cancels. Gamepad uses a fixed layout.")

	UiPush()
		UiTranslate(UiCenter() - panel_width / 2, 300)
		for _, row in ipairs(group.data) do
			local locked = row.host and host_locked
			UiPush()
				UiColor(0, 0, 0, 0.35)
				UiImageBox("ui/common/box-solid-6.png", panel_width, row_height - 6, 6, 6)
			UiPop()

			UiPush()
				UiTranslate(16, (row_height - 6) / 2)
				UiAlign("left middle")
				UiFont("regular.ttf", 22)
				if locked then UiColor(1, 1, 1, 0.45) end
				UiText(locked and row.title .. " (host only)" or row.title)
			UiPop()

			UiPush()
				UiTranslate(panel_width - 226, 3)
				UiAlign("left top")
				UiFont("bold.ttf", 20)
				if capture and capture.code == row.code then UiColor(1, 1, 0.5) end
				if locked then
					UiColor(1, 1, 1, 0.45)
				end
				if row.type == "range" then
					draw_range(row)
				elseif button(UiTextButton(control_value(row), 220, row_height - 12)) and not locked then
					activate_control(row)
				end
			UiPop()

			UiTranslate(0, row_height)
		end
	UiPop()
end

local function draw_loadouts()
	if host_locked then
		draw_hint("Only the host can change loadouts in multiplayer.")
	else
		draw_hint("Click a pylon to change its store. The host's loadout is used in multiplayer; changes apply to newly spawned aircraft.")
	end

	UiPush()
		UiTranslate(110, 300)
		UiFont("bold.ttf", 17)
		for _, name in ipairs(loadout_aircraft) do
			local options = aircraft_config[name].loadout
			local list = current_loadout(name)

			UiPush()
				UiTranslate(0, (row_height - 6) / 2)
				UiAlign("left middle")
				UiFont("regular.ttf", 22)
				UiText(aircraft_title(name))
			UiPop()

			UiPush()
				UiTranslate(300, 3)
				UiAlign("left top")
				for pylon=1, #options do
					local value = list[pylon]
					local label = value <= 1 and "EMPTY" or attachment_label(options[pylon][value - 1])
					UiPush()
						if value <= 1 or host_locked then UiColor(1, 1, 1, 0.45) end
						if button(UiTextButton(label, pylon_width, row_height - 12)) and not host_locked then
							list[pylon] = value % (#options[pylon] + 1) + 1
							write_aircraft_loadout(name, list)
						end
					UiPop()
					UiTranslate(pylon_width + pylon_gap, 0)
				end

				UiTranslate(12, 0)
				if button(UiTextButton("FULL", 80, row_height - 12)) and not host_locked then fill_loadout(name, 2) end
				UiTranslate(88, 0)
				if button(UiTextButton("EMPTY", 80, row_height - 12)) and not host_locked then fill_loadout(name, 1) end
			UiPop()

			UiTranslate(0, row_height)
		end
	UiPop()
end

local function draw_footer(on_close)
	local tab = tabs[tab_index]

	UiPush()
		UiTranslate(UiCenter(), 1000)
		UiAlign("center middle")
		UiFont("bold.ttf", 24)
		UiPush()
			UiTranslate(-120, 0)
			if not tab.data and host_locked then
				UiColor(1, 1, 1, 0.45)
			end
			if button(UiTextButton(tab.data and "Reset tab" or "Reset loadouts", 220, 48)) then
				capture = nil
				if tab.data then
					reset_group(tab)
				elseif not host_locked then
					for _, name in ipairs(loadout_aircraft) do fill_loadout(name, aircraft_config[name].default_empty_loadout and 1 or 2) end
				end
			end
		UiPop()
		UiPush()
			UiTranslate(120, 0)
			if button(UiTextButton("Close", 220, 48)) then
				capture = nil
				on_close()
			end
		UiPop()
	UiPop()
end

function settings_draw(on_close, locked)
	host_locked = locked or false
	capture_mouse()
	UiPush()
		UiColor(1, 1, 1)
		UiButtonHoverColor(1, 1, 0.5, 1)
		UiButtonImageBox("ui/common/box-outline-6.png", 6, 6)

		draw_header()
		draw_tabs()

		local tab = tabs[tab_index]
		if tab.data then
			draw_controls(tab)
		else
			draw_loadouts()
		end

		draw_footer(on_close)
	UiPop()
end
