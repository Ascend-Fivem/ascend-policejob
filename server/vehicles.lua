-- The vehicles of the police, impounded vehicles, plates and radars.
local TAKE_DISTANCE = 15.0 -- metres, from the player to the point
local IMPOUND_REACH = 8.0
local SPOT_WIDTH = 4.0 -- metres: a vehicle closer than this is in the way
local RADAR_DISTANCE = 60.0
local RADAR_COOLDOWN = 30000

local Vehicles = {}
Police.Vehicles = Vehicles

---@type table<number, string?> the plates of the vehicles made here, by network id
local jobVehicles = {}

---@param vehicle table
---@return vector3
local function getVehicleCoords(vehicle)
    return vec3(vehicle.x, vehicle.y, vehicle.z)
end

---@return boolean
local function hasGarage()
    return GetResourceState('ascend-garage') == 'started'
end

-- The vehicles of the police -----------------------------------------------------------------------

---@param grade number
---@param model any
---@return boolean
local function isAuthorized(grade, model)
    for lowestGrade, vehicles in pairs(Config.AuthorizedVehicles) do
        if grade >= lowestGrade and vehicles[model] then return true end
    end

    return false
end

---@param netId any what the game of the player answered
---@param known table<number, true> the vehicles that were already there
---@return boolean
local function isNewVehicle(netId, known)
    if math.type(netId) ~= 'integer' or known[netId] then return false end

    local stop = GetGameTimer() + 3000

    while not ZexM.GetNetworkVehicle(netId) do
        if GetGameTimer() > stop then return false end

        Wait(100)
    end

    return true
end

---@type table<number, true?>
local busy = {}

---@param source number
---@param kind 'vehicle' | 'helicopter'
---@param model string
---@return boolean
---@return string? problem
local function takeVehicle(source, kind, model)
    local nearest = Police.Stations.findNearest(Police.getCoords(source), kind, TAKE_DISTANCE)
    if not nearest then return false, 'error.too_far' end

    local known = {}

    for _, vehicle in ipairs(ZexM.GetNetworkVehicles()) do
        known[vehicle.id] = true
        if #(getVehicleCoords(vehicle) - ToCoords(nearest.point)) < SPOT_WIDTH then return false, 'error.no_free_spot' end
    end

    local netId = Ascend.Functions.SpawnVehicle(source, model, nearest.point, true)
    if not isNewVehicle(netId, known) then return false, 'error.failed' end

    local plate = Lang:t('info.police_plate') .. math.random(1000, 9999)

    jobVehicles[netId] = plate
    TriggerClientEvent('police:client:SetPlate', source, netId, plate)

    return true
end

lib.callback.register('ascend-policejob:takeVehicle', function(source, kind, model)
    local officer = Police.getOfficer(source)
    if not officer then return false, Lang:t('error.on_duty_police_only') end
    if busy[source] then return false, Lang:t('error.busy') end

    if kind == 'helicopter' then
        model = Config.Helicopter
    elseif kind ~= 'vehicle' or not isAuthorized(officer.PlayerData.job.grade.level, model) then
        return false, Lang:t('error.impossible')
    end

    busy[source] = true
    local isDone, result, problem = pcall(takeVehicle, source, kind, model)
    busy[source] = nil

    if not isDone then
        lib.print.error(result)
        return false, Lang:t('error.failed')
    end

    return result, problem and Lang:t(problem)
end)

---With several players, ZexM has already brought a removed vehicle back once.
---@param netId number
---@return boolean isGone
local function removeVehicle(netId)
    for _ = 1, 3 do
        if not ZexM.GetNetworkVehicle(netId) then return true end

        ZexM.DeleteNetworkEntity(netId)
        Wait(500)
    end

    return not ZexM.GetNetworkVehicle(netId)
end

lib.callback.register('ascend-policejob:storeVehicle', function(source, netId)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    local vehicle = math.type(netId) == 'integer' and ZexM.GetNetworkVehicle(netId)
    if not vehicle or not jobVehicles[netId] then return false, Lang:t('error.not_police_vehicle') end

    local coords = getVehicleCoords(vehicle)
    local nearest = Police.Stations.findNearest(coords, { 'vehicle', 'helicopter' }, TAKE_DISTANCE)
    if not nearest or #(Police.getCoords(source) - coords) > TAKE_DISTANCE then return false, Lang:t('error.too_far') end
    if next(ZexM.GetVehicleOccupants(netId)) then return false, Lang:t('error.vehicle_in_use') end
    if not removeVehicle(netId) then return false, Lang:t('error.failed') end

    jobVehicles[netId] = nil

    return true, Lang:t('success.vehicle_stored')
end)

-- Impounded vehicles ---------------------------------------------------------------------------------

