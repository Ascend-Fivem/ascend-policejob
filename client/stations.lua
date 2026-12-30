-- The stations in the world of this player: the icon on the map, and what can be done at each point.
local Stations = {}
Police.Stations = Stations

local MARKER_COLOR = { 0, 110, 255, 130 }
local MARKER_SIZE = 3.0
local LOCKER = 'police_locker'
local ARMORY = 'police_armory'

---@type Station[]
local stations = {}
local blips, markers, zones = {}, {}, {}

---@return Station[]
function Stations.getAll()
    return stations
end

---@param coords vector3
---@param kinds? string | string[]
---@param maxDistance? number
function Stations.findNearest(coords, kinds, maxDistance)
    return FindNearestPoint(stations, coords, kinds, maxDistance)
end

-- What can be done ---------------------------------------------------------------------------------

local function openTrash()
    local id = lib.callback.await('ascend-policejob:getTrash', false)
    if not id then return Police.showResult(false) end

    exports.ox_inventory:openInventory('stash', id)
end

local isOfficer = Police.isOfficerOnFoot

---@type table<string, { radius: number, distance: number, hasMarker?: boolean, canInteract: function, onSelect: function }>
local KINDS = {
    duty = {
        radius = 1.0,
        distance = 2.5,
        canInteract = Police.isOnFoot,
        onSelect = function() TriggerServerEvent('Ascend:ToggleDuty') end
    },
    stash = {
        radius = 1.0,
        distance = 2.5,
        canInteract = isOfficer,
        onSelect = function() exports.ox_inventory:openInventory('stash', LOCKER) end
    },
    armory = {
        radius = 1.0,
        distance = 2.5,
        canInteract = isOfficer,
        onSelect = function() exports.ox_inventory:openInventory('shop', { type = ARMORY }) end
    },
    evidence = {
        radius = 1.0,
        distance = 2.5,
        canInteract = isOfficer,
        onSelect = function() exports.ox_inventory:openInventory('policeevidence') end
    },
    trash = { radius = 1.0, distance = 2.5, canInteract = isOfficer, onSelect = openTrash },
    fingerprint = {
        radius = 1.0,
        distance = 2.5,
        canInteract = isOfficer,
        onSelect = function() Police.scanFinger() end
    },
    impound = {
        radius = 1.5,
        distance = 3.0,
        canInteract = isOfficer,
        onSelect = function() Police.Vehicles.openImpound() end
    },
    vehicle = {
        radius = 2.0,
        distance = 5.0,
        hasMarker = true,
        canInteract = isOfficer,
        onSelect = function() Police.Vehicles.openGarage() end
    },
    helicopter = {
        radius = 2.0,
        distance = 5.0,
        hasMarker = true,
        canInteract = isOfficer,
        onSelect = function() Police.Vehicles.takeHelicopter() end
    }
}

-- In the world -------------------------------------------------------------------------------------

---@param station Station
local function addBlip(station)
    local point = GetPoints(station, 'station')[1]
    if not point then return end

    local blip = BlipAddForCoords('blip_style_center', point.x, point.y, point.z)

    SetBlipSprite(blip, 'blip_location_police_station')
    SetBlipColour(blip, 15)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(station.label)
    EndTextCommandSetBlipName(blip)

    blips[#blips + 1] = blip
end

---@param point StationPoint
local function addMarker(point)
    markers[#markers + 1] = ZexM.CreateMarker({
        type = 25,
        pos = vec3(point.x, point.y, point.z - 0.95),
        size = vec3(MARKER_SIZE, MARKER_SIZE, MARKER_SIZE),
        color = MARKER_COLOR,
        distance = 30.0
    })
end

---@param kind string
---@param icon string
---@param point StationPoint
local function addPoint(kind, icon, point)
    local what = KINDS[kind]

    if not what then return end
    if what.hasMarker then addMarker(point) end

    zones[#zones + 1] = exports.ox_target:addSphereZone({
        coords = ToCoords(point),
        radius = what.radius,
        options = {
            {
                name = 'ascend-policejob:' .. kind,
                icon = 'fas fa-' .. icon,
                label = Lang:t('target.' .. kind),
                groups = Police.groups,
                distance = what.distance,
                canInteract = what.canInteract,
                onSelect = what.onSelect
            }
        }
    })
end

local function clear()
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
    for _, marker in ipairs(markers) do ZexM.DeleteMarker(marker) end
    for _, zone in ipairs(zones) do exports.ox_target:removeZone(zone) end

    blips, markers, zones = {}, {}, {}
end

---@param list Station[]
local function setStations(list)
    clear()
    stations = list

    for _, station in ipairs(stations) do
        addBlip(station)

        for _, pointType in ipairs(PointTypes) do
            for _, point in ipairs(GetPoints(station, pointType.id)) do
                addPoint(pointType.id, pointType.icon, point)
            end
        end
    end
end

RegisterNetEvent('police:client:SetStations', setStations)

CreateThread(function()
    setStations(lib.callback.await('ascend-policejob:getStations', false) or {})
end)
