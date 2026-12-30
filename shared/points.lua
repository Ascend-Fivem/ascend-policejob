-- What a station is made of. An admin places them with /station.

---@class StationPoint
---@field x number
---@field y number
---@field z number
---@field w number the heading

---@class Station
---@field label string
---@field points table<string, StationPoint[]>

---@type { id: string, icon: string }[] in the order of the menu. The names are in locales, under point
PointTypes = {
    { id = 'station', icon = 'building-shield' },
    { id = 'duty', icon = 'user-clock' },
    { id = 'stash', icon = 'box-archive' },
    { id = 'armory', icon = 'gun' },
    { id = 'evidence', icon = 'folder-open' },
    { id = 'trash', icon = 'trash-can' },
    { id = 'fingerprint', icon = 'fingerprint' },
    { id = 'vehicle', icon = 'car-side' },
    { id = 'helicopter', icon = 'helicopter' },
    { id = 'impound', icon = 'warehouse' },
    { id = 'cell', icon = 'handcuffs' },
    { id = 'release', icon = 'door-open' },
    { id = 'camera', icon = 'video' },
    { id = 'radar', icon = 'tower-broadcast' }
}

---@param station Station
---@param kind string
---@return StationPoint[]
function GetPoints(station, kind)
    return station.points[kind] or {}
end

---@param point StationPoint
---@return vector3
function ToCoords(point)
    return vec3(point.x, point.y, point.z)
end

---@param stations Station[]
---@param coords vector3
---@param kinds? string | string[] nil: every kind
---@param maxDistance? number
---@return { station: Station, index: number, kind: string, slot: number, point: StationPoint, distance: number }?
function FindNearestPoint(stations, coords, kinds, maxDistance)
    if type(kinds) == 'string' then kinds = { kinds } end

    local nearest
    local allowed = kinds and {}

    for _, kind in ipairs(kinds or {}) do
        allowed[kind] = true
    end

    for index, station in ipairs(stations) do
        for kind, points in pairs(station.points) do
            for slot, point in ipairs((not allowed or allowed[kind]) and points or {}) do
                local distance = #(coords - ToCoords(point))

                if distance <= (nearest and nearest.distance or maxDistance or math.huge) then
                    nearest = {
                        station = station,
                        index = index,
                        kind = kind,
                        slot = slot,
                        point = point,
                        distance = distance
                    }
                end
            end
        end
    end

    return nearest
end

---The names of the police jobs, as ox_target and ox_inventory want them.
---@param jobs table<string, table>
---@return table<string, 0>
function GetPoliceGroups(jobs)
    local groups = {}

    for name, job in pairs(jobs) do
        if job.type == 'leo' then groups[name] = 0 end
    end

    return groups
end

---A plate as it is compared: capitals, without spaces.
---@param plate any
---@return string? plate nil if it isn't one
function CleanPlate(plate)
    if type(plate) ~= 'string' then return end

    plate = plate:upper():gsub('[^%w]', '')

    return #plate > 0 and #plate <= 12 and plate or nil
end
