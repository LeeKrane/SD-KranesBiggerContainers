local migrate = require("migrate")

local okC, cfg = pcall(require, "config")
if not okC or type(cfg) ~= "table" then
    migrate.log("config.lua broken, using defaults: " .. tostring(cfg))
    cfg = {}
end
local verbose = cfg.debug == true

local st = { added = {} }
local stopped = false
local seen = {}

local pawns = {}
local jig
pcall(NotifyOnNewObject, "/Game/Blueprints/BP_PlayerCharacter.BP_PlayerCharacter_C", function(o)
    pawns[#pawns + 1] = o
end)

local watch = pcall(NotifyOnNewObject, "/Game/JigSInventory/Jigsaw/Components/BP_JigComponent.BP_JigComponent_C", function(o)
    st.added[#st.added + 1] = o
end)

if not pcall(RegisterLoadMapPreHook, function()
    st, pawns, jig = { added = {} }, {}, nil
end) then
    migrate.log("load-map hook unavailable, loading another save can crash")
end

LoopAsync(250, function()
    ExecuteInGameThread(function()
        if stopped then return end
        if #pawns > 0 and not jig then
            local ok, c = pcall(function()
                local c = StaticFindObject("/Game/JigSInventory/Jigsaw/Components/BP_JigComponent.BP_JigComponent_C")
                return c and c:IsValid() and c or nil
            end)
            if ok and c then jig = c else pawns = {} end
        end
        local ok, r = pcall(migrate.step, { state = st, watch = watch, pawns = pawns, jig = jig, debug = verbose })
        if not ok then
            local m = tostring(r)
            if not seen[m] then seen[m] = true; migrate.log("error: " .. m) end
        elseif r == "stop" then stopped = true; migrate.log("migration stopped: restart the game and restore your save") end
    end)
    return stopped
end)

migrate.log("loaded, new-component watch " .. (watch and "on" or "off") .. (verbose and ", debug logging on" or ""))
