#include "keybinds.lua"

local compass_right = {"N", "NE", "E", "SE", "S", "SW"}
local compass_left = {"N", "NW", "W", "SW", "S", "SE"}
local instrument_lerp = 0
local lerp_finish = 0
local blink_t = 0
local warning_loop

emergency_states = {}

metric = GetString("savegame.mod.ava.keys.ui_flight_unit") == "metric"

local gamepad_labels = {
	throttle_key = "RT", throttledown_key = "LT", brake_key = "A", start_key = "Y",
	fire_key = "B", switch_weapon_key = "DPAD LEFT", hover_key = "DPAD RIGHT",
	landing_gear_key = "DPAD UP", ramp_key = "DPAD DOWN", auto_pilot_key = "R3+UP",
	landinglight_key = "R3+LEFT", navigationlight_key = "R3+LEFT", interiorlight_key = "R3+LEFT",
	vtol_key = "R3+RIGHT", hook_key = "R3+DOWN", flare_key = "FLASHLIGHT",
}
local gamepad_pair_labels = {
	throttle_key = "RT LT", pitchforward_key = "RS UP DOWN",
	rollleft_key = "LS LEFT RIGHT", yawleft_key = "LB RB",
}

function control_label(first, second)
	if gamepad_active() then
		return (second and gamepad_pair_labels[first]) or gamepad_labels[first] or "-"
	end
	if second then return string.upper(_G[first] .. " " .. _G[second]) end
	return string.upper(_G[first])
end

function create_controls_ui_groups()
	local flight_controls = {}
	local systems = {}
	local weapons = {}

	if param.type == "helicopter" then
		table.insert(flight_controls, {control_label("throttle_key", "throttledown_key"), "Altitude"})
	end
	if param.type == "plane" then
		table.insert(flight_controls, {control_label("throttle_key", "throttledown_key"), "Throttle"})
		table.insert(flight_controls, {control_label("auto_pilot_key"), "Autopilot"})
	end
	if hasAirBrakes then 
		table.insert(flight_controls, {control_label("brake_key"), "Airbrake"})
	end

	table.insert(flight_controls, {control_label("pitchforward_key", "pitchbackward_key"), "Pitch"})
	table.insert(flight_controls, {control_label("rollleft_key", "rollright_key"), "Roll"})
	table.insert(flight_controls, {control_label("yawleft_key", "yawright_key"), "Yaw"})

	if hasLandingGear then
		table.insert(systems, {control_label("landing_gear_key"), "Landing Gear"})
	end
	if hasNavigationLights then
		table.insert(systems, {control_label("navigationlight_key"), "Navigation Lights"})
	end
	if hasInteriorLights then
		table.insert(systems, {control_label("interiorlight_key"), "Interior Lights"})
	end
	if hasLandingLights then
		table.insert(systems, {control_label("landinglight_key"), "Landing Lights"})
	end
	if (hasWeapons or param.type == "plane") and not gamepad_active() then
		table.insert(systems, {control_label("hud_key"), "HUD"})
	end
	if hasVTOL then
		table.insert(flight_controls, {control_label("vtol_key"), "VTOL Mode"})
	end
	if hasRamp then
		table.insert(systems, {control_label("ramp_key"), "Cargo Door"})
	end
	if hasHook then
		table.insert(systems, {control_label("hook_key"), "Cargo Hook"})
	end
	if not gamepad_active() then
		table.insert(systems, {control_label("hide_controls_key"), "Hide Controls"})
	end
	if param.type == "helicopter" then
		table.insert(flight_controls, {control_label("hover_key"), "Hover Mode"})
	end
	if hasWeapons then
		table.insert(weapons, {control_label("switch_weapon_key"), "Switch Weapon"})
		table.insert(weapons, {control_label("fire_key"), "Fire Weapon"})
	end
	if hasFlares then
		table.insert(weapons, {control_label("flare_key"), "Flares"})
	end

	return {flight_controls, systems, weapons}
