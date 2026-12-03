-- LocalScriptrbx v0.1.2: change these settings before running.
getgenv().Config = {
    Enabled = false, -- true: start immediately; false: use the UI button
    Farming = {
        Enabled = true,
        AttackMode = "Remote", -- "Remote": known damage remote; "Signal": game input handler
        TargetMode = "All", -- "All": round-robin; "Nearest": one nearest target
        SpeedMultiplier = 10, -- multiplies the total client request rate, not damage
        MaxBurst = 8, -- bounded catch-up after slow frames
        Duration = 60, -- seconds in the farming area
        AttackInterval = 0.125, -- base rate 8/sec; with multiplier10: target total80/sec
        ScanInterval = 1,
        MaxTargetDistance = 35,
    },
    Crafting = {
        Enabled = true,
        BasicReserve = 20, -- total Basic boxes to keep
        ReserveByTier = {}, -- optional: {[2] = 5, [3] = 2}
        MaxPerRequest = 1000, -- client batch cap; server may reject a lower limit
        MaxRequestsPerCycle = 20,
        ConfirmationTimeout = 20, -- wait for inventory updates after each craft
    },
    Selling = {Enabled = true, Duration = 30},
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


-- LocalScriptrbx v0.1.2 -- client controller, no bundled game source.
-- Legacy loader marker: LocalScriptrbx v0.1.0
local VERSION = "0.1.2"
local env = type(getgenv) == "function" and getgenv() or _G
local old = env.LocalScriptrbx
if old then
    if old.Pending then error("A previous server request is still pending. Wait before reloading.") end
    if old.UnresolvedCraft and type(old.RecheckCraft) == "function" then old:RecheckCraft() end
    if old.UnresolvedCraft then error("An earlier craft has not been reconciled. Use LocalScriptrbx:CopyReport() before reloading.") end
    old:Destroy()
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
    Farming = {Enabled = true, Duration = 60, AttackMode = "Remote", TargetMode = "All", SpeedMultiplier = 10,
        MaxBurst = 8, AttackInterval = 0.125, ScanInterval = 1, MaxTargetDistance = 35},
    Crafting = {Enabled = true, BasicReserve = 20, ReserveByTier = {}, MaxPerRequest = 1000, MaxRequestsPerCycle = 20, ConfirmationTimeout = 20},
    Selling = {Enabled = true, Duration = 30},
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
bounded(Config.Farming.SpeedMultiplier, 1, 10, "Farming.SpeedMultiplier")
bounded(Config.Farming.MaxBurst, 1, 16, "Farming.MaxBurst")
bounded(Config.Farming.ScanInterval, 0.2, 30, "Farming.ScanInterval")
bounded(Config.Farming.MaxTargetDistance, 1, 200, "Farming.MaxTargetDistance")
bounded(Config.Crafting.BasicReserve, 0, 1e12, "Crafting.BasicReserve")
bounded(Config.Crafting.MaxPerRequest, 1, 1000, "Crafting.MaxPerRequest")
bounded(Config.Crafting.MaxRequestsPerCycle, 1, 100, "Crafting.MaxRequestsPerCycle")
bounded(Config.Crafting.ConfirmationTimeout, 1, 120, "Crafting.ConfirmationTimeout")
bounded(Config.Selling.Duration, 0, 3600, "Selling.Duration")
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
local Base = module("Client/MysteryStoreCmds").Feature("Base")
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
        detailLabel.Text = string.format("База: %s · цели: %d · атаки: %d · урон: %d\n%s",
            tostring(s.BaseLevel or "?"), s.Targets, s.AttackAttempts, s.DamageConfirmations, s.CraftReason)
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
            if part and root then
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

local function craft(plot, token)
    if not Config.Crafting.Enabled then Controller.Stats.CraftReason = "Крафт выключен"; return end
    status("Крафт коробок")
    local moved, calls, produced = false, 0, 0
    local _, basicCount = boxes(1)
    local basicReserve = Config.Crafting.ReserveByTier[1] or Config.Crafting.BasicReserve
    Controller.Stats.CraftReason = string.format("Крафт: Basic %d, резерв %d", basicCount, math.ceil(basicReserve))
    refreshDetails()
    for tier = 1, 4 do
        while calls < Config.Crafting.MaxRequestsPerCycle do
            check(token, plot)
            local ratio = Recipes.Ratio(tier)
            if type(ratio) ~= "number" or ratio ~= ratio or ratio < 1 or ratio == math.huge then break end
            ratio = math.floor(ratio)
            local records, total = boxes(tier)
            local reserve = Config.Crafting.ReserveByTier[tier]
            if reserve == nil then reserve = tier == 1 and Config.Crafting.BasicReserve or 0 end
            local budget = math.max(0, total - math.ceil(reserve))
            local chosen, output
            for _, record in ipairs(records) do
                local count = math.min(math.floor(math.min(record.amount, budget) / ratio), math.floor(Config.Crafting.MaxPerRequest))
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
local function sell(plot, token)
    if not Config.Selling.Enabled then return end
    status("Продажа / пополнение стенда")
    local pad = path(model(plot), "StockPad")
    assert(pad, "Не найден StockPad; путь продажи требует проверки")
    moveTo(pad, token, plot)
    pause(Config.Selling.Duration, token, plot)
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
            craft(plot, token)
            sell(plot, token)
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
    if self.UnresolvedCraft and not resolveCraft() then
        status("Предыдущий крафт не подтверждён. Скопируй отчёт; повтор не отправлен.")
        return false
    end
    if worker then status("Предыдущий цикл завершается; нажми ВКЛ ещё раз"); return false end
    self.Enabled = true
    epoch = epoch + 1
    worker = true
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
    frame.Size = UDim2.fromOffset(340, 245)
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
    detailLabel.Size = UDim2.new(1, -24, 0, 58)
    detailLabel.Position = UDim2.fromOffset(12, 94)
    detailLabel.BackgroundTransparency = 1
    detailLabel.TextColor3 = Color3.fromRGB(160, 185, 210)
    detailLabel.Font = Enum.Font.Gotham
    detailLabel.TextSize = 12
    detailLabel.TextWrapped = true
    detailLabel.Parent = frame
    button = Instance.new("TextButton")
    button.Size = UDim2.new(1, -24, 0, 36)
    button.Position = UDim2.fromOffset(12, 158)
    button.Font = Enum.Font.GothamBold
    button.TextSize = 15
    button.TextColor3 = Color3.new(1, 1, 1)
    button.Parent = frame
    local buttonCorner = Instance.new("UICorner")
    buttonCorner.Parent = button
    local reportButton = Instance.new("TextButton")
    reportButton.Size = UDim2.new(1, -24, 0, 30)
    reportButton.Position = UDim2.fromOffset(12, 201)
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

if Config.Enabled then Controller:Start() end
return Controller
