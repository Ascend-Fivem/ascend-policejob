-- Cones, barriers and spike strips.
local SPIKES = 'spikes'
local PLACE_TIME = 2500

-- Where the wheels of a vehicle are, from its middle, and their numbers.
local WHEELS = {
    { index = 0, x = -0.85, y = 1.4 },
    { index = 1, x = 0.85, y = 1.4 },
    { index = 4, x = -0.85, y = -1.4 },
    { index = 5, x = 0.85, y = -1.4 }
}

---@type (number | string)[]
local zones = {}

---@type vector3[]
local spikes = {}

-- Placing ------------------------------------------------------------------------------------------

---@return StationPoint point one step in front of the player, on the ground
local function getPointInFront()
    local coords = GetOffsetFromEntityInWorldCoords(cache.ped, 0.0, 1.2, 0.0)
    local hasGround, ground = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z + 0.5, false)

    return { x = coords.x, y = coords.y, z = hasGround and ground or coords.z - 1.0, w = GetEntityHeading(cache.ped) }
end

---@param kind string
local function place(kind)
    if not Police.isOfficerOnFoot() then return end
    if not Police.progress(Lang:t('progressbar.place_object'), PLACE_TIME, 'KNEEL_INSPECT') then return end

    Police.ask('placeObject', kind, getPointInFront())
end

---@param id? number nil: the closest one
local function remove(id)
    if not Police.isOfficerOnFoot() then return end
    if not Police.progress(Lang:t('progressbar.remove_object'), PLACE_TIME, 'KNEEL_INSPECT') then return end

    Police.ask('removeObject', id)
end

RegisterNetEvent('police:client:SpawnSpikeStrip', function() place(SPIKES) end)

RegisterNetEvent('police:client:PlaceObject', function(kind)
    kind = tostring(kind):lower()

    if kind == 'delete' then return remove() end
    if Config.Objects[kind] then return place(kind) end

    local names = {}

    for name in pairs(Config.Objects) do names[#names + 1] = name end

    table.sort(names)
    Police.notify(Lang:t('error.unknown_object', { names = table.concat(names, ', ') }), 'error')
end)

-- Driving over spikes --------------------------------------------------------------------------------

---@param coords vector3 the middle of the strip
local function burstTyres(coords)
    local vehicle = cache.vehicle

    for _, wheel in ipairs(WHEELS) do
        local wheelCoords = GetOffsetFromEntityInWorldCoords(vehicle, wheel.x, wheel.y, 0.0)

        if #(wheelCoords.xy - coords.xy) <= Config.SpikeRadius
            and math.abs(wheelCoords.z - coords.z) < 2.0
            and not IsVehicleTyreBurst(vehicle, wheel.index, false) then
            SetVehicleTyreBurst(vehicle, wheel.index, false, 1000.0)
        end
    end
end

---Only the game of the driver can burst the tyres. A fast car crosses a strip in a few frames: close to one, each frame counts.
CreateThread(function()
    while true do
        local wait = 500

        if #spikes > 0 and cache.vehicle and cache.seat == -1 then
            local coords = GetEntityCoords(cache.vehicle)

            for _, spike in ipairs(spikes) do
                local distance = #(coords - spike)

                if distance < 60.0 then wait = 0 end
                if distance < 8.0 then burstTyres(spike) end
            end
        end

        Wait(wait)
    end
end)

-- In the world -------------------------------------------------------------------------------------

---@param list PoliceObject[]
local function setObjects(list)
    for _, zone in ipairs(zones) do exports.ox_target:removeZone(zone) end

    zones, spikes = {}, {}

    for _, object in ipairs(list) do
        if object.kind == SPIKES then spikes[#spikes + 1] = vec3(object.x, object.y, object.z) end

        zones[#zones + 1] = exports.ox_target:addSphereZone({
            coords = vec3(object.x, object.y, object.z + 0.3),
            radius = 0.9,
            options = {
                {
                    name = 'ascend-policejob:object',
                    icon = 'fas fa-trash',
                    label = Lang:t('target.remove_object'),
                    groups = Police.groups,
                    distance = 3.0,
                    canInteract = Police.isOfficerOnFoot,
                    onSelect = function() remove(object.id) end
                }
            }
        })
    end
end

RegisterNetEvent('police:client:SetObjects', setObjects)

CreateThread(function()
    setObjects(lib.callback.await('ascend-policejob:getObjects', false) or {})
end)
