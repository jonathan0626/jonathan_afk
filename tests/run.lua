-- Stock Lua 5.4. Drive the real event handlers with a deterministic clock.
local total = 0
local function check(condition, label)
    assert(condition, label)
    total = total + 1
end

local now, events, threads, nui = 0, {}, {}, {}
function GetGameTimer() return now & 0xffffffff end
function GetCurrentResourceName() return 'jonathan_afk' end
function RegisterNetEvent(event, fn) events[event] = fn end
AddEventHandler = RegisterNetEvent
function RegisterNUICallback(name, fn) nui[name] = fn end
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
Wait = coroutine.yield

local function tick(ms)
    now = now + ms
    local delay
    for index = #threads, 1, -1 do
        local worker = threads[index]
        local ok, wait = coroutine.resume(worker)
        assert(ok, wait)
        if coroutine.status(worker) == 'dead' then table.remove(threads, index) end
        if index == 1 then delay = wait end
    end
    return delay
end

local function send(id, name, ...)
    source = id
    events['jonathan_afk:' .. name](...)
end

dofile('config.lua')
dofile('shared/rules.lua')
local home, away = Config.locations[1], { x = 0, y = 0, z = 0 }
check(AfkRules.interval == 1800 and Config.rewards[1].count == 5, 'default interval and amount')
check(AfkRules.zoneAt(home) == 1 and AfkRules.zoneAt(away) == nil, 'zones')
check(not AfkRules.zoneAt({ x = home.x, y = home.y, z = home.z + 6 }), 'check the vertical axis')
check(AfkRules.elapsed(100, 0xffffffff - 99) == 200, 'clock wrap')

Config.afktime = 0
check(not pcall(dofile, 'shared/rules.lua'), 'reject zero duration')
Config.afktime = 1/6 -- ten seconds
Config.rewards[2] = { item = 'afkreward', count = 1 }
check(not pcall(dofile, 'shared/rules.lua'), 'reject duplicate item names')
Config.rewards[2].item = 'bonus'
Config.rewards[2].label = 4
check(not pcall(dofile, 'shared/rules.lua'), 'reject labels that cannot render in NUI')
Config.rewards[2].label = nil
dofile('shared/rules.lua')
check(Config.rewards[2].label == 'bonus', 'optional labels')

local players, replies, logs = {}, {}, {}
local function player(id)
    local p = {
        identifier = 'test-' .. id, name = '@everyone', ped = id, bucket = 0, pos = home,
        health = 200, vehicle = 0, bag = { afkreward = 0, bonus = 0 }, capacity = 100,
    }
    p.getInventoryItem = function(item)
        if p.bag[item] then return { count = p.bag[item] } end
    end
    p.canCarryItem = function(_, amount)
        return p.bag.afkreward + p.bag.bonus + amount <= p.capacity
    end
    p.addInventoryItem = function(item, amount) p.bag[item] = p.bag[item] + amount end
    p.removeInventoryItem = function(item, amount) p.bag[item] = p.bag[item] - amount end
    players[id] = p
    return p
end
ESX = { GetPlayerFromId = function(id) return players[id] end }
function GetPlayerPed(id) return players[id] and players[id].ped or 0 end
function DoesEntityExist(ped) return players[ped] ~= nil end
function GetEntityHealth(ped) return players[ped].health end
function GetEntityCoords(ped) return players[ped].pos end
function GetVehiclePedIsIn(ped, last) assert(last == false) return players[ped].vehicle end
function GetPlayerRoutingBucket(id) return players[id].bucket end
function TriggerClientEvent(name, target, id, param, rounds)
    assert(target > 0)
    replies[target] = { name = name, id = id, param = param, rounds = rounds }
end
function GetConvar(key)
    assert(key == 'jonathan_afk_webhook')
    return 'https://discord.com/api/' .. 'webhooks/0/example'
