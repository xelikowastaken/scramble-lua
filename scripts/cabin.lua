auto_pilot_mode = false

local previous_pilot
local departure
local seated = {}
local exits = {}
local exit_speed = 2
local world_up = Vec(0, 1, 0)
local cabin_longitudinal_offsets = {0.8, 1.6, 2.4, 3.2, 4, 4.8, 5.6, 6.4, 7.2, 8, 9, 10, 11, 12, 0, -0.8, -1.6, -2.4}
local marker_offsets = {0, 0.2, -0.2, 0.35, -0.35}
local cabin_lateral_offsets = {0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2}

local function cabin_raycast(origin, direction, distance, radius)
    QueryRequire("physical")
    return QueryRaycast(origin, direction, distance, radius or 0)
end

local function hits_fuselage(origin, direction, distance)
    local hit, _, _, shape = cabin_raycast(origin, direction, distance)
    return hit and GetShapeBody(shape) == aircraft.body
end

local function hits_airframe(origin, direction, distance)
    local hit, _, _, shape = cabin_raycast(origin, direction, distance)
    if not hit then return false end
    local body = GetShapeBody(shape)
    for _, part in ipairs(GetJointedBodies(aircraft.body)) do
        if part == body then return true end
    end
    return body == aircraft.body
end

local function is_seat_shape(shape)
    return HasTag(shape, "seat") or HasTag(shape, "troop_seat")
end