end

function keys_init()
	check_null_keybinds()

	if 	(param.type == "plane") then
		yawleft_key = GetString("savegame.mod.ava.keys.yaw_left_p")
		yawright_key = GetString("savegame.mod.ava.keys.yaw_right_p")
		pitchforward_key = GetString("savegame.mod.ava.keys.pitch_forward_p")
		pitchbackward_key = GetString("savegame.mod.ava.keys.pitch_backward_p")
		rollleft_key = GetString("savegame.mod.ava.keys.roll_left_p")
		rollright_key = GetString("savegame.mod.ava.keys.roll_right_p")
		throttle_key = GetString("savegame.mod.ava.keys.throttle_up")
		throttledown_key = GetString("savegame.mod.ava.keys.throttle_down")
		brake_key = GetString("savegame.mod.ava.keys.brake")
	end

	if (param.type == "helicopter") then
		yawleft_key = GetString("savegame.mod.ava.keys.yaw_left_h")
		yawright_key = GetString("savegame.mod.ava.keys.yaw_right_h")
		pitchforward_key = GetString("savegame.mod.ava.keys.pitch_forward_h")
		pitchbackward_key = GetString("savegame.mod.ava.keys.pitch_backward_h")
		rollleft_key = GetString("savegame.mod.ava.keys.roll_left_h")
		rollright_key = GetString("savegame.mod.ava.keys.roll_right_h")
		throttle_key = GetString("savegame.mod.ava.keys.altitude_up")
		throttledown_key = GetString("savegame.mod.ava.keys.altitude_down")
	end

	start_key = GetString("savegame.mod.ava.keys.start")
	landing_gear_key = GetString("savegame.mod.ava.keys.gear")
	ramp_key = GetString("savegame.mod.ava.keys.ramp")
	hover_key = GetString("savegame.mod.ava.keys.hover")
	vtol_key = GetString("savegame.mod.ava.keys.vtol")
	hook_key = GetString("savegame.mod.ava.keys.hook")
	auto_pilot_key = GetString("savegame.mod.ava.keys.autopilot")
	landinglight_key = GetString("savegame.mod.ava.keys.landing")
	interiorlight_key = GetString("savegame.mod.ava.keys.interior")
	navigationlight_key = GetString("savegame.mod.ava.keys.navigation")

	switch_weapon_key = GetString("savegame.mod.ava.keys.switch_wp")
	fire_key = GetString("savegame.mod.ava.keys.fire_wp")
	flare_key = GetString("savegame.mod.ava.keys.flare")
	hud_key = GetString("savegame.mod.ava.keys.hud")
	hide_controls_key = GetString("savegame.mod.ava.keys.hide_controls")

end

local spawn_x, spawn_z

local function record_nearest_spawn()
	local player = GetLocalPlayer()
	if not IsPlayerValid(player) then return end
	local start = GetPlayerTransform(player).pos
	local spawn
	local nearest_distance = math.huge
	for _, location in ipairs(FindLocations("playerspawn", true)) do
		local position = GetLocationTransform(location).pos
		local distance = VecLength(VecSub(position, start))
		if distance < nearest_distance then
			spawn = position
			nearest_distance = distance
		end
	end
	if spawn then
		SetString("level.mod.ava.compass_spawn", string.format("%.4f %.4f", spawn[1], spawn[3]))
	end
end

function spawn_direction(yaw)
	if not spawn_x or not spawn_z then
		if not HasKey("level.mod.ava.compass_spawn") then record_nearest_spawn() end
		local x, z = GetString("level.mod.ava.compass_spawn"):match("^(%S+) (%S+)$")
		spawn_x, spawn_z = tonumber(x), tonumber(z)
		if not spawn_x or not spawn_z then return end
	end

	local dx = spawn_x - aircraft.transform.pos[1]
	local dz = spawn_z - aircraft.transform.pos[3]
	if dx * dx + dz * dz < 4 then return 0 end
	return (math.deg(math.atan2(dx, -dz)) + yaw + 180) % 360 - 180
