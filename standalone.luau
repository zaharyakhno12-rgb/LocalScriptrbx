-- LocalScriptrbx v0.1.4: change these settings before running.
getgenv().Config = {
    Enabled = false, -- true: start immediately; false: use the UI button
    Farming = {
        Enabled = true,
        AttackMode = "Remote", -- "Remote": known damage remote; "Signal": game input handler
        TargetMode = "All", -- "All": round-robin; "Nearest": one nearest target
        SpeedMultiplier = 20, -- total client rate: twice v0.1.3, not damage
        MaxBurst = 16, -- bounded catch-up after slow frames
        Duration = 60, -- seconds in the farming area
        AttackInterval = 0.125, -- base rate 8/sec; with multiplier20: target total160/sec
        ScanInterval = 0.5,
        MaxTargetDistance = 35,
    },
    Crafting = {
        Enabled = true,
        BasicReserve = 20, -- total Basic boxes to keep
        ReserveByTier = {}, -- optional: {[2] = 5, [3] = 2}
        MaxPerRequest = 1000, -- client batch cap; server may reject a lower limit
        MaxRequestsPerCycle = 20,
        ConfirmationTimeout = 20, -- wait for inventory updates after each craft
        MythicalFromBaseLevel = 3, -- no Legendary->Mythical crafting below this base level
    },
    Selling = {
        Enabled = true,
        Duration = 30,
        ProtectRarities = true, -- preserve Rare/Epic/Legendary; sell Mythical from base3
        RecallHeldBoxes = true, -- return protected boxes that are already on the booth
        RestoreLocksOnStop = true, -- return only flags changed by this controller
        BulkSaleEvery = 4, -- every fourth normal sale visit: offer Rare/Epic/Legendary; 3 also works, 0 disables
        BulkMinimum = 1, -- try to prepare at least this many of each tier2..4 before the periodic visit
    },
    BigBuyers = {
        Enabled = true,
        MaxPending = 16,
        ArrivalGrace = 25,
        RetrySeconds = 5,
        MaxWait = 90,
        CustomerLifetime = 90, -- fallback until a customer Wait event gives the actual deadline
        WaitForCustomer = true, -- prepare early, open requested tiers when the NPC is waiting at the counter
    },
    Progression = {
        Enabled = true,
        MaxBaseLevel = 5,
        StopAtMaxLevel = true,
        UpgradeCap = 4, -- total upgrade tier cap; set 6 for targets up to 6
        TargetsBeforeNextLevel = {1, 2, 4, 6}, -- for base levels 1, 2, 3, 4
        UpgradeOrder = {"CoinYield", "BoxDrops", "PadSpeed", "BoothSlots", "CustomerFlow"},
    },
    Decor = {
        Enabled = true,
        RequireBeforeNextLevel = false,
        PreferredIds = {}, -- empty: best owned rarity first
        Purchase = false, -- unknown purchase arguments; existing decor is placed
    },
    Movement = {
        Mode = "MoveTo", -- "MoveTo" or "Teleport"; MoveTo needs a walkable route
        WalkSpeed = 32, -- applies to walking; restored on stop
        Timeout = 20,
        ArrivalDistance = 5,
        HeightTolerance = 10,
        Offset = 3,
    },
    Timing = {RequestTimeout = 12, ReplicationTimeout = 8, ActionDelay = 0.5, CycleDelay = 1},
    UI = {Enabled = true, AutoCloseMenus = true, X = 24, Y = 180},
    Debug = false,
}


-- LocalScriptrbx v0.1.4 -- client controller, no bundled game source.
-- Legacy loader marker: LocalScriptrbx v0.1.0
local VERSION = "0.1.4"
local env = type(getgenv) == "function" and getgenv() or _G
local old = env.LocalScriptrbx
if old then
    if old.RestoringLocks then error("Sale locks are still being restored. Wait before reloading.") end
    if old.Pending then error("A previous server request is still pending. Wait before reloading.") end
    if old.UnresolvedCraft and type(old.RecheckCraft) == "function" then old:RecheckCraft() end
    if old.UnresolvedCraft then error("An earlier craft has not been reconciled. Use LocalScriptrbx:CopyReport() before reloading.") end
    old:Destroy()
    assert(not old.RestoringLocks, "Предыдущий скрипт возвращает настройки продаж. Повтори запуск после завершения.")
end

local function merge(base, override)
    local result = {}
    for k, v in pairs(base) do
        result[k] = type(v) == "table" and merge(v, {}) or v
    end
    for k, v in pairs(override or {}) do
        if type(result[k]) == "table" and type(v) == "table" then
            result[k] = merge(result[k], v)
        else result[k] = v end
    end
    return result
end

local Config = merge({
    Enabled = false,
    Farming = {Enabled = true, Duration = 60, AttackMode = "Remote", TargetMode = "All", SpeedMultiplier = 20,
        MaxBurst = 16, AttackInterval = 0.125, ScanInterval = 0.5, MaxTargetDistance = 35},
    Crafting = {Enabled = true, BasicReserve = 20, ReserveByTier = {}, MaxPerRequest = 1000, MaxRequestsPerCycle = 20, ConfirmationTimeout = 20, MythicalFromBaseLevel = 3},
    Selling = {Enabled = true, Duration = 30, ProtectRarities = true, RecallHeldBoxes = true, RestoreLocksOnStop = true, BulkSaleEvery = 4, BulkMinimum = 1},
    BigBuyers = {Enabled = true, MaxPending = 16, ArrivalGrace = 25, RetrySeconds = 5, MaxWait = 90, CustomerLifetime = 90, WaitForCustomer = true},
    Progression = {
        Enabled = true, MaxBaseLevel = 5, StopAtMaxLevel = true, UpgradeCap = 4,
        TargetsBeforeNextLevel = {1, 2, 4, 6},
        UpgradeOrder = {"CoinYield", "BoxDrops", "PadSpeed", "BoothSlots", "CustomerFlow"},
    },
    Decor = {Enabled = true, RequireBeforeNextLevel = false, PreferredIds = {}, Purchase = false},
    Movement = {Mode = "MoveTo", WalkSpeed = 32, Timeout = 20, ArrivalDistance = 5, HeightTolerance = 10, Offset = 3},
    Timing = {RequestTimeout = 12, ReplicationTimeout = 8, ActionDelay = 0.5, CycleDelay = 1},
    UI = {Enabled = true, AutoCloseMenus = true, X = 24, Y = 180},
    Debug = false,
}, env.Config)

local function bounded(value, low, high, name)
    assert(type(value) == "number" and value == value and value >= low and value <= high, "Invalid Config." .. name)
end
bounded(Config.Farming.Duration, 0, 3600, "Farming.Duration")
bounded(Config.Farming.AttackInterval, 0.05, 10, "Farming.AttackInterval")
bounded(Config.Farming.SpeedMultiplier, 1, 20, "Farming.SpeedMultiplier")
bounded(Config.Farming.MaxBurst, 1, 16, "Farming.MaxBurst")
bounded(Config.Farming.ScanInterval, 0.2, 30, "Farming.ScanInterval")
bounded(Config.Farming.MaxTargetDistance, 1, 200, "Farming.MaxTargetDistance")
bounded(Config.Crafting.BasicReserve, 0, 1e12, "Crafting.BasicReserve")
bounded(Config.Crafting.MaxPerRequest, 1, 1000, "Crafting.MaxPerRequest")
bounded(Config.Crafting.MaxRequestsPerCycle, 1, 100, "Crafting.MaxRequestsPerCycle")
bounded(Config.Crafting.ConfirmationTimeout, 1, 120, "Crafting.ConfirmationTimeout")
bounded(Config.Crafting.MythicalFromBaseLevel, 1, 5, "Crafting.MythicalFromBaseLevel")
bounded(Config.BigBuyers.MaxPending, 1, 32, "BigBuyers.MaxPending")
bounded(Config.BigBuyers.ArrivalGrace, 1, 120, "BigBuyers.ArrivalGrace")
bounded(Config.BigBuyers.RetrySeconds, 1, 60, "BigBuyers.RetrySeconds")
bounded(Config.BigBuyers.MaxWait, 1, 180, "BigBuyers.MaxWait")
bounded(Config.BigBuyers.CustomerLifetime, 5, 180, "BigBuyers.CustomerLifetime")
bounded(Config.Selling.Duration, 0, 3600, "Selling.Duration")
bounded(Config.Selling.BulkSaleEvery, 0, 100, "Selling.BulkSaleEvery")
assert(Config.Selling.BulkSaleEvery % 1 == 0, "Selling.BulkSaleEvery must be an integer")
bounded(Config.Selling.BulkMinimum, 1, 100, "Selling.BulkMinimum")
assert(Config.Selling.BulkMinimum % 1 == 0, "Selling.BulkMinimum must be an integer")
bounded(Config.Progression.MaxBaseLevel, 1, 5, "Progression.MaxBaseLevel")
bounded(Config.Progression.UpgradeCap, 0, 100, "Progression.UpgradeCap")
for i = 1, 4 do bounded(Config.Progression.TargetsBeforeNextLevel[i], 0, 100, "Progression.TargetsBeforeNextLevel") end
for tier, count in pairs(Config.Crafting.ReserveByTier) do
    bounded(tier, 1, 5, "Crafting.ReserveByTier key")
    bounded(count, 0, 1e12, "Crafting.ReserveByTier value")
