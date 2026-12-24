#include "keybinds.lua"

local warning_loop

emergency_states = {}

metric = GetString("savegame.mod.ava.keys.ui_flight_unit") == "metric"

local gamepad_labels = {
	throttle_key = "RT", throttledown_key = "LT", brake_key = "A", start_key = "Y", stop_key = "Y",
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

	table.insert(systems, {control_label("stop_key"), shared.features.engineCount > 1 and "Stop Engines" or "Stop Engine"})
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
	if not gamepad_active() then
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
	stop_key = GetString("savegame.mod.ava.keys.stop")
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
	if aircraft.inside then
		if aircraft.autopilot then
			table.insert(emergency_states, {text = "autopilot", colour = Vec(0.25, 0.9, 0.55)})
		end

		if shared.engineStopAsked then
			table.insert(emergency_states, {text = "press again to stop engine", colour = Vec(1, 0.6, 0.1)})
		end

		if shared.gearLocked then
			table.insert(emergency_states, {text = "gear locked", colour = Vec(1, 0.6, 0.1)})
		end

		if shared.vtolLow then
			table.insert(emergency_states, {text = "too low", colour = Vec(1, 0.6, 0.1)})
		end

		if param.type == "plane" and not aircraft.grounded and not aircraft.autopilot and (vtolDone or 0) == 0 then
			local pull_up, stalling = flight_warnings()
			if pull_up then
				table.insert(emergency_states, {text = "pull up", colour = Vec(1, 0.15, 0.1)})
				warning_loop = warning_loop or LoadLoop("MOD/sounds/system/pullup.ogg")
				PlayLoop(warning_loop, GetCameraTransform().pos, sound_volume("warnings"))
			elseif stalling then
				table.insert(emergency_states, {text = "stall", colour = Vec(1, 0.6, 0.1)})
			end
		end
	end

	if aircraft_hud_visible() then aircraft_warnings_ui(emergency_states) end
	emergency_states = {}
end

function controls_ui_tick()
	if not hide_controls_key or hide_controls_key == "" or not InputPressed(hide_controls_key) then return end
	if GetBool("level.mod.ava.settings_open") then return end
	SetBool("savegame.mod.ava.keys.ui_controls", not GetBool("savegame.mod.ava.keys.ui_controls"))
end
