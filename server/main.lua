local prefix = 'jonathan_afk:'
local elapsed, duration = AfkRules.elapsed, AfkRules.interval * 1000
local sessions, lastStart = {}, {}
local monitoring = false

local webhook = GetConvar('jonathan_afk_webhook', '')
if webhook ~= '' and not webhook:match('^https://discord%.com/api/webhooks/%d+/[%w_-]+$') then
    print('[jonathan_afk] Invalid Discord webhook setting. Logging disabled.')
    webhook = ''
end

local function report(session, action)
    if webhook == '' then return end
    local name = session.name:gsub('[@*_~|`<>%c]', '')
    local message = ('%s (#%d) %s · %s · %d 輪'):format(name, session.src, action,
        Config.locations[session.zone].name, session.rounds)
    PerformHttpRequest(webhook, function() end, 'POST',
        json.encode({ content = message, allowed_mentions = { parse = {} } }),
        { ['Content-Type'] = 'application/json' })
end

local function close(session, reason, silent)
    if sessions[session.src] ~= session then return end
    sessions[session.src] = nil
    if not silent then TriggerClientEvent(prefix .. 'closed', session.src, session.id, reason) end
    if session.ack then report(session, '結束掛機') end
end

local function zoneFor(ped)
    if ped == 0 or not DoesEntityExist(ped) or GetEntityHealth(ped) <= 0
        or GetVehiclePedIsIn(ped, false) ~= 0 then return end
    return AfkRules.zoneAt(GetEntityCoords(ped))
end

local function itemCount(player, reward)
    local item = player.getInventoryItem(reward.item)
    return item and item.count
end

local function checkInventory(player)
    if not player.addInventoryItem or not player.removeInventoryItem then return false end
    for _, reward in ipairs(Config.rewards) do
        if not itemCount(player, reward) then return false end
        if not player.canCarryItem(reward.item, reward.count) then
            return false, '請先騰出背包空間再開始掛機。'
        end
    end
    return true
end

-- Standard ESX updates inventory synchronously. Recheck capacity after each
-- addition, since a group of items can exceed the limit even if each fits.
local function pay(player)
    local added = {}
    local ok, complete = pcall(function()
        for _, reward in ipairs(Config.rewards) do
            local count = itemCount(player, reward)
            if not count or not player.canCarryItem(reward.item, reward.count) then return false end
            player.addInventoryItem(reward.item, reward.count)
            if itemCount(player, reward) ~= count + reward.count then return false end
            added[#added + 1] = reward
        end
        return true
    end)
    if ok and complete then return true end
    for _, reward in ipairs(added) do
        player.removeInventoryItem(reward.item, reward.count)
    end
    if not ok then error(complete) end
    return false
end

local function update(session, now)
    local src = session.src
    local player = ESX.GetPlayerFromId(src)
    if not player or player.identifier ~= session.identifier
        or GetPlayerRoutingBucket(src) ~= session.bucket or GetPlayerPed(src) ~= session.ped
        or zoneFor(session.ped) ~= session.zone then
        return close(session, '已離開掛機區或角色狀態改變。')
    end
    if not session.ack then
        if elapsed(now, session.start) >= 10000 then close(session, '掛機連線逾時。') end
        return
    end
    if elapsed(now, session.ack) >= 15000 then return close(session, '掛機連線逾時。') end

    local remaining = duration - elapsed(now, session.start)
    if remaining <= 0 then
        -- A delayed server tick can complete one round, never a burst of grants.
        if not pay(player) then return close(session, '無法存入獎勵，請確認背包空間。') end
        session.rounds = session.rounds + 1
        session.start, remaining = now, duration
    elseif elapsed(now, session.sync) < 5000 then
        return
    end
    session.sync = now
    TriggerClientEvent(prefix .. 'sync', src, session.id, remaining, session.rounds)
end

-- One worker for active players only. A broken inventory bridge must not
-- interrupt the other sessions or retry the failed grant automatically.
local function monitor()
    if monitoring then return end
    monitoring = true
    CreateThread(function()
        while next(sessions) do
            Wait(1000)
            local now = GetGameTimer()
            for src, session in pairs(sessions) do
                local ok, err = pcall(update, session, now)
                if not ok then
                    print(('[jonathan_afk] Session failed for #%d: %s'):format(src, err))
                    close(session, '無法更新掛機狀態，請稍後再試。')
                end
            end
        end
        monitoring = false
    end)
end

RegisterNetEvent(prefix .. 'start', function(id)
    local src, now = source, GetGameTimer()
    if type(id) ~= 'number' or not math.tointeger(id) or id < 1 or id > 0xffffffff then return end
    if lastStart[src] and elapsed(now, lastStart[src]) < 1000 then return end
    lastStart[src] = now
    if sessions[src] then return end
    local player, ped = ESX.GetPlayerFromId(src), GetPlayerPed(src)
    local zone = zoneFor(ped)
    if not player or not zone then
        return TriggerClientEvent(prefix .. 'closed', src, id, '請在掛機區內下車後再試。')
    end
    local ok, ready, reason = pcall(checkInventory, player)
    if not ok or not ready then
        return TriggerClientEvent(prefix .. 'closed', src, id, reason or '無法載入掛機獎勵，請聯絡管理員。')
    end
    sessions[src] = {
        src = src, id = id, ped = ped, zone = zone, bucket = GetPlayerRoutingBucket(src),
        identifier = player.identifier, name = tostring(player.name or src),
        start = now, sync = now, rounds = 0,
    }
    TriggerClientEvent(prefix .. 'opened', src, id, zone)
    monitor()
end)

-- The client can confirm presence or end its own session. Reward timing,
-- location, amounts and the round counter all stay on this server.
RegisterNetEvent(prefix .. 'ack', function(id)
    local session = sessions[source]
    if not session or session.id ~= id then return end
    local first = not session.ack
    session.ack = GetGameTimer()
    if first then report(session, '開始掛機') end
end)

RegisterNetEvent(prefix .. 'stop', function(id)
    local session = sessions[source]
    if session and session.id == id then close(session) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    lastStart[src] = nil
    if sessions[src] then close(sessions[src], nil, true) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, session in pairs(sessions) do close(session, nil, true) end
end)