end

local function draw_spawn_marker(width, multiplier, yaw)
	local angle = spawn_direction(yaw)
	if not angle then return end
	local center = width / 2
	local margin = 30
	local edge_band = 30
	local tape_radius = center - margin - edge_band
	local tape_angle = tape_radius / multiplier
	local distance = math.abs(angle)
	local offset = distance * multiplier
	local label = "SPAWN"
	if distance > tape_angle then
		local edge_progress = (distance - tape_angle) / (180 - tape_angle)
		offset = tape_radius + edge_progress * edge_band
		label = angle < 0 and "< SPAWN" or "SPAWN >"
	end
	local x = center + (angle < 0 and -offset or offset)

	UiPush()
	UiTranslate(x, 7)
	UiAlign("center middle")
	UiColor(1, 0.81, 0.43)
	UiImageBox("ui/common/box-solid-6.png", 58, 12, 6, 6)
	UiColor(0.12, 0.10, 0.07)
	UiFont("bold.ttf", 10)
	UiText(label)
	UiPop()
end

local function draw_instrument_card(x, width, height, label, value, warning)
	UiPush()
	UiTranslate(x, 0)
	UiAlign("left top")
	UiColor(0, 0, 0, 0.3)
	UiImageBox("ui/common/box-solid-6.png", width, height, 6, 6)

	UiAlign("center middle")
	UiTranslate(width / 2, 9)
	UiFont("regular.ttf", 12)
	UiColor(1, 1, 1, 0.72)
	UiText(label)

	UiTranslate(0, 14)
	UiFont("bold.ttf", 19)
	if warning then
		UiColor(1, 0.35, 0.25)
	else
		UiColor(1, 1, 1)
	end
	UiText(value)
	UiPop()
end

