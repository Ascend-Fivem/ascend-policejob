# ascend-policejob

The police job for ascend-base on ZexM: handcuffs, escorting, searching, fines, licenses, jail, evidence, impounded vehicles, plates, spike strips and cameras.

It needs ascend-base, ox_lib, ox_target and ox_inventory, all started before it. With ascend-garage, the vehicles of the players can be impounded. With ascend-banking, fines go to the account of the police.

## Start

1. `config.cfg` needs these lines, and a full restart of the server:

   ```
   setr 6m_porter 1
   set 6m_etats_partages 1
   set 6m_voiture_script 1
   ```

2. `server.cfg` needs `setr sv_stateBagStrictMode true` before `ensure ox_lib`, and `ensure ascend-policejob` after ox_inventory.
3. In game, an admin stands where the icon of the station must be and types `/station`, then **New station here**.
4. Still with `/station`, open the station and add its points, each one where you stand:

| Point | What it does |
| --- | --- |
| On/off duty | Starts and ends the duty |
| Lockers | A private locker for each officer |
| Armory | The list is in `config.lua` |
| Evidence room | The numbered lockers of ox_inventory |
| Trash | Empty again after each restart |
| Fingerprint scanner | Reads the fingerprint of the closest person |
| Police garage, Helicopter pad | Where the vehicles come out: park there first |
| Impounded vehicles | Where an officer gives a vehicle back |
| Jail cell | `/jail` doesn't work without one |
| Exit of the jail | Where a prisoner goes at the end |
| Security camera | Looks where you look, 2.5 m above you |
| Radar | Tells the officers when a flagged plate passes |

The points are kept in `data/stations.json`.

## For the officers

Hold Alt and aim at a player, a vehicle or an object. **More...** on a player has the fine, the jail, the cash, the driver license, the DNA and the ankle tracker.

`G` lets go of somebody and picks up evidence. `E` opens the camera of the helicopter. Players can change both keys.

| Command | |
| --- | --- |
| `/cuff`, `/sc` | Handcuff the closest person, or free them. With `/sc` they can walk |
| `/escort` | Take somebody along, or let go |
| `/jail id minutes`, `/unjail id` | |
| `/fine id amount` | |
| `/grantlicense id driver`, `/revokelicense id weapon` | From grade 2 |
| `/seizecash`, `/takedrivinglicense`, `/takedna`, `/anklet` | The closest person |
| `/ankletlocation citizenid` | |
| `/impound`, `/depot price` | The police keeps the vehicle, or the owner pays in a garage |
| `/plateinfo`, `/flagplate plate reason`, `/unflagplate` | |
| `/evidence`, `/clearcasings`, `/clearblood` | |
| `/spikestrip`, `/pobject cone` | Also barrier, roadsign, tent, light and delete |
| `/cam`, `/cam 1` | |
| `/paytow id`, `/paylawyer id`, `/callsign name`, `/panic` | |

Everybody can use `/911p message` and `/escort`. With the `handcuffs` item, everybody can handcuff somebody who has their hands up or is down.

## Good to know

- An officer needs the `handcuffs` item to handcuff. It is not used up.
- Jail time only passes while the player is in game. What they carried comes back at the end.
- Handcuffs stay on when a player leaves and comes back. A restart of the server frees everybody.
- Flagged plates and evidence are forgotten when the server restarts.

## What changed from the FiveM version

- The tablet window is gone: everything is in the menus.
- GTA VI has no marked patrol car with a known name yet. The garage has civil cars and the riot van: change them in `config.lua` when you find better ones.
- The helicopter has no spotlight, no night vision and no rope.
- Vehicles come out without items in the trunk, and without extras or liveries.
- Many functions of ZexM used here were not seen in game yet: escorting, tyres, some objects and the cameras. If one does nothing, look at the console first.

## For other scripts

```lua
-- Server
exports['ascend-policejob']:GetCopCount()
exports['ascend-policejob']:IsHandcuffed(source)
exports['ascend-policejob']:SetHandcuffed(source, true)
exports['ascend-policejob']:IsPlateFlagged(plate)
exports['ascend-policejob']:Alert(coords, 'Robbery at the bank')

-- Client
exports['ascend-policejob']:IsHandcuffed()
exports['ascend-policejob']:GetCopCount()
TriggerServerEvent('police:server:policeAlert', 'Robbery at the bank')
TriggerServerEvent('evidence:server:CreateFingerDrop')
TriggerEvent('evidence:client:SetStatus', 'alcohol', 300)
```

The names of the states are in `config.lua`. The event `police:SetCopCount` still gives the number of officers.

The language is the one of `qb_locale`. New texts are in English in the other languages.
