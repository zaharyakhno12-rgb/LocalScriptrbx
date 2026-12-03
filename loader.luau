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

-- This URL is usable without a token only if the repository is public.
-- For a private repository use the standalone.luau file instead.
local url = "https://raw.githubusercontent.com/zaharyakhno12-rgb/LocalScriptrbx/main/main.luau?v=0.1.4"
local ok, source = pcall(function() return game:HttpGet(url) end)
assert(ok and type(source) == "string" and source:find("-- LocalScriptrbx", 1, true),
    "Could not load main.luau. For a private repo use standalone.luau. " .. tostring(ok and "Unexpected response" or source))
local run, compileError = loadstring(source)
assert(run, compileError)
return run()
