-- LocalScriptrbx v0.1.9: change these settings before running.
getgenv().Config = {
    Enabled = false, -- true: start immediately; false: use the UI button
    Farming = {
        Enabled = true,
        AttackMode = "Remote", -- "Remote": known damage remote; "Signal": game input handler
        TargetMode = "Sweep", -- "Sweep": every live target per pass; "All": round-robin; "Nearest": closest
        SpeedMultiplier = 20, -- total request budget = SpeedMultiplier / AttackInterval
        MaxBurst = 16, -- catch-up cap; Sweep always allows one complete pass if it has enough credit
        Duration = 60, -- seconds in the farming area
        AttackInterval = 0.05, -- with multiplier20: target total400/sec across all targets
        ScanInterval = 0.05, -- registry refresh; folder events also discover new objects
        MaxTargetDistance = 200, -- own farm zone only; reduce if needed
        AutoFarm = true, -- enable native Auto Farm in the farm zone once, then leave it on for pets (including Stop)
        AutoFarmRetrySeconds = 5, -- bounded retry if the game's Enable is declined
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
        RecallRetrySeconds = 5, -- a box currently being purchased is left alone, then checked later
        RecallConfirmationTimeout = 2, -- ambiguous accepted recalls are tracked without stopping or blindly resending
    },
    BigBuyers = {
        Enabled = true,
        MaxPending = 16,
        ArrivalGrace = 25,
        RetrySeconds = 5,
        MaxWait = 90,
        CustomerLifetime = 90, -- fallback until a customer Wait event gives the actual deadline
        WaitForCustomer = false, -- open an available requested tier immediately; true opts into waiting for Wait
        PollInterval = 0.5, -- also find existing customers through the game's public Customers API
    },
    Progression = {
        Enabled = true,
        MaxBaseLevel = 5,
        StopAtMaxLevel = true,
        UpgradeCap = 4, -- total upgrade tier cap; set 6 for targets up to 6
        UpgradeAtMaxLevel = true, -- finish the last pre-ascension target even when the base is already at its goal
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
    UI = {Enabled = true, AutoCloseMenus = true, GemsCurrency = "Diamonds"},
    Debug = false,
}


-- LocalScriptrbx v0.1.9 -- client controller, no bundled game source.
-- Legacy loader marker: LocalScriptrbx v0.1.0
local VERSION = "0.1.9"
local env = type(getgenv) == "function" and getgenv() or _G
local old = env.LocalScriptrbx
if old then
    local deadline = os.clock() + 30
    while old.RestoringLocks or old.StoppingAutoFarm or old.Pending do
        assert(os.clock() < deadline, "Previous requests or sale-lock restoration are still pending. Copy the old controller report before reloading.")
        task.wait(0.1)
    end
    if old.UnresolvedCraft and type(old.RecheckCraft) == "function" then old:RecheckCraft() end
    if old.UnresolvedCraft then error("An earlier craft has not been reconciled. Use LocalScriptrbx:CopyReport() before reloading.") end
    old:Destroy()
    while old.RestoringLocks or old.StoppingAutoFarm do
        assert(os.clock() < deadline, "Sale-lock restoration did not finish. Copy the old controller report before reloading.")
        task.wait(0.1)
    end
    assert(not old.RestorationError, "Sale-lock restoration failed: " .. tostring(old.RestorationError))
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
    Farming = {Enabled = true, Duration = 60, AttackMode = "Remote", TargetMode = "Sweep", SpeedMultiplier = 20,
        MaxBurst = 16, AttackInterval = 0.05, ScanInterval = 0.05, MaxTargetDistance = 200, AutoFarm = true, AutoFarmRetrySeconds = 5},
    Crafting = {Enabled = true, BasicReserve = 20, ReserveByTier = {}, MaxPerRequest = 1000, MaxRequestsPerCycle = 20, ConfirmationTimeout = 20, MythicalFromBaseLevel = 3},
    Selling = {Enabled = true, Duration = 30, ProtectRarities = true, RecallHeldBoxes = true, RestoreLocksOnStop = true, BulkSaleEvery = 4, BulkMinimum = 1, RecallRetrySeconds = 5, RecallConfirmationTimeout = 2},
    BigBuyers = {Enabled = true, MaxPending = 16, ArrivalGrace = 25, RetrySeconds = 5, MaxWait = 90, CustomerLifetime = 90, WaitForCustomer = false, PollInterval = 0.5},
    Progression = {
        Enabled = true, MaxBaseLevel = 5, StopAtMaxLevel = true, UpgradeCap = 4, UpgradeAtMaxLevel = true,
        TargetsBeforeNextLevel = {1, 2, 4, 6},
        UpgradeOrder = {"CoinYield", "BoxDrops", "PadSpeed", "BoothSlots", "CustomerFlow"},
    },
    Decor = {Enabled = true, RequireBeforeNextLevel = false, PreferredIds = {}, Purchase = false},
    Movement = {Mode = "MoveTo", WalkSpeed = 32, Timeout = 20, ArrivalDistance = 5, HeightTolerance = 10, Offset = 3},
    Timing = {RequestTimeout = 12, ReplicationTimeout = 8, ActionDelay = 0.5, CycleDelay = 1},
    UI = {Enabled = true, AutoCloseMenus = true, GemsCurrency = "Diamonds"},
    Debug = false,
}, env.Config)

local function bounded(value, low, high, name)
    assert(type(value) == "number" and value == value and value >= low and value <= high, "Invalid Config." .. name)
