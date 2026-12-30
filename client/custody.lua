-- Being handcuffed, and escorting somebody.
local CUFFED = { dict = 'gameplay@locomotion@male_type@arrest@handcuffs@back@idle@stance_left', clip = 'idle' }
local CUFFING = { dict = 'gameplay@interaction_ped@restrain@zip_tie@indirect@1', officer = 'zip_tie', target = 'zip_tie_vtm' }
local LOOP_WALKING = 49 -- 1: again and again, 16: the upper body only, 32: the player can walk

-- Sprint, jump, getting in, shooting, aiming, weapons, reloading, getting out and punches.
local OFF = { 21, 22, 23, 24, 25, 37, 45, 75, 140, 141, 142, 257, 263, 264 }
local MOVES = { 30, 31, 32, 33, 34, 35 }

exports('IsHandcuffed', function() return Police.cuffs ~= nil end)

-- Handcuffed ---------------------------------------------------------------------------------------

---@param controls number[]
local function disable(controls)
    for _, control in ipairs(controls) do
        DisableControlAction(0, control, true)
    end
end

local function keepGesture()
    if Police.isDown() or IsPedRagdoll(cache.ped) or lib.progressActive() then return end
    if IsEntityPlayingAnim(cache.ped, CUFFED.dict, CUFFED.clip, 3) then return end
    if not Police.loadGestures(CUFFED.dict) or not Police.cuffs then return end

    TaskPlayAnim(cache.ped, CUFFED.dict, CUFFED.clip, 4.0, -4.0, -1, LOOP_WALKING, 0.0)
end

local function cuffedLoop()
    CreateThread(function()
        while Police.cuffs do
            keepGesture()
            Wait(1000)
        end

        StopAnimTask(cache.ped, CUFFED.dict, CUFFED.clip, 4.0)
        RemoveAnimDict(CUFFED.dict)
    end)

    while Police.cuffs do
        disable(OFF)

        -- Held by somebody, they have to follow.
        if Police.cuffs == 'hard' and not ZexM.GetPlayerCarrier() then disable(MOVES) end

        Wait(0)
    end
end

---@param kind? 'hard' | 'soft' nil: free
local function setCuffs(kind)
    local wasCuffed = Police.cuffs ~= nil
    Police.cuffs = kind

    if kind and not wasCuffed then CreateThread(cuffedLoop) end
end

RegisterNetEvent('police:client:SetCuffs', setCuffs)

CreateThread(function()
    setCuffs(lib.callback.await('ascend-policejob:getCuffs', false))
end)

---Both games play their part.
---@param role 'officer' | 'target'
---@param other number the server id of the other one
RegisterNetEvent('police:client:PlayCuffing', function(role, other)
    local player = GetPlayerFromServerId(other)
    local ped = player and player ~= -1 and GetPlayerPed(player) or 0

    if GetResourceState('ascend-emotes') == 'started' then exports['ascend-emotes']:Stop() end

    -- The officer stands behind them.
    if role == 'target' and ped ~= 0 then SetEntityHeading(cache.ped, GetEntityHeading(ped)) end
    if not Police.loadGestures(CUFFING.dict) then return end

    TaskPlayAnim(cache.ped, CUFFING.dict, CUFFING[role], 4.0, -4.0, Config.CuffTime, 0, 0.0)
    Wait(Config.CuffTime)
    StopAnimTask(cache.ped, CUFFING.dict, CUFFING[role], 4.0)
    RemoveAnimDict(CUFFING.dict)
end)

---@param isSoft? boolean
RegisterNetEvent('police:client:CuffPlayer', function(isSoft)
    if not Police.isOnFoot() then return end

    local target = Police.getClosestPlayer(2.0)
    if target then Police.ask('cuff', target, isSoft == true) end
end)

-- Escorting ----------------------------------------------------------------------------------------

---@return boolean
function Police.isEscorting()
    return ZexM.GetCarriedPlayer() ~= nil
end

local isHelpShown = false

local function showEscortHelp()
    if isHelpShown then return end

    isHelpShown = true
    lib.showTextUI(Lang:t('info.let_go', { key = Police.getKey() }), { position = 'right-center', icon = 'person-walking' })

    while Police.isEscorting() do Wait(250) end

    isHelpShown = false
    lib.hideTextUI()
end

---@param target? number
function Police.escort(target)
    local wasEscorting = Police.isEscorting()

    if not wasEscorting then
        if not Police.isOnFoot() then return end

        target = target or Police.getClosestPlayer(2.5)
        if not target then return end
    end

    local isDone, problem = lib.callback.await('ascend-policejob:escort', false, target)
    if not isDone then return Police.showResult(false, problem) end
    if wasEscorting then return end

    -- The game hears of it a moment later.
    local stop = GetGameTimer() + 3000
    while not Police.isEscorting() and GetGameTimer() < stop do Wait(50) end

    showEscortHelp()
end

RegisterNetEvent('police:client:EscortPlayer', function() Police.escort() end)

Police.onKey(function()
    if not Police.isEscorting() then return false end

    Police.escort()

    return true
end)

-- In a vehicle -------------------------------------------------------------------------------------

RegisterNetEvent('police:client:LeaveVehicle', function()
    local vehicle = cache.vehicle
    if not vehicle then return end

    TaskLeaveVehicle(cache.ped, vehicle, 0)

    local stop = GetGameTimer() + 4000
    while cache.vehicle and GetGameTimer() < stop do Wait(100) end
    if not cache.vehicle or not DoesEntityExist(vehicle) then return end

    -- Somebody who is down can't get out alone: next to the door.
    local coords = GetOffsetFromEntityInWorldCoords(vehicle, -2.0, 0.0, 0.5)
    SetEntityCoords(cache.ped, coords.x, coords.y, coords.z, false, false, false, false)
end)
