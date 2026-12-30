-- Handcuffs, escorting, vehicles, searching and taking things from somebody.
local REACH = 3.0 -- metres
local VEHICLE_REACH = 6.0
local BAG = 'moneybag'

local Custody = {}
Police.Custody = Custody

---Kept while the server runs: leaving and coming back does not free a player, a restart does.
---@type table<string, 'hard' | 'soft'> by citizen id
local cuffedCitizens = {}

---@type table<number, true?> the players somebody is handcuffing
local busy = {}

-- Handcuffs ----------------------------------------------------------------------------------------

---@param target number
---@param kind? 'hard' | 'soft' nil: frees them
---@return boolean isDone
function Custody.setCuffs(target, kind)
    local player = Police.getPlayer(target)
    if not player then return false end

    cuffedCitizens[player.PlayerData.citizenid] = kind
    player.Functions.SetMetaData('ishandcuffed', kind ~= nil)

    -- Handcuffed, they can't hold somebody any more.
    if kind and ZexM.GetCarriedPlayer(target) then ZexM.PutDownPlayer(target) end

    TriggerClientEvent('police:client:SetCuffs', target, kind)
    TriggerEvent('police:server:CuffsChanged', target, kind)

    return true
end

exports('SetHandcuffed', function(target, isCuffed)
    return Custody.setCuffs(target, isCuffed and 'soft' or nil)
end)
exports('IsHandcuffed', Police.isCuffed)

---Officers can always handcuff. The others need the item, and somebody who gives up.
---@param source number
---@param target number
---@param isRemoving boolean
---@return string? problem
local function getCuffProblem(source, target, isRemoving)
    local isOfficer = Police.getOfficer(source) ~= nil
    local item = Config.CuffItem

    if not isOfficer and not Config.CuffsForEveryone then return Lang:t('error.on_duty_police_only') end

    if item and not (isOfficer and isRemoving) and exports.ox_inventory:GetItemCount(source, item) < 1 then
        return Lang:t('error.no_cuff')
    end

    if isRemoving then return end
    if Police.getVehicle(target) or Police.getVehicle(source) then return Lang:t('error.vehicle_cuff') end

    if not isOfficer and not Police.isDown(target) and not Player(target).state.canSteal then
        return Lang:t('error.hands_up')
    end
end

---Handcuffs a player, or frees them.
---@param target number
---@param isSoft? boolean they can walk
lib.callback.register('ascend-policejob:cuff', function(source, target, isSoft)
    local player, problem = Police.getTarget(source, target, REACH)
    if not player then return false, problem end
    if busy[target] or busy[source] then return false, Lang:t('error.busy') end

    local isRemoving = Police.isCuffed(target)

    problem = getCuffProblem(source, target, isRemoving)
    if problem then return false, problem end

    busy[target], busy[source] = true, true

    if not isRemoving then
        TriggerClientEvent('police:client:PlayCuffing', target, 'target', source)
        TriggerClientEvent('police:client:PlayCuffing', source, 'officer', target)
    end

    Wait(isRemoving and 1000 or Config.CuffTime)
    busy[target], busy[source] = nil, nil

    -- They may have run away, or left.
    if not Police.isAble(source) or not Police.getPlayer(target) or not Police.isNear(source, target, REACH + 1.0) then
        return false, Lang:t('error.got_away')
    end

    if isRemoving then
        Custody.setCuffs(target)
        Police.notify(target, Lang:t('success.uncuffed'), 'success')

        return true, Lang:t('success.uncuffed_player')
    end

    Custody.setCuffs(target, isSoft and 'soft' or 'hard')
    Police.notify(target, Lang:t(isSoft and 'info.cuffed_walk' or 'info.cuff'), 'primary')

    return true, Lang:t('success.cuffed_player')
end)

---@param player table
AddEventHandler('Ascend:Server:PlayerLoaded', function(player)
    local data = player.PlayerData
    local kind = cuffedCitizens[data.citizenid]

    if kind then return TriggerClientEvent('police:client:SetCuffs', data.source, kind) end
    if data.metadata.ishandcuffed then Custody.setCuffs(data.source) end
end)

---The game of a player asks once it is ready, after a restart of this script too.
lib.callback.register('ascend-policejob:getCuffs', function(source)
    local player = Police.getPlayer(source)
    if not player or not player.PlayerData.metadata.ishandcuffed then return end

    local citizenId = player.PlayerData.citizenid
    cuffedCitizens[citizenId] = cuffedCitizens[citizenId] or 'soft'

    return cuffedCitizens[citizenId]
end)

if Config.CuffItem then
    Ascend.Functions.CreateUseableItem(Config.CuffItem, function(source)
        TriggerClientEvent('police:client:CuffPlayer', source, true)
    end)
end

-- Escorting ----------------------------------------------------------------------------------------
-- ZexM does it all: who holds whom, what the others see, and when it ends by itself.

local isCarryOffShown = false

