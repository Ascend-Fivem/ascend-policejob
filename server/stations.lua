-- Where the stations are. /station writes them in data/stations.json.
local FILE = 'data/stations.json'
local LOCKER = 'police_locker'
local ARMORY = 'police_armory'
local MAX_LABEL = 40

---@type Station[]
local stations = json.decode(LoadResourceFile(cache.resource, FILE) or '[]') or {}

local Stations = {}
Police.Stations = Stations

---@param coords vector3
---@param kinds? string | string[]
---@param maxDistance? number
function Stations.findNearest(coords, kinds, maxDistance)
    return FindNearestPoint(stations, coords, kinds, maxDistance)
end

---@param point StationPoint
---@return { x: number, y: number, z: number, h: number, w: number }
function Stations.toPlace(point)
    return { x = point.x, y = point.y, z = point.z, h = point.w, w = point.w }
end

---@param source number
---@param point StationPoint
function Stations.teleport(source, point)
    -- The server allows the move, or it would look like a cheat.
    Ascend.ZexM.AllowTeleport(source, Stations.toPlace(point))
    TriggerClientEvent('police:client:Teleport', source, point)
end

-- ox_inventory -------------------------------------------------------------------------------------

---@type string? the trash has another id at each start: it is not kept
local trash

---@param kind string
---@return vector3[]
local function getAllCoords(kind)
    local coords = {}

    for _, station in ipairs(stations) do
        for _, point in ipairs(GetPoints(station, kind)) do
            coords[#coords + 1] = ToCoords(point)
        end
    end

    return coords
end

---ox_inventory lets the officers open their locker close to these points only.
local function registerLockers()
    local coords = getAllCoords('stash')
    if not coords[1] then return end

    exports.ox_inventory:RegisterStash(LOCKER, Lang:t('point.stash'), Config.LockerSlots, Config.LockerWeight, true, Police.groups, coords)
end

local function registerArmory()
    exports.ox_inventory:RegisterShop(ARMORY, {
        name = Lang:t('point.armory'),
        inventory = Config.Armory,
        groups = Police.groups
    })
end

local function createTrash()
    trash = exports.ox_inventory:CreateTemporaryStash({
        label = Lang:t('info.trash'),
        slots = Config.TrashSlots,
        maxWeight = Config.TrashWeight,
        groups = Police.groups,
        items = {}
    })
end

AddEventHandler('onResourceStart', function(resource)
    if resource ~= 'ox_inventory' then return end

    registerLockers()
    registerArmory()
    createTrash()
end)

registerLockers()
registerArmory()
createTrash()

lib.callback.register('ascend-policejob:getTrash', function(source)
    if Police.getOfficer(source) and Stations.findNearest(Police.getCoords(source), 'trash', 4.0) then return trash end
end)

-- The players --------------------------------------------------------------------------------------

lib.callback.register('ascend-policejob:getStations', function()
    return stations
end)

-- /station -----------------------------------------------------------------------------------------

local function save()
    if not SaveResourceFile(cache.resource, FILE, json.encode(stations, { indent = true }), -1) then
        lib.print.error(('%s could not be written: this change is lost at the next start'):format(FILE))
    end

    registerLockers()
    TriggerClientEvent('police:client:SetStations', -1, stations)
end

---@param source number
---@param point any
---@return StationPoint? point nil if it is not where the admin is
function Stations.toPoint(source, point)
    if type(point) ~= 'table' then return end

    local x, y, z, w = tonumber(point.x), tonumber(point.y), tonumber(point.z), tonumber(point.w)
    if not (x and y and z and w) then return end
    if not (#(Police.getCoords(source) - vec3(x, y, z)) <= 15.0) then return end

    return { x = x, y = y, z = z, w = w }
end

---@param kind any
---@return boolean
local function isPointKind(kind)
    for _, pointType in ipairs(PointTypes) do
        if pointType.id == kind then return true end
    end

    return false
end

---@type table<string, fun(source: number, data: table): boolean, string>
local setup = {}

function setup.create(source, data)
    local label = Police.cleanText(data.label, MAX_LABEL)
    local point = Stations.toPoint(source, data.point)
    if not label or not point then return false, Lang:t('error.failed') end

    stations[#stations + 1] = { label = label, points = { station = { point } } }

    return true, Lang:t('success.station_added', { station = label })
end

function setup.addPoint(source, data)
    local station = stations[tonumber(data.station)]
    local point = Stations.toPoint(source, data.point)
    if not station or not point or not isPointKind(data.kind) then return false, Lang:t('error.failed') end

    local points = station.points[data.kind] or {}
    station.points[data.kind] = points
    points[#points + 1] = point

    return true, Lang:t('success.point_added', { station = station.label, point = Lang:t('point.' .. data.kind) })
end

function setup.removePoint(source)
    local nearest = Stations.findNearest(Police.getCoords(source), nil, 10.0)
    if not nearest then return false, Lang:t('error.too_far') end

    table.remove(nearest.station.points[nearest.kind], nearest.slot)

    return true, Lang:t('success.point_removed', { station = nearest.station.label, point = Lang:t('point.' .. nearest.kind) })
end

function setup.remove(_, data)
    local station = table.remove(stations, tonumber(data.station) or #stations + 1)
    if not station then return false, Lang:t('error.failed') end

    return true, Lang:t('success.station_removed', { station = station.label })
end

---@param action string
---@param data? table
lib.callback.register('ascend-policejob:setup', function(source, action, data)
    if not Ascend.Commands.IsAllowed(source, 'station') then return false, Lang:t('error.failed') end

    local change = type(action) == 'string' and setup[action]
    if not change then return false, Lang:t('error.failed') end

    local isDone, text = change(source, type(data) == 'table' and data or {})
    if isDone then save() end

    return isDone, text
end)
