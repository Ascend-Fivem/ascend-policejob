-- The vehicles of the police, impounded vehicles, plates and radars.
local Vehicles = {}
Police.Vehicles = Vehicles

local GARAGE_MENU = 'ascend-policejob:vehicles'
local IMPOUND_MENU = 'ascend-policejob:impound'
local STORE_DISTANCE = 12.0 -- metres
local REACH = 5.0
local RADAR_DISTANCE = 25.0

-- Taking one out -----------------------------------------------------------------------------------

---@return { model: string, label: string }[]
local function getAuthorized()
    local grade = Police.getGrade()
    local vehicles = {}

    for lowestGrade, models in pairs(Config.AuthorizedVehicles) do
        for model, label in pairs(grade >= lowestGrade and models or {}) do
            vehicles[#vehicles + 1] = { model = model, label = label }
        end
    end

    table.sort(vehicles, function(a, b) return a.label < b.label end)

    return vehicles
end

function Vehicles.openGarage()
    local options = {}

    for i, vehicle in ipairs(getAuthorized()) do
        options[i] = {
            title = vehicle.label,
            icon = 'car-side',
            onSelect = function() Police.ask('takeVehicle', 'vehicle', vehicle.model) end
        }
    end

    lib.registerContext({ id = GARAGE_MENU, title = Lang:t('menu.garage_title'), options = options })
    lib.showContext(GARAGE_MENU)
end

function Vehicles.takeHelicopter()
    Police.ask('takeVehicle', 'helicopter')
end

---A vehicle that has just come out isn't always ready: it is asked again.
RegisterNetEvent('police:client:SetPlate', function(netId, plate)
    for _ = 1, 10 do
        local vehicle = ZexM.GetVehicleFromNetworkId(netId)
        if vehicle and vehicle ~= 0 and ZexM.SetVehiclePlateText(vehicle, plate) then return end

        Wait(500)
    end
end)

-- Putting it away ----------------------------------------------------------------------------------

---@param vehicle number
---@return boolean
local function canStore(vehicle)
    return Police.isOfficer()
        and Police.Stations.findNearest(GetEntityCoords(vehicle), { 'vehicle', 'helicopter' }, STORE_DISTANCE) ~= nil
end

---@param vehicle number
local function store(vehicle)
    local netId = ZexM.GetVehicleNetworkId(vehicle)

    if cache.vehicle == vehicle then
        TaskLeaveVehicle(cache.ped, vehicle, 0)

        local stop = GetGameTimer() + 6000
        while cache.vehicle and GetGameTimer() < stop do Wait(100) end

        -- The server hears of it a moment later.
        Wait(500)
    end

    Police.ask('storeVehicle', netId)
end

-- Impounding ---------------------------------------------------------------------------------------

---@param vehicle? number
---@param price? any nil: the police keeps it
local function impound(vehicle, price)
    if not Police.isOfficerOnFoot() then return end

    vehicle = vehicle or lib.getClosestVehicle(GetEntityCoords(cache.ped), REACH, false)
    if not vehicle then return Police.notify(Lang:t('error.no_vehicle'), 'error') end

    local netId = ZexM.GetVehicleNetworkId(vehicle)

    if Police.progress(Lang:t('progressbar.impound'), Config.ImpoundTime, 'STAND_CLIPBOARD_INVENTORY') then
        Police.ask('impound', netId, price)
    end
end

RegisterNetEvent('police:client:ImpoundVehicle', function(price) impound(nil, price) end)

---@param vehicle number
local function askDepotPrice(vehicle)
    local answers = lib.inputDialog(Lang:t('menu.depot'), {
        { type = 'number', label = Lang:t('info.impound_price'), required = true, min = 1, max = Config.MaxDepotPrice, default = 500 }
    })

    if answers then impound(vehicle, answers[1]) end
end

---The vehicles the police holds: an officer gives one back to its owner.
function Vehicles.openImpound()
    local vehicles = lib.callback.await('ascend-policejob:getImpounded', false) or {}
    if #vehicles == 0 then return Police.notify(Lang:t('error.no_impound'), 'error') end

    local options = {}

    for i, vehicle in ipairs(vehicles) do
        options[i] = {
            title = vehicle.name,
            description = Lang:t(vehicle.price > 0 and 'info.held_price' or 'info.held', { plate = vehicle.plate, price = vehicle.price }),
            icon = 'lock-open',
            onSelect = function() Police.ask('releaseVehicle', vehicle.plate) end
        }
    end

    lib.registerContext({ id = IMPOUND_MENU, title = Lang:t('menu.impound'), options = options })
    lib.showContext(IMPOUND_MENU)
end

-- Plates -------------------------------------------------------------------------------------------

---@param info PlateInfo
---@return string
local function describe(info)
    local lines = { Lang:t('info.plate_owner', { owner = info.owner or Lang:t('info.unknown') }) }

    if info.isPolice then lines[1] = Lang:t('info.plate_police') end
    if info.vehicle then lines[#lines + 1] = Lang:t('info.plate_vehicle', { vehicle = info.vehicle }) end

    lines[#lines + 1] = info.reason and Lang:t('info.vehicle_flagged', { vehicle = info.plate, reason = info.reason })
        or Lang:t('error.vehicle_not_flag')

    return table.concat(lines, '  \n')
end

---@param netId? number
---@param plate string
function Vehicles.showPlate(netId, plate)
    local info, problem = lib.callback.await('ascend-policejob:getPlateInfo', false, netId, plate)
    if not info then return Police.showResult(false, problem) end

    lib.alertDialog({ header = info.plate, content = describe(info), centered = true })
end

RegisterNetEvent('police:client:ShowPlate', function(plate) Vehicles.showPlate(nil, plate) end)

-- Aiming at a vehicle ------------------------------------------------------------------------------

---@param vehicle number
---@return boolean
local function hasPassenger(vehicle)
    for seat = -1, GetVehicleMaxNumberOfPassengers(vehicle) - 1 do
        if not IsVehicleSeatFree(vehicle, seat) then return true end
    end

    return false
end

---@param name string
---@param icon string
---@param canInteract fun(vehicle: number): boolean
---@param action fun(vehicle: number, netId: number)
local function option(name, icon, canInteract, action)
    return {
        name = 'ascend-policejob:' .. name,
        icon = 'fas fa-' .. icon,
        label = Lang:t('target.' .. name),
        distance = 3,
        canInteract = canInteract,
        onSelect = function(data) action(data.entity, ZexM.GetVehicleNetworkId(data.entity)) end
    }
end

local isOfficer = Police.isOfficerOnFoot

exports.ox_target:addGlobalVehicle({
    option('put_in_vehicle', 'right-to-bracket', Police.isEscorting, function(_, netId)
        Police.ask('putInVehicle', netId)
    end),
    option('take_out_of_vehicle', 'right-from-bracket', function(vehicle)
        return Police.isOnFoot() and not Police.isEscorting() and hasPassenger(vehicle)
    end, function(_, netId)
        Police.ask('takeOutOfVehicle', netId)
    end),
    option('store', 'square-parking', function(vehicle)
        return isOfficer() and canStore(vehicle)
    end, store),
    option('plate', 'id-card', isOfficer, function(vehicle, netId)
        Vehicles.showPlate(netId, GetVehicleNumberPlateText(vehicle) or '')
    end),
    option('seize', 'warehouse', isOfficer, function(vehicle) impound(vehicle) end),
    option('depot', 'truck-pickup', isOfficer, askDepotPrice)
})

-- At the wheel, whatever the player aims at.
exports.ox_target:addGlobalOption({
    name = 'ascend-policejob:storeOwn',
    icon = 'fas fa-square-parking',
    label = Lang:t('target.store'),
    canInteract = function() return cache.vehicle and cache.seat == -1 and canStore(cache.vehicle) end,
    onSelect = function()
        if cache.vehicle then store(cache.vehicle) end
    end
})

-- Radars -------------------------------------------------------------------------------------------

---The driver tells the server when they come close to a radar, once each time.
CreateThread(function()
    local isInside = false

    while true do
        Wait(300)

        local vehicle = cache.vehicle and cache.seat == -1 and cache.vehicle
        local wasInside = isInside
        isInside = vehicle and Police.Stations.findNearest(GetEntityCoords(vehicle), 'radar', RADAR_DISTANCE) ~= nil

        if isInside and not wasInside then
            TriggerServerEvent('police:server:PassRadar', GetVehicleNumberPlateText(vehicle) or '')
        end
    end
end)