---@param problem? string what ZexM answered
---@return string text
local function toCarryText(problem)
    if problem == 'off' then
        if not isCarryOffShown then
            isCarryOffShown = true
            lib.print.warn('escorting needs this line in config.cfg: setr 6m_porter 1')
        end

        return Lang:t('error.escort_off')
    end

    return Lang:t(problem == 'far' and 'error.none_nearby' or 'error.impossible')
end

lib.callback.register('ascend-policejob:escort', function(source, target)
    if ZexM.GetCarriedPlayer(source) then
        ZexM.PutDownPlayer(source)
        return true
    end

    local player, problem = Police.getTarget(source, target, REACH)
    if not player then return false, problem end

    local isDown = Police.isDown(target)

    if not Police.getOfficer(source) and not isDown and not Police.isCuffed(target) then
        return false, Lang:t('error.not_cuffed_dead')
    end

    local isDone, answer = ZexM.CarryPlayer(source, target, isDown and 'shoulder' or 'escort')

    return isDone == true, isDone ~= true and toCarryText(answer) or nil
end)

-- Vehicles -----------------------------------------------------------------------------------------

---@param source number
---@param netId any
---@return table? vehicle nil if they are not next to it
local function getVehicleNear(source, netId)
    local vehicle = math.type(netId) == 'integer' and ZexM.GetNetworkVehicle(netId)
    if not vehicle or not Police.isAble(source) then return end

    return #(Police.getCoords(source) - vec3(vehicle.x, vehicle.y, vehicle.z)) <= VEHICLE_REACH and vehicle or nil
end

lib.callback.register('ascend-policejob:putInVehicle', function(source, netId)
    if not getVehicleNear(source, netId) then return false, Lang:t('error.too_far') end
    if not ZexM.GetCarriedPlayer(source) then return false, Lang:t('error.not_escorting') end

    local isDone, answer = ZexM.PutCarriedPlayerInVehicle(source, netId)

    return isDone == true, isDone ~= true and toCarryText(answer) or nil
end)

---Officers take everybody out, the others only somebody who can't move by themselves.
lib.callback.register('ascend-policejob:takeOutOfVehicle', function(source, netId)
    if not getVehicleNear(source, netId) then return false, Lang:t('error.too_far') end

    local isOfficer = Police.getOfficer(source) ~= nil
    local count = 0

    for _, player in pairs(ZexM.GetVehicleOccupants(netId)) do
        if player ~= source and (isOfficer or Police.isCuffed(player) or Police.isDown(player)) then
            count = count + 1
            TriggerClientEvent('police:client:LeaveVehicle', player)
        end
    end

    return count > 0, count == 0 and Lang:t('error.nobody_inside') or nil
end)

-- Searching and taking -----------------------------------------------------------------------------

---ox_inventory opens the window and checks the rest.
RegisterNetEvent('police:server:SearchPlayer', function(target)
    local source = source
    if not Police.getTarget(source, target, REACH) then return end

    if Police.getOfficer(source) then
        Police.notify(target, Lang:t('info.being_searched'), 'primary')
    elseif Player(target).state.canSteal then
        Police.notify(target, Lang:t('info.being_robbed'), 'error')
    end
end, { debit = 1 })

lib.callback.register('ascend-policejob:seizeCash', function(source, target)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    local player, problem = Police.getTarget(source, target, REACH)
    if not player then return false, problem end

    local cash = player.PlayerData.money.cash
    if cash < 1 then return false, Lang:t('error.no_cash') end

    local metadata = { cash = cash, description = Lang:t('info.bag_content', { cash = cash }) }
    if not exports.ox_inventory:CanCarryItem(source, BAG, 1, metadata) then return false, Lang:t('error.no_room') end
    if not player.Functions.RemoveMoney('cash', cash, 'police-cash-seized') then return false, Lang:t('error.failed') end

    if not exports.ox_inventory:AddItem(source, BAG, 1, metadata) then
        player.Functions.AddMoney('cash', cash, 'police-cash-seized')
        return false, Lang:t('error.failed')
    end

    Police.notify(target, Lang:t('info.cash_confiscated'), 'error')

    return true, Lang:t('info.cash_found', { cash = cash })
end)

---The bag is evidence for an officer. Anybody else empties it into their pocket.
Ascend.Functions.CreateUseableItem(BAG, function(source, item)
    local player = Police.getPlayer(source)
    local cash = item and math.tointeger(tonumber((item.metadata or item.info or {}).cash))
    if not player or not cash or cash < 1 then return end
    if player.PlayerData.job.type == 'leo' then return Police.notify(source, Lang:t('error.bag_is_evidence'), 'error') end

    if exports.ox_inventory:RemoveItem(source, BAG, 1, nil, item.slot) then
        player.Functions.AddMoney('cash', cash, 'money-bag')
    end
end)

lib.callback.register('ascend-policejob:seizeDriverLicense', function(source, target)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    local player, problem = Police.getTarget(source, target, REACH)
    if not player then return false, problem end
    if not Police.Records.setLicense(player, 'driver', false) then return false, Lang:t('error.no_driver_license') end

    Police.notify(target, Lang:t('info.driving_license_confiscated'), 'error')

    return true, Lang:t('success.revoke_license')
end)

AddEventHandler('playerDropped', function()
    busy[source] = nil
end)
