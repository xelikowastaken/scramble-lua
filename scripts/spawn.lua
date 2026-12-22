#version 2

local vehicle
local spawned = false
local preview = false

local function delete_spawn_marks()
    for _, shape in ipairs(FindShapes("ava_spawn_mark")) do
        Delete(shape)
    end
end

function server.init()
    vehicle = FindVehicle()
    if vehicle ~= 0 then SetTag(vehicle, "spawning") end
end

function server.tick()
    if spawned or not vehicle or vehicle == 0 or not IsHandleValid(vehicle) then return end

    delete_spawn_marks()
    SetTag(vehicle, "weapon")
    RemoveTag(vehicle, "spawning")
    spawned = true
end

function client.init()
    if FindVehicle() >= 0 then return end
    preview = true

    for _, light in ipairs(FindLights()) do
        SetLightEnabled(light, false)
    end
    for _, shape in ipairs(FindShapes()) do
        SetShapeEmissiveScale(shape, 0)
    end
end

function client.tick()
    if not preview then return end
    preview = false

    delete_spawn_marks()
    for _, wheel in ipairs(GetEntityChildren(FindVehicle(), "", true, "wheel")) do
        for _, shape in ipairs(GetEntityChildren(wheel, "", true, "shape")) do
            Delete(shape)
        end
    end
end

function server.handleCommand(cmd)
    if cmd ~= "quickload" then return end

    vehicle = FindVehicle()
    spawned = vehicle ~= 0 and not HasTag(vehicle, "spawning")
end
