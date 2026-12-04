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

-- This URL is usable without a token only if the repository is public.
-- For a private repository use the standalone.luau file instead.
local url = "https://raw.githubusercontent.com/zaharyakhno12-rgb/LocalScriptrbx/main/main.luau?v=0.1.9&t=" .. tostring(os.time())
local ok, source = pcall(function() return game:HttpGet(url) end)
assert(ok and type(source) == "string" and source:find("-- LocalScriptrbx", 1, true),
    "Could not load main.luau. For a private repo use standalone.luau. " .. tostring(ok and "Unexpected response" or source))
local major, minor, patch = source:match('local VERSION = "(%d+)%.(%d+)%.(%d+)"')
local sourceVersion = major and tonumber(major) * 1000000 + tonumber(minor) * 1000 + tonumber(patch)
assert(sourceVersion and sourceVersion >= 1009, "An old main.luau was returned. Reload the latest loader or use standalone.luau.")
local run, compileError = loadstring(source)
assert(run, compileError)
return run()
