-- The stations are not in this file. In game, an admin types /station and places every point: they are kept in
-- data/stations.json.
Config = {}

-- Calls and map
Config.AlertBlipTime = 180            -- Seconds a call stays on the map of the officers
Config.DutyBlips = true               -- Officers and doctors on duty see each other on the map
Config.DutyBlipInterval = 5           -- Seconds between two updates of these icons

-- Handcuffs
Config.CuffItem = 'handcuffs'         -- What an officer needs to handcuff somebody. false: nothing
Config.CuffTime = 3400                -- Milliseconds to put them on or take them off
Config.CuffsForEveryone = true        -- Anyone can use the item, on somebody who has their hands up or is down

-- Records and money
Config.LicenseRank = 2                -- From this grade, an officer can give and take away licenses
Config.MaxFine = 50000
Config.ServicePay = 500               -- What /paytow and /paylawyer give, from the account of the police

-- Jail
Config.MaxJailTime = 120              -- Minutes
Config.JailRadius = 60.0              -- Metres a prisoner can go from their cell before they are brought back
Config.JailGrace = 60                 -- Seconds they can be further, for the hospital
Config.JailTakesItems = true          -- What they carry, cash too, is kept and given back when they leave

-- Vehicles. The grade is the key: a grade also gets the vehicles of the lower ones.
-- No marked patrol car of the game has a known name yet: these are the closest ones.
Config.AuthorizedVehicles = {
    [0] = {
        ['stanier'] = 'Stanier',
        ['buffalo6'] = 'Buffalo'
    },
    [1] = {
        ['bison1800'] = 'Bison'
    },
    [2] = {
        ['riot'] = 'Police Riot'
    }
}
Config.Helicopter = 'polmav'
Config.ImpoundTime = 5000             -- Milliseconds to impound a vehicle
Config.MaxDepotPrice = 10000

-- Lockers
Config.LockerSlots = 50
Config.LockerWeight = 100000
Config.TrashSlots = 100               -- The trash is empty again after each restart of the server
Config.TrashWeight = 1000000
Config.Armory = {
    { name = 'WEAPON_NIGHTSTICK', price = 0 },
    { name = 'WEAPON_FLASHLIGHT', price = 0 },
    { name = 'WEAPON_STUNGUN', price = 0, metadata = { registered = true, serial = 'POL' } },
    { name = 'WEAPON_PISTOL', price = 0, metadata = { registered = true, serial = 'POL' } },
    { name = 'WEAPON_CARBINERIFLE', price = 0, metadata = { registered = true, serial = 'POL' }, grade = 3 },
    { name = 'ammo-9', price = 0 },
    { name = 'ammo-rifle', price = 0, grade = 3 },
    { name = 'armour', price = 0 },
    { name = 'handcuffs', price = 0 },
    { name = 'empty_evidence_bag', price = 0 },
    { name = 'radio', price = 0 }
}

-- Evidence
Config.EvidenceTime = 30              -- Minutes before a trace disappears
Config.MaxEvidence = 300              -- The oldest one goes when there are more
Config.EvidenceDistance = 10.0        -- Metres an officer who looks for evidence sees
Config.GunpowderTime = 300            -- Seconds gunpowder stays on the clothes

-- What scripts can put on a player with the client event evidence:client:SetStatus (name, seconds)
Config.Statuses = {
    fight = Lang:t('evidence.red_hands'),
    widepupils = Lang:t('evidence.wide_pupils'),
    redeyes = Lang:t('evidence.red_eyes'),
    weedsmell = Lang:t('evidence.weed_smell'),
    gunpowder = Lang:t('evidence.gunpowder'),
    chemicals = Lang:t('evidence.chemicals'),
    heavybreath = Lang:t('evidence.heavy_breathing'),
    sweat = Lang:t('evidence.sweat'),
    handbleed = Lang:t('evidence.handbleed'),
    confused = Lang:t('evidence.confused'),
    alcohol = Lang:t('evidence.alcohol'),
    heavyalcohol = Lang:t('evidence.heavy_alcohol'),
    agitated = Lang:t('evidence.agitated')
}

-- /pobject and /spikestrip. The names are real ones of GTA VI: https://getzexm.com/docs/props/
Config.Objects = {
    cone = 'prop_am_roadcone_01a',
    barrier = 'prop_am_barrier_concrete_01a',
    roadsign = 'prop_am_sign_roadhazard_01a',
    tent = 'prop_am_gazebo_01a',
    light = 'prop_am_worklight_01a',
    spikes = 'prop_am_ld_spike_strip_01a'
}
Config.MaxObjects = 60                -- All officers together
Config.MaxSpikes = 5
Config.SpikeRadius = 1.6              -- Metres from the middle of the strip

-- Cameras
Config.CameraHeight = 2.5             -- Metres above the place where the admin stood
Config.HeliCameraKey = 'E'
