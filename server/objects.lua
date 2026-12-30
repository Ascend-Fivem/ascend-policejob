-- Cones, barriers and spike strips on the road. The server makes them: everybody sees the same ones.
local REACH = 6.0 -- metres
local SPIKES = 'spikes'

---@class PoliceObject
---@field id number
---@field kind string
---@field x number
---@field y number
---@field z number
---@field w number

---@type PoliceObject[]
local objects = {}

local function sendObjects()
    TriggerClientEvent('police:client:SetObjects', -1, objects)
end

lib.callback.register('ascend-policejob:getObjects', function()
    return objects
end)

---@param kind string
---@return number
local function countObjects(kind)
    local count = 0

    for _, object in ipairs(objects) do
        if object.kind == kind then count = count + 1 end
    end

    return count
end

---@param kind any
---@param point any
lib.callback.register('ascend-policejob:placeObject', function(source, kind, point)
    if not Police.getOfficer(source) or not Police.isAble(source) then
        return false, Lang:t('error.on_duty_police_only')
    end

    local model = type(kind) == 'string' and Config.Objects[kind]
    local place = Police.Stations.toPoint(source, point)
    if not model or not place or #(Police.getCoords(source) - ToCoords(place)) > REACH then return false, Lang:t('error.failed') end

    if kind == SPIKES and countObjects(SPIKES) >= Config.MaxSpikes then return false, Lang:t('error.no_spikestripe') end
    if #objects >= Config.MaxObjects then return false, Lang:t('error.too_many_objects') end

    local id = ZexM.CreateNetworkObject(model, place.x, place.y, place.z, place.w)
    if not id or id == 0 then return false, Lang:t('error.failed') end

    ZexM.SetNetworkEntityFrozen(id, true)
    if kind == SPIKES then ZexM.SetNetworkEntityCollision(id, false) end

    objects[#objects + 1] = { id = id, kind = kind, x = place.x, y = place.y, z = place.z, w = place.w }
    sendObjects()

    return true
end)

---@param id? any nil: the closest one
lib.callback.register('ascend-policejob:removeObject', function(source, id)
    if not Police.getOfficer(source) then return false, Lang:t('error.on_duty_police_only') end

    local coords = Police.getCoords(source)
    local nearest, nearestDistance

    for index, object in ipairs(objects) do
        local distance = #(coords - vec3(object.x, object.y, object.z))

        if distance <= (nearestDistance or REACH) and (id == nil or object.id == id) then
            nearest, nearestDistance = index, distance
        end
    end

    if not nearest then return false, Lang:t('error.no_object') end

    ZexM.DeleteNetworkEntity(table.remove(objects, nearest).id)
    sendObjects()

    return true
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= cache.resource then return end

    for _, object in ipairs(objects) do
        ZexM.DeleteNetworkEntity(object.id)
    end
end)