end
bounded(Config.Farming.Duration, 0, 3600, "Farming.Duration")
bounded(Config.Farming.AttackInterval, 0.05, 10, "Farming.AttackInterval")
bounded(Config.Farming.SpeedMultiplier, 1, 20, "Farming.SpeedMultiplier")
bounded(Config.Farming.MaxBurst, 1, 16, "Farming.MaxBurst")
bounded(Config.Farming.ScanInterval, 0.02, 30, "Farming.ScanInterval")
bounded(Config.Farming.MaxTargetDistance, 1, 200, "Farming.MaxTargetDistance")
bounded(Config.Farming.AutoFarmRetrySeconds, 1, 60, "Farming.AutoFarmRetrySeconds")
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
bounded(Config.BigBuyers.PollInterval, 0.2, 10, "BigBuyers.PollInterval")
bounded(Config.Selling.RecallRetrySeconds, 1, 30, "Selling.RecallRetrySeconds")
bounded(Config.Selling.RecallConfirmationTimeout, 0.2, 10, "Selling.RecallConfirmationTimeout")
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
assert(Config.Farming.TargetMode == "Sweep" or Config.Farming.TargetMode == "All" or Config.Farming.TargetMode == "Nearest", "Invalid Farming.TargetMode")
assert(Config.Decor.Purchase == false or type(Config.Decor.Purchase) == "function", "Decor.Purchase must be false or a function")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
local uiView, updateDashboard
local createdAt = os.clock()
local connections = {}
local activeHumanoid
local savedWalkSpeeds = setmetatable({}, {__mode = "k"})
local recentTargets = {}
local resolveCraft
local priorityOrder, servePriority, restoreLocks, seedBuyerOrder
local canFillOrder, pollCustomers
local servingPriority = false
local PRIORITY = "__LocalScriptrbx_Priority__"
local lockChanges = {}
local saleWindow, relockWindow
local moveTo, leaveStockPad
local autoFarmApi, nativeNextTry = nil, 0
local farmArrival = false
local recallRetries = setmetatable({}, {__mode = "k"})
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
    if updateDashboard then updateDashboard() end
end
local function status(message)
    Controller.Status = tostring(message)
    if statusLabel then statusLabel.Text = Controller.Status end
    refreshDetails()
    if Config.Debug then print("[LocalScriptrbx] " .. Controller.Status) end
end
local function repaint()
    if button then
        button.Text = Controller.Enabled and "Stop" or "Start"
    end
end
function Controller:Stop(reason, source)
    self.LastStop = {Reason = tostring(reason or "Остановлено"), Source = source or "Manual", At = os.clock()}
    if source == "Automatic" then self.LastAutomaticStop = self.LastStop end
    self.Enabled = false
    saleWindow = nil -- Stop follows RestoreLocksOnStop; a new Start applies accumulation again.
    self.Stats.SaleMode = Config.Selling.RestoreLocksOnStop and "Stopped / original settings" or "Stopped / keep settings"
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
    Controller:Stop("Не подтверждено изменение: " .. tostring(Controller.LastOperation or "неизвестная операция") .. ". Скопируй отчёт.", "Automatic")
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
            Controller:Stop("Тайм-аут запроса. Ожидается ответ сервера; повтор не отправлен.", "Automatic")
            error(CANCEL, 0)
        end
        pause(0.05, token, plot)
    end
    check(token, plot)
    if not result[1] then
        Controller:Stop("Ошибка запроса: " .. tostring(result[2]), "Automatic")
        error(CANCEL, 0)
    end
    pause(servingPriority and math.min(0.1, Config.Timing.ActionDelay) or Config.Timing.ActionDelay, token, plot)
    return table.unpack(result, 2, result.n)
end
local function nativeFarmApi()
    if not Config.Farming.AutoFarm then return nil end
    if autoFarmApi then return autoFarmApi end
    if Controller.NativeApiRetryAt and os.clock() < Controller.NativeApiRetryAt then return nil end
    local ok, api = pcall(module, "Client/AutoFarmCmds")
    if ok and type(api) == "table" and type(api.Enable) == "function" and type(api.IsEnabled) == "function" then
        autoFarmApi = api
        Controller.Stats.AutoFarmError = nil
        return api
    end
    Controller.Stats.AutoFarmStatus = "API unavailable"
    Controller.Stats.AutoFarmError = tostring(ok and "Incomplete AutoFarmCmds API" or api)
    Controller.NativeApiRetryAt = os.clock() + 10
    return nil
end
local function syncNativeFarm(inside, token, plot)
    if not Config.Farming.AutoFarm then return end
    Controller.Stats.AutoFarmInZone = inside
    if not inside then return end -- Only the initial Enable needs a farm-zone position.
    local api = nativeFarmApi()
    if not api then return end
    if api.IsEnabled() then Controller.Stats.AutoFarmStatus = "On / persistent pet farm"; return end
    if os.clock() < nativeNextTry then return end
    nativeNextTry = os.clock() + Config.Farming.AutoFarmRetrySeconds
    Controller.LastOperation = "AutoFarm.Enable()"
    local enabled = request(function()
        api.Enable()
        local on = api.IsEnabled()
        Controller.Stats.AutoFarmStatus = on and "On / persistent pet farm" or "Enable rejected; direct clicks continue"
        return on
    end, token, plot)
    if enabled then Controller.Stats.AutoFarmError = nil end
