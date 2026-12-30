Ascend = exports['ascend-base']:GetCoreObject({ 'Functions', 'Shared', 'ZexM' })

-- What the files of the game share.
Police = {
    cuffs = nil, ---@type 'hard' | 'soft' | nil
}

local JOB_TYPE = 'leo'
local USE_COMMAND = 'policeuse'

Police.groups = GetPoliceGroups(Ascend.Shared.Jobs)

local job
local isDown = false

---@param text string
---@param kind? 'success' | 'error' | 'primary'
function Police.notify(text, kind)
    Ascend.Functions.Notify(text, kind)
end

---Shows the answer of the server.
---@param isDone boolean?
---@param text? string
function Police.showResult(isDone, text)
    if isDone and not text then return end

    Police.notify(text or Lang:t('error.failed'), isDone and 'success' or 'error')
end

---@param name string
---@param ... any
function Police.ask(name, ...)
    Police.showResult(lib.callback.await('ascend-policejob:' .. name, false, ...))
end

-- The player ---------------------------------------------------------------------------------------

---@param metadata? table
local function readMetadata(metadata)
    isDown = metadata ~= nil and (metadata.isdead == true or metadata.inlaststand == true)
end

local function readPlayer()
    local playerData = exports['ascend-base']:GetPlayerData()

    job = playerData and playerData.job
    readMetadata(playerData and playerData.metadata)
end

readPlayer()

RegisterNetEvent('Ascend:Client:OnPlayerLoaded', readPlayer)
RegisterNetEvent('Ascend:Client:OnJobUpdate', readPlayer)
RegisterNetEvent('Ascend:Client:SetDuty', function(isOnDuty)
    if job then job.onduty = isOnDuty end
end)
RegisterNetEvent('Ascend:Client:OnPlayerUpdated', function(key, value)
    if key == 'metadata' then readMetadata(value) end
end)

-- How many officers are on duty, for the other scripts.
local copCount = 0

RegisterNetEvent('police:SetCopCount', function(count) copCount = count end)
exports('GetCopCount', function() return copCount end)

---@return boolean
function Police.isOfficer()
    return job ~= nil and job.type == JOB_TYPE and job.onduty == true
end

---@return number
function Police.getGrade()
    return job and job.grade and job.grade.level or 0
end

---Up and free: they can do something.
---@return boolean
function Police.isAble()
    return not isDown and not Police.cuffs
end

---@return boolean
function Police.isDown()
    return isDown
end

---@return boolean
function Police.isOnFoot()
    return Police.isAble() and not cache.vehicle
end

---@return boolean
function Police.isOfficerOnFoot()
    return Police.isOfficer() and Police.isOnFoot()
end

---@param distance number
---@return number? target the server id of the closest player
function Police.getClosestPlayer(distance)
    local player = lib.getClosestPlayer(GetEntityCoords(cache.ped), distance)
    if player then return GetPlayerServerId(player) end

    Police.notify(Lang:t('error.none_nearby'), 'error')
end

-- Gestures -----------------------------------------------------------------------------------------

---@param dict string
---@return boolean isLoaded
function Police.loadGestures(dict)
    if not DoesAnimDictExist(dict) then return false end

    RequestAnimDict(dict)
    local stop = GetGameTimer() + 3000

    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > stop then return false end

        Wait(50)
    end

    return true
end

---@param label string
---@param duration number
---@param scenario? string
---@return boolean isDone
function Police.progress(label, duration, scenario)
    if lib.progressActive() then return false end

    local isDone = lib.progressCircle({
        label = label,
        duration = duration,
        position = 'bottom',
        canCancel = true,
        anim = scenario and { scenario = scenario },
        disable = { combat = true, move = true, car = true }
    }) == true

    if not isDone then Police.notify(Lang:t('error.canceled'), 'error') end

    return isDone
end

-- One key for what is in front of the officer --------------------------------------------------------

---@type fun(): boolean[] each one answers true if it used the key
local keyActions = {}

