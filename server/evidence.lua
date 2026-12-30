-- Bullet casings, blood and fingerprints on the ground, and what can be seen on a player.
-- The server sees where they are left: nothing here comes from the game of a player.
local EMPTY_BAG = 'empty_evidence_bag'
local FULL_BAG = 'filled_evidence_bag'
local TAKE_DISTANCE = 3.0 -- metres
local CLEAR_DISTANCE = 12.0
local SAME_SPOT = 2.0 -- metres: two traces of a kind closer than this are only one
local MAX_STATUS_TIME = 3600

local Evidence = {}
Police.Evidence = Evidence

---@class Trace
---@field id number
---@field kind 'casing' | 'blood' | 'fingerprint'
---@field coords vector3
---@field label string what an officer sees
---@field owner string who left it: never sent to the games
---@field bag table what goes in the evidence bag
---@field expiresAt number

---@type Trace[] the oldest first
local traces = {}
local lastId = 0

---@param kind string
---@param coords vector3
---@param owner string
---@return boolean
local function isAlreadyThere(kind, coords, owner)
    for _, trace in ipairs(traces) do
        if trace.kind == kind and trace.owner == owner and #(trace.coords - coords) < SAME_SPOT then return true end
    end

    return false
end

---@param kind 'casing' | 'blood' | 'fingerprint'
---@param source number who leaves it
---@param label string
---@param bag table
local function addTrace(kind, source, label, bag)
    local player = Police.getPlayer(source)
    if not player then return end

    local coords = Police.getCoords(source)
    local owner = ('%s:%s'):format(player.PlayerData.citizenid, bag.weapon or '')
    if isAlreadyThere(kind, coords, owner) then return end
    if #traces >= Config.MaxEvidence then table.remove(traces, 1) end

    lastId = lastId + 1
    bag.type = kind
    bag.label = label

    traces[#traces + 1] = {
        id = lastId,
        kind = kind,
        coords = coords,
        label = label,
        owner = owner,
        bag = bag,
        expiresAt = GetGameTimer() + Config.EvidenceTime * 60000
    }
end

CreateThread(function()
    while true do
        Wait(30000)

        while traces[1] and traces[1].expiresAt < GetGameTimer() do
            table.remove(traces, 1)
        end
    end
end)

-- Leaving traces -----------------------------------------------------------------------------------

---@param source number
local function addBlood(source)
    local player = Police.getPlayer(source)
    if not player then return end

    local dna = Police.Records.getDna(player)
    local bloodType = player.PlayerData.metadata.bloodtype

    addTrace('blood', source, Lang:t('info.blood'), {
        dna = dna,
        bloodtype = bloodType,
        description = Lang:t('info.blood_text', { type = bloodType, dna = dna })
    })
end

---@param source number
local function addCasing(source)
    local weapon = exports.ox_inventory:GetCurrentWeapon(source)
    if not weapon or not weapon.metadata or not weapon.metadata.ammo then return end

    local serial = weapon.metadata.serial or Lang:t('evidence.serial_not_visible')

    addTrace('casing', source, Lang:t('info.casing'), {
        weapon = weapon.name,
        serial = serial,
        description = Lang:t('info.casing_text', { weapon = weapon.label, serial = serial })
    })
    Evidence.setStatus(source, 'gunpowder', Config.GunpowderTime)
end

---ox_inventory hears of every shot this way: the rounds left in the weapon.
RegisterNetEvent('ox_inventory:updateWeapon', function(action)
    local source = source
    if action == 'ammo' then addCasing(source) end
end)

-- From ascend-ambulancejob, when somebody bleeds.
RegisterNetEvent('evidence:server:CreateBloodDrop', function()
    addBlood(source)
end, { debit = 1 })

-- For scripts of yours, when somebody touches something.
RegisterNetEvent('evidence:server:CreateFingerDrop', function()
    local source = source
    local player = Police.getPlayer(source)
    if not player then return end

    local fingerprint = player.PlayerData.metadata.fingerprint

    addTrace('fingerprint', source, Lang:t('info.fingerprint'), {
        fingerprint = fingerprint,
        description = Lang:t('info.fingerprint_text', { fingerprint = fingerprint })
    })
end, { debit = 1 })

