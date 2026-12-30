-- Looking for evidence: casings, blood and fingerprints around an officer.
local TAKE_DISTANCE = 2.0 -- metres
local MAX_MARKERS = 5 -- a marker costs some frames on ZexM: only the closest ones
local REFRESH = 1000

local COLORS = {
    casing = { 255, 200, 40, 200 },
    blood = { 220, 30, 30, 200 },
    fingerprint = { 0, 162, 255, 200 }
}

local isSearching = false

---@type table? the one the key picks up
local closest

---@type table<number, number?> the markers, by trace
local markers = {}
local shownText

---@param text? string
local function showText(text)
    if text == shownText then return end

    shownText = text

    if text then
        lib.showTextUI(text, { position = 'right-center', icon = 'magnifying-glass' })
    else
        lib.hideTextUI()
    end
end

---@param list table[]
local function showMarkers(list)
    local wanted = {}

    for i = 1, math.min(#list, MAX_MARKERS) do
        local trace = list[i]
        wanted[trace.id] = true

        markers[trace.id] = markers[trace.id] or ZexM.CreateMarker({
            type = 25,
            pos = vec3(trace.coords.x, trace.coords.y, trace.coords.z - 0.95),
            size = vec3(0.5, 0.5, 0.5),
            color = COLORS[trace.kind],
            distance = 30.0
        })
    end

    for id, marker in pairs(markers) do
        if not wanted[id] then
            ZexM.DeleteMarker(marker)
            markers[id] = nil
        end
    end
end

local function searchLoop()
    while isSearching and Police.isOfficerOnFoot() do
        local list = lib.callback.await('ascend-policejob:getEvidence', false) or {}

        closest = list[1] and list[1].distance <= TAKE_DISTANCE and list[1] or nil
        showMarkers(list)
        showText(closest and Lang:t('info.pick_up', { key = Police.getKey(), evidence = closest.label })
            or Lang:t('info.searching', { count = #list }))

        Wait(REFRESH)
    end

    isSearching = false
    closest = nil
    showMarkers({})
    showText()
end

RegisterNetEvent('police:client:SearchEvidence', function()
    if isSearching then
        isSearching = false
        return
    end

    if not Police.isOfficerOnFoot() then return end

    isSearching = true
    searchLoop()
end)

Police.onKey(function()
    if not isSearching or not closest or lib.progressActive() then return false end

    local id = closest.id

    if Police.progress(Lang:t('progressbar.evidence'), 2000, 'KNEEL_INSPECT') then Police.ask('takeEvidence', id) end

    return true
end)

---@param kind 'casing' | 'blood'
---@param label string
local function clear(kind, label)
    if not Police.isOfficerOnFoot() then return end
    if Police.progress(Lang:t(label), 5000, 'KNEEL_INSPECT') then Police.ask('clearEvidence', kind) end
end

RegisterNetEvent('police:client:ClearCasings', function() clear('casing', 'progressbar.bullet_casing') end)
RegisterNetEvent('police:client:ClearBlood', function() clear('blood', 'progressbar.blood_clear') end)

---For the other scripts: what an officer can see on this player.
---@param name string a key of Config.Statuses
---@param seconds number
RegisterNetEvent('evidence:client:SetStatus', function(name, seconds)
    TriggerServerEvent('evidence:server:SetStatus', name, seconds)
end)
