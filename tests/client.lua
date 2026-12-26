local check, tick, send, home, away, nui, events = ...
local actor, pos, dead, vehicle, pressed = 1, away, false, false, false
local frozen, invincible, colliding = false, false, true
local focused, playing, loaded = false, false, true
local blips, statusOn, hunger, thirst = 0, true, 765432, 345678
local sent, frame, message, frames, released = nil, nil, nil, 0, 0

function GetEntityCoords() return pos end
function DoesEntityExist() return true end
function PlayerPedId() return actor end
function PlayerId() return 42 end
function NetworkGetNetworkIdFromEntity(ped) return ped + 100 end
function IsEntityDead() return dead end
function IsPedInAnyVehicle() return vehicle end
function IsEntityPositionFrozen() return frozen end
function FreezeEntityPosition(_, value) frozen = value end
function GetEntityCanBeDamaged() return not invincible end
function GetPlayerInvincible() return invincible end
function SetEntityInvincible(_, value) invincible = value end
function GetEntityCollisionDisabled() return not colliding end
function SetEntityCollision(_, value) colliding = value end
function SetNuiFocus(value, mouse) assert(value == mouse) focused = value end
function RequestAnimDict() end
function HasAnimDictLoaded() return loaded end
function TaskPlayAnim(ped, dict, clip)
    assert(actor == ped and loaded and not playing)
    playing = dict .. clip
end
function StopAnimTask(_, dict, clip)
    assert(playing == dict .. clip)
    playing = false
end
function RemoveAnimDict() released = released + 1 end
function AddBlipForCoord() blips = blips + 1 return blips end
function RemoveBlip() blips = blips - 1 end
local function noop() end
SetBlipSprite, SetBlipDisplay, SetBlipScale, SetBlipColour = noop, noop, noop, noop
SetBlipAsShortRange, BeginTextCommandSetBlipName, EndTextCommandSetBlipName = noop, noop, noop
AddTextComponentString = noop
function IsControlJustReleased(_, control) assert(control == 38) return pressed end
function ESX.ShowNotification(text) message = text end
function GetResourceState(name)
    assert(name == 'esx_status')
    return statusOn and 'started' or 'stopped'
end
function TriggerEvent(name, key, arg)
    assert(statusOn and (key == 'hunger' or key == 'thirst'))
    if name == 'esx_status:getStatus' then
        if key == 'hunger' then arg({ val = hunger }) elseif thirst then arg({ val = thirst }) end
    else
        assert(name == 'esx_status:set')
        if key == 'hunger' then hunger = arg else thirst = arg end
    end
end
function TriggerServerEvent(name, id) sent = { name = name, id = id } end
local panelVisible = false
function SendNUIMessage(data)
    frame, frames = data, frames + 1
    if data.type == 'showAFK' then panelVisible = true end
    if data.type == 'hideAFK' then panelVisible = false end
end

dofile('client/main.lua')

local function call(name, id)
    local reply
    nui[name]({ id = id }, function(value) assert(not reply) reply = value end)
    assert(reply == 'ok')
end

local function request()
    sent, pressed = nil, true
    tick(1500)
    pressed = false
    assert(sent.name == 'jonathan_afk:start' and not focused)
    return sent.id
end

local function start()
    local id = request()
    send(65535, 'opened', id, 1)
    assert(focused and panelVisible and frame.type == 'showAFK' and frame.id == id
        and sent.name == 'jonathan_afk:ack' and sent.id == id)
    return id
end

local function closed()
    return not focused and not panelVisible and not playing and not frozen
        and not invincible and colliding
end

