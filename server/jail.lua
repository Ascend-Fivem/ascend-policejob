-- The jail: a player stays close to their cell until their time is over, also after they leave and come back.
local REACH = 10.0 -- metres, between the officer and the player
local CHECK_INTERVAL = 5000
local MINUTE = 60000

local Jail = {}
Police.Jail = Jail

---@class Prisoner
---@field releaseAt number
---@field cell StationPoint
---@field awaySince? number

---@type table<number, Prisoner?>
local prisoners = {}

---@param coords vector3
---@param kind 'cell' | 'release'
---@return StationPoint? point one of the closest station that has some
local function getPoint(coords, kind)
    local nearest = Police.Stations.findNearest(coords, kind)
    if not nearest then return end

    local points = GetPoints(nearest.station, kind)

    return points[math.random(#points)]
end

---@param player table
---@param minutes number
---@return boolean isDone
local function lockUp(player, minutes)
    local source = player.PlayerData.source
    local cell = getPoint(Police.getCoords(source), 'cell')
    if not cell then return false end

    prisoners[source] = { releaseAt = GetGameTimer() + minutes * MINUTE, cell = cell }
    player.Functions.SetMetaData('injail', minutes)

    Police.Stations.teleport(source, cell)
    TriggerClientEvent('police:client:SetJailTime', source, minutes)

    return true
end

---@param source number
---@param target any
---@param minutes any
---@return boolean isDone
---@return string text
function Jail.send(source, target, minutes)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    local player, problem = Police.getTarget(source, target, REACH)
    if not player then return false, problem end

    minutes = math.tointeger(tonumber(minutes))
    if not minutes or minutes < 1 then return false, Lang:t('error.time_higher') end
    if minutes > Config.MaxJailTime then return false, Lang:t('error.time_max', { time = Config.MaxJailTime }) end
    if Police.isDown(target) then return false, Lang:t('error.impossible') end
    if not Police.Stations.findNearest(Police.getCoords(source), 'cell') then return false, Lang:t('error.no_cell') end

    if ZexM.GetPlayerCarrier(target) then ZexM.PutDownPlayer(ZexM.GetPlayerCarrier(target)) end
    if Police.isCuffed(target) then Police.Custody.setCuffs(target) end

    -- Never twice: the second time would replace what is kept from the first one.
    if Config.JailTakesItems and not player.PlayerData.metadata.itemsheld then
        player.Functions.SetMetaData('itemsheld', true)
        exports.ox_inventory:ConfiscateInventory(target)
    end

    player.Functions.SetMetaData('criminalrecord', { hasRecord = true, date = os.date('%Y-%m-%d') })
    lockUp(player, minutes)
    Police.notify(target, Lang:t('info.jailed', { time = minutes }), 'error')

    return true, Lang:t('info.sent_jail_for', { time = minutes })
end

---@param target any
---@return boolean isDone
---@return string text
function Jail.release(target)
    local player = Police.getPlayer(target)
    if not player then return false, Lang:t('error.not_online') end
    if (tonumber(player.PlayerData.metadata.injail) or 0) <= 0 then return false, Lang:t('error.not_in_jail') end

    prisoners[target] = nil
    player.Functions.SetMetaData('injail', 0)

    if player.PlayerData.metadata.itemsheld then
        player.Functions.SetMetaData('itemsheld', false)
        exports.ox_inventory:ReturnInventory(target)
    end

    local exit = getPoint(Police.getCoords(target), 'release') or getPoint(Police.getCoords(target), 'station')
    if exit and not Police.isDown(target) then Police.Stations.teleport(target, exit) end

    TriggerClientEvent('police:client:SetJailTime', target, 0)
    Police.notify(target, Lang:t('success.released'), 'success')

    return true, Lang:t('success.released_player')
end

lib.callback.register('ascend-policejob:jail', Jail.send)

---@param source number
---@param prisoner Prisoner
local function bringBack(source, prisoner)
    local distance = #(Police.getCoords(source) - ToCoords(prisoner.cell))

    if distance <= Config.JailRadius or Police.isDown(source) then
        prisoner.awaySince = nil
        return
    end

    prisoner.awaySince = prisoner.awaySince or GetGameTimer()
    if GetGameTimer() - prisoner.awaySince < Config.JailGrace * 1000 then return end

    prisoner.awaySince = nil
    Police.Stations.teleport(source, prisoner.cell)
end

CreateThread(function()
    while true do
        Wait(CHECK_INTERVAL)

        for source, prisoner in pairs(prisoners) do
            local player = Police.getPlayer(source)
            local minutes = math.ceil((prisoner.releaseAt - GetGameTimer()) / MINUTE)

            if not player then
                prisoners[source] = nil
            elseif minutes <= 0 then
                Jail.release(source)
            else
                if player.PlayerData.metadata.injail ~= minutes then
                    player.Functions.SetMetaData('injail', minutes)
                    TriggerClientEvent('police:client:SetJailTime', source, minutes)
                end

                bringBack(source, prisoner)
            end
        end
    end
end)

---A prisoner who comes back finishes their time. Without a cell any more, they are free.
---@param source number
local function resume(source)
    local player = Police.getPlayer(source)
    local minutes = player and tonumber(player.PlayerData.metadata.injail) or 0
    if not player or minutes <= 0 or prisoners[source] then return end

    if not lockUp(player, minutes) then Jail.release(source) end
end

-- After the character is in the world: before, another script would move them again.
RegisterNetEvent('police:server:PlayerReady', function()
    resume(source)
end, { debit = 1 })

AddEventHandler('Ascend:Server:OnPlayerUnload', function(source)
    prisoners[source] = nil
end)

AddEventHandler('playerDropped', function()
    prisoners[source] = nil
end)