end
local function invoke(plot, command, token, ...)
    local args = table.pack(...)
    local labels = {}
    for i = 1, args.n do labels[i] = tostring(args[i]) end
    Controller.LastOperation = command .. "(" .. table.concat(labels, ", ") .. ")"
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
        "Attack dispatch: " .. tostring(s.AttackMode) .. "; target requests/sec: " .. tostring(s.AttackRate) .. "; complete sweeps: " .. tostring(s.SweepPasses or 0),
        "Craft: " .. s.CraftReason,
        "Buyer: " .. tostring(s.BuyerStatus or "none"),
        "Confirmed priority sales: " .. tostring(s.PrioritySales or 0),
        "Normal sale visits: " .. tostring(s.SaleCycles or 0) .. "; bulk visits: " .. tostring(s.BulkSaleCycles or 0),
        "Restoring locks: " .. tostring(self.RestoringLocks == true),
        "Restore error: " .. tostring(self.RestorationError),
        "Last operation: " .. tostring(self.LastOperation),
        "Last stop source: " .. tostring(self.LastStop and self.LastStop.Source),
        "Last automatic stop: " .. tostring(self.LastAutomaticStop and self.LastAutomaticStop.Reason),
        "Buyer events: " .. tostring(s.BuyerEvents or 0) .. "; last: " .. tostring(s.LastBuyerEvent),
        "Buyer payload: " .. tostring(s.LastBuyerPayload),
        "Customer polling: " .. tostring(s.CustomerPolling) .. "; error: " .. tostring(s.CustomerPollError),
        "Deferred recalls: " .. tostring(s.DeferredRecalls or 0),
        "Upgrade reason: " .. tostring(s.UpgradeReason),
        "Upgrade cap: " .. Config.Progression.UpgradeCap .. "; upgrade at max base: " .. tostring(Config.Progression.UpgradeAtMaxLevel),
        "Confirmed upgrade purchases: " .. tostring(s.UpgradePurchases or 0),
        "Sale mode: " .. tostring(s.SaleMode or "Idle") .. "; protect rarities: " .. tostring(Config.Selling.ProtectRarities),
        "Relock pending: " .. tostring(saleWindow ~= nil) .. "; last error: " .. tostring(s.RelockError),
        "Last interrupted sale: " .. tostring(s.LastSaleError),
        "Auto Farm: " .. tostring(s.AutoFarmStatus) .. "; last activation-zone check: " .. tostring(s.AutoFarmInZone),
        "Auto Farm error: " .. tostring(s.AutoFarmError) .. "; mode: keep enabled for pets",
        "Uncertain recalls: " .. tostring(s.UncertainRecalls or 0),
        "StockPad exit: " .. tostring(s.RecallExitReason),
    }
    local recall = s.LastRecall
    if autoFarmApi then
        local known, on = pcall(autoFarmApi.IsEnabled)
        lines[#lines + 1] = "Auto Farm observed enabled: " .. (known and tostring(on) or "unknown")
    end
    if recall then
        lines[#lines + 1] = string.format("Recall: state=%s slot=%s uid=%s response=%s; inventory %s -> %s; slot UID now=%s",
            tostring(recall.State), tostring(recall.Index), tostring(recall.Uid), tostring(recall.Response),
            tostring(recall.UidBefore), tostring(recall.UidNow), tostring(recall.SlotUidNow))
    end
    for _, track in ipairs(Config.Progression.UpgradeOrder) do
        local item = s.UpgradeTracks and s.UpgradeTracks[track]
        if item then lines[#lines + 1] = string.format("Upgrade %s: %s/%s; next cost=%s; coins=%s; %s", track,
            tostring(item.Current), tostring(item.Goal), tostring(item.Cost), tostring(item.Coins), tostring(item.Reason or "")) end
    end
    local plot = Base.Plot()
    local instance = Store.Instance()
    if plot and instance and type(instance.GetSavedValue) == "function" then
        local ok, locks = pcall(instance.GetSavedValue, instance, "BoxLocks")
        if ok then
            locks = type(locks) == "table" and locks or {}
            for tier = 2, 5 do lines[#lines + 1] = "Sale lock tier" .. tier .. ": " .. tostring(locks[tostring(tier)] == true) end
        end
    end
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
function Controller:GetDashboardData()
    local function read(fn)
        local ok, value = pcall(fn)
        if ok and type(value) == "number" and value == value and math.abs(value) < math.huge then return value end
        return nil
    end
    local plot = Base.Plot()
    local coins = read(function() return CurrencyCmds.Get(UpgradeTypes.CURRENCY) end)
    local gems = read(function() return CurrencyCmds.Get(Config.UI.GemsCurrency) end)
    if gems and self.InitialGems == nil then self.InitialGems, self.GemsBaselineAt = gems, os.clock() end
    local elapsed = math.max(0, os.clock() - createdAt)
    local measured = self.GemsBaselineAt and os.clock() - self.GemsBaselineAt or 0
    local upgraded, goal, inspected = 0, 0, 0
    for _, item in pairs(self.Stats.UpgradeTracks or {}) do
        upgraded, goal, inspected = upgraded + math.min(item.Current, item.Goal), goal + item.Goal, inspected + 1
    end
    return {Elapsed = elapsed, Coins = coins, Gems = gems,
        GemsPerMinute = gems and measured > 0 and (gems - self.InitialGems) * 60 / measured or 0,
        Level = plot and read(function() return level(plot) end),
        Sales = plot and read(function() local stats = plot:Save("Stats"); return type(stats) == "table" and stats.Sales end),
        UpgradeSummary = inspected > 0 and (upgraded .. "/" .. goal) or nil}
end
function Controller:SetUIHidden(hidden)
    self.UIHidden = hidden == true
    if uiView then
        uiView.Overlay.Visible = not self.UIHidden
        uiView.HideButton.Text = self.UIHidden and "Show GUI" or "Hide GUI"
    end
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
    local retries = recallRetries[plot] or {}
    recallRetries[plot] = retries
    local function uidAmount(uid)
        local record = type(uid) == "string" and (inventory().Lootbox or {})[uid]
        return type(record) == "table" and amount(record) or 0
    end
    local function changed(operation)
        local record = (plot:Save("Booth") or {})[tostring(operation.Index)]
        operation.UidNow = uidAmount(operation.Uid)
        operation.SlotUidNow = type(record) == "table" and record.Uid or nil
        return not record or record.Id ~= operation.Id or record.Uid ~= operation.Uid
            or (operation.UidBefore ~= nil and operation.UidNow > operation.UidBefore)
    end
    for slot, record in pairs(booth) do
        local tier = type(record) == "table" and type(record.Id) == "string" and tonumber(record.Id:match("^MysteryStore Box ([1-5])$"))
        local index = tonumber(slot)
        local retry = index and retries[index]
        if retry and retry.State and retry.State ~= "Busy" and retry.State ~= "Cooldown" then
            if changed(retry) then
                retry.State = "Confirmed"
                if type(record) == "table" and record.Id == retry.Id and record.Uid == retry.Uid then
                    retry = {State = "Cooldown", Id = retry.Id, Uid = retry.Uid, At = os.clock() + Config.Selling.RecallRetrySeconds}
                    retries[index] = retry
                else retries[index], retry = nil, nil end
            end
        end
        local awaiting = retry and retry.State and retry.State ~= "Busy" and retry.State ~= "Cooldown"
        local cooling = retry and type(record) == "table" and retry.Id == record.Id and retry.Uid == record.Uid and os.clock() < retry.At
        if tier and desired[tier] and index and index % 1 == 0 and not cooling and not awaiting then slots[#slots + 1] = {Index = index, Record = record} end
    end
    assert(#slots <= 12, "Неожиданное число слотов стенда")
    if #slots > 0 and leaveStockPad and not leaveStockPad(plot, token) then return end
    for _, entry in ipairs(slots) do
        check(token, plot)
        local fresh = (plot:Save("Booth") or {})[tostring(entry.Index)]
        if fresh and fresh.Id == entry.Record.Id and fresh.Uid == entry.Record.Uid then
            status("Вернуть коробку со стенда: слот " .. entry.Index)
            local operation = {State = "Sent", PlotId = plot.Id, Index = entry.Index, Id = fresh.Id, Uid = fresh.Uid,
                UidBefore = uidAmount(fresh.Uid), At = math.huge}
            retries[entry.Index], Controller.Stats.LastRecall = operation, operation
            Controller.LastOperation = "BX_Recall(" .. entry.Index .. ")"
            local ok, why = request(function()
                local reply = table.pack(Network.Invoke("Plots_Invoke", plot.Id, "BX_Recall", entry.Index))
                operation.Response = tostring(reply[1])
                operation.State = reply[1] == false and "Rejected" or "Awaiting"
                return table.unpack(reply, 1, reply.n)
            end, token, plot)
            if ok == false then
                local after = (plot:Save("Booth") or {})[tostring(entry.Index)]
                local busy = tostring(why):lower():find("a customer is buying that box", 1, true)
                if busy then
                    retries[entry.Index] = {State = "Busy", Id = fresh.Id, Uid = fresh.Uid, At = os.clock() + Config.Selling.RecallRetrySeconds}
                    Controller.Stats.DeferredRecalls = (Controller.Stats.DeferredRecalls or 0) + 1
                    status("Коробку покупают: возврат слота " .. entry.Index .. " отложен")
                elseif after and after.Id == fresh.Id and after.Uid == fresh.Uid then
                    retries[entry.Index] = nil
                    error("Возврат со стенда отклонён: " .. tostring(why))
                else retries[entry.Index] = nil
                end
            else
                local deadline = os.clock() + Config.Selling.RecallConfirmationTimeout
                while not changed(operation) and os.clock() < deadline do
                    if not servingPriority and priorityOrder(plot) then break end
                    pause(0.1, token, plot)
                end
                if changed(operation) then
                    operation.State = "Confirmed"
                    local record = (plot:Save("Booth") or {})[tostring(entry.Index)]
                    retries[entry.Index] = record and record.Id == operation.Id and record.Uid == operation.Uid
                        and {State = "Cooldown", Id = operation.Id, Uid = operation.Uid, At = os.clock() + Config.Selling.RecallRetrySeconds} or nil
                else
                    operation.State = "Uncertain"
                    Controller.Stats.UncertainRecalls = (Controller.Stats.UncertainRecalls or 0) + 1
                    status("Возврат слота " .. entry.Index .. " пока не подтверждён; повтор заблокирован, цикл продолжается")
                end
            end
        end
    end
end
relockWindow = function(token)
    if not saleWindow then return end
    local window = saleWindow
    if Base.Plot() ~= window.Plot or Store.Instance() ~= window.Instance then
        saleWindow = nil
        Controller.Stats.SaleMode = "Changed plot"
        return
    end
    local ok, why = pcall(setSalePolicy, window.Plot, normalSalePolicy(window.Plot), token)
    if not ok then Controller.Stats.RelockError = tostring(why); error(why, 0) end
    saleWindow = nil
    Controller.Stats.RelockError = nil
    Controller.Stats.SaleMode = "Accumulation"
    Controller.Stats.RelockCount = (Controller.Stats.RelockCount or 0) + 1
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
    for _, tier in pairs(type(list) == "table" and list or {}) do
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
    if not payload.FromPoll then
        Controller.Stats.BuyerEvents = (Controller.Stats.BuyerEvents or 0) + 1
        Controller.Stats.LastBuyerEvent = event .. "/" .. tostring(payload.Kind)
        Controller.Stats.LastBuyerPayload = string.format("Id=%s Base=%s Tier=%s Want=%s Boxes=%s Basket=%s",
            tostring(payload.Id), tostring(payload.Base), tostring(payload.Tier), tostring(payload.Want), type(payload.Boxes), type(payload.Basket))
    end
    if payload.Base ~= nil and payload.Base ~= plot.Id then return end
    if event == "MST_Customer" and payload.Kind == "Snapshot" then
        for _, item in pairs(type(payload.List) == "table" and payload.List or {}) do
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
        existing.NextAttempt = 0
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
        orders[key].Ready = orders[key].Ready or (type(payload.WaitUntil) == "number" and payload.WaitUntil > now)
        if not existing or not payload.FromPoll then orders[key].Ends = ends end
    end
    Controller.Stats.BuyerStatus = "Обнаружен заказ: " .. orders[key].Title
    refreshDetails()
end
local function bubbleWant(record)
    local rig = record.Rig
    if not rig or type(rig.FindFirstChild) ~= "function" then return nil end
    local bubble = rig:FindFirstChild("MysteryStoreCustomerWant", true)
    if not bubble or bubble.Enabled ~= true then return nil end
    local icon = bubble:FindFirstChild("Box")
    if not icon or not icon:IsA("ImageLabel") or type(icon.Image) ~= "string" then return nil end
    local types = module("Types/MysteryStore/Boxes")
    for tier = 1, 5 do
        local box = types.Box(tier)
        if box and box.Icon == icon.Image then return tier end
    end
    return nil
end
pollCustomers = function()
    if not Config.BigBuyers.Enabled then return end
    local plot = Base.Plot()
    if not plot or not Store.Instance() then return end
    local customers = Store.Feature("Customers")
    if not customers or type(customers.Ids) ~= "function" or type(customers.Get) ~= "function" then
        Controller.Stats.CustomerPolling = "API unavailable"
        return
    end
    local count = 0
    for _, id in pairs(customers.Ids()) do
        count = count + 1
        if count > 400 then break end
        local record = customers.Get(id)
        if type(record) == "table" and record.Base == plot.Id and type(record.Tier) == "number" and record.Tier >= 4 then
            local key = "customer:" .. tostring(record.Id)
            if record.Sold == true then
                if orders[key] then receiveBuyer("MST_Customer", {Kind = "Leave", Id = record.Id, Base = record.Base, Sold = true, FromPoll = true}) end
            elseif not orders[key] then
                -- Get() omits the original Want: use the actual visible bubble, not a tier guess.
                local want = record.Want or bubbleWant(record)
                if type(want) == "number" then
                    receiveBuyer("MST_Customer", {Kind = "Spawn", Id = record.Id, Base = record.Base, Tier = record.Tier, Want = want, FromPoll = true})
                end
            end
        end
    end
    Controller.Stats.CustomerPolling, Controller.Stats.CustomerPollError = "active", nil
end
priorityOrder = function(plot)
    if not Config.BigBuyers.Enabled then return nil end
    local now, best = serverNow(), nil
    for key, order in pairs(orders) do
        if order.WaitingForStock and canFillOrder and canFillOrder(plot, order) then
            order.NextAttempt, order.WaitingForStock = 0, false
        end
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
moveTo = function(target, token, plot)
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
            if not servingPriority and not Controller.Pending and not Controller.UnresolvedCraft and priorityOrder(plot) then
                humanoid:MoveTo(root.Position)
                error(PRIORITY, 0)
            end
            local delta = root.Position - cf.Position
            local arrival = farmArrival and math.min(Config.Movement.ArrivalDistance, 1) or Config.Movement.ArrivalDistance
            if Vector2.new(delta.X, delta.Z).Magnitude <= arrival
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
leaveStockPad = function(plot, token)
    local feature = Store.Feature("Pad")
    if not feature or type(feature.OnPad) ~= "function" or not feature.OnPad() then return true end
    local landing = Base.ZoneLanding(plot)
    if not landing then
        Controller.Stats.RecallExitReason = "Не найдена точка выхода со StockPad; возврат отложен"
        return false
    end
    status("Выходим со StockPad перед возвратом коробок")
    moveTo(landing, token, plot)
    local off = not feature.OnPad()
    Controller.Stats.RecallExitReason = off and nil or "Персонаж ещё на StockPad; возврат отложен"
    return off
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

local function farmLoop(plot, token, watchers)
    if not Config.Farming.Enabled then return end
    status("Фарм")
    local landing = Base.ZoneLanding(plot)
    assert(landing, "Зона фарма ещё не загружена")
    local zoneRoot = path(model(plot), "BreakArea/BREAK_ZONES")
    assert(zoneRoot, "Не найдены BREAK_ZONES")
    local zones = {}
    for _, item in ipairs(zoneRoot:GetDescendants()) do
        if item:IsA("BasePart") then zones[#zones + 1] = item end
    end
    local function inZone(position, strict)
        for _, zone in ipairs(zones) do
            local delta = zone.CFrame:PointToObjectSpace(position)
            local margin = strict and 0 or 2
            if math.abs(delta.X) <= zone.Size.X / 2 + margin and math.abs(delta.Z) <= zone.Size.Z / 2 + margin
                and math.abs(delta.Y) <= zone.Size.Y / 2 + 15 then return true end
        end
        return false
    end
    farmArrival = true
    local arrived, why = pcall(moveTo, landing, token, plot)
    farmArrival = false
    if not arrived then error(why, 0) end
    local deadline, nextScan, targets = os.clock() + Config.Farming.Duration, 0, {}
    local attackInterval = Config.Farming.AttackInterval / Config.Farming.SpeedMultiplier
    local nextAttack, cursor = os.clock(), 0
    local candidates, changed = {}, false
    local watchedFolder, nextHierarchyScan, nextMenuClose, nextDisplay = nil, 0, 0, 0
    local sweepCredit, lastBudgetAt = nil, os.clock()
    recentTargets = {}
    Controller.Stats.AttackMode = Config.Farming.TargetMode
    Controller.Stats.AttackRate = 1 / attackInterval
    local function remember(object)
        local uid = object:GetAttribute("BreakableUID")
        if uid and candidates[uid] ~= object then candidates[uid], changed = object, true end
    end
    local function watch(folder)
        for _, connection in ipairs(watchers) do connection:Disconnect() end
        for i = #watchers, 1, -1 do watchers[i] = nil end
        watchedFolder = folder
        if folder and folder.DescendantAdded then
            watchers[#watchers + 1] = folder.DescendantAdded:Connect(remember)
        end
        if folder and folder.DescendantRemoving then
            watchers[#watchers + 1] = folder.DescendantRemoving:Connect(function(object)
                local uid = object:GetAttribute("BreakableUID")
                if uid and candidates[uid] == object then candidates[uid], changed = nil, true end
            end)
        end
    end
    while os.clock() < deadline do
        check(token, plot)
        if priorityOrder(plot) then return end
        local farmerRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        syncNativeFarm(farmerRoot ~= nil and inZone(farmerRoot.Position, true), token, plot)
        local now = os.clock()
        if now >= nextMenuClose then
            closeMenusNow()
            nextMenuClose = now + 0.5
        end
        if now >= nextScan then
            -- The game registry catches late UID/record initialization. Folder events
            -- discover newly spawned objects between registry refreshes.
            for _, className in ipairs({"Normal", "Chest"}) do
                for uid, target in pairs(Breakables.AllByInstanceAndClass(className)) do candidates[uid] = target end
            end
            local things = workspace:FindFirstChild("__THINGS")
            local folder = things and things:FindFirstChild("Breakables")
            if folder ~= watchedFolder then watch(folder); nextHierarchyScan = 0 end
            if folder and now >= nextHierarchyScan then
                for _, object in ipairs(folder:GetDescendants()) do remember(object) end
                nextHierarchyScan = now + math.max(0.5, Config.Farming.ScanInterval)
            end
            for uid, target in pairs(candidates) do
                if not target.Parent then candidates[uid] = nil end
            end
            changed, nextScan = true, now + Config.Farming.ScanInterval
            for uid, sentAt in pairs(recentTargets) do
                if now - sentAt > 5 then recentTargets[uid] = nil end
            end
        end
        if changed then
            targets = {}
            for uid, target in pairs(candidates) do
                local part = target.Parent and partOf(target)
                if part and target:GetAttribute("BreakableUID") == uid and inZone(part.Position) then
                    targets[#targets + 1] = {Model = target, Part = part, Uid = uid}
                end
            end
            changed = false
        end
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        local closest, distance, eligible = nil, Config.Farming.MaxTargetDistance, {}
        for _, target in ipairs(targets) do
            local part = target.Model.Parent and target.Part
            local record = part and target.Model:GetAttribute("BreakableUID") == target.Uid and BreakableFrontend.Get(target.Uid)
            local owner = record and record.modifier and record.modifier.Owner or target.Model:GetAttribute("Owner")
            if part and root and record and (type(record.health) ~= "number" or record.health > 0)
                and (owner == nil or owner == player.Name or owner == player.UserId) and inZone(part.Position) then
                local delta = (part.Position - root.Position).Magnitude
                if delta <= Config.Farming.MaxTargetDistance then
                    eligible[#eligible + 1] = target
                    if delta <= distance then closest, distance = target, delta end
                end
            end
        end
        Controller.Stats.Targets = #eligible
        local function attack(chosen)
            check(token, plot)
            local uid = chosen.Uid
            local record = chosen.Model.Parent and chosen.Model:GetAttribute("BreakableUID") == uid and BreakableFrontend.Get(uid)
            local owner = record and record.modifier and record.modifier.Owner or chosen.Model:GetAttribute("Owner")
            if record and (type(record.health) ~= "number" or record.health > 0)
                and (owner == nil or owner == player.Name or owner == player.UserId) then
                recentTargets[uid] = os.clock()
                if Config.Farming.AttackMode == "Remote" then
                    Network.UnreliableFire("Breakables_PlayerDealDamage", uid)
                else Signal.Fire("Shoot_Breakable", chosen.Model) end
                Controller.Stats.AttackAttempts = Controller.Stats.AttackAttempts + 1
            end
        end
        now = os.clock()
        if Config.Farming.TargetMode == "Sweep" then
            if #eligible > 0 then
                -- Reserve a complete pass before sending it: every eligible target
                -- gets a turn in the same resume, without per-target waits/spawns.
                -- Credit is bounded to one full pass or MaxBurst, whichever is larger.
                local capacity = math.max(#eligible, math.floor(Config.Farming.MaxBurst))
                sweepCredit = sweepCredit == nil and #eligible or math.min(capacity, sweepCredit + (now - lastBudgetAt) / attackInterval)
                local rounds = math.min(math.floor(sweepCredit / #eligible), math.max(1, math.floor(Config.Farming.MaxBurst / #eligible)))
                for _ = 1, rounds do
                    sweepCredit = sweepCredit - #eligible
                    for _, target in ipairs(eligible) do attack(target) end
                    Controller.Stats.SweepPasses = (Controller.Stats.SweepPasses or 0) + 1
                end
            else sweepCredit = nil end
            lastBudgetAt = now
        else
            -- Legacy modes preserve their shared budget and round-robin behavior.
            local due = math.min(math.floor(Config.Farming.MaxBurst), math.max(0, math.floor((now - nextAttack) / attackInterval) + 1))
            for _ = 1, due do
                local chosen = closest
                if Config.Farming.TargetMode == "All" and #eligible > 0 then
                    cursor = cursor % #eligible + 1
                    chosen = eligible[cursor]
                end
                if not chosen then break end
                attack(chosen)
            end
            if due > 0 then nextAttack = nextAttack + due * attackInterval end
            if not closest or nextAttack < now - attackInterval * Config.Farming.MaxBurst then nextAttack = now + attackInterval end
        end
        -- Dashboard reads currencies/save data; keep it out of the attack cadence.
        if now >= nextDisplay then
            status(#eligible > 0 and ("Фарм: живых целей " .. #eligible) or "Фарм: нет доступных целей в своей зоне")
            nextDisplay = now + 0.25
        end
        pause(math.min(0.05, attackInterval), token, plot)
    end
    closeMenusNow()
end
local function farm(plot, token)
    local watchers = {}
    local ok, why = pcall(farmLoop, plot, token, watchers)
    for _, connection in ipairs(watchers) do connection:Disconnect() end
    farmArrival = false
    if not ok then error(why, 0) end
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
canFillOrder = function(plot, order)
    for tier, count in pairs(order.Needed) do
        if usableBoxes(tier) + shelfCount(plot, tier) < count then return false end
    end
    return true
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
                Controller.LastOperation = "BX_Merge(tier=" .. tier .. ", output=" .. output .. ")"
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
                        Controller:Stop("Крафт не подтверждён. Скопируй отчёт; повторный запрос заблокирован.", "Automatic")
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
    if bulk then saleWindow = {Plot = plot, Instance = Store.Instance(), Kind = "Bulk"} end
    Controller.Stats.SaleMode = bulk and "Bulk sale" or "Accumulation / normal sale"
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
        relockWindow(token)
        recallHeld(plot, normalSalePolicy(plot), token)
    end
end
local function serveOrder(plot, token)
    if not Config.Selling.Enabled then return false end
    local order = priorityOrder(plot)
    if not order then return false end
    if not canFillOrder(plot, order) or (order.Customer and Config.BigBuyers.WaitForCustomer and not order.Ready) then
        -- Prepare only missing stock. An already available request goes straight to sale.
        local normal = normalSalePolicy(plot)
        setSalePolicy(plot, normal, token)
        recallHeld(plot, normal, token)
        Controller.Stats.BuyerStatus = "Готовим заказ: " .. order.Title
        craft(plot, token, order.Needed)
    end
    if order.State ~= "Pending" or order.Ends <= serverNow() then return true end
    for tier, count in pairs(order.Needed) do
        if usableBoxes(tier) + shelfCount(plot, tier) < count then
            order.NextAttempt = serverNow() + Config.BigBuyers.RetrySeconds
            order.WaitingForStock = true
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
    saleWindow = {Plot = plot, Instance = Store.Instance(), Kind = "Buyer"}
    Controller.Stats.SaleMode = "Buyer: " .. order.Title
    setSalePolicy(plot, desired, token)
    recallHeld(plot, desired, token)
    if order.State ~= "Pending" or order.Ends <= serverNow() then
        relockWindow(token)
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
    relockWindow(token)
    recallHeld(plot, normalSalePolicy(plot), token)
    return true
end
servePriority = function(plot, token)
    servingPriority = true
    local ok, result = pcall(serveOrder, plot, token)
    servingPriority = false
    if not ok then error(result, 0) end
    return result
end

local function upgrades(plot, token, target)
    local moved = false
    local tracks = {}
    Controller.Stats.UpgradeTracks = tracks
    local function inspect(track, goal)
        local id = UpgradeTypes.Id(track)
        local current = UpgradeCmds.GetTier(id)
        assert(type(current) == "number" and current == current and current >= 0, "Неизвестный уровень апгрейда " .. track)
        local coins = CurrencyCmds.Get(UpgradeTypes.CURRENCY)
        local cost = current < goal and UpgradeTypes.Price(track, current + 1) or nil
        local item = {Current = current, Goal = goal, Cost = cost, Coins = coins}
        tracks[track] = item
        return id, current, cost, coins, item
    end
    for _, track in ipairs(Config.Progression.UpgradeOrder) do
        local goal = math.min(target, UpgradeTypes.MaxTier(track), math.floor(Config.Progression.UpgradeCap))
        inspect(track, goal)
    end
    for round = 1, target do
        local blocked = {}
        for _, track in ipairs(Config.Progression.UpgradeOrder) do
            check(token, plot)
            if priorityOrder(plot) then Controller.Stats.UpgradeReason = "Отложено: приоритет покупателя"; return false end
            local goal = math.min(target, UpgradeTypes.MaxTier(track), math.floor(Config.Progression.UpgradeCap))
            local id, current, cost, coins, item = inspect(track, goal)
            if current < math.min(round, goal) then
                if type(cost) ~= "number" or cost ~= cost or cost < 0 or cost == math.huge then
                    item.Reason = "Цена недоступна"
                elseif type(coins) ~= "number" or coins < cost then
                    item.Reason = "Не хватает монет"
                else
                  if not moved then machine(plot, UpgradeTypes.MACHINE, token); moved = true end
                  id, current, cost, coins, item = inspect(track, goal)
                  if current < math.min(round, goal) and type(cost) == "number" and cost == cost and cost >= 0 and cost < math.huge
                    and type(coins) == "number" and coins >= cost then
                    status("Улучшение: " .. track .. " → " .. (current + 1))
                    Controller.LastOperation = "Upgrade(" .. id .. ")"
                    local ok, why = request(function() return UpgradeCmds.Purchase(id) end, token, plot)
                    if ok == false then item.Reason = "Отклонено: " .. tostring(why)
                    else
                        confirmed(function() return UpgradeCmds.GetTier(id) > current end, token, plot)
                        Controller.Stats.UpgradePurchases = (Controller.Stats.UpgradePurchases or 0) + 1
                        id, current, cost, coins, item = inspect(track, goal)
                    end
                  end
                end
                if item.Current < math.min(round, goal) then
                    blocked[#blocked + 1] = track .. ": " .. (item.Reason or "Ожидаем следующий цикл")
                end
            end
        end
        if #blocked > 0 then
            Controller.Stats.UpgradeReason = table.concat(blocked, "; ")
            return false -- Still finish affordable tracks in this round; do not jump to the next one.
        end
    end
    Controller.Stats.UpgradeReason = "Цели выполнены: до " .. target .. " (лимит " .. Config.Progression.UpgradeCap .. ")"
    return true
end

local function decor(plot, token)
    if not Config.Decor.Enabled then return true end
    local total = DecorTypes.PlinthCount(level(plot))
    for slot = 1, total do
        check(token, plot)
        if priorityOrder(plot) then return false end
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
    local atMax = current >= Config.Progression.MaxBaseLevel
    local goalLevel = atMax and math.max(1, Config.Progression.MaxBaseLevel - 1) or current
    local target = math.min(Config.Progression.TargetsBeforeNextLevel[goalLevel] or 0, math.floor(Config.Progression.UpgradeCap))
    local ready = true
    if not Config.Progression.Enabled then Controller.Stats.UpgradeReason = "Progression.Enabled=false"
    elseif not atMax or Config.Progression.UpgradeAtMaxLevel then ready = upgrades(plot, token, target)
    else Controller.Stats.UpgradeReason = "Апгрейды на конечном уровне отключены" end
    local decorated = decor(plot, token)
    if not Config.Progression.Enabled or not ready then return false end
    if Config.Decor.RequireBeforeNextLevel and not decorated then return false end
    if atMax then return true end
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
    return false -- Re-evaluate the final upgrade target after ascending.
end

local function run(token)
    local failures = 0
    while Controller.Enabled and epoch == token and not Controller.Destroyed do
        local ok, err = pcall(function()
            check(token)
            local plot = Base.Plot()
            if not plot then status("Ожидание своего участка"); pause(1, token); return end
            inventory()
            if saleWindow then relockWindow(token) end
            if servePriority(plot, token) then return end
            local policy = normalSalePolicy(plot)
            setSalePolicy(plot, policy, token)
            Controller.Stats.SaleMode = "Accumulation"
            recallHeld(plot, policy, token)
            if servePriority(plot, token) then return end
            status("Проверка прогресса")
            closeMenusNow()
            local goalsReady = progress(plot, token)
            check(token, plot)
            if goalsReady and Config.Progression.Enabled and level(plot) >= Config.Progression.MaxBaseLevel
                and Config.Progression.StopAtMaxLevel then
                Controller:Stop("Достигнут уровень базы " .. level(plot) .. "; цели апгрейдов выполнены", "Automatic")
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
            goalsReady = progress(plot, token)
            if goalsReady and Config.Progression.Enabled and level(plot) >= Config.Progression.MaxBaseLevel
                and Config.Progression.StopAtMaxLevel then
                Controller:Stop("Достигнут уровень базы " .. level(plot) .. "; цели апгрейдов выполнены", "Automatic")
                return
            end
            closeMenusNow()
            pause(Config.Timing.CycleDelay, token, plot)
        end)
        if not ok then
            if saleWindow and Controller.Enabled and not Controller.Pending and token == epoch then
                Controller.Stats.LastSaleError = tostring(err)
                local locked, why = pcall(relockWindow, token)
                if not locked then err = why end
            end
            if tostring(err):find(CANCEL, 1, true) then break end
            if tostring(err) == PRIORITY then
                failures = 0
            else
            failures = failures + 1
            status("Ошибка: " .. tostring(err))
            warn("[LocalScriptrbx] " .. tostring(err))
            if failures >= 3 then Controller:Stop("Остановлено после 3 ошибок: " .. tostring(err), "Automatic"); break end
            task.wait(2)
            end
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
    if pollCustomers then
        local ok, err = pcall(pollCustomers)
        if not ok then self.Stats.CustomerPollError = tostring(err) end
    end
    repaint()
    task.spawn(run, epoch)
    return true
end
function Controller:Destroy()
    self:Stop("Выгружено")
    self.Destroyed = true
    for _, connection in ipairs(connections) do connection:Disconnect() end
    if gui then gui:Destroy(); gui = nil; statusLabel = nil; detailLabel = nil; button = nil end
    uiView, updateDashboard = nil, nil
end

if Config.UI.Enabled then
    gui = Instance.new("ScreenGui")
    gui.Name = "LocalScriptrbx"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 100
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local parent = player:WaitForChild("PlayerGui", 10)
    assert(parent, "PlayerGui unavailable")
    gui.Parent = parent

    local overlay = Instance.new("Frame")
    overlay.Name = "Dashboard"
    overlay.Size = UDim2.fromScale(1, 1)
    overlay.BackgroundColor3 = Color3.fromRGB(9, 9, 9)
    overlay.BorderSizePixel = 0
    overlay.Parent = gui
    local content = Instance.new("Frame")
    content.Name = "Statistics"
    content.AnchorPoint = Vector2.new(0.5, 0.5)
    content.Position = UDim2.fromScale(0.5, 0.45)
    content.Size = UDim2.new(0.92, 0, 0, 250)
    content.BackgroundTransparency = 1
    content.Parent = overlay
    local width = Instance.new("UISizeConstraint")
    width.MaxSize = Vector2.new(1100, 250)
    width.Parent = content
    local function label(name, y, height, size)
        local item = Instance.new("TextLabel")
        item.Name = name
        item.Size = UDim2.new(1, 0, 0, height)
        item.Position = UDim2.fromOffset(0, y)
        item.BackgroundTransparency = 1
        item.TextColor3 = Color3.new(1, 1, 1)
        item.Font = Enum.Font.GothamBold
        item.TextSize = size
        item.TextScaled = true
        item.TextWrapped = true
        item.Parent = content
        local bounds = Instance.new("UITextSizeConstraint")
        bounds.MinTextSize, bounds.MaxTextSize = 10, size
        bounds.Parent = item
        return item
    end
    local function divider(y)
        local line = Instance.new("Frame")
        line.Name = "Divider"
        line.Size = UDim2.new(1, 0, 0, 3)
        line.Position = UDim2.fromOffset(0, y)
        line.BackgroundColor3 = Color3.new(1, 1, 1)
        line.BorderSizePixel = 0
        line.Parent = content
    end
    statusLabel = label("Status", 0, 48, 34)
    divider(55)
    local timer = label("Timer", 66, 38, 30)
    divider(115)
    local wallet = label("Wallet", 129, 32, 25)
    local progressLabel = label("Progress", 171, 32, 25)
    local credit = label("Credit", 212, 30, 24)
    credit.Text = "Made By Renuwar"
    credit.TextColor3 = Color3.fromRGB(174, 174, 174)
    local version = label("Version", 246, 20, 12)
    version.TextColor3 = Color3.fromRGB(120, 120, 120)
    local function control(name, text, x)
        local item = Instance.new("TextButton")
        item.Name = name
        item.AnchorPoint = Vector2.new(0, 1)
        item.Position = UDim2.new(0, x, 1, -20)
        item.Size = UDim2.fromOffset(120, 42)
        item.BackgroundColor3 = Color3.fromRGB(9, 9, 9)
        item.BorderColor3 = Color3.fromRGB(24, 24, 24)
        item.BorderSizePixel = 1
        item.TextColor3 = Color3.new(1, 1, 1)
        item.Font = Enum.Font.GothamBold
        item.TextSize = 16
        item.Text = text
        item.ZIndex = 5
        item.Parent = gui
        return item
    end
    local hide = control("HideGUI", "Hide GUI", 0)
    button = control("StartStop", "Start", 130)
    local report = control("CopyReport", "Copy report", 260)
    uiView = {Overlay = overlay, HideButton = hide}
    connections[#connections + 1] = hide.Activated:Connect(function() Controller:SetUIHidden(not Controller.UIHidden) end)
    connections[#connections + 1] = button.Activated:Connect(function()
        if Controller.Enabled then Controller:Stop("Остановлено", "Manual") else Controller:Start() end
    end)
    connections[#connections + 1] = report.Activated:Connect(function() Controller:CopyReport() end)
    local function short(value)
        if type(value) ~= "number" then return "--" end
        local magnitude = math.abs(value)
        for _, suffix in ipairs({{1e12, "T"}, {1e9, "B"}, {1e6, "M"}, {1e3, "K"}}) do
            if magnitude >= suffix[1] then return string.format("%.2f%s", value / suffix[1], suffix[2]) end
        end
        return string.format("%.0f", value)
    end
    updateDashboard = function()
        local data = Controller:GetDashboardData()
        local elapsed = math.floor(data.Elapsed)
        timer.Text = string.format("%02d:%02d:%02d", math.floor(elapsed / 3600), math.floor(elapsed / 60) % 60, elapsed % 60)
        wallet.Text = "Coins: " .. short(data.Coins) .. " | Gems: " .. short(data.Gems) .. " | Gems/Min: " .. short(data.GemsPerMinute)
        progressLabel.Text = "Level: " .. tostring(data.Level or "--") .. " | Sales: " .. short(data.Sales)
            .. (data.UpgradeSummary and " | Upgrades: " .. data.UpgradeSummary or "")
        version.Text = "v" .. VERSION .. " | Sale visits: " .. (Controller.Stats.SaleCycles or 0) .. " | Bulk: " .. (Controller.Stats.BulkSaleCycles or 0)
            .. " | Upgrade cap: " .. Config.Progression.UpgradeCap .. " | " .. (Controller.Stats.SaleMode or "Idle")
    end
    Controller:SetUIHidden(false)
    repaint()
    status("Ready. Press Start")
    task.spawn(function()
        while not Controller.Destroyed do
            pcall(updateDashboard)
            task.wait(0.25)
        end
    end)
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
    task.spawn(function()
        while not Controller.Destroyed do
            local polled, err = pcall(pollCustomers)
            if not polled then Controller.Stats.CustomerPollError = tostring(err) end
            task.wait(Config.BigBuyers.PollInterval)
        end
    end)
end
if Config.Enabled then Controller:Start() end
return Controller
