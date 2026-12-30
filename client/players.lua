-- What can be done to another player: aiming at them, or the commands for the closest one.
local DISTANCE = 2.5 -- metres
local SEARCH_DISTANCE = 1.8 -- the one of ox_inventory
local FINE_DISTANCE = 8.0
local MENU = 'ascend-policejob:player'

---@param ped number
---@return number? target
local function getServerId(ped)
    local player = NetworkGetPlayerIndexFromPed(ped)
    if player and player ~= -1 then return GetPlayerServerId(player) end
end

---Handcuffed, down or with their hands up.
---@param ped number
---@return boolean
local function isHelpless(ped)
    if IsEntityDead(ped) == true then return true end

    local target = getServerId(ped)

    return target ~= nil and Player(target).state.canSteal == true
end

---@param target? number
---@param distance? number
---@return number?
local function pick(target, distance)
    if not Police.isOfficer() or not Police.isAble() then return end

    return target or Police.getClosestPlayer(distance or DISTANCE)
end

-- Searching ----------------------------------------------------------------------------------------

---@param target number
local function search(target)
    TriggerServerEvent('police:server:SearchPlayer', target)
    exports.ox_inventory:openInventory('player', target)
end

---@param ped number
local function rob(ped)
    local target = getServerId(ped)
    if not target or not Police.progress(Lang:t('progressbar.robbing'), 5000) then return end

    -- They may have run away.
    if not isHelpless(ped) then return Police.notify(Lang:t('error.got_away'), 'error') end

    search(target)
end

-- The questions --------------------------------------------------------------------------------------

---@param target? number
---@param amount? any
local function fine(target, amount)
    target = pick(target, FINE_DISTANCE)
    if not target then return end

    local answers = lib.inputDialog(Lang:t('menu.fine'), {
        { type = 'number', label = Lang:t('info.amount'), required = true, min = 1, max = Config.MaxFine, default = tonumber(amount) },
        { type = 'input', label = Lang:t('info.fine_reason'), max = 80 }
    })

    if answers then Police.ask('fine', target, answers[1], answers[2]) end
end

---@param target number
local function jail(target)
    local answers = lib.inputDialog(Lang:t('menu.jail'), {
        { type = 'number', label = Lang:t('info.time_minutes'), required = true, min = 1, max = Config.MaxJailTime, default = 10 }
    })

    if answers then Police.ask('jail', target, answers[1]) end
end

---@param target number
local function showStatus(target)
    local list, problem = lib.callback.await('ascend-policejob:getStatus', false, target)
    if not list then return Police.showResult(false, problem) end

    lib.alertDialog({
        header = Lang:t('menu.status'),
        content = #list > 0 and '- ' .. table.concat(list, '\n- ') or Lang:t('info.nothing_seen'),
        centered = true
    })
end

function Police.scanFinger()
    local target = pick()
    if not target or not Police.progress(Lang:t('info.finger_scan'), 3000) then return end

    local fingerprint, problem = lib.callback.await('ascend-policejob:scanFinger', false, target)
    if not fingerprint then return Police.showResult(false, problem) end

    lib.alertDialog({
        header = Lang:t('info.fingerprint'),
        content = fingerprint,
        centered = true
    })
end

---The rest of what an officer can do, in one list.
---@param target number
local function openMenu(target)
    ---@param text string
    ---@param icon string
    ---@param action fun()
    local function line(text, icon, action)
        return { title = Lang:t(text), icon = icon, onSelect = action }
    end

    lib.registerContext({
        id = MENU,
        title = Lang:t('menu.player'),
        options = {
            line('menu.fine', 'file-invoice-dollar', function() fine(target) end),
            line('menu.jail', 'building-lock', function() jail(target) end),
            line('menu.status', 'eye', function() showStatus(target) end),
            line('menu.seize_cash', 'money-bill', function() Police.ask('seizeCash', target) end),
            line('menu.seize_license', 'id-card', function() Police.ask('seizeDriverLicense', target) end),
            line('menu.dna', 'dna', function() Police.ask('takeDna', target) end),
            line('menu.anklet', 'location-crosshairs', function() Police.ask('anklet', target) end)
        }
    })
    lib.showContext(MENU)
end

-- Aiming at a player -------------------------------------------------------------------------------

---@param name string
---@param icon string
---@param distance number
---@param canInteract fun(ped: number): boolean
---@param action fun(target: number, ped: number)
local function option(name, icon, distance, canInteract, action)
    return {
        name = 'ascend-policejob:' .. name,
        icon = 'fas fa-' .. icon,
        label = Lang:t('target.' .. name),
        distance = distance,
        canInteract = canInteract,
        onSelect = function(data)
            local target = getServerId(data.entity)
            if target then action(target, data.entity) end
        end
    }
end

local isOfficer = Police.isOfficerOnFoot

---@param ped number
---@return boolean
local function canEscort(ped)
    return Police.isOnFoot() and not Police.isEscorting() and (Police.isOfficer() or isHelpless(ped))
end

---@param ped number
---@return boolean
local function canRob(ped)
    return Police.isOnFoot() and not Police.isOfficer() and isHelpless(ped)
end

exports.ox_target:addGlobalPlayer({
    option('cuff', 'handcuffs', DISTANCE, isOfficer, function(target) Police.ask('cuff', target, false) end),
    option('softcuff', 'handcuffs', DISTANCE, isOfficer, function(target) Police.ask('cuff', target, true) end),
    option('escort', 'person-walking', DISTANCE, canEscort, function(target) Police.escort(target) end),
    option('search', 'magnifying-glass', SEARCH_DISTANCE, isOfficer, search),
    option('rob', 'mask', SEARCH_DISTANCE, canRob, function(_, ped) rob(ped) end),
    option('police', 'shield-halved', DISTANCE, isOfficer, openMenu)
})

-- Commands -----------------------------------------------------------------------------------------

---@param event string
---@param name string
local function onClosest(event, name)
    RegisterNetEvent(event, function(target)
        target = pick(target)
        if target then Police.ask(name, target) end
    end)
end

onClosest('police:client:SeizeCash', 'seizeCash')
onClosest('police:client:SeizeDriverLicense', 'seizeDriverLicense')
onClosest('police:client:CheckAnklet', 'anklet')
onClosest('police:client:TakeDna', 'takeDna')

RegisterNetEvent('police:client:FinePlayer', function(target, amount)
    fine(math.tointeger(tonumber(target)), amount)
end)