call('ready')
check(not frame and tick(0) == 750 and blips == #Config.locations, 'idle polling and map blips')
pos, pressed, vehicle = home, true, true
check(tick(0) == 250 and not sent and frame.state == 'vehicle', 'blocked in vehicle')
vehicle, dead = false, true
tick(0)
check(not sent and frame.state == 'hidden', 'blocked while dead')
dead, pressed = false, false
tick(0)
local beforeHint = frames
check(tick(0) == 0 and frames == beforeHint and frame.state == 'enter', 'no repeated hint frames')
call('ready')
check(frames == beforeHint + 1 and frame.state == 'enter', 'restore hint after NUI reload')
pos = away
tick(0)
check(frame.state == 'hidden' and not focused, 'leaving clears the entry hint')
pos = home
local id = request()
check(frame.state == 'hidden', 'pending start hides the hint')
send(0, 'opened', id, 1)
send(65535, 'opened', id + 1, 1)
check(not focused and not frozen, 'ignore local and stale opens')
tick(8000)
send(65535, 'opened', id, 1)
check(not focused and sent.name == 'jonathan_afk:stop' and message, 'late response cannot lock player')

id = start()
check(frame.protected and frame.remaining == 10 and frame.zone == home.name and frame.rounds == 0
    and frame.rewards[1].label == '掛機點數', 'initial NUI state')
check(frozen and invincible and not colliding, 'activation after confirmation')
local initial = frames
tick(200)
check(playing and frames == initial, 'no duplicate clock frame')
hunger, thirst = 1, 2
tick(1100)
check(hunger == 765432 and thirst == 345678 and frame.type == 'updateAFKTime'
    and frame.remaining == 9, 'needs preserved at original values')
tick(2800)
call('ready')
check(frame.type == 'showAFK' and frame.remaining == 6 and focused, 'reload retains time')
tick(5900)
check(frame.remaining == 0 and frame.rounds == 0 and sent.name == 'jonathan_afk:ack', 'display waits for server')
send(65535, 'sync', id, 10000, 1)
check(frame.rounds == 1 and frame.remaining == 10, 'server only round updates')
send(65535, 'closed', id - 1)
check(focused, 'stale close')
hunger, thirst = 0, 0
call('stopAFK', id)
check(frame.id == id, 'hide message identifies the session that ended')
check(closed() and hunger == 765432 and thirst == 345678 and sent.name == 'jonathan_afk:stop', 'manual exit')
local after = frames
call('stopAFK', id)
call('ready')
check(after == frames, 'idempotent exit and idle ready')

frozen, invincible, colliding, statusOn = true, true, false, false
local previous = id
id = start()
call('stopAFK', previous)
call('stopAFK')
check(focused and panelVisible and sent.name == 'jonathan_afk:ack', 'late and unscoped stop callbacks do not end a new session')
check(not frame.protected, 'esx_status is optional')
send(65535, 'closed', id, 'Ended')
check(frozen and invincible and not colliding and not focused and message == 'Ended', 'retain preexisting flags')
frozen, invincible, colliding, statusOn = false, false, true, true
thirst = nil
start()
check(not frame.protected, 'both statuses required')
tick(15000)
check(closed(), 'server timeout releases focus')

thirst, loaded = 333, false
id = start()
tick(0)
local before = released
call('stopAFK', id)
loaded = true
tick(100)
check(released == before + 1 and closed() and frame.state == 'enter',
    'cancelled animation does not restart when the entry hint returns')
start()
statusOn = false
events.onClientResourceStop('esx_status')
check(not frame.protected and focused, 'status resource stop clears protection label')
actor = 2
tick(200)
check(closed(), 'character change')
start()
pos = away
tick(200)
check(closed(), 'zone exit')
pos = home
start()
dead = true
tick(200)
check(closed(), 'death')
dead = false
start()
events['esx:onPlayerLogout']()
check(closed(), 'logout')
start()
tick(500)
events.onResourceStop('other')
check(focused and playing, 'unrelated resource stops')
events.onResourceStop(GetCurrentResourceName())
events.onClientResourceStop(GetCurrentResourceName())
check(closed() and blips == 0, 'restart releases blips, animation, focus and ped flags once')