end
bounded(Config.Movement.Timeout, 1, 120, "Movement.Timeout")
bounded(Config.Movement.WalkSpeed, 1, 300, "Movement.WalkSpeed")
bounded(Config.Movement.ArrivalDistance, 1, 15, "Movement.ArrivalDistance")
bounded(Config.Movement.HeightTolerance, 1, 30, "Movement.HeightTolerance")
bounded(Config.Timing.RequestTimeout, 1, 120, "Timing.RequestTimeout")
bounded(Config.Timing.ReplicationTimeout, 1, 120, "Timing.ReplicationTimeout")
bounded(Config.Timing.ActionDelay, 0.1, 30, "Timing.ActionDelay")
bounded(Config.Timing.CycleDelay, 0.2, 60, "Timing.CycleDelay")
assert(Config.Movement.Mode == "MoveTo" or Config.Movement.Mode == "Teleport", "Invalid Movement.Mode")
assert(Config.Farming.AttackMode == "Remote" or Config.Farming.AttackMode == "Signal", "Invalid Farming.AttackMode")
assert(Config.Farming.TargetMode == "All" or Config.Farming.TargetMode == "Nearest", "Invalid Farming.TargetMode")
assert(Config.Decor.Purchase == false or type(Config.Decor.Purchase) == "function", "Decor.Purchase must be false or a function")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer
assert(player, "Run on the client after joining")
local Library = ReplicatedStorage:WaitForChild("Library", 20)
assert(Library, "Game Library not available")
local function module(path)
    local item = Library
    for name in path:gmatch("[^/]+") do
        item = item:WaitForChild(name, 10)
        assert(item, "Module unavailable: " .. path)
    end
    return require(item)
end
local Store = module("Client/MysteryStoreCmds")
local Base = Store.Feature("Base")
local Save = module("Client/Save")
local Network = module("Client/Network")
local Recipes = module("Util/MysteryStoreCombine")
local UpgradeTypes = module("Types/MysteryStore/Upgrades")
local LevelButtons = module("Util/MysteryStoreButtons")
local DecorTypes = module("Types/MysteryStore/Decor")
local UpgradeCmds = module("Client/EventUpgradeCmds")
local CurrencyCmds = module("Client/CurrencyCmds")
local Signal = module("Signal")
local Breakables = module("Client/BreakableCmds")
local BreakableFrontend = module("Client/BreakableFrontend")
local Tabs = module("Client/TabController")

for _, track in ipairs(Config.Progression.UpgradeOrder) do
    assert(UpgradeTypes.ROWS[track], "Unknown upgrade track: " .. tostring(track))
end

local Controller = {Version = VERSION, Enabled = false, Pending = false, Destroyed = false, Status = "Готово", Config = Config,
    Stats = {Targets = 0, AttackAttempts = 0, DamageConfirmations = 0, CraftRequests = 0, CraftedBoxes = 0, CraftReason = "Крафт ещё не проверялся"}}
env.LocalScriptrbx = Controller
local epoch = 0
local worker = false
local gui, statusLabel, detailLabel, button
local connections = {}
local activeHumanoid
local savedWalkSpeeds = setmetatable({}, {__mode = "k"})
local recentTargets = {}
local resolveCraft
local priorityOrder, servePriority, restoreLocks, seedBuyerOrder
local lockChanges = {}
local orders = {}
local CANCEL = "__LocalScriptrbx_Cancelled__"
local function closeMenusNow()
    if not Config.UI.AutoCloseMenus then return end
    local ok, why = pcall(function()
        local current = Tabs.Get()
        if type(current) == "string" and (current:find("MysteryStore", 1, true) or
            (Controller.OpenedMachine and (current == "Merchant" or current == "InventorySelect"))) then
            Tabs.CloseTab(true)
        end
    end)
    if not ok then warn("[LocalScriptrbx] Не удалось закрыть меню: " .. tostring(why)) end
end
local function refreshDetails()
    if detailLabel then
        local s = Controller.Stats
        detailLabel.Text = string.format("База: %s · цели: %d · атаки: %d · урон: %d\n%s\n%s",
            tostring(s.BaseLevel or "?"), s.Targets, s.AttackAttempts, s.DamageConfirmations, s.CraftReason, s.BuyerStatus or "")
    end
end
local function status(message)
    Controller.Status = tostring(message)
    if statusLabel then statusLabel.Text = Controller.Status end
    refreshDetails()
    if Config.Debug then print("[LocalScriptrbx] " .. Controller.Status) end
end
local function repaint()
    if button then
        button.Text = Controller.Enabled and "ВЫКЛ" or "ВКЛ"
        button.BackgroundColor3 = Controller.Enabled and Color3.fromRGB(182, 65, 75) or Color3.fromRGB(48, 153, 111)
    end
end
function Controller:Stop(reason)
    self.Enabled = false
    epoch = epoch + 1
    closeMenusNow()
    for humanoid, originalSpeed in pairs(savedWalkSpeeds) do
        pcall(function() if humanoid.Parent then humanoid.WalkSpeed = originalSpeed end end)
        savedWalkSpeeds[humanoid] = nil
    end
    if activeHumanoid and activeHumanoid.Parent then
        local root = activeHumanoid.Parent:FindFirstChild("HumanoidRootPart")
        if root then activeHumanoid:MoveTo(root.Position) end
    end
    if reason then status(reason) end
    repaint()
    if restoreLocks then restoreLocks() end
end
if Breakables.DamageDealt and type(Breakables.DamageDealt.Connect) == "function" then
    connections[#connections + 1] = Breakables.DamageDealt:Connect(function(record, _, damage, fromPet, sourcePlayer)
        local sentAt = type(record) == "table" and recentTargets[record.uid]
        if Controller.Enabled and sourcePlayer == player and not fromPet and sentAt and os.clock() - sentAt <= 5
            and type(damage) == "number" and damage > 0 then
            Controller.Stats.DamageConfirmations = Controller.Stats.DamageConfirmations + 1
        end
    end)
end
local function check(token, plot)
    if Controller.Destroyed or not Controller.Enabled or token ~= epoch then error(CANCEL, 0) end
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then error("Персонаж недоступен; цикл будет восстановлен") end
    if plot and Base.Plot() ~= plot then error("Участок изменился; повторное определение") end
end
local function pause(seconds, token, plot)
    local untilTime = os.clock() + seconds
    repeat
        check(token, plot)
        task.wait(math.min(0.1, math.max(0, untilTime - os.clock())))
    until os.clock() >= untilTime
    check(token, plot)
