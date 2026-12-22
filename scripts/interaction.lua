local interaction_reach = 1.3
local interaction_cone = math.cos(math.rad(25))

function can_use_nearby_aircraft_interaction(player)
    return IsPlayerValid(player) and GetPlayerHealth(player) > 0 and GetPlayerVehicle(player) == 0
        and not GetPlayerParam("disableInteract", player)
        and GetPlayerInteractShape(player) == 0 and GetPlayerInteractBody(player) == 0
end

local function view_alignment(origin, look, point)
    local offset = VecSub(point, origin)
    local distance = VecLength(offset)
    if distance < 0.02 then return 1 end
    return VecDot(look, VecScale(offset, 1 / distance))
end

function nearby_aircraft_interaction(player)
    if not can_use_nearby_aircraft_interaction(player) then return 0 end

    local eye = GetPlayerEyeTransform(player)
    local origin = eye.pos
    local look = TransformToParentVec(eye, Vec(0, 0, -1))
    local reach = Vec(interaction_reach, interaction_reach, interaction_reach)
    local candidates = QueryAabbShapes(VecSub(origin, reach), VecAdd(origin, reach))
    local nearest = 0
    local best_alignment = interaction_cone

    for _, shape in ipairs(candidates) do
        if IsHandleValid(shape) and HasTag(shape, "ava_near_interact") and HasTag(shape, "interact")
            and not IsShapeBroken(shape) then
            local found, point = GetShapeClosestPoint(shape, origin)
            if found then
                local offset = VecSub(point, origin)
                local distance = VecLength(offset)
                local min, max = GetShapeBounds(shape)
                local alignment = math.max(view_alignment(origin, look, point), view_alignment(origin, look, VecLerp(min, max, 0.5)))
                if distance < interaction_reach and (alignment > best_alignment or (alignment == best_alignment and shape < nearest)) then
                    local visible = distance < 0.02
                    if not visible then
                        local hit, reached, _, obstruction = QueryRaycast(origin, VecScale(offset, 1 / distance), distance + 0.03)
                        visible = not hit or obstruction == shape or (HasTag(obstruction, "interior")
                            and reached > distance - 0.2 and GetShapeBody(obstruction) == GetShapeBody(shape))
                    end
                    if visible then
                        nearest = shape
                        best_alignment = alignment
                    end
                end
            end
        end
    end

    return nearest
end

function set_aircraft_interaction(shape, action)
    if shape and shape ~= 0 and IsHandleValid(shape) then
        if GetTagValue(shape, "interact") ~= action then SetTag(shape, "interact", action) end
        if not HasTag(shape, "ava_near_interact") then SetTag(shape, "ava_near_interact") end
    end
end

function clear_aircraft_interaction(shape)
    if shape and shape ~= 0 and IsHandleValid(shape) then
        RemoveTag(shape, "interact")
        RemoveTag(shape, "ava_near_interact")
    end
end
