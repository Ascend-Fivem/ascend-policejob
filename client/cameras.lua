-- The security cameras an admin placed, and the camera of the helicopter.
local Cameras = {}
Police.Cameras = Cameras

local MENU = 'ascend-policejob:cameras'
local MOUSE_SPEED = 8.0
local EXIT_CONTROLS = { 177, 200 } -- Backspace, Escape
local ZOOM_IN, ZOOM_OUT = 241, 242 -- the wheel of the mouse
local MIN_FOV, MAX_FOV = 10.0, 60.0
local SCAN_DISTANCE = 400.0
local SCAN_INTERVAL = 500
local SCAN_ANGLE = 0.06 -- how far from the middle of the picture a vehicle can be

---@type number? the camera of the game
local camera

---@param text string
local function showHelp(text)
    lib.showTextUI(text, { position = 'top-center', icon = 'video' })
end

---@return boolean
local function wantsToLeave()
    for _, control in ipairs(EXIT_CONTROLS) do
        if IsDisabledControlJustPressed(0, control) or IsControlJustPressed(0, control) then return true end
    end

    return false
end

local function stop()
    if not camera then return end

    RenderScriptCams(false, false, 0, true, true)
    DestroyCam(camera, false)
    ClearFocus()
    lib.hideTextUI()

    camera = nil
end

AddEventHandler('onResourceStop', function(resource)
    if resource == cache.resource then stop() end
end)

---@class CameraView
---@field getCoords fun(): vector3
---@field getHeading fun(): number
---@field canStay fun(): boolean
---@field help string
---@field maxTurn number degrees to each side
---@field pitch number the one at the start
---@field minPitch number
---@field maxPitch number
---@field onScan? fun(coords: vector3, rotation: vector3): string? what to show under the help

---Shows a view until the officer leaves it. The mouse turns it and the wheel zooms.
---@param view CameraView
local function watch(view)
    if camera then return end

    local turn, pitch, fov = 0.0, view.pitch, MAX_FOV
    local nextScan = 0

    camera = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamActive(camera, true)
    RenderScriptCams(true, false, 0, true, true)
    showHelp(view.help)

    while camera and view.canStay() and not wantsToLeave() do
        local speed = MOUSE_SPEED * fov / MAX_FOV
        local coords = view.getCoords()

        turn = math.max(-view.maxTurn, math.min(view.maxTurn, turn - GetDisabledControlNormal(0, 1) * speed))
        pitch = math.max(view.minPitch, math.min(view.maxPitch, pitch - GetDisabledControlNormal(0, 2) * speed))

        if IsDisabledControlPressed(0, ZOOM_IN) then fov = math.max(MIN_FOV, fov - 2.0) end
        if IsDisabledControlPressed(0, ZOOM_OUT) then fov = math.min(MAX_FOV, fov + 2.0) end

        local rotation = vec3(pitch, 0.0, view.getHeading() + turn)

        SetCamCoord(camera, coords.x, coords.y, coords.z)
        SetCamRot(camera, rotation.x, rotation.y, rotation.z, 2)
        SetCamFov(camera, fov)

        if view.onScan and GetGameTimer() >= nextScan then
            nextScan = GetGameTimer() + SCAN_INTERVAL
            CreateThread(function()
                local found = view.onScan(coords, rotation)
                if camera then showHelp(found and ('%s  \n%s'):format(view.help, found) or view.help) end
            end)
        end

        -- The mouse is for the camera: no shot, no weapon.
        for _, control in ipairs({ 1, 2, 24, 25, 37, 140, 141, 142, 257 }) do
            DisableControlAction(0, control, true)
        end

        Wait(0)
    end

    stop()
end

-- Security cameras -----------------------------------------------------------------------------------

---@return { label: string, point: StationPoint }[]
local function getAll()
    local list = {}

    for _, station in ipairs(Police.Stations.getAll()) do
        for slot, point in ipairs(GetPoints(station, 'camera')) do
            list[#list + 1] = { label = ('%s %d'):format(station.label, slot), point = point }
        end
    end

    return list
end

---@param security { label: string, point: StationPoint }
local function watchSecurity(security)
    if camera or not Police.isOfficerOnFoot() then return end

    local point = security.point
    local coords = vec3(point.x, point.y, point.z + Config.CameraHeight)
    local ped = cache.ped

    -- The game shows the world around the camera, not around the officer.
    SetFocusPosAndVel(coords.x, coords.y, coords.z, 0.0, 0.0, 0.0)
    FreezeEntityPosition(ped, true)

    watch({
        getCoords = function() return coords end,
        getHeading = function() return point.w end,
        canStay = Police.isOfficer,
        help = Lang:t('info.camera_help', { camera = security.label }),
        maxTurn = 70.0,
        pitch = -20.0,
        minPitch = -60.0,
        maxPitch = 10.0
    })

    FreezeEntityPosition(ped, false)
end

function Cameras.open()
    local list = getAll()
    if #list == 0 then return Police.notify(Lang:t('error.no_cameras'), 'error') end

    local options = {}

    for i, security in ipairs(list) do
        options[i] = {
            title = security.label,
            icon = 'video',
            onSelect = function() CreateThread(function() watchSecurity(security) end) end
        }
    end

    lib.registerContext({ id = MENU, title = Lang:t('menu.cameras'), options = options })
    lib.showContext(MENU)
end

---@param number? any nil: the list
RegisterNetEvent('police:client:ActiveCamera', function(number)
    if number == nil then return Cameras.open() end

    local security = getAll()[tonumber(number)]
    if not security then return Police.notify(Lang:t('error.no_camera'), 'error') end

    watchSecurity(security)
end)

-- The helicopter -----------------------------------------------------------------------------------

---@param rotation vector3
---@return vector3
local function toDirection(rotation)
    local pitch, heading = math.rad(rotation.x), math.rad(rotation.z)
    local flat = math.abs(math.cos(pitch))

    return vec3(-math.sin(heading) * flat, math.cos(heading) * flat, math.sin(pitch))
end

---The plate and the speed of the vehicle in the middle of the picture.
---@param coords vector3
---@param rotation vector3
---@return string?
local function scanVehicle(coords, rotation)
    local direction = toDirection(rotation)
    local closest
    local closestAngle = SCAN_ANGLE

    for _, nearby in ipairs(lib.getNearbyVehicles(coords, SCAN_DISTANCE, false)) do
        local offset = nearby.coords - coords
        local angle = #(offset / #offset - direction)

        if angle < closestAngle then
            closest, closestAngle = nearby.vehicle, angle
        end
    end

    if not closest then return end

    return Lang:t('info.heli_target', {
        plate = GetVehicleNumberPlateText(closest) or '',
        speed = math.floor(GetEntitySpeed(closest) * 2.236936)
    })
end

RegisterCommand('helicam', function()
    if camera then return stop() end

    local vehicle = cache.vehicle
    if not vehicle or not Police.isOfficer() or not Police.isAble() then return end
    if GetEntityModel(vehicle) ~= joaat(Config.Helicopter) then return end

    watch({
        getCoords = function() return GetOffsetFromEntityInWorldCoords(vehicle, 0.0, 2.8, -1.2) end,
        getHeading = function() return GetEntityHeading(vehicle) end,
        canStay = function() return cache.vehicle == vehicle and Police.isAble() end,
        help = Lang:t('info.helicam_help'),
        maxTurn = 180.0,
        pitch = -25.0,
        minPitch = -89.0,
        maxPitch = 20.0,
        onScan = scanVehicle
    })
end, false)
RegisterKeyMapping('helicam', 'Police: camera of the helicopter', 'keyboard', Config.HeliCameraKey)
