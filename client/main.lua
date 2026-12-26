local prefix = 'jonathan_afk:'
local elapsed, duration = AfkRules.elapsed, AfkRules.interval * 1000
local session, previousRequest
local blips = {}
local animations = {
    { 'anim@arena@celeb@flat@solo@props@', 'smoking_b_player_b' },
    { 'switch@franklin@press_ups', 'pressups_loop' },
    { 'amb@world_human_sunbathe@female@front@idle_a', 'idle_a' },
    { 'amb@world_human_sunbathe@female@front@idle_a', 'idle_b' },
    { 'anim@cellphone@in_car@ps', 'cellphone_call_listen_base' },
}

local function captureNeeds()
    if not Config.pauseNeeds or GetResourceState('esx_status') ~= 'started' then return end
    local values = {}
    for _, key in ipairs({ 'hunger', 'thirst' }) do
        TriggerEvent('esx_status:getStatus', key, function(status)
            if status and type(status.val) == 'number' then values[key] = status.val end
        end)
    end
    if values.hunger and values.thirst then return values end
end

local function restoreNeeds(current)
    if not current.needs or current.ped ~= PlayerPedId() then return end
    for key, value in pairs(current.needs) do TriggerEvent('esx_status:set', key, value) end
end

local function animate(current)
    local animation = animations[math.random(#animations)]
    CreateThread(function()
        local dict, clip = animation[1], animation[2]
        local start = GetGameTimer()
        RequestAnimDict(dict)
        while session == current and not HasAnimDictLoaded(dict) and elapsed(GetGameTimer(), start) < 5000 do
            Wait(50)
        end
        if session == current and PlayerPedId() == current.ped and not IsEntityDead(current.ped)
            and HasAnimDictLoaded(dict) then
            TaskPlayAnim(current.ped, dict, clip, 8.0, -8.0, -1, 1, 0, false, false, false)
            current.animation = animation
        end
        RemoveAnimDict(dict)
    end)
end

-- The countdown is for display only. A zero waits for the server's result.
local function display(current, now, full)
    local remaining = math.max(0, math.ceil((current.left - elapsed(now, current.sync)) / 1000))
    if not full and remaining == current.shown and current.rounds == current.shownRounds then return end
    current.shown, current.shownRounds = remaining, current.rounds
    local data = { type = 'updateAFKTime', id = current.id, remaining = remaining, rounds = current.rounds }
    if full then
        data.type = 'showAFK'
        data.zone, data.interval = Config.locations[current.zone].name, AfkRules.interval
        data.rewards, data.protected = Config.rewards, current.needs ~= nil
    end
    SendNUIMessage(data)
end

local function finish(notifyServer, message)
    local current = session
    if not current then return end
    session = nil
    if notifyServer then TriggerServerEvent(prefix .. 'stop', current.id) end
    if current.sync then
        SetNuiFocus(false, false)
        SendNUIMessage({ type = 'hideAFK', id = current.id })
        local ped = current.ped
        if DoesEntityExist(ped) and NetworkGetNetworkIdFromEntity(ped) == current.netId then
            local animation = current.animation
            if animation then StopAnimTask(ped, animation[1], animation[2], 2.0) end
            if current.collides then SetEntityCollision(ped, true, true) end
            if current.vulnerable then SetEntityInvincible(ped, false) end
            if current.mobile then FreezeEntityPosition(ped, false) end
            if not IsEntityDead(ped) then restoreNeeds(current) end
        end
    end
    if message then ESX.ShowNotification(message) end
end

local function eligible(current)
    local ped = PlayerPedId()
    return current.ped == ped and not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false)
        and AfkRules.zoneAt(GetEntityCoords(ped)) == current.zone
end

-- Keep the entry hint in the web view for CJK font support. Only send changes.
local hint
local function prompt(state)
    if state == hint then return end
    hint = state
    SendNUIMessage({ type = 'afkHint', state = state or 'hidden' })
end

local function request(ped, zone)
    local now = GetGameTimer()
    if previousRequest and elapsed(now, previousRequest) < 1200 then return end
    previousRequest = now
    prompt(nil)
    session = { id = (now % 0xffffffff) + 1, ped = ped, zone = zone, requested = now }
    TriggerServerEvent(prefix .. 'start', session.id)
end

RegisterNetEvent(prefix .. 'opened', function(id, zone)
    local current = session
    if source ~= 65535 or not current or current.id ~= id or current.sync then return end
    if zone ~= current.zone or not eligible(current) then return finish(true) end

    local ped = current.ped
    current.netId = NetworkGetNetworkIdFromEntity(ped)
    current.mobile = not IsEntityPositionFrozen(ped)
    current.vulnerable = GetEntityCanBeDamaged(ped) and not GetPlayerInvincible(PlayerId())
    current.collides = not GetEntityCollisionDisabled(ped)
    current.needs = captureNeeds()
    current.sync, current.left, current.rounds = GetGameTimer(), duration, 0
    current.needsTick = current.sync

    if current.mobile then FreezeEntityPosition(ped, true) end
    if current.vulnerable then SetEntityInvincible(ped, true) end
    if current.collides then SetEntityCollision(ped, false, true) end
    animate(current)
    display(current, current.sync, true)
    SetNuiFocus(true, true)
    TriggerServerEvent(prefix .. 'ack', id)
end)

RegisterNetEvent(prefix .. 'sync', function(id, left, rounds)
    if source ~= 65535 or not session or not session.sync or session.id ~= id then return end
    if not eligible(session) then return finish(true) end
    session.sync, session.left, session.rounds = GetGameTimer(), left, rounds
    display(session, session.sync)
    TriggerServerEvent(prefix .. 'ack', id)
end)

RegisterNetEvent(prefix .. 'closed', function(id, message)
    if source == 65535 and session and session.id == id then finish(false, message) end
end)

RegisterNUICallback('ready', function(_, cb)
    if session and session.sync then display(session, GetGameTimer(), true) end
    if hint then SendNUIMessage({ type = 'afkHint', state = hint }) end
    cb('ok')
end)

RegisterNUICallback('stopAFK', function(data, cb)
    -- A late click or retry belongs only to the panel that issued it.
    if session and session.sync and type(data) == 'table' and data.id == session.id then
        finish(true)
    end
    cb('ok')
end)

local function update(current, now)
    if not eligible(current) then return finish(true) end
    if not current.sync then
        if elapsed(now, current.requested) >= 8000 then finish(true, '掛機連線逾時。') end
        return
    end
    if elapsed(now, current.sync) >= 15000 then return finish(true, '掛機連線逾時。') end
    if current.needs and elapsed(now, current.needsTick) >= 1000 then
        current.needsTick = now
        restoreNeeds(current)
    end
    display(current, now)
end

CreateThread(function()
    for _, zone in ipairs(Config.locations) do
        local blip = AddBlipForCoord(zone.x, zone.y, zone.z)
        blips[#blips + 1] = blip
        SetBlipSprite(blip, 792)
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, 0.5)
        SetBlipColour(blip, 3)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(zone.name)
        EndTextCommandSetBlipName(blip)
    end

    while true do
        if session then
            update(session, GetGameTimer())
            Wait(200)
        else
            local ped = PlayerPedId()
            local zone = AfkRules.zoneAt(GetEntityCoords(ped))
            if zone and not IsEntityDead(ped) then
                local vehicle = IsPedInAnyVehicle(ped, false)
                prompt(vehicle and 'vehicle' or 'enter')
                if not vehicle and IsControlJustReleased(0, 38) then request(ped, zone) end
                Wait(vehicle and 250 or 0)
            else
                prompt(nil)
                Wait(750)
            end
        end
    end
end)

AddEventHandler('esx:onPlayerLogout', function()
    prompt(nil)
    if session then session.needs = nil end
    finish(true)
end)

local function cleanup(resource)
    if resource == 'esx_status' and session and session.needs then
        session.needs = nil
        display(session, GetGameTimer(), true)
    end
    if resource ~= GetCurrentResourceName() then return end
    prompt(nil)
    finish(true)
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
    blips = {}
end

AddEventHandler('onResourceStop', cleanup)
AddEventHandler('onClientResourceStop', cleanup)
