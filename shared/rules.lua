local interval = math.tointeger(Config.afktime * 60)
assert(interval and interval > 0 and interval <= 86400, 'Set afktime to between one second and one day')
assert(#Config.locations > 0 and #Config.rewards > 0, 'Define at least one AFK zone and reward')

local seen = {}
for _, reward in ipairs(Config.rewards) do
    assert(type(reward.item) == 'string' and reward.item ~= '' and not seen[reward.item],
        'Each reward needs a unique item name')
    assert(type(reward.count) == 'number' and math.tointeger(reward.count) and reward.count > 0,
        'Use positive integer reward counts')
    seen[reward.item] = true
    reward.label = reward.label or reward.item
    assert(type(reward.label) == 'string' and reward.label ~= '', 'Use text for reward labels')
end

for _, zone in ipairs(Config.locations) do
    zone.radius = zone.radius or 5.0
    assert(type(zone.x) == 'number' and type(zone.y) == 'number' and type(zone.z) == 'number'
        and zone.radius > 0 and type(zone.name) == 'string', 'Invalid AFK zone')
end

AfkRules = { interval = interval }

function AfkRules.elapsed(now, start)
    return (now - start) & 0xffffffff
end

function AfkRules.zoneAt(coords)
    for index, zone in ipairs(Config.locations) do
        local x, y, z = coords.x - zone.x, coords.y - zone.y, coords.z - zone.z
        if x*x + y*y + z*z <= zone.radius * zone.radius then return index end
    end
end
