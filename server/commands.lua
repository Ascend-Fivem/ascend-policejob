-- The names of the commands are the ones of the first version.
local ID = { name = 'id', help = Lang:t('info.player_id') }
local PLATE = { name = 'plate', help = Lang:t('info.plate_number') }
local LICENSE = { name = 'license', help = Lang:t('info.license_type') }

---@param source number
---@return boolean
local function isInGame(source)
    if source ~= 0 then return true end

    print(Lang:t('error.only_in_game'))

    return false
end

---@param name string
---@param help string the name of a text
---@param args table[]
---@param isRequired boolean
---@param action fun(source: number, args: string[]): boolean?, string? what to answer
---@param permission? string
local function add(name, help, args, isRequired, action, permission)
    Ascend.Commands.Add(name, Lang:t('commands.' .. help), args, isRequired, function(source, values)
        if not isInGame(source) then return end

        local isDone, text = action(source, values)
        if text then Police.notify(source, text, isDone and 'success' or 'error') end
    end, permission)
end

---For the officers on duty: their game does the rest.
---@param name string
---@param help string
---@param event string
---@param args? table[]
---@param isRequired? boolean
local function addOfficerCommand(name, help, event, args, isRequired)
    add(name, help, args or {}, isRequired or false, function(source, values)
        if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

        TriggerClientEvent(event, source, table.unpack(values))
    end)
end

-- For everybody ------------------------------------------------------------------------------------

add('911p', 'police_report', { { name = 'message', help = Lang:t('commands.message_sent') } }, true, function(source, args)
    local message = Police.cleanText(table.concat(args, ' '), 200)
    if not message then return false, Lang:t('error.failed') end

    Police.alert(Police.getCoords(source), ('%s: %s'):format(Lang:t('commands.civilian_call'), message))

    return true, Lang:t('success.call_sent')
end)

add('escort', 'escort', {}, false, function(source)
    TriggerClientEvent('police:client:EscortPlayer', source)
end)

-- Custody ------------------------------------------------------------------------------------------

addOfficerCommand('cuff', 'cuff_player', 'police:client:CuffPlayer')

add('sc', 'softcuff', {}, false, function(source)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    TriggerClientEvent('police:client:CuffPlayer', source, true)
end)

addOfficerCommand('seizecash', 'seizecash', 'police:client:SeizeCash')
addOfficerCommand('takedrivinglicense', 'drivinglicense', 'police:client:SeizeDriverLicense')
addOfficerCommand('anklet', 'anklet', 'police:client:CheckAnklet')

add('takedna', 'takedna', { ID }, false, function(source, args)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    TriggerClientEvent('police:client:TakeDna', source, math.tointeger(tonumber(args[1])))
end)

add('jail', 'jail_player', { ID, { name = 'time', help = Lang:t('info.jail_time') } }, true, function(source, args)
    return Police.Jail.send(source, math.tointeger(tonumber(args[1])), args[2])
end)

add('unjail', 'unjail_player', { ID }, true, function(source, args)
    if not Police.getOfficer(source) and not Ascend.Commands.IsAllowed(source, 'station') then
        return false, Lang:t('error.on_duty_police_only')
    end

    return Police.Jail.release(math.tointeger(tonumber(args[1])))
end)

-- Records and money ----------------------------------------------------------------------------------

addOfficerCommand('fine', 'fine', 'police:client:FinePlayer', {
    ID,
    { name = 'amount', help = Lang:t('info.amount') }
}, true)

add('grantlicense', 'license_grant', { ID, LICENSE }, true, function(source, args)
    return Police.Records.changeLicense(source, math.tointeger(tonumber(args[1])), args[2]:lower(), true)
end)

add('revokelicense', 'license_revoke', { ID, LICENSE }, true, function(source, args)
    return Police.Records.changeLicense(source, math.tointeger(tonumber(args[1])), args[2]:lower(), false)
end)

add('callsign', 'callsign', { { name = 'name', help = Lang:t('info.callsign_name') } }, true, function(source, args)
    local player = Police.getPlayer(source)
    local callsign = Police.cleanText(table.concat(args, ' '), 16)
    if not player or not callsign then return false, Lang:t('error.failed') end

    player.Functions.SetMetaData('callsign', callsign)

    return true, Lang:t('success.callsign', { callsign = callsign })
end)

add('ankletlocation', 'ankletlocation', { { name = 'cid', help = Lang:t('info.citizen_id') } }, true, function(source, args)
    return Police.Records.locateAnklet(source, args[1]:upper())
end)

add('paytow', 'paytow', { ID }, true, function(source, args)
    return Police.Records.payService(source, math.tointeger(tonumber(args[1])), 'tow', Lang:t('error.not_towdriver'))
end)

add('paylawyer', 'paylawyer', { ID }, true, function(source, args)
    return Police.Records.payService(source, math.tointeger(tonumber(args[1])), 'lawyer', Lang:t('error.not_lawyer'))
end)

-- Vehicles and plates --------------------------------------------------------------------------------

addOfficerCommand('impound', 'impound', 'police:client:ImpoundVehicle')
addOfficerCommand('depot', 'depot', 'police:client:ImpoundVehicle', {
    { name = 'price', help = Lang:t('info.impound_price') }
}, true)
addOfficerCommand('plateinfo', 'plateinfo', 'police:client:ShowPlate', { PLATE }, true)

add('flagplate', 'flagplate', { PLATE, { name = 'reason', help = Lang:t('info.flag_reason') } }, true, function(source, args)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    return Police.Vehicles.flag(args[1], table.concat(args, ' ', 2))
end)

add('unflagplate', 'unflagplate', { PLATE }, true, function(source, args)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    return Police.Vehicles.unflag(args[1])
end)

-- On the ground and cameras ------------------------------------------------------------------------

addOfficerCommand('spikestrip', 'place_spike', 'police:client:SpawnSpikeStrip')
addOfficerCommand('pobject', 'place_object', 'police:client:PlaceObject', {
    { name = 'type', help = Lang:t('info.poobject_object') }
}, true)
addOfficerCommand('evidence', 'evidence', 'police:client:SearchEvidence')
addOfficerCommand('clearcasings', 'clear_casign', 'police:client:ClearCasings')
addOfficerCommand('clearblood', 'clearblood', 'police:client:ClearBlood')
addOfficerCommand('cam', 'camera', 'police:client:ActiveCamera', { { name = 'camera', help = Lang:t('info.camera_id') } })
addOfficerCommand('panic', 'panic', 'police:client:SendPoliceEmergencyAlert')

-- For the admins -----------------------------------------------------------------------------------

add('station', 'station', {}, false, function(source)
    TriggerClientEvent('police:client:OpenSetup', source)
end, 'admin')
