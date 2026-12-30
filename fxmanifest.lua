fx_version 'cerulean'
game 'gta6'
lua54 'yes'

name 'ascend-policejob'
author 'Sanyo'
description 'Police job for ascend-base on ZexM: custody, jail, evidence, plates, spikes and cameras'
version '2.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    '@ascend-base/shared/locale.lua',
    'locales/en.lua', -- keep first: the other languages fall back on it
    'locales/*.lua',
    'config.lua',
    'shared/points.lua'
}

client_scripts {
    'client/main.lua', -- keep first: it makes the Police table the other files use
    'client/custody.lua',
    'client/players.lua',
    'client/vehicles.lua',
    'client/evidence.lua',
    'client/objects.lua',
    'client/cameras.lua',
    'client/stations.lua',
    'client/setup.lua'
}

server_scripts {
    'server/main.lua', -- keep first: it makes the Police table the other files use
    'server/stations.lua',
    'server/custody.lua',
    'server/records.lua',
    'server/jail.lua',
    'server/vehicles.lua',
    'server/evidence.lua',
    'server/objects.lua',
    'server/commands.lua'
}

dependencies {
    'ascend-base',
    'ox_lib',
    'ox_target',
    'ox_inventory'
}