local function clear_view(from, to, skip)
    local direction = VecSub(to, from)
    local distance = VecLength(direction) - skip
    if distance <= 0 then return true end
    direction = VecNormalize(direction)
    local origin = VecAdd(from, VecScale(direction, skip))
    local rejected = {}
    for _ = 1, 4 do
        QueryRequire("physical")
        for _, shape in ipairs(rejected) do QueryRejectShape(shape) end
        local hit, _, _, shape = QueryRaycast(origin, direction, distance)
        if not hit then return true end
        if not is_seat_shape(shape) and not HasTag(shape, "interior") then return false end
        rejected[#rejected + 1] = shape
    end
    return false
end

local function cabin_floor(seed, up, side, occupants, view)
    local down = VecScale(up, -1)
    local hit, distance, normal, shape = cabin_raycast(seed, down, 2.6)
    if not hit or GetShapeBody(shape) ~= aircraft.body or VecDot(normal, up) < 0.72
        or normal[2] < 0.7 or is_seat_shape(shape) then
        return
    end

    local floor = VecAdd(seed, VecScale(down, distance))
    local chest = VecAdd(floor, VecScale(up, 0.9))
    if not (hits_airframe(chest, side, 3) or hits_airframe(chest, VecScale(side, -1), 3))
        or not hits_fuselage(VecAdd(floor, VecScale(up, 0.35)), up, 4.5) then
        return
    end

    local clearance_height = 0.28 / normal[2] + 0.08
    local clearance_start = VecAdd(floor, VecScale(world_up, clearance_height))
    if cabin_raycast(clearance_start, world_up, 1.2 - clearance_height, 0.28) then return end

    for _, occupant in ipairs(occupants) do
        local offset = VecSub(occupant, floor)
        if math.abs(offset[2]) < 1.7 and offset[1] * offset[1] + offset[3] * offset[3] < 0.65 * 0.65 then
            return
        end
    end

    if view and not clear_view(view.eye, VecAdd(floor, VecScale(up, 1)), view.skip) then return end

    return VecAdd(floor, VecScale(world_up, 0.025))
end

local function find_cabin_exit(player, body_transform, seat)
    local occupants = {}
    for _, other in ipairs(GetAllPlayers()) do
        if other ~= player and GetPlayerHealth(other) > 0 then
            occupants[#occupants + 1] = GetPlayerTransform(other).pos
        end
    end

    local up = TransformToParentVec(body_transform, world_up)
    local side = TransformToParentVec(body_transform, Vec(1, 0, 0))

    local view = {eye = TransformToParentPoint(body_transform, seat.eye), skip = seat.driver and 0.8 or 0.2}
    if not seat.driver then
        for _, lateral in ipairs(cabin_lateral_offsets) do
            local position = cabin_floor(VecAdd(view.eye, VecScale(side, lateral)), up, side, occupants, view)
            if position then return position end
        end
    end

    for _, location in ipairs(FindLocations("cabin_exit")) do
        local marker = GetLocationTransform(location).pos
        for _, lateral in ipairs(marker_offsets) do
            local seed = VecAdd(marker, VecScale(side, lateral))
            local position = cabin_floor(seed, up, side, occupants)
            if position then return position end
        end
    end

    local vehicle_transform = GetVehicleTransform(aircraft.vehicle)
    local driver = GetVehicleDriverPos(aircraft.vehicle)
    for _, longitudinal in ipairs(cabin_longitudinal_offsets) do
        for _, lateral in ipairs(cabin_lateral_offsets) do
            local offset = Vec(driver[1] + lateral, driver[2], driver[3] + longitudinal)
            local seed = TransformToParentPoint(vehicle_transform, offset)
            local position = cabin_floor(seed, up, side, occupants, view)
            if position then return position end
        end
    end
end

function can_finish_autopilot_request(player)
    if param.type ~= "plane" or aircraft.crashed then return false end
    local vehicle = GetPlayerVehicle(player)
    if vehicle ~= 0 and vehicle ~= aircraft.vehicle then return false end
    return pilot == player or (not pilot and departure and departure.player == player and GetTime() <= departure.request_until)
end

function update_autopilot(was_started)
    if auto_pilot_mode and not autopilot_can_fly() then
        auto_pilot_mode = false
    end
    if param.type ~= "plane" or aircraft.crashed then return end

    if pilot then
        departure = nil
        if consume_autopilot_request(pilot) then
            if auto_pilot_mode then
                auto_pilot_mode = false
            elseif autopilot_capture() then
                auto_pilot_mode = true
            end
        end
    elseif previous_pilot then
        local now = GetTime()
        departure = {player = previous_pilot, request_until = now + 0.4, was_started = was_started}
    end
    previous_pilot = pilot

    if not pilot and departure and not auto_pilot_mode and departure.was_started
        and GetTime() <= departure.request_until and IsPlayerValid(departure.player)
        and GetPlayerHealth(departure.player) > 0 and consume_autopilot_request(departure.player) then
        local started = aircraft.startup
        aircraft.startup = true
        auto_pilot_mode = autopilot_capture()
        if not auto_pilot_mode then aircraft.startup = started end
    end
end

function cabin_exit_pending()
    local now = GetTime()
    for _, exit in pairs(exits) do
        if not exit.local_position and now <= exit.expires then return true end
    end
    return false
end

local function place_exit_player(player, position)
    local transform = GetPlayerTransform(player)
    SetPlayerTransform(Transform(position, transform.rot), player)
    SetPlayerVelocity(GetBodyVelocityAtPos(aircraft.body, position), player)
end

local function track_occupants(body_transform, moving)
    local current = {}
    for _, player in ipairs(GetAllPlayers()) do
        local vehicle = GetPlayerVehicle(player)
        if vehicle == aircraft.vehicle then
            current[player] = {
                eye = TransformToLocalPoint(body_transform, GetPlayerEyeTransform(player).pos),
                driver = IsPlayerVehicleDriver(aircraft.vehicle, player),
            }
            exits[player] = nil
        elseif seated[player] and vehicle == 0 and (moving or param.cabin_exit) and GetPlayerHealth(player) > 0 then
            exits[player] = {seat = seated[player], expires = GetTime() + 1.6}
        end
    end
    seated = current
end

function update_cabin_exit()
    if aircraft.crashed or not IsHandleValid(aircraft.vehicle) or not IsHandleValid(aircraft.body) then
        seated = {}
        exits = {}
        return
    end

    local body_transform = GetBodyTransform(aircraft.body)
    track_occupants(body_transform, VecLength(GetBodyVelocity(aircraft.body)) >= exit_speed)

    local now = GetTime()
    for player, exit in pairs(exits) do
        if not IsPlayerValid(player) or GetPlayerHealth(player) <= 0 or GetPlayerVehicle(player) ~= 0
            or now > exit.expires then
            exits[player] = nil
        elseif exit.local_position then
            local grounded, shape = GetPlayerGroundContact(player)
            if (grounded and GetShapeBody(shape) == aircraft.body) or IsPlayerJumping(player)
                or exit.remaining_updates == 0 then
                exits[player] = nil
            else
                place_exit_player(player, TransformToParentPoint(body_transform, exit.local_position))
                exit.remaining_updates = exit.remaining_updates - 1
            end
        elseif not exit.next_search or now >= exit.next_search then
            exit.next_search = now + 0.07
            local position = find_cabin_exit(player, body_transform, exit.seat)
            if position then
                exit.local_position = TransformToLocalPoint(body_transform, position)
                exit.remaining_updates = 2
                place_exit_player(player, position)
            end
        end
    end
end