end
json = { encode = function(data) assert(#data.allowed_mentions.parse == 0) return data.content end }
function PerformHttpRequest(_, _, method, body)
    assert(method == 'POST' and not body:find('@'))
    logs[#logs + 1] = body
end

dofile('server/main.lua')
local function replied(src, name, id)
    local r = replies[src]
    return r and r.name == 'jonathan_afk:' .. name and r.id == id
end
local function start(src, id)
    send(src, 'start', id)
    assert(replied(src, 'opened', id) and replies[src].param == 1)
    send(src, 'ack', id)
    tick(0)
end

check(not events['afk:reward'] and not events['jonathan_afk:reward'], 'no client reward request')
for _, id in ipairs({ 0, -1, 2.2, '1', {}, 0x100000000 }) do send(1, 'start', id) end
check(not replies[1] and #threads == 0, 'malformed request IDs ignored')
send(1, 'start', 1)
check(replied(1, 'closed', 1), 'unknown player rejected')
local p = player(1)
send(1, 'start', 2)
check(replied(1, 'closed', 1), 'cooldown enforced')
local function denied(id, label)
    tick(1000)
    send(1, 'start', id)
    check(replied(1, 'closed', id) and #threads == 0 and #logs == 0, label)
end
p.health = 0
denied(3, 'dead')
p.health, p.vehicle = 200, 10
denied(4, 'vehicle')
p.vehicle, p.pos = 0, away
denied(5, 'outside zone')
p.pos, p.bag.bonus = home, nil
denied(6, 'unknown item')
p.bag.bonus = 0
p.capacity = 0
denied(7, 'insufficient space at start')
p.capacity = 100
now = 0xffffffff - 2000
start(1, 7)
send(1, 'ack', 7)
check(#logs == 1, 'one start notification')
tick(4999)
send(1, 'start', 8)
send(1, 'stop', 8)
send(2, 'stop', 7)
check(replied(1, 'opened', 7) and #threads == 1, 'duplicates and stale or foreign stops ignored')
tick(1)
check(replied(1, 'sync', 7) and replies[1].param == 5000, 'sync across clock wrap')
send(1, 'ack', 7)
tick(4999)
check(p.bag.afkreward == 0 and p.bag.bonus == 0, 'no early payout')
tick(1)
check(p.bag.afkreward == 5 and p.bag.bonus == 1 and replies[1].rounds == 1, 'first completed interval')
send(1, 'ack', 7)
tick(13000)
check(p.bag.afkreward == 10 and replies[1].param == 10000, 'late tick starts a fresh interval')
send(1, 'stop', 7)
send(1, 'stop', 7)
tick(10000)
check(replied(1, 'closed', 7) and #logs == 2 and #threads == 0, 'stop once and retire the monitor')

local function interrupted(change, label)
    local victim = player(1)
    start(1, 9)
    change(victim)
    tick(10000)
    check(replied(1, 'closed', 9) and victim.bag.afkreward == 0, label)
end
interrupted(function(v) v.pos = Config.locations[2] end, 'zone switch')
interrupted(function(v) v.bucket = 9 end, 'routing bucket switch')
interrupted(function(v) v.ped = 33 end, 'ped switch')
interrupted(function(v) v.identifier = 'new' end, 'character switch')
interrupted(function(v) v.health = 0 end, 'death')
interrupted(function(v) v.vehicle = 77 end, 'entry into vehicle')
interrupted(function(v) v.capacity = 5 end, 'combined capacity failure rolls back first item')
interrupted(function(v) v.addInventoryItem = function() end end, 'silent inventory failure')
interrupted(function() players[1] = nil end, 'missing ESX account')

p = player(1)
send(1, 'start', 10)
tick(0)
tick(10000)
check(replied(1, 'closed', 10) and p.bag.afkreward == 0, 'unconfirmed session times out')
start(1, 11)
tick(15000)
check(replied(1, 'closed', 11) and p.bag.afkreward == 0, 'lost connection never earns another round')
local second = player(2)
start(1, 12)
start(2, 13)
p.canCarryItem = function() error('inventory unavailable') end
local originalPrint, logged = print, ''
print = function(line) logged = line end
tick(10000)
print = originalPrint
check(logged:find('inventory unavailable') and replied(1, 'closed', 12)
    and second.bag.afkreward == 5, 'an inventory error cannot stop other players')
source = 2
events.playerDropped()
tick(10000)
check(second.bag.afkreward == 5 and #threads == 0, 'disconnect clears sessions')
start(2, 14)
events.onResourceStop(GetCurrentResourceName())
tick(10000)
check(second.bag.afkreward == 5 and #threads == 0, 'server shutdown clears sessions')

events, threads = {}, {}
assert(loadfile('tests/client.lua'))(check, tick, send, home, away, nui, events)
print(('%d AFK checks passed'):format(total))
