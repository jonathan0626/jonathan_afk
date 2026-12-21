Config = {}

-- Existing zones in world coordinates. Radius is measured in metres.
Config.locations = {
    { x = 2422.5454101562,  y = 3129.9631347656,  z = 48.177352905273, radius = 5.0,  name = '協會｜掛機區' },
    { x = -579.70404052734, y = -131.08575439453, z = 35.196098327637, radius = 5.0,  name = '協會｜掛機區' },
    { x = -3572.595703125,  y = -4077.7412109375, z = 57.519847869873, radius = 10.0, name = '協會｜掛機區' },
}

Config.afktime = 30 -- Minutes per completed round.
Config.rewards = {
    { item = 'afkreward', count = 5, label = '掛機點數' },
}

-- Requires both hunger and thirst to be registered with esx_status.
Config.pauseNeeds = true
