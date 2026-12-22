local crash_cleanup_done = false
local was_inside = false
local wreck_parts = {}
local wreck_velocity = nil
local wreck_time = 0
local wreck_settle_time = 30
local wreck_part_health = 0.7
local wreck_jolt_speed = 5
local wreck_jolt_range = 40
local wreck_tear_chance = 0.5

local function valid_panel_handle(handle)
    return handle ~= nil and handle ~= 0 and IsHandleValid(handle)
end

initial_panel_voxels = {}

local function panel_shape_ruined(shape)
    if not valid_panel_handle(shape) then return true end
    local count = GetShapeVoxelCount(shape)
    local initial = initial_panel_voxels[shape]
    if not initial then
        initial_panel_voxels[shape] = count
        return count == 0
    end
    return count < initial * 0.5
end

local function release_panel_joint(panel)
    if valid_panel_handle(panel.joint) then
        Delete(panel.joint)
    end
    panel.joint = nil
end

function add_wreck_part(shapes, joint)
    if not valid_panel_handle(joint) then return end
    for _, shape in ipairs(shapes) do panel_shape_ruined(shape) end
    SetJointMotor(joint, 0, 0)
    wreck_parts[#wreck_parts + 1] = {shapes = shapes, joint = joint}
end

local function wreck_part_torn(part)
    for _, shape in ipairs(part.shapes) do
        if panel_shape_ruined(shape) or GetShapeVoxelCount(shape) < initial_panel_voxels[shape] * wreck_part_health then
            return true
        end
    end
    return false
end

local function wreck_jolt()
    if not valid_panel_handle(aircraft.body) or not IsBodyDynamic(aircraft.body) then
        wreck_velocity = nil
        return 0
    end
    local velocity = GetBodyVelocity(aircraft.body)
    local jolt = wreck_velocity and VecLength(VecSub(velocity, wreck_velocity)) or 0
    wreck_velocity = velocity
    return jolt
end

local function wreck_parts_tick(jolt)
    if #wreck_parts == 0 or wreck_time >= wreck_settle_time then return end
    wreck_time = wreck_time + delta
    local chance = clamp((jolt - wreck_jolt_speed) / wreck_jolt_range, 0, wreck_tear_chance)
    for i = #wreck_parts, 1, -1 do
        local part = wreck_parts[i]
        if not valid_panel_handle(part.joint) or IsJointBroken(part.joint) then
            table.remove(wreck_parts, i)
        elseif wreck_part_torn(part) or math.random() < chance then
            release_panel_joint(part)
            table.remove(wreck_parts, i)
        end
    end
end

function interact_init()
    was_inside = false
    wreck_parts = {}
    wreck_velocity = nil
    wreck_time = 0
    findPanels = FindBodies("panel")
    openableFound = FindBodies("openable")

    nonOpenableArray = {}
    openableArray = {}
    
    openableGroupArray = {}
    openableIndexFound = {}

    crash_cleanup_done = false
    initial_panel_voxels = {}
    for _, panel in ipairs(findPanels) do
        for _, shape in ipairs(GetBodyShapes(panel)) do panel_shape_ruined(shape) end
    end
    for _, panel in ipairs(openableFound) do
        for _, shape in ipairs(GetBodyShapes(panel)) do panel_shape_ruined(shape) end
    end
    allOpened = true
    
    inspect = false
    inspectShape = nil
    panelOpenSpeed = 1

    inspect = false

    for i=1, #findPanels do
        local panel = findPanels[i]
        local shape = GetBodyShapes(panel)[1]
        if valid_panel_handle(shape) then
            local joint = GetShapeJoints(shape)[1]
            SetTag(shape, "nocull")
            if HasTag(panel, "trigger") then
                inspectShape = shape
                set_aircraft_interaction(shape, "Inspect")
            end
            nonOpenableArray[#nonOpenableArray+1] = {body = panel, shape = shape, joint = joint, destroyed = false}
        end
    end

    for i=1, #openableFound do
        local panel = openableFound[i]
        local shape = {}
        for _, part in ipairs(GetBodyShapes(panel)) do
            if not HasTag(part, "interior") then shape[#shape + 1] = part end
        end
        local joint = nil
        local triggers = {shape[1]}

        for j=1, #shape do
            local s = shape[j]
            local jo = GetShapeJoints(s)[1]
            if not (jo == nil) then
                joint = jo
            end
            set_collision_filter(s, 2, 255-2)

            if j > 1 and HasTag(s, "trigger") then
                table.insert(triggers, s)
            end
        end
        
        local tag = GetTagValue(panel, "openable")
        local open = 1
        local close = 1
        local link = 0
        
        if HasTag(panel, "open") then
            open = tonumber(GetTagValue(panel, "open")) or 1
        end

        if HasTag(panel, "close") then
            close = tonumber(GetTagValue(panel, "close")) or 1
        end

        if HasTag(panel, "link") then
            link = tonumber(GetTagValue(panel, "link"))
        end

        if (tag == "") then
            openableArray[#openableArray+1] = {body = panel, shape = triggers, joint = joint, open = open, close = close, active = false, enter = HasTag(panel, "enter"), auto = HasTag(panel, "auto"), destroyed = false, link = link}
        else
            local found = false

            for k=1, #openableIndexFound do
                if openableIndexFound[k] == tag then
                    found = true
                end
            end
    
            if not found then
                openableIndexFound[#openableIndexFound+1] = tag
            end
        end
    end

    for i=1, #openableIndexFound do
        local num = openableIndexFound[i]
        local triggerShape = nil
        local linkedPanels = {}

        for k=1, #openableFound do
            local panel = openableFound[k]
            local tag = GetTagValue(panel, "openable")

            local shape = tag == num and GetBodyShapes(panel)[1]
            if shape and valid_panel_handle(shape) then
                local joint = GetShapeJoints(shape)[1]
                local open = 1
                local close = 1
                
                if HasTag(panel, "trigger") then
                    triggerShape = shape
                end
                if HasTag(panel, "open") then
                    open = tonumber(GetTagValue(panel, "open"))
                end
                if HasTag(panel, "close") then
                    close = tonumber(GetTagValue(panel, "close"))
                end
                
                linkedPanels[#linkedPanels+1] = {shape = {shape}, joint = joint, open = open, close = close, destroyed = false}
            end
        end
        openableGroupArray[#openableGroupArray+1] = {trigger = triggerShape, openables = linkedPanels, active = false}
    end
end

function openingGroupFUNC()
    for _, group in ipairs(openableGroupArray) do
        local trigger = group.trigger
        local manual = not panel_shape_ruined(trigger)
        if manual and player_interacted_with(trigger) then
            group.active = not group.active
        end

        for _, panel in ipairs(group.openables) do
            if not panel.destroyed then
                local shape = panel.shape[1]
                if panel_shape_ruined(shape) then
                    panel.destroyed = true
                    clear_aircraft_interaction(shape)
                    if shape == group.trigger then
                        group.trigger = nil
                    end
                    release_panel_joint(panel)
                else
                    if valid_panel_handle(panel.joint) then
                        SetJointMotor(panel.joint, group.active and -panel.open or panel.close)
                    end
                    set_collision_filter(shape, 2, 255-2)
                    if manual and shape == trigger then
                        set_aircraft_interaction(shape, group.active and "Close" or "Open")
                    elseif HasTag(shape, "ava_near_interact") then
                        clear_aircraft_interaction(shape)
                    end
                end
            end
        end
    end
end

function openingFUNC()
    local spawning = HasTag(aircraft.vehicle, "spawning")
    local entered = aircraft.inside and not was_inside
    was_inside = aircraft.inside
    for _, panel in ipairs(openableArray) do
        if not panel.destroyed and valid_panel_handle(panel.body) then
            local activate = false
            for _, shape in ipairs(GetBodyShapes(panel.body)) do
                set_collision_filter(shape, 2, 255-2)
                if player_interacted_with(shape) then activate = true end
            end
            if activate then panel.active = not panel.active end

            if spawning or (entered and panel.enter) then
                panel.active = false
            elseif panel.auto and not allOpened and not aircraft.inside then
                panel.active = true
            end
        end
    end

    allOpened = true
end

function panelsFUNC()
    if not panel_shape_ruined(inspectShape) then
        set_aircraft_interaction(inspectShape, "Inspect")
    end
    if player_interacted_with(inspectShape) ~= nil then
        inspect = not inspect
        for _, panel in ipairs(nonOpenableArray) do
            panel.active = inspect
        end
        for _, group in ipairs(openableGroupArray) do
            group.active = inspect
        end
        for _, panel in ipairs(openableArray) do
            panel.active = inspect
        end
    end

    for _, panel in ipairs(nonOpenableArray) do
        if not panel.destroyed then
            local shape = panel.shape
            if panel_shape_ruined(shape) then
                panel.destroyed = true
                clear_aircraft_interaction(shape)
                if shape == inspectShape then
                    inspectShape = nil
                end
                release_panel_joint(panel)
            else
                set_collision_filter(shape, 2, 255-2)
                if valid_panel_handle(panel.joint) then
                    if panel.active then
                        SetJointMotor(panel.joint, -panelOpenSpeed)
                    else
                        SetJointMotorTarget(panel.joint, 0, panelOpenSpeed)
                    end
                end
            end
        end
    end

    for _, panel in ipairs(openableArray) do
        if not panel.destroyed then
            for _, shape in ipairs(panel.shape) do
                if panel_shape_ruined(shape) then
                    panel.destroyed = true
                    break
                end
            end

            if panel.destroyed then
                for _, shape in ipairs(panel.shape) do
                    clear_aircraft_interaction(shape)
                end
                release_panel_joint(panel)
            else
                for _, shape in ipairs(panel.shape) do
                    set_aircraft_interaction(shape, panel.active and "Close" or "Open")
                end
                if valid_panel_handle(panel.joint) then
                    SetJointMotor(panel.joint, panel.active and -panel.open or panel.close)
                end
            end
        end
    end
end

function interact_tick()
    local jolt = wreck_jolt()
    if not aircraft.crashed then
        panelsFUNC()
        openingFUNC()
        openingGroupFUNC()

        if aircraft.inside then
            allOpened = false
        end
    elseif not crash_cleanup_done then
        crash_cleanup_done = true

        if valid_panel_handle(aircraft.vehicle) then
            SetTag(aircraft.vehicle, "nodrive")
        end
        for _, shape in ipairs(FindShapes("interact")) do
            clear_aircraft_interaction(shape)
        end
        for _, body in ipairs(FindBodies("interact")) do
            if valid_panel_handle(body) then RemoveTag(body, "interact") end
        end

        for _, panel in ipairs(nonOpenableArray) do
            if not panel.destroyed then add_wreck_part({panel.shape}, panel.joint) end
        end

        for _, panel in ipairs(openableArray) do
            if not panel.destroyed then add_wreck_part(panel.shape, panel.joint) end
        end

        for _, group in ipairs(openableGroupArray) do
            for _, panel in ipairs(group.openables) do
                if not panel.destroyed then add_wreck_part(panel.shape, panel.joint) end
            end
        end
    end

    if aircraft.crashed then wreck_parts_tick(jolt) end
end
