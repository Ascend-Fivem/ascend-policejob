Ascend = exports['ascend-base']:GetCoreObject({ 'Functions', 'Commands', 'Shared', 'ZexM' })

-- What the files of the server share.
Police = {}

local JOB_TYPE = 'leo'
local MEDIC_TYPE = 'ems'

Police.groups = GetPoliceGroups(Ascend.Shared.Jobs)

-- Players ------------------------------------------------------------------------------------------

---@param source number 0 for the console of the server
---@param text string
---@param kind? 'success' | 'error' | 'primary'
function Police.notify(source, text, kind)
    if source == 0 then return print(text) end

    Ascend.Functions.Notify(source, text, kind)
end

---@param source any
---@return table? player
function Police.getPlayer(source)
    return math.type(source) == 'integer' and source > 0 and Ascend.Functions.GetPlayer(source) or nil
end

---@param source number
---@return vector3
function Police.getCoords(source)
    return GetEntityCoords(GetPlayerPed(source))
end

---@param source number
---@param target number
---@param distance number
---@return boolean
function Police.isNear(source, target, distance)
    return #(Police.getCoords(source) - Police.getCoords(target)) <= distance
end

---@param player table
---@return string
function Police.getName(player)
    local info = player.PlayerData.charinfo

    return ('%s %s'):format(info.firstname, info.lastname)
end

---@param source number
---@return table? player nil if they are not an officer on duty
function Police.getOfficer(source)
    local player = Police.getPlayer(source)
    local job = player and player.PlayerData.job

    return job and job.type == JOB_TYPE and job.onduty and player or nil
end

---@param source number
---@return boolean
function Police.isDown(source)
    local player = Police.getPlayer(source)
    local metadata = player and player.PlayerData.metadata

    return metadata ~= nil and (metadata.isdead == true or metadata.inlaststand == true)
end

---@param source number
---@return boolean
function Police.isCuffed(source)
    local player = Police.getPlayer(source)

    return player ~= nil and player.PlayerData.metadata.ishandcuffed == true
end

---Up and free: they can do something to somebody.
---@param source number
---@return boolean
function Police.isAble(source)
    return Police.getPlayer(source) ~= nil and not Police.isDown(source) and not Police.isCuffed(source)
end

---@param source number
---@param target any
---@param distance number
---@return table? player the one next to them
---@return string? problem
function Police.getTarget(source, target, distance)
    if not Police.isAble(source) then return nil, Lang:t('error.impossible') end

    local player = target ~= source and Police.getPlayer(target)
    if not player or not Police.isNear(source, target, distance) then return nil, Lang:t('error.none_nearby') end

    return player
end

---@return number[] players
function Police.getOfficers()
    return (Ascend.Functions.GetPlayersByJob(JOB_TYPE, true))
end

---@param accountName string
---@param amount number
---@param reason string
function Police.addToAccount(accountName, amount, reason)
    if GetResourceState('ascend-banking') ~= 'started' then return end

    exports['ascend-banking']:AddMoney(accountName, amount, reason)
end

---The percent sign has a meaning for the texts, and < and > for the windows.
---@param text any
---@param length number
---@return string? text nil if there is nothing to read
function Police.cleanText(text, length)
    if type(text) ~= 'string' then return end

    text = text:gsub('[%%<>~^%c]', ''):sub(1, length)

    return text:match('%S') and text or nil
end

---The vehicle a player is in. The server only knows who sits in each one.
---@param source number
---@return table? vehicle
---@return number? seat
function Police.getVehicle(source)
    for _, vehicle in ipairs(ZexM.GetNetworkVehicles()) do
        for seat, player in pairs(ZexM.GetVehicleOccupants(vehicle.id)) do
            if player == source then return vehicle, tonumber(seat) end
        end
    end
end

-- The number of officers ---------------------------------------------------------------------------

local function sendCopCount()
    local count = #Police.getOfficers()

    TriggerClientEvent('police:SetCopCount', -1, count)
    TriggerEvent('police:SetCopCount', count)
end

AddEventHandler('Ascend:Server:SetDuty', sendCopCount)
AddEventHandler('Ascend:Server:OnJobUpdate', sendCopCount)

---One call for all the changes at the end of a login or of a departure.
local function sendCopCountLater()
    SetTimeout(1000, sendCopCount)
end

AddEventHandler('Ascend:Server:PlayerLoaded', sendCopCountLater)
AddEventHandler('Ascend:Server:OnPlayerUnload', sendCopCountLater)
AddEventHandler('playerDropped', sendCopCountLater)

exports('GetCopCount', function() return #Police.getOfficers() end)

Ascend.Functions.CreateCallback('police:GetCops', function(_, cb)
    cb(#Police.getOfficers())
end)

Ascend.Functions.CreateCallback('police:server:IsPoliceForcePresent', function(_, cb)
    cb(#Police.getOfficers() > 0)
end)

-- Calls to the police --------------------------------------------------------------------------------

---@param coords vector3
---@param text string
function Police.alert(coords, text)
    for _, officer in ipairs(Police.getOfficers()) do
        TriggerClientEvent('police:client:policeAlert', officer, coords, text)
    end
end

exports('Alert', Police.alert)

---The call is where the player is, whatever their game says.
RegisterNetEvent('police:server:policeAlert', function(text)
    local source = source
    text = Police.cleanText(text, 200)

    if text and Police.getPlayer(source) then Police.alert(Police.getCoords(source), text) end
end, { debit = 1 })

RegisterNetEvent('police:server:SendPoliceEmergencyAlert', function()
    local source = source
    local officer = Police.getOfficer(source)
    if not officer then return end

    Police.alert(Police.getCoords(source), Lang:t('info.officer_down', {
        lastname = officer.PlayerData.charinfo.lastname,
        callsign = officer.PlayerData.metadata.callsign
    }))
end, { debit = 1 })

-- Colleagues on the map ------------------------------------------------------------------------------

---@param players number[]
---@param kind 'police' | 'ambulance'
---@param list table[]
local function addColleagues(players, kind, list)
    for _, source in ipairs(players) do
        local player = Police.getPlayer(source)

        if player then
            local coords = Police.getCoords(source)
            local label = ('%s | %s'):format(Police.getName(player), player.PlayerData.metadata.callsign or '')

            list[#list + 1] = { id = source, kind = kind, label = label, x = coords.x, y = coords.y, z = coords.z }
        end
    end
end

if Config.DutyBlips then
    CreateThread(function()
        while true do
            Wait(Config.DutyBlipInterval * 1000)

            local list = {}

            addColleagues(Police.getOfficers(), 'police', list)
            addColleagues((Ascend.Functions.GetPlayersByJob(MEDIC_TYPE, true)), 'ambulance', list)

            for _, colleague in ipairs(#list > 1 and list or {}) do
                TriggerClientEvent('police:client:UpdateBlips', colleague.id, list)
            end
        end
    end)
end