---@param netId any
---@param price? any what the owner pays to get it back in a garage. nil: the police keeps it
lib.callback.register('ascend-policejob:impound', function(source, netId, price)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    local vehicle = math.type(netId) == 'integer' and ZexM.GetNetworkVehicle(netId)
    if not vehicle or #(Police.getCoords(source) - getVehicleCoords(vehicle)) > IMPOUND_REACH then
        return false, Lang:t('error.too_far')
    end

    if next(ZexM.GetVehicleOccupants(netId)) then return false, Lang:t('error.vehicle_in_use') end

    if price ~= nil then
        price = math.tointeger(tonumber(price))
        if not price or price < 0 then return false, Lang:t('error.amount_higher') end
        if price > Config.MaxDepotPrice then return false, Lang:t('error.amount_max', { amount = Config.MaxDepotPrice }) end
    end

    local isOwned = vehicle.key and hasGarage() and exports['ascend-garage']:GetOwner(vehicle.key) ~= nil

    if isOwned then
        if not exports['ascend-garage']:Impound(vehicle.key, price) then return false, Lang:t('error.failed') end
    elseif not removeVehicle(netId) then
        return false, Lang:t('error.failed')
    end

    jobVehicles[netId] = nil

    if not isOwned then return true, Lang:t('success.removed_vehicle') end
    if price then return true, Lang:t('info.vehicle_taken_depot', { price = price }) end

    return true, Lang:t('info.vehicle_seized')
end)

---@param source number
---@return boolean
local function isAtImpound(source)
    return Police.getOfficer(source) ~= nil and Police.Stations.findNearest(Police.getCoords(source), 'impound', 5.0) ~= nil
end

lib.callback.register('ascend-policejob:getImpounded', function(source)
    if not isAtImpound(source) or not hasGarage() then return {} end

    return exports['ascend-garage']:GetImpounded()
end)

lib.callback.register('ascend-policejob:releaseVehicle', function(source, plate)
    if not isAtImpound(source) or not hasGarage() then return false, Lang:t('error.too_far') end
    if not exports['ascend-garage']:Release(plate) then return false, Lang:t('error.failed') end

    return true, Lang:t('success.impound_vehicle_removed')
end)

-- Plates -------------------------------------------------------------------------------------------

---@type table<string, string?> the reason, by plate. Until the server restarts
local flaggedPlates = {}

---@param plate any
---@param reason any
---@return boolean isDone
---@return string text
function Vehicles.flag(plate, reason)
    plate = CleanPlate(plate)
    reason = Police.cleanText(reason, 100)
    if not plate or not reason then return false, Lang:t('error.failed') end

    flaggedPlates[plate] = reason

    return true, Lang:t('success.vehicle_flagged', { plate = plate, reason = reason })
end

---@param plate any
---@return boolean isDone
---@return string text
function Vehicles.unflag(plate)
    plate = CleanPlate(plate)
    if not plate or not flaggedPlates[plate] then return false, Lang:t('error.vehicle_not_flag') end

    flaggedPlates[plate] = nil

    return true, Lang:t('info.unflag_vehicle', { vehicle = plate })
end

exports('IsPlateFlagged', function(plate)
    return flaggedPlates[CleanPlate(plate) or ''] ~= nil
end)

---@param plate string
---@return string? name
---@return string? vehicle
local function findOwner(plate)
    local owned = hasGarage() and exports['ascend-garage']:GetOwner(plate)
    if not owned then return end

    local player = Ascend.Functions.GetPlayerByCitizenId(owned.citizenid)
        or Ascend.Functions.GetOfflinePlayerByCitizenId(owned.citizenid)

    return player and Police.getName(player) or owned.citizenid, owned.name
end

---The plate the server knows. For the other vehicles, only the game can read it.
---@param netId any
---@param seen any
---@return string? plate
local function getPlate(netId, seen)
    local vehicle = math.type(netId) == 'integer' and ZexM.GetNetworkVehicle(netId)
    if not vehicle then return CleanPlate(seen) end
    if jobVehicles[netId] then return jobVehicles[netId] end

    local isOwned = vehicle.key and hasGarage() and exports['ascend-garage']:GetOwner(vehicle.key)

    return CleanPlate(isOwned and vehicle.key or seen)
end

---@class PlateInfo
---@field plate string
---@field owner? string
---@field vehicle? string
---@field reason? string
---@field isPolice? boolean

---@param netId? any nil: only the plate
---@param seen any the plate that was typed or read
lib.callback.register('ascend-policejob:getPlateInfo', function(source, netId, seen)
    if not Police.getOfficer(source) then return nil, Lang:t('error.on_duty_police_only') end

    local plate = getPlate(netId, seen)
    if not plate then return nil, Lang:t('error.no_plate') end

    local owner, vehicle = findOwner(plate)

    return {
        plate = plate,
        owner = owner,
        vehicle = vehicle,
        reason = flaggedPlates[plate],
        isPolice = math.type(netId) == 'integer' and jobVehicles[netId] ~= nil
    }
end)

-- Radars -------------------------------------------------------------------------------------------

---@type table<string, number?> when each plate can be seen again
local radarCooldowns = {}

---The game of the driver tells when it passes a radar. The server looks at the plate and at the place.
RegisterNetEvent('police:server:PassRadar', function(seen)
    local source = source
    local coords = Police.getPlayer(source) and Police.getCoords(source)
    local radar = coords and Police.Stations.findNearest(coords, 'radar', RADAR_DISTANCE)
    local vehicle = radar and Police.getVehicle(source)
    if not radar or not vehicle then return end

    local plate = getPlate(vehicle.id, seen)
    if not plate or not flaggedPlates[plate] or (radarCooldowns[plate] or 0) > GetGameTimer() then return end

    radarCooldowns[plate] = GetGameTimer() + RADAR_COOLDOWN
    Police.alert(ToCoords(radar.point), Lang:t('info.flagged_vehicle_radar', { plate = plate }))
end, { debit = 2 })
