local default_fire_key = "mmb"
local default_switch_weapon_key = "x"

local helicopter_controls = {
	{title = "Altitude Up", reset = "lmb", code = "altitude_up", type = "bind"},
	{title = "Altitude Down", reset = "rmb", code = "altitude_down", type = "bind"},
	{title = "Pitch Forward", reset = "w", code = "pitch_forward_h", type = "bind"},
	{title = "Pitch Backward", reset = "s", code = "pitch_backward_h", type = "bind"},
	{title = "Roll Right", reset = "d", code = "roll_right_h", type = "bind"},
	{title = "Roll Left", reset = "a", code = "roll_left_h", type = "bind"},
	{title = "Yaw Right", reset = "c", code = "yaw_right_h", type = "bind"},
	{title = "Yaw Left", reset = "z", code = "yaw_left_h", type = "bind"},
}

local plane_controls = {
	{title = "Throttle Up", reset = "lmb", code = "throttle_up", type = "bind"},
	{title = "Throttle Down", reset = "rmb", code = "throttle_down", type = "bind"},
	{title = "Autopilot", reset = "p", code = "autopilot", type = "bind"},
	{title = "Airbrake", reset = "space", code = "brake", type = "bind"},
	{title = "Pitch Forward", reset = "w", code = "pitch_forward_p", type = "bind"},
	{title = "Pitch Backward", reset = "s", code = "pitch_backward_p", type = "bind"},
	{title = "Roll Right", reset = "d", code = "roll_right_p", type = "bind"},
	{title = "Roll Left", reset = "a", code = "roll_left_p", type = "bind"},
	{title = "Yaw Right", reset = "c", code = "yaw_right_p", type = "bind"},
	{title = "Yaw Left", reset = "z", code = "yaw_left_p", type = "bind"},
}

local function_controls = {
	{title = "Start Engines", reset = "lmb", code = "start", type = "bind"},
	{title = "Stop Engines", reset = "r", code = "stop", type = "bind"},
	{title = "Navigation Lights", reset = "n", code = "navigation", type = "bind"},
	{title = "Interior Lights", reset = "o", code = "interior", type = "bind"},
	{title = "Landing Lights", reset = "m", code = "landing", type = "bind"},
	{title = "HUD", reset = "u", code = "hud", type = "bind"},
	{title = "Hide Controls", reset = "i", code = "hide_controls", type = "bind"},
	{title = "Landing Gear", reset = "g", code = "gear", type = "bind"},
	{title = "Cargo Door", reset = "j", code = "ramp", type = "bind"},
	{title = "Hover Mode", reset = "h", code = "hover", type = "bind"},
	{title = "VTOL Mode", reset = "v", code = "vtol", type = "bind"},
	{title = "Cargo Hook", reset = "k", code = "hook", type = "bind"},
}
local weapon_controls = {
	{title = "Fire Weapon", reset = default_fire_key, code = "fire_wp", type = "bind"},
	{title = "Switch Weapon", reset = default_switch_weapon_key, code = "switch_wp", type = "bind"},
	{title = "Flares", reset = "f", code = "flare", type = "bind"},
	{title = "Infinite Ammo", reset = false, code = "infinite_ammo", type = "toggle", host = true},
}

local misc_controls = {
	{title = "UI Controls", reset = true, code = "ui_controls", type = "toggle"},
	{title = "UI Flight Display", reset = true, code = "ui_flight_display", type = "toggle"},
	{title = "UI Aircraft HUD", reset = true, code = "cockpit_hud", type = "toggle"},
	{title = "UI Flight Unit", reset = 1, code = "ui_flight_unit", type = "multi", choises = {"metric", "imperial"}, index = 1},
}
local sound_controls = {
	{title = "All Sounds", reset = 100, code = "sound_volume", type = "range", min = 0, max = 200, step = 10},
	{title = "Engines and Rotors", reset = 100, code = "sound_engines", type = "range", min = 0, max = 200, step = 10},
	{title = "Guns", reset = 100, code = "sound_guns", type = "range", min = 0, max = 200, step = 10},
	{title = "Missiles, Rockets and Bombs", reset = 100, code = "sound_missiles", type = "range", min = 0, max = 200, step = 10},
	{title = "Flares", reset = 100, code = "sound_flares", type = "range", min = 0, max = 200, step = 10},
	{title = "Gear, Doors and Rearming", reset = 100, code = "sound_mechanisms", type = "range", min = 0, max = 200, step = 10},
	{title = "Warnings and Lock Tones", reset = 100, code = "sound_warnings", type = "range", min = 0, max = 200, step = 10},
}
local controls_list = {
	{title = "Helicopter", data = helicopter_controls},
	{title = "Plane", data = plane_controls},
	{title = "Functions", data = function_controls},
	{title = "Weapons", data = weapon_controls},
	{title = "Sound", data = sound_controls, hint = "Each volume is multiplied by All Sounds. Only changes what you hear. Explosions use the game volume."},
	{title = "UI", data = misc_controls},
}

function check_null_keybinds()
	local migration_key = "savegame.mod.ava.fire_mmb_default"
	if not GetBool(migration_key) then
		local fire_bind = "savegame.mod.ava.keys.fire_wp"
		if GetString(fire_bind) == "1" then
			SetString(fire_bind, default_fire_key)
		end
		SetBool(migration_key, true)
	end

	local switch_migration_key = "savegame.mod.ava.switch_weapon_x_default"
	if not GetBool(switch_migration_key) then
		local switch_bind = "savegame.mod.ava.keys.switch_wp"
		if GetString(switch_bind) == "q" then
			SetString(switch_bind, default_switch_weapon_key)
		end
		SetBool(switch_migration_key, true)
	end

	for i=1, #controls_list do
		local list = controls_list[i]

		for k=1, #list.data do
			local row = list.data[k]

			if (not HasKey("savegame.mod.ava.keys." .. row.code)) then
				if row.type == "bind" then
					SetString("savegame.mod.ava.keys." .. row.code, row.reset)
				end

				if row.type == "toggle" then
					SetBool("savegame.mod.ava.keys." .. row.code, row.reset)
				end

				if row.type == "range" then
					SetInt("savegame.mod.ava.keys." .. row.code, row.reset)
				end

				if row.type == "multi" then
					SetString("savegame.mod.ava.keys." .. row.code, row.choises[row.reset])
				end
			end
		end
	end
end

function get_keybind_groups()
	return controls_list
end
