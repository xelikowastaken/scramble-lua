local interior_hosts = {}
local interior_check_wait = 0
local interior_check_interval = 0.2
local interior_keep_share = 0.5
local instruments_lit = true

local function holds_point(host, point)
    return GetShapeMaterialAtPosition(host, point) ~= ""
end

local function find_host(hosts, point)
    for i, host in ipairs(hosts) do
        if holds_point(host, point) then
            table.remove(hosts, i)
            table.insert(hosts, 1, host)
            return host
        end
    end
end

local function tagged_points(shape)
    local numbers = {}
    for number in string.gmatch(GetTagValue(shape, "interior"), "%d+") do
        numbers[#numbers + 1] = (tonumber(number) - 5000) / 100
    end
    local points = {}
    for i = 1, #numbers - 2, 3 do
        points[#points + 1] = Vec(numbers[i], numbers[i + 1], numbers[i + 2])
    end
    return points
end

local function solid_shapes(body)
    local list = {}
    for _, shape in ipairs(GetBodyShapes(body)) do
        if not HasTag(shape, "interior") then list[#list + 1] = shape end
    end
    return list
end

function interior_details_init()
    interior_hosts = {}
    interior_check_wait = 0
    local solid = {}
    for _, shape in ipairs(FindShapes("interior")) do
        local body = GetShapeBody(shape)
        local transform = GetBodyTransform(body)
        local world = GetShapeWorldTransform(shape)
        local detail = {shape = shape, points = {}}
        set_collision_filter(shape, 2, 255-2)
        solid[body] = solid[body] or solid_shapes(body)
        for _, point in ipairs(tagged_points(shape)) do
            local position = TransformToParentPoint(transform, point)
            local host = find_host(solid[body], position)
            if host then
                detail.points[#detail.points + 1] = {host = host, position = TransformToLocalPoint(world, position)}
                interior_hosts[host] = interior_hosts[host] or {body = body, voxels = GetShapeVoxelCount(host), details = {}}
                interior_hosts[host].details[detail] = true
            end
        end
    end
end

local function check_detail(detail)
    local shape = detail.shape
    if not IsHandleValid(shape) then return end

    local world = GetShapeWorldTransform(shape)
    local held = {}
    local best, count = 0, 0
    for _, point in ipairs(detail.points) do
        if IsHandleValid(point.host) and holds_point(point.host, TransformToParentPoint(world, point.position)) then
            local body = GetShapeBody(point.host)
            held[body] = (held[body] or 0) + 1
            if held[body] > count then best, count = body, held[body] end
        end
    end

    if count < #detail.points * interior_keep_share then
        Delete(shape)
    elseif best ~= GetShapeBody(shape) then
        SetShapeBody(shape, best, TransformToLocalTransform(GetBodyTransform(best), world))
    end
end

function restore_instrument_glow()
    instruments_lit = nil
end

function update_instrument_glow()
    local lit = not aircraft.crashed
    if lit == instruments_lit then return end
    instruments_lit = lit
    for _, shape in ipairs(FindShapes("interior")) do
        SetShapeEmissiveScale(shape, lit and 1 or 0)
    end
end

function update_interior_details(dt)
    interior_check_wait = interior_check_wait - dt
    local count_voxels = interior_check_wait <= 0
    if count_voxels then interior_check_wait = interior_check_interval end

    local changed = {}
    for host, state in pairs(interior_hosts) do
        local dirty = false
        if not IsHandleValid(host) then
            dirty = true
            interior_hosts[host] = nil
        else
            local body = GetShapeBody(host)
            dirty = body ~= state.body
            state.body = body
            if count_voxels then
                local voxels = GetShapeVoxelCount(host)
                dirty = dirty or voxels ~= state.voxels
                state.voxels = voxels
            end
        end
        if dirty then
            for detail in pairs(state.details) do changed[detail] = true end
        end
    end
    for detail in pairs(changed) do check_detail(detail) end
end