function instruments_ui()
	UiPush()
		local w = 300
		local h = 36
		local top_margin = 14
		local spacing = 20
		local index = 1
		local multiplier = 4
		local yaw = (aircraft.euler[2] + 180) % 360 - 180

		if aircraft.inside and aircraft.startup and not aircraft_hud_visible() then
			instrument_lerp = lerp_animate(instrument_lerp, h + top_margin, 0.1)
		else
			instrument_lerp = lerp_animate(instrument_lerp, 0, 0.1)
		end

		lerp_finish = (instrument_lerp / (h + top_margin))

		UiPush()
			UiTranslate(UiCenter() - w / 2, -h + instrument_lerp)

			UiPush()
				UiPush()
					UiColor(0, 0, 0, 0.3)
					UiImageBox("ui/common/box-solid-6.png", w, h, 6, 6)
				UiPop()
				UiWindow(w, h, true)
				draw_spawn_marker(w, multiplier, yaw)

				UiPush()
					UiTranslate(w / 2, h - 2)
					UiAlign("center middle")
					UiColor(1, 1, 1)
					UiRect(2, 4)
				UiPop()

				UiPush()
					UiTranslate(w / 2, 0)
					UiTranslate(yaw * multiplier, 16)
					UiColor(1, 1, 1)

					UiPush()
						for i=0, 225 do
							if (i ~= 0 or i ~= 180) and (i % 45) == 0 then
								UiAlign("center middle")
								UiRect(4, 6)
								
								UiPush()
									UiTranslate(0, 10)
									UiFont("bold.ttf", 15)
									UiColor(1, 1, 1)
									UiText(compass_right[index])
									index = index + 1
								UiPop()

								UiTranslate(spacing, 0)
							end

							if ((i % 5) == 0) and (i % 45) ~= 0 then
								UiRect(3, 5)
								UiTranslate(spacing, 0)
							end
						end
					UiPop()

					index = 1

					UiPush()
						for i=0, 225 do
							if (i ~= 0 or i ~= 180) and (i % 45) == 0 then
								UiAlign("center middle")
								UiRect(4, 6)
								UiPush()
									UiTranslate(0, 10)
									UiFont("bold.ttf", 15)
									UiColor(1, 1, 1)
									UiText(compass_left[index])
									index = index + 1
								UiPop()
								UiTranslate(-spacing, 0)
							end

							if ((i % 5) == 0) and (i % 45) ~= 0 then
								UiRect(3, 5)
								UiTranslate(-spacing, 0)
							end
						end
					UiPop()
				UiPop()
			UiPop()

			local card_width = 96
			local card_gap = 8
			local compass_gap = 18
			local step = card_width + card_gap
			local round_speed = aircraft.grounded and math.floor or math.ceil
			local speed = round_speed(aircraft.speed * (metric and 3.6 or 2.237))
			local altitude = math.floor(aircraft.altitude / (metric and 1 or 0.3048))
			local climb = math.ceil(aircraft.velocity[2] / (metric and 1 or 0.3048))
			local fuel = aircraft.fuel or 1

			local flight_cards = {
				{"VERT SPEED", string.format("%d %s", climb, metric and "m/s" or "ft/s")},
				{"ALTITUDE", string.format("%d %s", altitude, metric and "m" or "ft")},
				{"SPEED", string.format("%d %s", speed, metric and "km/h" or "mph")},
			}
			if param.type == "plane" or (hasVTOL and param.type == "helicopter" and vtolDone ~= 0) then
				table.insert(flight_cards, {"THROTTLE", math.ceil(accelerationDelta * 100) .. "%"})
			end

			local system_cards = {
				{"CONDITION", math.ceil(aircraft.health * 100) .. "%", aircraft.health < 0.75},
				{"FUEL", math.ceil(fuel * 100) .. "%", fuel < 0.15},
			}
			if flare_hud then
				table.insert(system_cards, {"FLARES", flare_hud < 0 and "INF" or tostring(flare_hud), flare_hud == 0})
			end
			if hasLandingGear then
				table.insert(system_cards, {"GEAR", gear_up and "UP" or "DOWN"})
			end

			for index, card in ipairs(flight_cards) do
				draw_instrument_card(-compass_gap - card_width - step * (index - 1), card_width, h, card[1], card[2], card[3])
			end
			for index, card in ipairs(system_cards) do
				draw_instrument_card(w + compass_gap + step * (index - 1), card_width, h, card[1], card[2], card[3])
			end

		UiPop()
		
		emergency_handler()

	UiPop()
end		

local function ground_clearance(origin, direction, distance)
	QueryRejectVehicle(aircraft.vehicle)
	local hit, dist = QueryRaycast(origin, direction, distance)
	if hit then return dist end
	local point = VecAdd(origin, VecScale(direction, distance))
	if IsPointInWater(point) then return distance end
end

function flight_warnings()
	local position = aircraft.transform.pos
	local velocity = aircraft.velocity
	local speed = VecLength(velocity)

	local pull_up = false
	if speed > 15 and velocity[2] < -5 and velocity[2] < -0.14 * speed then
		pull_up = ground_clearance(position, VecScale(velocity, 1 / speed), math.min(speed * 4, 400)) ~= nil
	end

	local stalling = -local_velocity[3] < param.flight.terminal_velocity * 0.3
		and ground_clearance(position, Vec(0, -1, 0), 10) == nil

	return pull_up, stalling
end

