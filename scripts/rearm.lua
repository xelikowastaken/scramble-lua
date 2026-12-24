local rearm_reach = 7
local rearm_duration = 20
local rearm_scan_interval = 0.5
local rearm_sound_interval = 0.35

local rearm_scan_time
local rearm_crate = false
local rearm_sound_time = 0
local rearm_carry = {}

local function find_rearm_crate()
    for _, crate in ipairs(FindBodies("ava_ammo_crate", true)) do
        local position = TransformToParentPoint(GetBodyTransform(crate), GetBodyCenterOfMass(crate))
        local hit, point = GetBodyClosestPoint(aircraft.body, position)
        if hit and VecLength(VecSub(point, position)) < rearm_reach then return true end
    end
    return false
end

local function crate_nearby()
    local now = GetTime()
    if not rearm_scan_time or now < rearm_scan_time or now - rearm_scan_time >= rearm_scan_interval then
        rearm_scan_time = now
        rearm_crate = find_rearm_crate()
    end
    return rearm_crate
end

local function gun_store(gun)
    local capacity = param.weapons[gun.name].ammo
    return {
        key = gun.name, count = gun.ammo, capacity = capacity,
        load = function(amount)
            gun.ammo = math.min(gun.ammo + amount, capacity)
            weapons_data[gun.name].ammo = gun.ammo
        end,
    }
end

local function load_next_pylon()
    local emptiest, lowest
    for _, pylon in ipairs(pylons_list) do
        local capacity = #pylon.projectiles_save
        if not pylon.destroyed and #pylon.projectiles < capacity then
            local filled = #pylon.projectiles / capacity
            if not lowest or filled < lowest then emptiest, lowest = pylon, filled end
        end
    end
    if emptiest then restore_pylon_projectile(emptiest) end
end

local function rearm_stores()
    local stores = {}
    for _, cannon in ipairs(cannon_list) do
        if not cannon.destroyed then stores[#stores + 1] = gun_store(cannon) end
    end
    for _, turret in ipairs(turret_list) do
        if IsHandleValid(turret.body) and turret.barrels[1] and IsHandleValid(turret.barrels[1]) then
            stores[#stores + 1] = gun_store(turret)
        end
    end

    local loaded, capacity = 0, 0
    for _, pylon in ipairs(pylons_list) do
        if not pylon.destroyed then
            loaded = loaded + #pylon.projectiles
            capacity = capacity + #pylon.projectiles_save
        end
    end
    if capacity > 0 then
        stores[#stores + 1] = {
            key = "pylons", count = loaded, capacity = capacity, audible = true,
            load = function(amount)
                for _ = 1, amount do load_next_pylon() end
            end,
        }
    end
    if flare_capacity > 0 then
        stores[#stores + 1] = {
            key = "flares", count = flare_count, capacity = flare_capacity, audible = true,
            load = function(amount) flare_count = math.min(flare_count + amount, flare_capacity) end,
        }
    end
    return stores
end

local function rearm_state(dt)
    if aircraft.crashed or infinite_ammo or not (weapons_spawned or flare_capacity > 0) then return nil end
    if HasTag(aircraft.vehicle, "spawning") or HasTag(aircraft.vehicle, "weapon") then return nil end
    if not crate_nearby() then return nil end

    local stores = rearm_stores()
    if #stores == 0 then return nil end
    local filled = 0
    local full = true
    for _, store in ipairs(stores) do
        filled = filled + store.count / store.capacity / #stores
        full = full and store.count >= store.capacity
    end

    local running = aircraft.startup or (aircraft.engines.working or 0) > 0
    if full then return not running and "full" or nil end
    if running then
        if VecLength(GetBodyVelocity(aircraft.body)) > 3 then return nil end
        return aircraft.startup and "engine" or "wait"
    end

    for _, store in ipairs(stores) do
        if store.count < store.capacity then
            local carry = (rearm_carry[store.key] or 0) + store.capacity * dt / rearm_duration
            local amount = math.min(math.floor(carry), store.capacity - store.count)
            rearm_carry[store.key] = carry - math.floor(carry)
            if amount > 0 then
                store.load(amount)
                if store.audible and math.abs(GetTime() - rearm_sound_time) >= rearm_sound_interval then
                    rearm_sound_time = GetTime()
                    aircraft_play_sound("clickdown.ogg", GetBodyTransform(aircraft.body).pos, 0.8, "mechanisms")
                end
            end
        end
    end
    return math.min(math.floor(filled * 100), 99)
end

function rearm_tick(dt)
    infinite_ammo = GetBool("savegame.mod.ava.keys.infinite_ammo")
    share("rearm", rearm_state(dt))
end