end
local function confirmed(predicate, token, plot)
    local deadline = os.clock() + Config.Timing.ReplicationTimeout
    repeat
        check(token, plot)
        if predicate() then return true end
        pause(0.1, token, plot)
    until os.clock() >= deadline
    Controller:Stop("Изменение не подтверждено. Проверь игру перед повторным включением.")
    error(CANCEL, 0)
end

-- There is only one in-flight request. A timeout stops the controller without retrying.
local function request(callback, token, plot)
    check(token, plot)
    assert(not Controller.Pending, "Предыдущий запрос ещё выполняется")
    Controller.Pending = true
    local result
    task.spawn(function()
        result = table.pack(pcall(callback))
        Controller.Pending = false
    end)
    local deadline = os.clock() + Config.Timing.RequestTimeout
    while not result do
        if os.clock() >= deadline then
            Controller:Stop("Тайм-аут запроса. Ожидается ответ сервера; повтор не отправлен.")
            error(CANCEL, 0)
        end
        pause(0.05, token, plot)
    end
    check(token, plot)
    if not result[1] then
        Controller:Stop("Ошибка запроса: " .. tostring(result[2]))
        error(CANCEL, 0)
    end
    pause(Config.Timing.ActionDelay, token, plot)
    return table.unpack(result, 2, result.n)
end
local function invoke(plot, command, token, ...)
    local args = table.pack(...)
    return request(function()
        return Network.Invoke("Plots_Invoke", plot.Id, command, table.unpack(args, 1, args.n))
    end, token, plot)
end

local function amount(record)
    if type(record) ~= "table" then return 0 end
    local value = record._am == nil and 1 or record._am
    return type(value) == "number" and value == value and value > 0 and value < math.huge and math.floor(value) or 0
end
local function inventory()
    local save = Save.Get()
    assert(type(save) == "table" and type(save.Inventory) == "table", "Инвентарь ещё не загружен")
    return save.Inventory
end
local function itemCount(id)
    local count = 0
    for _, records in pairs(inventory()) do
        if type(records) == "table" then
            for _, record in pairs(records) do
                if type(record) == "table" and record.id == id and record._lk ~= true then count = count + amount(record) end
            end
        end
    end
    return count