---@param action fun(): boolean
function Police.onKey(action)
    keyActions[#keyActions + 1] = action
end

---The key of the player: they can change it.
---@return string
function Police.getKey()
    return ZexM.GetKeyMapping and ZexM.GetKeyMapping(USE_COMMAND) or 'G'
end

RegisterCommand(USE_COMMAND, function()
    for _, action in ipairs(keyActions) do
        if action() then return end
    end
end, false)
RegisterKeyMapping(USE_COMMAND, 'Police: let go of somebody, pick up evidence', 'keyboard', 'G')

-- For /controls of ascend-emotes.
AddEventHandler('ascend:controls:ask', function()
    if not Police.isOfficer() then return end

    TriggerEvent('ascend:controls:add', {
        title = 'Police',
        rows = {
            { keys = Police.getKey(), text = 'Let go of somebody, pick up evidence' },
            { keys = ZexM.GetKeyMapping and ZexM.GetKeyMapping('helicam') or Config.HeliCameraKey, text = 'Camera of the helicopter' },
            { keys = '/evidence', text = 'Look for evidence on the ground' },
            { keys = '/panic', text = 'Call for help' }
        }
    })
end)

-- Moving -------------------------------------------------------------------------------------------

---@param point StationPoint
RegisterNetEvent('police:client:Teleport', function(point)
    DoScreenFadeOut(500)
    Wait(600)
    Ascend.ZexM.Teleport(point.x, point.y, point.z, point.w)
    Wait(200)
    DoScreenFadeIn(500)
end)

-- Jail ---------------------------------------------------------------------------------------------

local isJailShown = false

---@param minutes number 0: free
RegisterNetEvent('police:client:SetJailTime', function(minutes)
    if minutes > 0 then
        isJailShown = true
        lib.showTextUI(Lang:t('info.jail_left', { time = minutes }), { position = 'top-center', icon = 'handcuffs' })
    elseif isJailShown then
        isJailShown = false
        lib.hideTextUI()
    end
end)

---The server puts a prisoner back in their cell once they are in the world.
local function tellReady()
    Wait(6000)
    TriggerServerEvent('police:server:PlayerReady')
end

RegisterNetEvent('Ascend:Client:OnPlayerLoaded', tellReady)
RegisterNetEvent('Ascend:Client:OnPlayerUnload', function()
    TriggerEvent('police:client:SetJailTime', 0)
end)

CreateThread(function()
    if job then tellReady() end
end)

-- Calls and colleagues -------------------------------------------------------------------------------

---@param coords vector3
---@param sprite string
---@param color number
---@param label string
---@return number blip
local function addBlip(coords, sprite, color, label)
    local blip = BlipAddForCoords('blip_style_center', coords.x, coords.y, coords.z)

    SetBlipSprite(blip, sprite)
    SetBlipColour(blip, color)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandSetBlipName(blip)

    return blip
end

---@param coords vector3
---@param text string
RegisterNetEvent('police:client:policeAlert', function(coords, text)
    local distance = math.floor(#(GetEntityCoords(cache.ped) - vec3(coords.x, coords.y, coords.z)))
    local blip = addBlip(coords, 'blip_cop_siren', 1, Lang:t('info.new_call'))

    Police.notify(Lang:t('info.call_distance', { text = text:gsub('%%', ''), distance = distance }), 'error')
    SetTimeout(Config.AlertBlipTime * 1000, function() RemoveBlip(blip) end)
end)

RegisterNetEvent('police:client:SendPoliceEmergencyAlert', function()
    TriggerServerEvent('police:server:SendPoliceEmergencyAlert')
end)

---@param coords vector3
---@param name string
RegisterNetEvent('police:client:ShowTracker', function(coords, name)
    local blip = addBlip(coords, 'blip_law', 15, ('%s: %s'):format(Lang:t('info.anklet_location'), name))

    SetTimeout(60000, function() RemoveBlip(blip) end)
end)

local COLLEAGUES = {
    police = { sprite = 'blip_law', color = 15 },
    ambulance = { sprite = 'blip_mission_ambulance', color = 1 }
}

---@type table<number, { blip: number, label: string }?> by server id
local colleagueBlips = {}
local lastColleagues = 0

---@param id number
local function removeColleague(id)
    RemoveBlip(colleagueBlips[id].blip)
    colleagueBlips[id] = nil
end

---@param colleague { id: number, kind: string, label: string, x: number, y: number, z: number }
local function showColleague(colleague)
    local known = colleagueBlips[colleague.id]
    if known and known.label ~= colleague.label then removeColleague(colleague.id) end

    if colleagueBlips[colleague.id] then
        return SetBlipCoords(colleagueBlips[colleague.id].blip, colleague.x, colleague.y, colleague.z)
    end

    local look = COLLEAGUES[colleague.kind]

    colleagueBlips[colleague.id] = {
        blip = addBlip(colleague, look.sprite, look.color, colleague.label),
        label = colleague.label
    }
end

RegisterNetEvent('police:client:UpdateBlips', function(list)
    local here = {}
    lastColleagues = GetGameTimer()

    for _, colleague in ipairs(list) do
        if colleague.id ~= cache.serverId then
            here[colleague.id] = true
            showColleague(colleague)
        end
    end

    for id in pairs(colleagueBlips) do
        if not here[id] then removeColleague(id) end
    end
end)

-- Off duty, the server no longer tells: the icons go away.
CreateThread(function()
    while true do
        Wait(2000)

        if next(colleagueBlips) and GetGameTimer() - lastColleagues > Config.DutyBlipInterval * 3000 then
            for id in pairs(colleagueBlips) do removeColleague(id) end
        end
    end
end)

-- ZexM takes the mouse back when a menu of the game opens.
AddEventHandler('sixm:focusLost', function(resource)
    local menu = resource == 'ox_lib' and lib.getOpenContextMenu()
    if menu and menu:find('ascend-policejob', 1, true) == 1 then lib.hideContext() end
end)