-- ZexM: a bullet hit somebody.
AddEventHandler('sixm:playerShot', function(victim)
    addBlood(math.tointeger(tonumber(victim)) or 0)
end)

-- Taking them --------------------------------------------------------------------------------------

---Uses an empty bag and gives a full one.
---@param source number
---@param metadata table
---@return boolean isDone
---@return string text
function Evidence.fillBag(source, metadata)
    local inventory = exports.ox_inventory

    if inventory:GetItemCount(source, EMPTY_BAG) < 1 then return false, Lang:t('error.have_evidence_bag') end
    if not inventory:RemoveItem(source, EMPTY_BAG, 1) then return false, Lang:t('error.failed') end

    if not inventory:AddItem(source, FULL_BAG, 1, metadata) then
        inventory:AddItem(source, EMPTY_BAG, 1)
        return false, Lang:t('error.no_room')
    end

    return true, Lang:t('success.evidence_taken')
end

---The traces around an officer, the closest first.
lib.callback.register('ascend-policejob:getEvidence', function(source)
    if not Police.getOfficer(source) then return {} end

    local coords = Police.getCoords(source)
    local list = {}

    for _, trace in ipairs(traces) do
        local distance = #(coords - trace.coords)

        if distance <= Config.EvidenceDistance then
            list[#list + 1] = {
                id = trace.id,
                kind = trace.kind,
                label = trace.label,
                coords = trace.coords,
                distance = distance
            }
        end
    end

    table.sort(list, function(a, b) return a.distance < b.distance end)

    return list
end)

lib.callback.register('ascend-policejob:takeEvidence', function(source, id)
    if not Police.getOfficer(source) or not Police.isAble(source) then
        return false, Lang:t('error.on_duty_police_only')
    end

    for index, trace in ipairs(traces) do
        if trace.id == id and #(Police.getCoords(source) - trace.coords) <= TAKE_DISTANCE then
            local isDone, text = Evidence.fillBag(source, trace.bag)
            if isDone then table.remove(traces, index) end

            return isDone, text
        end
    end

    return false, Lang:t('error.too_far')
end)

---@param kind 'casing' | 'blood'
lib.callback.register('ascend-policejob:clearEvidence', function(source, kind)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    local coords = Police.getCoords(source)

    for index = #traces, 1, -1 do
        local trace = traces[index]
        if trace.kind == kind and #(coords - trace.coords) <= CLEAR_DISTANCE then table.remove(traces, index) end
    end

    return true, Lang:t(kind == 'blood' and 'success.blood_clear' or 'success.bullet_casing_removed')
end)

-- What can be seen on a player -----------------------------------------------------------------------

---@type table<number, table<string, number>?> when each state ends
local statuses = {}

---@param source number
---@param name any a key of Config.Statuses
---@param seconds any
function Evidence.setStatus(source, name, seconds)
    seconds = tonumber(seconds)
    if type(name) ~= 'string' or not Config.Statuses[name] or not seconds then return end

    seconds = math.min(math.max(seconds, 0), MAX_STATUS_TIME)
    statuses[source] = statuses[source] or {}
    statuses[source][name] = GetGameTimer() + math.floor(seconds * 1000)
end

RegisterNetEvent('evidence:server:SetStatus', function(name, seconds)
    local source = source
    if Police.getPlayer(source) then Evidence.setStatus(source, name, seconds) end
end, { debit = 3 })

lib.callback.register('ascend-policejob:getStatus', function(source, target)
    if not Police.getOfficer(source) then return nil, Lang:t('error.on_duty_police_only') end

    local player, problem = Police.getTarget(source, target, TAKE_DISTANCE)
    if not player then return nil, problem end

    local list = {}

    for name, endsAt in pairs(statuses[target] or {}) do
        if endsAt > GetGameTimer() then list[#list + 1] = Config.Statuses[name] end
    end

    table.sort(list)

    return list
end)

AddEventHandler('playerDropped', function()
    statuses[source] = nil
end)