end
local function boxes(tier)
    local result, total = {}, 0
    for uid, record in pairs(inventory().Lootbox or {}) do
        if type(record) == "table" and record.id == "MysteryStore Box " .. tier then
            local count = amount(record)
            total = total + count
            if count > 0 and record._lk ~= true and type(uid) == "string" then
                result[#result + 1] = {uid = uid, amount = count}
            end
        end
    end
    table.sort(result, function(a, b) return a.uid < b.uid end)
    return result, total
end
local function level(plot)
    local value = plot:Save("Level")
    -- The game's Levels module treats an absent saved value as base level 1.
    local result = LevelButtons.Level(value)
    Controller.Stats.BaseLevel = result
    Controller.Stats.LevelSource = value == nil and "default level 1" or "plot save"
    return result
end
local function observeCraft(operation)
    local _, sourceTotal = boxes(operation.Tier)
    local _, outputTotal = boxes(operation.Tier + 1)
    operation.SourceNow, operation.OutputNow = sourceTotal, outputTotal
    operation.SourceSpent = operation.SourceBefore - sourceTotal
    operation.OutputGained = outputTotal - operation.OutputBefore
    -- Incoming loot can refill the input stack while a craft is being replicated.
    -- A successful response plus the expected output is sufficient in that case.
    local inputEvidence = operation.ServerAccepted or operation.SourceSpent >= operation.OutputRequested * operation.Ratio
    return operation.OutputGained >= operation.OutputRequested and inputEvidence
end
resolveCraft = function()
    local operation = Controller.UnresolvedCraft
    if not operation then return true end
    if Controller.Pending then return false end
    local plot = Base.Plot()
    if not plot or plot.Id ~= operation.PlotId then return false end
    if operation.ServerRejected then
        operation.State = "Rejected"
        Controller.UnresolvedCraft = nil
        return true
    end
    local ok, resolved = pcall(observeCraft, operation)
    if ok and resolved then
        operation.State = "Confirmed"
        Controller.Stats.CraftedBoxes = Controller.Stats.CraftedBoxes + operation.OutputRequested
        Controller.UnresolvedCraft = nil
        return true
    end
    return false
end
function Controller:RecheckCraft()
    return resolveCraft()
end
function Controller:GetReport()
    local s, operation = self.Stats, self.Stats.LastCraft
    local lines = {
        "LocalScriptrbx " .. VERSION,
        "Status: " .. self.Status,
        "Base: " .. tostring(s.BaseLevel) .. " (" .. tostring(s.LevelSource) .. ")",
        string.format("Targets: %d; attack attempts: %d; own damage confirmations: %d", s.Targets, s.AttackAttempts, s.DamageConfirmations),
        "Craft: " .. s.CraftReason,
        "Buyer: " .. tostring(s.BuyerStatus or "none"),
        "Confirmed priority sales: " .. tostring(s.PrioritySales or 0),
        "Normal sale visits: " .. tostring(s.SaleCycles or 0) .. "; bulk visits: " .. tostring(s.BulkSaleCycles or 0),
        "Restoring locks: " .. tostring(self.RestoringLocks == true),
        "Restore error: " .. tostring(self.RestorationError),
    }
    if operation then
        pcall(observeCraft, operation)
        for _, name in ipairs({"State", "PlotId", "Tier", "Uid", "Ratio", "OutputRequested", "SourceBefore", "SourceNow",
            "OutputBefore", "OutputNow", "SourceSpent", "OutputGained", "ResponseType", "Response", "Error"}) do
            lines[#lines + 1] = name .. ": " .. tostring(operation[name])
        end
    end
    return table.concat(lines, "\n")
end
function Controller:CopyReport()
    local report = self:GetReport()
    print(report)
    if type(setclipboard) == "function" then
        local ok, err = pcall(setclipboard, report)
        if not ok then warn("Clipboard: " .. tostring(err)) end
    end
    return report
end
local function saleLocks(plot)
    assert(Base.Plot() == plot, "Участок изменился при проверке продаж")
    local instance = Store.Instance()
    assert(instance and type(instance.GetSavedValue) == "function", "Не доступны настройки BoxLocks; продажа пропущена")
    local value = instance:GetSavedValue("BoxLocks")
    assert(value == nil or type(value) == "table", "Неизвестный формат BoxLocks")
    return instance, value or {}
end
local function normalSalePolicy(plot)
    return {[2] = true, [3] = true, [4] = true, [5] = level(plot) < Config.Crafting.MythicalFromBaseLevel}
end
local function setSalePolicy(plot, desired, token)
    if not Config.Selling.ProtectRarities then return end
    -- Close tiers first, then open the requested ones. This avoids exposing reserves
    -- while the character happens to be standing on StockPad.
    for _, state in ipairs({true, false}) do
        for tier = 2, 5 do
            if desired[tier] == state then
                check(token, plot)
                local instance, locks = saleLocks(plot)
                local current = locks[tostring(tier)] == true
                if current ~= state then
                    local changes = lockChanges[instance]
                    if not changes then changes = {Original = {}, Applied = {}}; lockChanges[instance] = changes end
                    local newlyOwned = changes.Original[tier] == nil
                    if newlyOwned then changes.Original[tier] = current end
                    local previousApplied = changes.Applied[tier]
                    changes.Applied[tier] = state
                    status("Продажа: " .. (state and "сохранить" or "разрешить") .. " тир " .. tier)
                    local ok, why = invoke(plot, "BX_Hold", token, tier, state)
                    if ok == false then
                        changes.Applied[tier] = previousApplied
                        if newlyOwned then changes.Original[tier] = nil end
                        error("Не удалось изменить блокировку продаж: " .. tostring(why))
                    end
                    confirmed(function()
                        local _, updated = saleLocks(plot)
                        return (updated[tostring(tier)] == true) == state
                    end, token, plot)
                end
            end
        end
    end
end
local function recallHeld(plot, desired, token)
    if not Config.Selling.ProtectRarities or not Config.Selling.RecallHeldBoxes then return end
    local booth = plot:Save("Booth") or {}
    assert(type(booth) == "table", "Неизвестный формат стенда")
    local slots = {}
    for slot, record in pairs(booth) do
        local tier = type(record) == "table" and type(record.Id) == "string" and tonumber(record.Id:match("^MysteryStore Box ([1-5])$"))
        local index = tonumber(slot)
        if tier and desired[tier] and index and index % 1 == 0 then slots[#slots + 1] = {Index = index, Record = record} end
    end
    assert(#slots <= 12, "Неожиданное число слотов стенда")
    for _, entry in ipairs(slots) do
        check(token, plot)
        local fresh = (plot:Save("Booth") or {})[tostring(entry.Index)]
        if fresh and fresh.Id == entry.Record.Id and fresh.Uid == entry.Record.Uid then
            status("Вернуть коробку со стенда: слот " .. entry.Index)
            local ok, why = invoke(plot, "BX_Recall", token, entry.Index)
            if ok == false then error("Возврат со стенда отклонён: " .. tostring(why)) end
            confirmed(function()
                local record = (plot:Save("Booth") or {})[tostring(entry.Index)]
                return not record or record.Id ~= entry.Record.Id or record.Uid ~= entry.Record.Uid
            end, token, plot)
        end
    end
end
restoreLocks = function()
    if not Config.Selling.RestoreLocksOnStop or Controller.RestoringLocks or next(lockChanges) == nil then return end
    Controller.RestoringLocks, Controller.RestorationError = true, nil
    task.spawn(function()
        -- An already sent operation must finish before restoration is safe.
        while Controller.Pending do task.wait(0.1) end
        local ok, why = pcall(function()
            for instance, changes in pairs(lockChanges) do
                local plot = Base.Plot()
                if plot and Store.Instance() == instance then
                  for tier, original in pairs(changes.Original) do
                    if Store.Instance() ~= instance or Base.Plot() ~= plot then break end
                    local _, locks = saleLocks(plot)
                    local current = locks[tostring(tier)] == true
                    local applied = changes.Applied[tier]
                    if current == applied and current ~= original then
                        Controller.Pending = true
                        local reply = table.pack(pcall(Network.Invoke, "Plots_Invoke", plot.Id, "BX_Hold", tier, original))
                        Controller.Pending = false
                        assert(reply[1] and reply[2] ~= false, "Не удалось вернуть блокировку тира " .. tier)
                        local deadline = os.clock() + Config.Timing.ReplicationTimeout
                        repeat
                            if Store.Instance() ~= instance or Base.Plot() ~= plot then break end
                            local _, updated = saleLocks(plot)
                            if (updated[tostring(tier)] == true) == original then break end
                            assert(os.clock() < deadline, "Возврат блокировок не подтверждён")
                            task.wait(0.1)
                        until false
                    end
                    -- If the user changed a flag independently, leave that value alone.
                    changes.Original[tier], changes.Applied[tier] = nil, nil
                  end
                end
                -- Old-instance settings must never be written into a new session.
                lockChanges[instance] = nil
            end
        end)
        Controller.RestoringLocks = false
        if not ok then Controller.RestorationError = tostring(why); warn("[LocalScriptrbx] " .. tostring(why)) end
    end)
end
local function serverNow()
    return workspace:GetServerTimeNow()
end
local function orderCounts(list)
    local counts, size = {}, 0
    for _, tier in ipairs(type(list) == "table" and list or {}) do
        if type(tier) ~= "number" or tier % 1 ~= 0 or tier < 1 or tier > 5 then return nil end
        counts[tier], size = (counts[tier] or 0) + 1, size + 1
        if size > 12 then return nil end
    end
    return size > 0 and counts or nil
end
local function receiveBuyer(event, payload)
    if not Config.BigBuyers.Enabled or Controller.Destroyed or type(payload) ~= "table" then return end
    local plot = Base.Plot()
    if not plot or not Store.Instance() then return end
    local now = serverNow()
    if payload.Base ~= nil and payload.Base ~= plot.Id then return end
    if event == "MST_Customer" and payload.Kind == "Snapshot" then
        for _, item in ipairs(type(payload.List) == "table" and payload.List or {}) do
            if type(item) == "table" then
                local entry = table.clone and table.clone(item) or {}
                if not table.clone then for k, v in pairs(item) do entry[k] = v end end
                entry.Kind = "Spawn"
                receiveBuyer(event, entry)
            end
        end
        return
    end
    local prefix = event == "MST_Order" and "order:" or "customer:"
    local key = payload.Id ~= nil and prefix .. tostring(payload.Id) or nil
    local existing = key and orders[key]
    if existing and ((event == "MST_Order" and payload.Kind == "Claim" and payload.Owner == player.UserId)
        or (event == "MST_Customer" and payload.Kind == "Leave" and payload.Sold == true)) then
        if existing.State ~= "Sold" then Controller.Stats.PrioritySales = (Controller.Stats.PrioritySales or 0) + 1 end
        existing.State = "Sold"
        Controller.Stats.BuyerStatus = "Заказ: продажа подтверждена сервером"
        return
    end
    if existing and (payload.Kind == "End" or payload.Kind == "Leave") then existing.State = "Ended"; return end
    if event == "MST_Customer" and payload.Kind == "Clear" then
        for _, order in pairs(orders) do
            if order.Customer and order.PlotId == payload.Base then order.State = "Ended" end
        end
        return
    end
    if event == "MST_Customer" and existing and payload.Kind == "Wait" then
        existing.Ready = true
        if type(payload.Until) == "number" and payload.Until == payload.Until and payload.Until < math.huge then
            existing.Ends = payload.Until
        end
        Controller.Stats.BuyerStatus = "Покупатель у стойки: " .. existing.Title
        refreshDetails()
        return
    end
    if event == "MST_Customer" and existing and payload.Kind == "Queue" then existing.Ready = false; return end
    local list
    if event == "MST_Rare" and payload.Kind == "Announce" then list = payload.Boxes
    elseif event == "MST_Order" and payload.Kind == "Post" then list = payload.Basket
    elseif event == "MST_Customer" and payload.Kind == "Spawn" and payload.Base == plot.Id
        and type(payload.Tier) == "number" and payload.Tier >= 4 then
        if payload.Sold == true or payload.Missed == true then return end
        local want = payload.Want
        if type(want) ~= "number" then
            -- Same fallback used by the game's customer bubble, not tier==box guessing.
            local ok, value = pcall(function() return module("Util/MysteryStoreSchedule").WantRung(payload.Tier, payload.Want) end)
            if ok then want = value end
        end
        list = {want}
    else return end
    local needed = orderCounts(list)
    if not needed then
        Controller.Stats.BuyerStatus = "Уведомление покупателя: нет распознанного списка коробок"
        return
    end
    local arrive = type(payload.ArriveAt) == "number" and payload.ArriveAt or now
    local customer = event == "MST_Customer"
    local ends = type(payload.Ends) == "number" and payload.Ends or arrive + (customer and Config.BigBuyers.CustomerLifetime or Config.BigBuyers.ArrivalGrace)
    if customer and type(payload.WaitUntil) == "number" then ends = payload.WaitUntil end
    if arrive ~= arrive or ends ~= ends or ends == math.huge or ends <= now then return end
    key = key or "announce:" .. tostring(payload.Base or plot.Id) .. ":" .. tostring(arrive)
    existing = orders[key]
    if existing and existing.State ~= "Pending" then return end
    local count = 0
    for id, order in pairs(orders) do
        if order.Ends <= now then orders[id] = nil else count = count + 1 end
    end
    if not existing and count >= Config.BigBuyers.MaxPending then return end
    orders[key] = existing or {Key = key, Needed = needed, Ends = ends, PlotId = plot.Id,
        State = "Pending", Title = tostring(payload.Title or (customer and (payload.Tier == 4 and "Big Spender" or "Celebrity") or "Большой покупатель")), NextAttempt = 0}
    if customer then
        orders[key].Customer = true
        orders[key].Ready = type(payload.WaitUntil) == "number" and payload.WaitUntil > now
        orders[key].Ends = ends
    end
    Controller.Stats.BuyerStatus = "Обнаружен заказ: " .. orders[key].Title
    refreshDetails()
end
priorityOrder = function(plot)
    if not Config.BigBuyers.Enabled then return nil end
    local now, best = serverNow(), nil
    for key, order in pairs(orders) do
        if order.Ends <= now then orders[key] = nil
        elseif order.State == "Pending" and order.PlotId == plot.Id and order.NextAttempt <= now then
            if order.Needed[5] and level(plot) < Config.Crafting.MythicalFromBaseLevel then
                Controller.Stats.BuyerStatus = "Заказ Mythical отложен: нужна база " .. Config.Crafting.MythicalFromBaseLevel
            elseif not best or order.Ends < best.Ends then best = order end
        end
    end
    return best
end
local function partOf(instance)
    if not instance then return nil end
    if instance:IsA("BasePart") then return instance end
    return instance:FindFirstChildWhichIsA("BasePart", true)
end
local function model(plot)
    local value = plot:GetModel()
    assert(value and value.Parent, "Модель участка ещё не загружена")
    return value
end
local function path(root, value)
    for name in value:gmatch("[^/]+") do root = root and root:FindFirstChild(name) end
    return root
end
local function moveTo(target, token, plot)
    check(token, plot)
    closeMenusNow()
    local cf
    if typeof(target) == "CFrame" then cf = target
    else
        local part = partOf(target)
        assert(part, "Не найдена точка перемещения")
        cf = part.CFrame * CFrame.new(0, part.Size.Y / 2 + Config.Movement.Offset, 0)
    end
    local character = player.Character
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    assert(root and humanoid, "Персонаж не готов")
    activeHumanoid = humanoid
    if Config.Movement.Mode == "Teleport" then
        character:PivotTo(cf)
        check(token, plot)
        return -- no tween, walking loop, or artificial travel delay
    else
        if savedWalkSpeeds[humanoid] == nil then savedWalkSpeeds[humanoid] = humanoid.WalkSpeed end
        humanoid.WalkSpeed = Config.Movement.WalkSpeed
        local deadline, nextMove = os.clock() + Config.Movement.Timeout, 0
        while true do
            check(token, plot)
            local delta = root.Position - cf.Position
            if Vector2.new(delta.X, delta.Z).Magnitude <= Config.Movement.ArrivalDistance
                and math.abs(delta.Y) <= Config.Movement.HeightTolerance then break end
            if os.clock() > deadline then
                humanoid:MoveTo(root.Position)
                error("Не удалось дойти до точки; проверь маршрут или Movement.Mode")
            end
            if os.clock() >= nextMove then
                humanoid:MoveTo(cf.Position)
                nextMove = os.clock() + 2
            end
            pause(0.1, token, plot)
        end
    end
    pause(0.4, token, plot)
end
local function machine(plot, name, token)
    local value = path(model(plot), "Interactable/Machines/" .. name)
    assert(value, "Не найдена машина " .. name)
    moveTo(value:FindFirstChild("Pad", true) or value, token, plot)
    check(token, plot)
    Controller.OpenedMachine = name
    Network.Fire("Machines: Mark Approached", name)
    pause(0.2, token, plot)
    closeMenusNow()
end

local function farm(plot, token)
    if not Config.Farming.Enabled then return end
    status("Фарм")
    local landing = Base.ZoneLanding(plot)
    assert(landing, "Зона фарма ещё не загружена")
    moveTo(landing, token, plot)
    local zoneRoot = path(model(plot), "BreakArea/BREAK_ZONES")
    assert(zoneRoot, "Не найдены BREAK_ZONES")
    local zones = {}
    for _, item in ipairs(zoneRoot:GetDescendants()) do
        if item:IsA("BasePart") then zones[#zones + 1] = item end
    end
    local function inZone(position)
        for _, zone in ipairs(zones) do
            local delta = zone.CFrame:PointToObjectSpace(position)
            if math.abs(delta.X) <= zone.Size.X / 2 + 2 and math.abs(delta.Z) <= zone.Size.Z / 2 + 2
                and math.abs(delta.Y) <= zone.Size.Y / 2 + 15 then return true end
        end
        return false
    end
    local deadline, nextScan, targets = os.clock() + Config.Farming.Duration, 0, {}
    local attackInterval = Config.Farming.AttackInterval / Config.Farming.SpeedMultiplier
    local nextAttack, cursor = os.clock(), 0
    recentTargets = {}
    while os.clock() < deadline do
        check(token, plot)
        if priorityOrder(plot) then return end
        if os.clock() >= nextScan then
            closeMenusNow()
            targets = {}
            local candidates = {}
            for _, className in ipairs({"Normal", "Chest"}) do
                for uid, target in pairs(Breakables.AllByInstanceAndClass(className)) do candidates[uid] = target end
            end
            local things = workspace:FindFirstChild("__THINGS")
            local folder = things and things:FindFirstChild("Breakables")
            if folder then
                for _, object in ipairs(folder:GetDescendants()) do
                    if object:GetAttribute("BreakableUID") then candidates[object:GetAttribute("BreakableUID")] = object end
                end
            end
            for uid, target in pairs(candidates) do
                local part = partOf(target)
                local record = BreakableFrontend.Get(uid)
                local owner = record and record.modifier and record.modifier.Owner or target:GetAttribute("Owner")
                if part and target:GetAttribute("BreakableUID") == uid and inZone(part.Position)
                    and record and (type(record.health) ~= "number" or record.health > 0)
                    and (owner == nil or owner == player.Name or owner == player.UserId) then
                    targets[#targets + 1] = target
                end
            end
            Controller.Stats.Targets = #targets
            for uid, sentAt in pairs(recentTargets) do
                if os.clock() - sentAt > 5 then recentTargets[uid] = nil end
            end
            status(#targets == 0 and "Фарм: в своей зоне цели не найдены" or "Фарм: поиск ближайшей цели")
            nextScan = os.clock() + Config.Farming.ScanInterval
        end
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        local closest, distance, eligible = nil, Config.Farming.MaxTargetDistance, {}
        for _, target in ipairs(targets) do
            local part = target.Parent and partOf(target)
            local record = part and BreakableFrontend.Get(target:GetAttribute("BreakableUID"))
            local owner = record and record.modifier and record.modifier.Owner
            if part and root and record and (type(record.health) ~= "number" or record.health > 0)
                and (owner == nil or owner == player.Name or owner == player.UserId) then
                local delta = (part.Position - root.Position).Magnitude
                if delta <= Config.Farming.MaxTargetDistance then
                    eligible[#eligible + 1] = target
                    if delta <= distance then closest, distance = target, delta end
                end
            end
        end
        -- One global rate budget, distributed fairly across nearby targets.
        -- Catch-up is bounded; a slow frame cannot create an unbounded request burst.
        local now = os.clock()
        local due = math.min(math.floor(Config.Farming.MaxBurst), math.max(0, math.floor((now - nextAttack) / attackInterval) + 1))
        for _ = 1, due do
            check(token, plot)
            local chosen = closest
            if Config.Farming.TargetMode == "All" and #eligible > 0 then
                cursor = cursor % #eligible + 1
                chosen = eligible[cursor]
            end
            if not chosen then break end
            local uid = chosen:GetAttribute("BreakableUID")
            local record = BreakableFrontend.Get(uid)
            local owner = record and record.modifier and record.modifier.Owner
            if record and (type(record.health) ~= "number" or record.health > 0)
                and (owner == nil or owner == player.Name or owner == player.UserId) then
                check(token, plot)
                recentTargets[uid] = os.clock()
                if Config.Farming.AttackMode == "Remote" then
                    Network.UnreliableFire("Breakables_PlayerDealDamage", uid)
                else Signal.Fire("Shoot_Breakable", chosen) end
                Controller.Stats.AttackAttempts = Controller.Stats.AttackAttempts + 1
            end
        end
        if due > 0 then nextAttack = nextAttack + due * attackInterval end
        if not closest or nextAttack < now - attackInterval * Config.Farming.MaxBurst then nextAttack = now + attackInterval end
        if not closest and #targets > 0 then
            status("Фарм: цели есть, но вне дистанции " .. Config.Farming.MaxTargetDistance)
        end
        refreshDetails()
        pause(math.min(0.05, attackInterval), token, plot)
    end
    closeMenusNow()
end

local function shelfCount(plot, tier)
    local count = 0
    for _, record in pairs(plot:Save("Booth") or {}) do
        if type(record) == "table" and record.Id == "MysteryStore Box " .. tier then count = count + 1 end
    end
    return count
end
local function usableBoxes(tier)
    local records, _ = boxes(tier)
    local total = 0
    for _, record in ipairs(records) do total = total + record.amount end
    return total
end
local function craft(plot, token, wantedCounts)
    if not Config.Crafting.Enabled then Controller.Stats.CraftReason = "Крафт выключен"; return end
    status("Крафт коробок")
    local moved, calls, produced = false, 0, 0
    local _, basicCount = boxes(1)
    local basicReserve = Config.Crafting.ReserveByTier[1] or Config.Crafting.BasicReserve
    Controller.Stats.CraftReason = string.format("Крафт: Basic %d, резерв %d", basicCount, math.ceil(basicReserve))
    refreshDetails()
    local required = wantedCounts and {}
    if wantedCounts then
        for tier, count in pairs(wantedCounts) do required[tier] = count end
        for tier = 5, 2, -1 do
            local shortage = math.max(0, (required[tier] or 0) - usableBoxes(tier) - shelfCount(plot, tier))
            if shortage > 0 then
                local ratio = Recipes.Ratio(tier - 1)
                if type(ratio) ~= "number" or ratio < 1 or ratio ~= ratio or ratio == math.huge then return end
                required[tier - 1] = (required[tier - 1] or 0) + shortage * math.floor(ratio)
            end
        end
    end
    for tier = 1, 4 do
        while calls < Config.Crafting.MaxRequestsPerCycle do
            check(token, plot)
            if tier == 4 and level(plot) < Config.Crafting.MythicalFromBaseLevel then break end
            if not wantedCounts and priorityOrder(plot) then return end
            local ratio = Recipes.Ratio(tier)
            if type(ratio) ~= "number" or ratio ~= ratio or ratio < 1 or ratio == math.huge then break end
            ratio = math.floor(ratio)
            local records, total = boxes(tier)
            local reserve = Config.Crafting.ReserveByTier[tier]
            if reserve == nil then reserve = tier == 1 and Config.Crafting.BasicReserve or 0 end
            if wantedCounts then reserve = math.max(reserve, (wantedCounts[tier] or 0) - shelfCount(plot, tier)) end
            local budget = math.max(0, total - math.ceil(reserve))
            local chosen, output
            for _, record in ipairs(records) do
                local count = math.min(math.floor(math.min(record.amount, budget) / ratio), math.floor(Config.Crafting.MaxPerRequest))
                if required then count = math.min(count, math.max(0, (required[tier + 1] or 0) - usableBoxes(tier + 1) - shelfCount(plot, tier + 1))) end
                if count > 0 then chosen, output = record, count; break end
            end
            if not chosen then break end
            if not moved then
                machine(plot, "MysteryStoreCombineMachine", token)
                moved = true
                -- Movement yields; recalculate inventory before sending anything.
            else
                local _, oldSourceTotal = boxes(tier)
                local _, oldOutputTotal = boxes(tier + 1)
                local operation = {State = "Pending", PlotId = plot.Id, Tier = tier, Uid = chosen.uid, Ratio = ratio,
                    OutputRequested = output, SourceBefore = oldSourceTotal, OutputBefore = oldOutputTotal}
                Controller.UnresolvedCraft, Controller.Stats.LastCraft = operation, operation
                Controller.Stats.CraftReason = string.format("Крафт: тир %d → %d, получить %d", tier, tier + 1, output)
                status(Controller.Stats.CraftReason)
                calls = calls + 1
                Controller.Stats.CraftRequests = Controller.Stats.CraftRequests + 1
                local ok, why = request(function()
                    local response = table.pack(Network.Invoke("Plots_Invoke", plot.Id, "BX_Merge", chosen.uid, output))
                    operation.ServerAccepted = response[1] == true
                    operation.ServerRejected = response[1] == false
                    operation.ResponseType, operation.Response = type(response[1]), tostring(response[1])
                    operation.Error = response[2] ~= nil and tostring(response[2]) or nil
                    return table.unpack(response, 1, response.n)
                end, token, plot)
                if ok == false then
                    operation.State, Controller.UnresolvedCraft = "Rejected", nil
                    Controller.Stats.CraftReason = "Крафт отклонён: " .. tostring(why)
                    status(Controller.Stats.CraftReason)
                    closeMenusNow()
                    return
                end
                local deadline = os.clock() + Config.Crafting.ConfirmationTimeout
                while not observeCraft(operation) do
                    check(token, plot)
                    if os.clock() >= deadline then
                        operation.State = "Uncertain"
                        Controller.Stats.CraftReason = string.format("Тир %d: вход %d→%d, выход %d→%d; запрос %d",
                            tier, operation.SourceBefore, operation.SourceNow, operation.OutputBefore, operation.OutputNow, output)
                        Controller:Stop("Крафт не подтверждён. Скопируй отчёт; повторный запрос заблокирован.")
                        warn(Controller:GetReport())
                        error(CANCEL, 0)
                    end
                    pause(0.1, token, plot)
                end
                operation.State, Controller.UnresolvedCraft = "Confirmed", nil
                produced = produced + output
                Controller.Stats.CraftedBoxes = Controller.Stats.CraftedBoxes + output
                closeMenusNow()
            end
        end
    end
    if calls == 0 then
        Controller.Stats.CraftReason = string.format("Нет комплектов: Basic %d, резерв %d (или коробки заблокированы)", basicCount, math.ceil(basicReserve))
    else Controller.Stats.CraftReason = string.format("Крафт подтверждён: %d коробок, %d запросов", produced, calls) end
    status(Controller.Stats.CraftReason)
    closeMenusNow()
end
local function bulkSaleDue()
    return Config.Selling.Enabled and Config.Selling.BulkSaleEvery > 0
        and ((Controller.Stats.SaleCycles or 0) + 1) % Config.Selling.BulkSaleEvery == 0
end
local function sell(plot, token)
    if not Config.Selling.Enabled then return end
    if priorityOrder(plot) then return end
    local bulk = bulkSaleDue()
    local policy = normalSalePolicy(plot)
    if bulk then for tier = 2, 4 do policy[tier] = false end end
    setSalePolicy(plot, policy, token)
    recallHeld(plot, policy, token)
    status(bulk and "Периодическая продажа: Rare / Epic / Legendary" or "Продажа / пополнение стенда")
    local pad = path(model(plot), "StockPad")
    assert(pad, "Не найден StockPad; путь продажи требует проверки")
    moveTo(pad, token, plot)
    Controller.Stats.SaleCycles = (Controller.Stats.SaleCycles or 0) + 1
    if bulk then Controller.Stats.BulkSaleCycles = (Controller.Stats.BulkSaleCycles or 0) + 1 end
    local deadline = os.clock() + Config.Selling.Duration
    while os.clock() < deadline do
        if priorityOrder(plot) then break end
        pause(0.1, token, plot)
    end
    if bulk then
        setSalePolicy(plot, normalSalePolicy(plot), token)
        recallHeld(plot, normalSalePolicy(plot), token)
    end
end
servePriority = function(plot, token)
    if not Config.Selling.Enabled then return false end
    local order = priorityOrder(plot)
    if not order then return false end
    -- Rare+ remain protected until the requested basket has been prepared.
    local normal = normalSalePolicy(plot)
    setSalePolicy(plot, normal, token)
    recallHeld(plot, normal, token)
    Controller.Stats.BuyerStatus = "Готовим заказ: " .. order.Title
    craft(plot, token, order.Needed)
    if order.State ~= "Pending" or order.Ends <= serverNow() then return true end
    for tier, count in pairs(order.Needed) do
        if usableBoxes(tier) + shelfCount(plot, tier) < count then
            order.NextAttempt = serverNow() + Config.BigBuyers.RetrySeconds
            Controller.Stats.BuyerStatus = "Для заказа не хватает коробок тира " .. tier .. "; продолжаем фарм"
            return true
        end
    end
    if order.Customer and Config.BigBuyers.WaitForCustomer and not order.Ready then
        status("Ждём покупателя у стойки: " .. order.Title)
        local deadline = math.min(order.Ends, serverNow() + Config.BigBuyers.MaxWait)
        while order.State == "Pending" and not order.Ready and serverNow() < deadline do pause(0.1, token, plot) end
        if order.State ~= "Pending" or order.Ends <= serverNow() or not order.Ready then
            order.NextAttempt = serverNow() + Config.BigBuyers.RetrySeconds
            Controller.Stats.BuyerStatus = "Покупатель не дождался / не подошёл; коробки сохранены"
            return true
        end
    end
    local desired = {[2] = true, [3] = true, [4] = true, [5] = true}
    for tier in pairs(order.Needed) do desired[tier] = false end
    setSalePolicy(plot, desired, token)
    recallHeld(plot, desired, token)
    if order.State ~= "Pending" or order.Ends <= serverNow() then
        setSalePolicy(plot, normalSalePolicy(plot), token)
        recallHeld(plot, normalSalePolicy(plot), token)
        return true
    end
    status("Приоритетная продажа: " .. order.Title)
    local pad = path(model(plot), "StockPad")
    assert(pad, "Не найден StockPad для приоритетной продажи")
    moveTo(pad, token, plot)
    local deadline = math.min(order.Ends, serverNow() + Config.BigBuyers.MaxWait)
    while order.State == "Pending" and serverNow() < deadline
        and (not order.Customer or not Config.BigBuyers.WaitForCustomer or order.Ready) do pause(0.1, token, plot) end
    if order.State == "Sold" then Controller.Stats.BuyerStatus = "Заказ: покупка подтверждена сервером"
    else
        order.NextAttempt = serverNow() + Config.BigBuyers.RetrySeconds
        Controller.Stats.BuyerStatus = "Коробки предложены; покупка не подтверждена"
    end
    setSalePolicy(plot, normalSalePolicy(plot), token)
    recallHeld(plot, normalSalePolicy(plot), token)
    return true
end

local function upgrades(plot, token, target)
    local moved = false
    for round = 1, target do
        for _, track in ipairs(Config.Progression.UpgradeOrder) do
            check(token, plot)
            local id = UpgradeTypes.Id(track)
            local current = UpgradeCmds.GetTier(id)
            local goal = math.min(target, UpgradeTypes.MaxTier(track), math.floor(Config.Progression.UpgradeCap))
            if current < math.min(round, goal) then
                local cost = UpgradeTypes.Price(track, current + 1)
                if type(cost) ~= "number" or CurrencyCmds.Get(UpgradeTypes.CURRENCY) < cost then return false end
                if not moved then machine(plot, UpgradeTypes.MACHINE, token); moved = true end
                current = UpgradeCmds.GetTier(id)
                if current < math.min(round, goal) then
                    status("Улучшение: " .. track .. " → " .. (current + 1))
                    local ok, why = request(function() return UpgradeCmds.Purchase(id) end, token, plot)
                    if ok == false then status("Улучшение отклонено: " .. tostring(why)); return false end
                    confirmed(function() return UpgradeCmds.GetTier(id) > current end, token, plot)
                end
            end
        end
    end
    return true
end

local function decor(plot, token)
    if not Config.Decor.Enabled then return true end
    local total = DecorTypes.PlinthCount(level(plot))
    for slot = 1, total do
        check(token, plot)
        local placed = plot:Save("Plinths") or {}
        if placed[tostring(slot)] == nil then
            local preferred = {}
            for _, id in ipairs(Config.Decor.PreferredIds) do preferred[#preferred + 1] = id end
            if #preferred == 0 then
                for i = #DecorTypes.PIECES, 1, -1 do preferred[#preferred + 1] = DecorTypes.PIECES[i].Id end
            end
            local selected
            for _, id in ipairs(preferred) do
                if DecorTypes.Piece(id) and itemCount(id) > 0 then selected = id; break end
            end
            if not selected and type(Config.Decor.Purchase) == "function" then
                machine(plot, "MysteryStoreDecorMerchant", token)
                status("Покупка декора")
                request(function()
                    return Config.Decor.Purchase({Plot = plot, Slot = slot, Level = level(plot), PreferredIds = preferred})
                end, token, plot)
                for _, id in ipairs(preferred) do
                    if itemCount(id) > 0 then selected = id; break end
                end
            end
            if not selected then
                status("Нет декора. Покупка пока не подключена; доступно ручное пополнение.")
                return false
            end
            local markers = path(model(plot), "Plinths")
            local marker = markers and markers:FindFirstChild(DecorTypes.Marker(slot))
            assert(marker, "Не найден маркер стенда " .. slot)
            status("Размещение декора: стенд " .. slot)
            moveTo(marker, token, plot)
            local fresh = plot:Save("Plinths") or {}
            if fresh[tostring(slot)] == nil and itemCount(selected) > 0 then
                local ok, why = invoke(plot, "DP_Arrange", token, slot, selected)
                if ok == false then status("Декор отклонён: " .. tostring(why)); return false end
                confirmed(function() return (plot:Save("Plinths") or {})[tostring(slot)] == selected end, token, plot)
            end
        end
    end
    return true
end
local function progress(plot, token)
    local current = level(plot)
    local target = math.min(Config.Progression.TargetsBeforeNextLevel[current] or 0, math.floor(Config.Progression.UpgradeCap))
    local ready = true
    if Config.Progression.Enabled and current < Config.Progression.MaxBaseLevel then ready = upgrades(plot, token, target) end
    local decorated = decor(plot, token)
    if not Config.Progression.Enabled or not ready or current >= Config.Progression.MaxBaseLevel then return end
    if Config.Decor.RequireBeforeNextLevel and not decorated then return end
    local allowed, reason, _, cost = LevelButtons.CanBuy(current, current + 1)
    if not allowed then status("Следующий этаж: " .. tostring(reason)); return end
    if CurrencyCmds.Get(UpgradeTypes.CURRENCY) < cost then return end
    local spot = LevelButtons.ResolvedSpot(model(plot), current + 1)
    assert(spot, "Не найдена кнопка следующего этажа")
    moveTo(spot, token, plot)
    if level(plot) ~= current then return end
    status("Покупка базы уровня " .. (current + 1))
    local ok, why = invoke(plot, "GL_Ascend", token, current + 1)
    if ok == false then status("Этаж отклонён: " .. tostring(why)); return end
    confirmed(function() return level(plot) > current end, token, plot)
    decor(plot, token)
end

local function run(token)
    local failures = 0
    while Controller.Enabled and epoch == token and not Controller.Destroyed do
        local ok, err = pcall(function()
            check(token)
            local plot = Base.Plot()
            if not plot then status("Ожидание своего участка"); pause(1, token); return end
            inventory()
            local policy = normalSalePolicy(plot)
            setSalePolicy(plot, policy, token)
            recallHeld(plot, policy, token)
            if servePriority(plot, token) then return end
            if Config.Progression.Enabled and level(plot) >= Config.Progression.MaxBaseLevel
                and Config.Progression.StopAtMaxLevel then
                decor(plot, token)
                Controller:Stop("Достигнут уровень базы " .. level(plot))
                return
            end
            status("Проверка прогресса")
            closeMenusNow()
            progress(plot, token)
            check(token, plot)
            if Config.Progression.Enabled and level(plot) >= Config.Progression.MaxBaseLevel
                and Config.Progression.StopAtMaxLevel then
                Controller:Stop("Достигнут уровень базы " .. level(plot))
                return
            end
            farm(plot, token)
            if servePriority(plot, token) then return end
            if bulkSaleDue() then
                local minimum = Config.Selling.BulkMinimum
                craft(plot, token, {[2] = minimum, [3] = minimum, [4] = minimum})
                Controller.Stats.CraftReason = "Сохраняем Rare/Epic/Legendary для периодической продажи"
            else craft(plot, token) end
            if servePriority(plot, token) then return end
            sell(plot, token)
            if servePriority(plot, token) then return end
            progress(plot, token)
            closeMenusNow()
            pause(Config.Timing.CycleDelay, token, plot)
        end)
        if not ok then
            if tostring(err):find(CANCEL, 1, true) then break end
            failures = failures + 1
            status("Ошибка: " .. tostring(err))
            warn("[LocalScriptrbx] " .. tostring(err))
            if failures >= 3 then Controller:Stop("Остановлено после 3 ошибок: " .. tostring(err)); break end
            task.wait(2)
        else failures = 0 end
    end
    worker = false
end
function Controller:Start()
    if self.Destroyed then return false end
    if self.Pending then status("Предыдущий запрос ещё выполняется"); return false end
    if self.RestoringLocks then status("Возвращаются исходные блокировки продаж"); return false end
    if self.RestorationError and next(lockChanges) ~= nil then restoreLocks(); return false end
    if self.UnresolvedCraft and not resolveCraft() then
        status("Предыдущий крафт не подтверждён. Скопируй отчёт; повтор не отправлен.")
        return false
    end
    if worker then status("Предыдущий цикл завершается; нажми ВКЛ ещё раз"); return false end
    self.Enabled = true
    epoch = epoch + 1
    worker = true
    if seedBuyerOrder then pcall(seedBuyerOrder) end
    repaint()
    task.spawn(run, epoch)
    return true
end
function Controller:Destroy()
    self:Stop("Выгружено")
    self.Destroyed = true
    for _, connection in ipairs(connections) do connection:Disconnect() end
    if gui then gui:Destroy(); gui = nil; statusLabel = nil; detailLabel = nil; button = nil end
end

if Config.UI.Enabled then
    gui = Instance.new("ScreenGui")
    gui.Name = "LocalScriptrbx"
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local parent = player:WaitForChild("PlayerGui", 10)
    assert(parent, "PlayerGui unavailable")
    gui.Parent = parent
    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromOffset(360, 275)
    frame.Position = UDim2.fromOffset(Config.UI.X, Config.UI.Y)
    frame.BackgroundColor3 = Color3.fromRGB(27, 30, 40)
    frame.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = frame
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(78, 89, 113)
    stroke.Parent = frame
    local title = Instance.new("TextLabel")
    title.Text = "Mystery Store · v" .. VERSION
    title.Font = Enum.Font.GothamBold
    title.TextSize = 15
    title.TextColor3 = Color3.fromRGB(240, 242, 250)
    title.BackgroundTransparency = 1
    title.Size = UDim2.new(1, -20, 0, 36)
    title.Position = UDim2.fromOffset(10, 0)
    title.Active = true
    title.Parent = frame
    statusLabel = Instance.new("TextLabel")
    statusLabel.Size = UDim2.new(1, -24, 0, 54)
    statusLabel.Position = UDim2.fromOffset(12, 38)
    statusLabel.BackgroundTransparency = 1
    statusLabel.TextColor3 = Color3.fromRGB(190, 202, 220)
    statusLabel.Font = Enum.Font.Gotham
    statusLabel.TextSize = 13
    statusLabel.TextWrapped = true
    statusLabel.Parent = frame
    detailLabel = Instance.new("TextLabel")
    detailLabel.Size = UDim2.new(1, -24, 0, 86)
    detailLabel.Position = UDim2.fromOffset(12, 94)
    detailLabel.BackgroundTransparency = 1
    detailLabel.TextColor3 = Color3.fromRGB(160, 185, 210)
    detailLabel.Font = Enum.Font.Gotham
    detailLabel.TextSize = 12
    detailLabel.TextWrapped = true
    detailLabel.Parent = frame
    button = Instance.new("TextButton")
    button.Size = UDim2.new(1, -24, 0, 36)
    button.Position = UDim2.fromOffset(12, 188)
    button.Font = Enum.Font.GothamBold
    button.TextSize = 15
    button.TextColor3 = Color3.new(1, 1, 1)
    button.Parent = frame
    local buttonCorner = Instance.new("UICorner")
    buttonCorner.Parent = button
    local reportButton = Instance.new("TextButton")
    reportButton.Size = UDim2.new(1, -24, 0, 30)
    reportButton.Position = UDim2.fromOffset(12, 231)
    reportButton.BackgroundColor3 = Color3.fromRGB(57, 68, 91)
    reportButton.TextColor3 = Color3.new(1, 1, 1)
    reportButton.Font = Enum.Font.Gotham
    reportButton.TextSize = 12
    reportButton.Text = "Скопировать отчёт"
    reportButton.Parent = frame
    connections[#connections + 1] = reportButton.Activated:Connect(function() Controller:CopyReport() end)
    connections[#connections + 1] = button.Activated:Connect(function()
        if Controller.Enabled then Controller:Stop("Остановлено") else Controller:Start() end
    end)
    local dragging, startPosition, startInput, dragInput
    connections[#connections + 1] = title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, startPosition, startInput, dragInput = true, frame.Position, input.Position, input
        end
    end)
    connections[#connections + 1] = UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input == dragInput) then
            local delta = input.Position - startInput
            frame.Position = UDim2.fromOffset(startPosition.X.Offset + delta.X, startPosition.Y.Offset + delta.Y)
        end
    end)
    connections[#connections + 1] = UserInputService.InputEnded:Connect(function(input)
        if input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end)
    repaint()
    status("Готово. Нажми ВКЛ")
end

if Config.BigBuyers.Enabled then
    local ok, why = pcall(function()
        connections[#connections + 1] = Network.Fired("Instancing_FireCustomFromServer"):Connect(function(_, event, payload)
            if event == "MST_Rare" or event == "MST_Order" or event == "MST_Customer" then
                local received, err = pcall(receiveBuyer, event, payload)
                if not received then Controller.Stats.BuyerStatus = "Ошибка данных покупателя: " .. tostring(err) end
            end
        end)
        seedBuyerOrder = function()
            if type(player.GetAttribute) ~= "function" or type(workspace.GetAttribute) ~= "function" then return end
            if (tonumber(player:GetAttribute("MysteryStoreOrderPlace")) or 0) > 0 then return end
            local raw = player:GetAttribute("MysteryStoreOrderBasket")
            if type(raw) ~= "string" then return end
            local basket = {}
            for value in raw:gmatch("[^,]+") do basket[#basket + 1] = tonumber(value) or 0 end
            local id, ends = workspace:GetAttribute("MysteryStoreOrderId"), workspace:GetAttribute("MysteryStoreOrderEnds")
            if type(id) == "number" and type(ends) == "number" then
                receiveBuyer("MST_Order", {Kind = "Post", Id = id, Ends = ends, Basket = basket, Title = "Celebrity Order"})
            end
        end
        if type(player.GetAttributeChangedSignal) == "function" then
            connections[#connections + 1] = player:GetAttributeChangedSignal("MysteryStoreOrderBasket"):Connect(function() pcall(seedBuyerOrder) end)
        end
        if type(workspace.GetAttributeChangedSignal) == "function" then
            connections[#connections + 1] = workspace:GetAttributeChangedSignal("MysteryStoreOrderEnds"):Connect(function() pcall(seedBuyerOrder) end)
        end
        Controller.Stats.BuyerStatus = "Уведомления покупателей подключены"
    end)
    if not ok then Controller.Stats.BuyerStatus = "Уведомления не подключены: " .. tostring(why) end
end
if Config.Enabled then Controller:Start() end
return Controller