function emergency_handler()
	local w = 150
	local h = 50
	local on_t = 0.17
	local off_t = 0.17
	local offset = 10

	if aircraft.inside then
		blink_t = blink_t + delta
		if aircraft.autopilot then
			table.insert(emergency_states, {text = "autopilot", colour = Vec(0.25, 0.9, 0.55)})
		end

		if param.type == "helicopter" and aircraft.hover then
			table.insert(emergency_states, {text = "hovering", colour = Vec(1, 0, 0)})
		end
		
		if shared.vtolLow then
			table.insert(emergency_states, {text = "too low", colour = Vec(1, 0.6, 0.1)})
		end

		if param.type == "plane" and not aircraft.grounded and not aircraft.autopilot and (vtolDone or 0) == 0 then
			local pull_up, stalling = flight_warnings()
			if pull_up then
				table.insert(emergency_states, {text = "pull up", colour = Vec(1, 0.15, 0.1)})
				warning_loop = warning_loop or LoadLoop("MOD/sounds/system/pullup.ogg")
				PlayLoop(warning_loop, GetCameraTransform().pos, sound_volume())
			elseif stalling then
				table.insert(emergency_states, {text = "stall", colour = Vec(1, 0.6, 0.1)})
			end
		end
	end

	if aircraft_hud_visible() then
		aircraft_warnings_ui(emergency_states)
		emergency_states = {}
		return
	end

	UiPush()
		UiTranslate(UiCenter() - (w / 2), 68)
		UiFont("bold.ttf", 20)
		for i=1, #emergency_states do
			local emer = emergency_states[i]

			UiPush()
				UiPush()
					UiColor(0, 0, 0, 0.3 * lerp_finish)
					UiImageBox("/ui/common/box-solid-6.png", w, h, 6, 6)
				UiPop()
					
				UiColor(0, 0, 0, 0.3 * lerp_finish)

				if blink_t > on_t then
					if blink_t < on_t + off_t then
						UiColor(emer.colour[1], emer.colour[2], emer.colour[3], lerp_finish)
						UiImageBox("/ui/common/box-outline-7.png", w, h, 6, 6)
					else	
						blink_t = 0
					end
				end

				UiTranslate(w / 2, h / 2)
				UiAlign("center middle")
				UiText(string.upper(emer.text))	
			UiPop()
			UiTranslate(0, h + offset)
		end	
	UiPop()

	emergency_states = {}
end

function controls_ui_tick()
	if not hide_controls_key or hide_controls_key == "" or not InputPressed(hide_controls_key) then return end
	if GetBool("level.mod.ava.settings_open") then return end
	SetBool("savegame.mod.ava.keys.ui_controls", not GetBool("savegame.mod.ava.keys.ui_controls"))
end

function controls_ui(groups)
	if aircraft_hud_enabled() then
		aircraft_hints_ui(groups)
		return
	end

	local row_height = 21
	local padding_x = 12
	local padding_y = 6
	local column_gap = 12
	local panel_gap = 6
	local margin = 20
	local key_width = 0
	local label_width = 0

	UiPush()
	UiFont("bold.ttf", 17)
	for _, group in ipairs(groups) do
		for _, row in ipairs(group) do
			local text_width = UiGetTextSize(row[1])
			key_width = math.max(key_width, text_width)
		end
	end

	UiFont("regular.ttf", 17)
	for _, group in ipairs(groups) do
		for _, row in ipairs(group) do
			local text_width = UiGetTextSize(row[2])
			label_width = math.max(label_width, text_width)
		end
	end

	local width = padding_x * 2 + key_width + column_gap + label_width
	UiTranslate(UiWidth() - width - margin, UiHeight() - margin)

	for index = #groups, 1, -1 do
		local group = groups[index]
		if #group > 0 then
			local height = #group * row_height + padding_y * 2
			UiTranslate(0, -height)
			UiAlign("left top")
			UiColor(0, 0, 0, 0.3)
			UiImageBox("ui/common/box-solid-6.png", width, height, 6, 6)

			UiPush()
			UiTranslate(padding_x + key_width, padding_y + row_height / 2)
			UiColor(1, 1, 1)
			for _, row in ipairs(group) do
				UiAlign("right middle")
				UiFont("bold.ttf", 17)
				UiText(row[1])

				UiTranslate(column_gap, 0)
				UiAlign("left middle")
				UiFont("regular.ttf", 17)
				UiText(row[2])
				UiTranslate(-column_gap, row_height)
			end
			UiPop()

			UiTranslate(0, -panel_gap)
		end
	end
	UiPop()
end
