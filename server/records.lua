-- Fines, licenses, fingerprints, DNA and ankle trackers.
local REACH = 3.0 -- metres
local FINE_REACH = 10.0

local Records = {}
Police.Records = Records

---@param source number
---@param target any
---@param distance? number
---@return table? player
---@return string? problem
---@return table? officer
local function getSuspect(source, target, distance)
    local officer = Police.getOfficer(source)
    if not officer then return nil, Lang:t('error.on_duty_police_only') end

    local player, problem = Police.getTarget(source, target, distance or REACH)

    return player, problem, officer
end

-- Fines --------------------------------------------------------------------------------------------

---@param target any
---@param amount any
---@param reason? any
lib.callback.register('ascend-policejob:fine', function(source, target, amount, reason)
    if target == source then return false, Lang:t('error.fine_yourself') end

    local player, problem, officer = getSuspect(source, target, FINE_REACH)
    if not player or not officer then return false, problem end

    amount = math.tointeger(tonumber(amount))
    if not amount or amount < 1 then return false, Lang:t('error.amount_higher') end
    if amount > Config.MaxFine then return false, Lang:t('error.amount_max', { amount = Config.MaxFine }) end

    local money = player.PlayerData.money
    local account = money.bank >= amount and 'bank' or money.cash >= amount and 'cash'

    if not account or not player.Functions.RemoveMoney(account, amount, 'police-fine') then
        return false, Lang:t('error.cant_pay')
    end

    reason = Police.cleanText(reason, 80) or Lang:t('info.fine')
    Police.addToAccount(officer.PlayerData.job.name, amount, reason)
    Police.notify(target, Lang:t('info.fine_received', { fine = amount, reason = reason }), 'error')

    return true, Lang:t('info.fine_issued')
end)

---Pays a tow truck driver or a lawyer.
---@param source number
---@param target any
---@param job string
---@param problem string the text when they have another job
---@return boolean isDone
---@return string text
function Records.payService(source, target, job, problem)
    local officer = Police.getOfficer(source)
    if not officer then return false, Lang:t('error.on_duty_police_only') end

    local player = Police.getPlayer(target)
    if not player then return false, Lang:t('error.not_online') end
    if player.PlayerData.job.name ~= job then return false, problem end

    local account = officer.PlayerData.job.name

    if GetResourceState('ascend-banking') == 'started'
        and not exports['ascend-banking']:RemoveMoney(account, Config.ServicePay, job) then
        return false, Lang:t('error.account_empty')
    end

    player.Functions.AddMoney('bank', Config.ServicePay, 'police-' .. job)
    Police.notify(target, Lang:t('success.service_paid', { amount = Config.ServicePay }), 'success')

    return true, Lang:t(job == 'tow' and 'info.tow_driver_paid' or 'info.paid_lawyer')
end

-- Licenses -----------------------------------------------------------------------------------------

---@param player table
---@param kind 'driver' | 'weapon'
---@param hasIt boolean
---@return boolean isChanged
function Records.setLicense(player, kind, hasIt)
    local licences = player.PlayerData.metadata.licences or {}
    if (licences[kind] == true) == hasIt then return false end

    licences[kind] = hasIt
    player.Functions.SetMetaData('licences', licences)

    return true
end

---@param source number
---@param target any
---@param kind any
---@param hasIt boolean
---@return boolean isDone
---@return string text
function Records.changeLicense(source, target, kind, hasIt)
    local officer = Police.getOfficer(source)
    if not officer then return false, Lang:t('error.on_duty_police_only') end

    if officer.PlayerData.job.grade.level < Config.LicenseRank then
        return false, Lang:t(hasIt and 'error.rank_license' or 'error.rank_revoke')
    end

    if kind ~= 'driver' and kind ~= 'weapon' then return false, Lang:t('error.error_license_type') end

    local player = Police.getPlayer(target)
    if not player then return false, Lang:t('error.not_online') end

    if not Records.setLicense(player, kind, hasIt) then
        return false, Lang:t(hasIt and 'error.license_already' or 'error.error_license')
    end

    Police.notify(target, Lang:t(hasIt and 'success.granted_license' or 'error.revoked_license'), hasIt and 'success' or 'error')

    return true, Lang:t(hasIt and 'success.grant_license' or 'success.revoke_license')
end

-- Fingerprints and DNA -----------------------------------------------------------------------------

---@param player table
---@return string
function Records.getDna(player)
    return ('%08X'):format(joaat(player.PlayerData.citizenid) & 0xFFFFFFFF)
end

---At the scanner of a station, whoever is next to the officer.
lib.callback.register('ascend-policejob:scanFinger', function(source, target)
    local player, problem = getSuspect(source, target)
    if not player then return nil, problem end

    if not Police.Stations.findNearest(Police.getCoords(source), 'fingerprint', 5.0) then
        return nil, Lang:t('error.too_far')
    end

    Police.notify(target, Lang:t('info.finger_scan'), 'primary')

    return player.PlayerData.metadata.fingerprint
end)

lib.callback.register('ascend-policejob:takeDna', function(source, target)
    local player, problem = getSuspect(source, target)
    if not player then return false, problem end

    return Police.Evidence.fillBag(source, {
        label = Lang:t('info.dna_sample'),
        type = 'dna',
        dna = Records.getDna(player),
        description = Lang:t('info.dna_text', { dna = Records.getDna(player) })
    })
end)

-- Ankle trackers -----------------------------------------------------------------------------------

---Puts one on, or takes it off.
lib.callback.register('ascend-policejob:anklet', function(source, target)
    local player, problem = getSuspect(source, target)
    if not player then return false, problem end

    local hasTracker = not player.PlayerData.metadata.tracker
    local name = { firstname = player.PlayerData.charinfo.firstname, lastname = player.PlayerData.charinfo.lastname }

    player.Functions.SetMetaData('tracker', hasTracker)
    Police.notify(target, Lang:t(hasTracker and 'success.put_anklet' or 'success.anklet_taken_off'), 'primary')

    return true, Lang:t(hasTracker and 'success.put_anklet_on' or 'success.took_anklet_from', name)
end)

---@param source number
---@param citizenId string
---@return boolean isDone
---@return string text
function Records.locateAnklet(source, citizenId)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    local player = Ascend.Functions.GetPlayerByCitizenId(citizenId)
    if not player then return false, Lang:t('error.not_online') end
    if not player.PlayerData.metadata.tracker then return false, Lang:t('error.no_anklet') end

    TriggerClientEvent('police:client:ShowTracker', source, Police.getCoords(player.PlayerData.source), Police.getName(player))

    return true, Lang:t('info.target_location', {
        firstname = player.PlayerData.charinfo.firstname,
        lastname = player.PlayerData.charinfo.lastname
    })
end
