local M = require("migrate")

local N = {
    cols = "Columns_1", rows = "Rows_2", ruid = "ReplicationUID_3", items = "ContainerItems_4", slots = "ContainerSlots_5",
    uid = "UniqueServerID_6", slot = "SlotIndex_7", isc = "IsContainer_8", sub = "SubContainers_9", subuid = "UniqueID_10",
    host = "HostingUID_11", info = "ItemInfo_12", id = "ItemID_13", rot = "Rotated_14",
}

local TARGETS = {
    DA_AmmoTin = { 10, 10 }, DA_LargeToolbox = { 10, 10 }, DA_LunchBox = { 10, 10 },
    DA_MedBag = { 10, 10 }, DA_MilitarySecureContainer = { 10, 20 }, DA_WeaponsCase = { 10, 20 },
}
local VANILLA = {
    DA_AmmoTin = { 6, 5 }, DA_LargeToolbox = { 7, 5 }, DA_LunchBox = { 6, 4 },
    DA_MedBag = { 6, 7 }, DA_MilitarySecureContainer = { 6, 3 }, DA_WeaponsCase = { 10, 4 },
}

local fails = 0
local function check(cond, msg)
    if not cond then fails = fails + 1; print("FAIL " .. msg) end
end

local function guid(i) return { A = i, B = 0, C = 0, D = 0 } end
local function key(g) return g.A .. ":" .. g.B .. ":" .. g.C .. ":" .. g.D end

local function item(uid, col, row, c, o)
    o = o or {}
    local it = { [N.uid] = guid(uid), [N.slot] = col + row * c, [N.isc] = o.da ~= nil, [N.sub] = {}, [N.rot] = o.rot or false, w = o.w or 1, h = o.h or 1, col = col, row = row }
    if o.da then
        it[N.sub][1] = { [N.subuid] = guid(o.sub) }
        local dims = o.dims or TARGETS[o.da]
        local id = { ContainerDimensions = { { X = dims[1], Y = dims[2] } } }
        if not o.noname then id.GetFullName = function() return "JigsawItem_DataAsset_C /Game/Items/" .. o.da .. "." .. o.da end end
        it[N.info] = { [N.id] = id }
    end
    return it
end

local function grid(id, c, r, items)
    local slots = {}
    for i = 1, c * r do slots[i] = { [N.host] = guid(0) } end
    for _, it in ipairs(items) do
        for dy = 0, it.h - 1 do
            for dx = 0, it.w - 1 do slots[(it.row + dy) * c + it.col + dx + 1][N.host] = guid(it[N.uid].A) end
        end
    end
    return { [N.cols] = c, [N.rows] = r, [N.ruid] = guid(id), [N.items] = items, [N.slots] = slots }
end

local function component(grids, o)
    o = o or {}
    local owner = {
        IsValid = function() return true end,
        GetFullName = function() return (o.owner or "BP_PlayerCharacter_C") .. " /Game/Maps/Level.Level:PersistentLevel.Owner_0" end,
        HasAuthority = function() return o.auth ~= false end,
    }
    nextAddr = (nextAddr or 0) + 1
    local addr = nextAddr
    local cp = { MainJigContainers = grids, expands = 0, moves = {}, owner = owner, IsValid = function(self) return not self.gone end, GetOwner = function() return owner end, GetAddress = function() return addr end }
    function cp:HandleClientMoveItemToIndex(u, g, idx, rot)
        self.moves[#self.moves + 1] = u.A .. ">" .. g.A .. ":" .. idx .. ":" .. tostring(rot)
    end
    function cp:ServerFuncExpandContainer(g, ac, ar)
        self.expands = self.expands + 1
        for j, c in ipairs(self.MainJigContainers) do
            if key(c[N.ruid]) == key(g) then
                c[N.cols], c[N.rows] = c[N.cols] + ac, c[N.rows] + ar
                local s = {}
                for i = 1, c[N.cols] * c[N.rows] do s[i] = { [N.host] = guid(0) } end
                c[N.slots] = s
                for _, it in ipairs(c[N.items]) do it[N.slot] = it[N.slot] + ac end
                if o.scramble then
                    local r = c[N.items]
                    for a = 1, #r // 2 do r[a], r[#r - a + 1] = r[#r - a + 1], r[a] end
                end
                if o.reorder then table.remove(self.MainJigContainers, j); table.insert(self.MainJigContainers, c) end
                return
            end
        end
    end
    return cp
end

local function run(cp, debug)
    local logs = {}
    local result = M.run({
        find_all = function() return { cp } end,
        names = function() return N end,
        log = function(m) logs[#logs + 1] = m end,
        state = {},
        debug = debug,
    })
    return result, table.concat(logs, "\n")
end

local function verify(name, g, nc, nr)
    check(g[N.cols] == nc and g[N.rows] == nr, name .. " dims")
    check(#g[N.slots] == nc * nr, name .. " cell count")
    local want = 0
    for _, it in ipairs(g[N.items]) do
        check(it[N.slot] == it.col + it.row * nc, name .. " slot of item " .. it[N.uid].A)
        for dy = 0, it.h - 1 do
            for dx = 0, it.w - 1 do
                want = want + 1
                local h = g[N.slots][(it.row + dy) * nc + it.col + dx + 1][N.host]
                check(h.A == it[N.uid].A, name .. " host of item " .. it[N.uid].A)
            end
        end
    end
    local nonzero = 0
    for _, s in ipairs(g[N.slots]) do if s[N.host].A ~= 0 then nonzero = nonzero + 1 end end
    check(nonzero == want, name .. " nonzero hosts " .. nonzero .. " vs " .. want)
end

local function main(carriers) return grid(1, 4, 4, carriers) end

do
    local tin = grid(2, 6, 5, { item(20, 4, 3, 6, { w = 2, h = 2, rot = true }), item(21, 0, 0, 6) })
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin })
    local r, log = run(cp)
    check(r == nil and cp.expands == 1, "a result")
    local mv = table.concat(cp.moves, " ")
    check(mv:find("20>2:34:true", 1, true) and mv:find("21>2:0:false", 1, true), "a window told about moves " .. mv)
    check(tin[N.items][1][N.slot] == 34, "a slot 34")
    verify("a", tin, 10, 10)
    check(log:find("migrate DA_AmmoTin ok 6x5 -> 10x10 items=2 owner=BP_PlayerCharacter_C grid=2:0:0:0", 1, true), "a log")
    check(log:find("scan: 1 components, 1 tracked containers", 1, true), "a scan log")
end

do
    local case = grid(2, 10, 4, { item(20, 8, 2, 10, { w = 2, h = 2 }), item(21, 0, 3, 10) })
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_WeaponsCase", sub = 2 }) }), case })
    run(cp)
    verify("b", case, 10, 20)
end

do
    local tin = grid(3, 6, 5, { item(30, 2, 2, 6, { w = 2, h = 1 }) })
    local med = grid(2, 6, 7, { item(20, 1, 1, 6, { da = "DA_AmmoTin", sub = 3 }), item(21, 5, 6, 6) })
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_MedBag", sub = 2 }) }), med, tin })
    local r = run(cp)
    check(r == nil and cp.expands == 2, "c expands")
    verify("c med", med, 10, 10)
    verify("c tin", tin, 10, 10)
end

do
    local tin = grid(2, 6, 5, { item(20, 4, 3, 6, { w = 2, h = 2 }) })
    local lunch = grid(3, 6, 4, { item(30, 3, 2, 6, { w = 3, h = 2 }), item(31, 0, 0, 6) })
    local cp = component({
        main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }), item(11, 1, 0, 4, { da = "DA_LunchBox", sub = 3 }) }),
        tin, lunch,
    }, { reorder = true })
    local r, log = run(cp, true)
    check(r == nil and cp.expands == 2, "d result " .. tostring(r) .. " expands " .. cp.expands)
    verify("d tin", tin, 10, 10)
    verify("d lunch", lunch, 10, 10)
    check(log:find("debug: order changed in BP_PlayerCharacter_C", 1, true), "d order log")
end

do
    local tin = grid(2, 6, 5, { item(20, 4, 3, 6, { w = 2, h = 2 }) })
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin })
    local st, logs = {}, {}
    local opts = {
        find_all = function() return { cp } end,
        names = function() return N end, log = function(m) logs[#logs + 1] = m end, state = st,
    }
    M.run(opts)
    local n = cp.expands
    M.run(opts)
    M.run({ find_all = opts.find_all, names = opts.names, log = opts.log, state = {} })
    check(n == 1 and cp.expands == 1, "e no second expand")
    verify("e", tin, 10, 10)
end

do
    local tin = grid(2, 6, 5, { item(20, 4, 3, 6, { w = 2, h = 2 }) })
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2, dims = VANILLA.DA_AmmoTin }) }), tin })
    local _, log = run(cp)
    check(cp.expands == 0 and tin[N.cols] == 6, "f untouched")
    check(log:find("pak not loaded for DA_AmmoTin, left unchanged", 1, true), "f log")
end

do
    local tin = grid(2, 8, 8, {})
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin })
    local _, log = run(cp)
    check(cp.expands == 0 and tin[N.cols] == 8, "g untouched")
    check(log:find("skip DA_AmmoTin 8x8", 1, true), "g log")
end

do
    local tin = grid(2, 6, 5, {})
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin }, { auth = false })
    run(cp)
    check(cp.expands == 0 and tin[N.cols] == 6, "h untouched")
end

do
    local tin = grid(2, 6, 5, { item(20, 4, 3, 6, { w = 2, h = 2 }) })
    local filler = grid(3, 4, 4, {})
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin, filler }, { reorder = true, owner = "BP_Storage_C" })
    local r, log = run(cp, true)
    check(r == nil and cp.expands == 1, "i no stop " .. tostring(r))
    verify("i", tin, 10, 10)
    check(log:find("debug: order changed in BP_Storage_C", 1, true), "i order log")
end

do
    local tin = grid(2, 6, 5, {})
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2, noname = true }) }), tin })
    local _, log = run(cp)
    check(cp.expands == 0 and tin[N.cols] == 6, "j untouched")
    check(log:find("item data asset unreadable:", 1, true), "j log")
end

do
    local tin = grid(2, 6, 5, {})
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2, dims = { 3, 3 } }) }), tin })
    local _, log = run(cp)
    check(cp.expands == 0 and tin[N.cols] == 6, "k untouched")
    check(log:find("unexpected dimensions for DA_AmmoTin: 3x3", 1, true), "k log")
end

do
    local tin = grid(2, 6, 5, { item(20, 4, 3, 6), item(21, 0, 0, 6) })
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin }, { scramble = true })
    local r, log = run(cp)
    check(r == "stop", "l stop")
    check(log:find("FAILED item order changed by expand", 1, true), "l log")
    for _, it in ipairs(tin[N.items]) do check(it[N.slot] == it.col + it.row * 6 + 4, "l slot unwritten " .. it[N.uid].A) end
end

do
    local tin = grid(2, 6, 5, { item(20, 4, 3, 6) })
    local med = grid(3, 10, 10, {})
    local carriers = { item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }), item(11, 1, 0, 4, { da = "DA_MedBag", sub = 3 }) }
    local calls = 0
    for _, it in ipairs(carriers) do
        local id = it[N.info][N.id]
        local f = id.GetFullName
        id.GetFullName = function(...) calls = calls + 1; return f(...) end
    end
    local cp = component({ main(carriers), tin, med })
    local opts = { find_all = function() return { cp } end, names = function() return N end, log = function() end, state = {} }
    M.run(opts)
    check(cp.expands == 1 and calls == 2, "m first pass " .. cp.expands .. " " .. calls)
    M.run(opts)
    check(calls == 2, "m done grids not read again " .. calls)
    local again = grid(2, 6, 5, { item(20, 4, 3, 6) })
    cp.MainJigContainers[2] = again
    M.run(opts)
    check(cp.expands == 2 and calls == 2, "m reverted grid migrates again " .. cp.expands .. " " .. calls)
    verify("m", again, 10, 10)
end

do
    local tin = grid(2, 6, 5, { item(20, 4, 3, 6) })
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin })
    local reads = 0
    local f = cp.owner.GetFullName
    cp.owner.GetFullName = function(...) reads = reads + 1; return f(...) end
    local opts = { find_all = function() return { cp } end, names = function() return N end, log = function() end, state = {} }
    M.run(opts)
    local first = reads
    M.run(opts)
    check(first > 0 and reads == first, "n unchanged component not walked again " .. first .. " " .. reads)
    local tin2 = grid(3, 6, 5, {})
    table.insert(cp.MainJigContainers[1][N.items], item(11, 1, 0, 4, { da = "DA_AmmoTin", sub = 3 }))
    table.insert(cp.MainJigContainers, tin2)
    M.run(opts)
    check(reads > first and tin2[N.cols] == 10, "n added grid walked and migrated")
end

do
    local comps = {}
    for i = 1, 5 do comps[i] = component({ main({}) }) end
    local finds, visited = 0, {}
    for _, cp in ipairs(comps) do
        local g = cp.GetOwner
        cp.GetOwner = function(self) visited[self] = (visited[self] or 0) + 1; return g(self) end
    end
    local now = 0
    local st = { added = {} }
    local opts = {
        find_all = function() finds = finds + 1; return { table.unpack(comps) } end,
        names = function() return N end, log = function() end, state = st,
        budget = 2, interval = 15, full = 300, watch = true,
    }
    local function step() opts.now = now; return M.step(opts) end
    step(); step(); step()
    check(finds == 1, "o one snapshot per cycle " .. finds)
    local all = true
    for _, cp in ipairs(comps) do if visited[cp] ~= 1 then all = false end end
    check(all, "o every component visited once per cycle")
    local late = component({ main({}) })
    st.added[#st.added + 1] = late
    step()
    check(finds == 1, "o no new cycle before interval")
    now = 15
    step(); step(); step()
    check(finds == 1, "o watched cycles reuse the known list " .. finds)
    check(late.owner ~= nil and late:IsValid(), "o late component exists")
    comps[2].gone = true
    now = 30
    step(); step(); step()
    now = 400
    step()
    check(finds == 2, "o full refresh after full interval " .. finds)
    local st2 = { added = {} }
    local finds2 = 0
    local o2 = { find_all = function() finds2 = finds2 + 1; return {} end, names = function() return N end, log = function() end, state = st2, budget = 2, interval = 15, full = 300, watch = false }
    o2.now = 0; M.step(o2); o2.now = 15; M.step(o2)
    check(finds2 == 2, "o without a watch every cycle takes a snapshot " .. finds2)
    local tin = grid(2, 6, 5, {})
    local cpp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin })
    local logs3 = {}
    local o3 = { find_all = function() return { cpp } end, names = function() return N end, log = function(m) logs3[#logs3 + 1] = m end, state = { added = {} }, budget = 5, interval = 15, full = 300, watch = true }
    o3.now = 0
    local okS, e = pcall(M.step, o3)
    o3.now = 15
    local okS2, e2 = pcall(M.step, o3)
    check(okS and okS2, "o tracked cycles run twice " .. tostring(e) .. " " .. tostring(e2))
    check(table.concat(logs3, "\n"):find("scan: 1 components, 1 tracked containers", 1, true), "o scan summary logged " .. table.concat(logs3, " | "))
end

do
    local t1, t2 = grid(2, 6, 5, {}), grid(3, 6, 5, {})
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }), item(11, 1, 0, 4, { da = "DA_AmmoTin", sub = 3 }) }), t1, t2 })
    local o = { find_all = function() return { cp } end, names = function() return N end, log = function() end, state = { added = {} }, budget = 50, interval = 15, full = 300, watch = true, now = 0 }
    M.step(o)
    check(cp.expands == 1, "p one migration per step " .. cp.expands)
    M.step(o)
    check(cp.expands == 2 and t1[N.cols] == 10 and t2[N.cols] == 10, "p next step migrates the rest " .. cp.expands)
    M.step(o)
    check(cp.expands == 2, "p nothing left " .. cp.expands)
end

do
    local tin = grid(2, 6, 5, {})
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }) })
    cp.IsValid = cp.IsValid or function() return true end
    local pawn = { IsValid = function() return true end, GetComponentByClass = function(self, cls) return cp end }
    local o = { find_all = function() return {} end, names = function() return N end, log = function() end, state = { added = {} }, interval = 15, full = 300, watch = true, pawns = { pawn }, jig = "cls" }
    local function at(t) o.now = t; M.step(o) end
    at(0)
    at(1); table.insert(cp.MainJigContainers, tin)
    at(2)
    check(cp.expands == 0, "q no migration while data still changes " .. cp.expands)
    at(4)
    check(cp.expands == 1 and tin[N.cols] == 10, "q pawn inventory migrated once stable " .. cp.expands)
    for t = 5, 8 do at(t) end
    table.insert(cp.MainJigContainers[1][N.items], item(12, 2, 0, 4, { da = "DA_AmmoTin", sub = 4 }))
    table.insert(cp.MainJigContainers, grid(4, 6, 5, {}))
    for t = 9, 20 do at(t) end
    check(cp.expands == 2, "q tin picked up within 120 s migrates early " .. cp.expands)
    local tin2 = grid(3, 6, 5, {})
    table.insert(cp.MainJigContainers[1][N.items], item(11, 1, 0, 4, { da = "DA_AmmoTin", sub = 3 }))
    table.insert(cp.MainJigContainers, tin2)
    for t = 200, 206 do at(t) end
    check(cp.expands == 2, "q pawn dropped after 120 s " .. cp.expands)
end

do
    local tin = grid(2, 6, 5, { item(20, 4, 3, 6, { w = 2, h = 2 }), item(21, 0, 0, 6) })
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin })
    local o = { find_all = function() return { cp } end, names = function() return N end, log = function() end, state = { added = {} }, interval = 15, drain_ms = 0 }
    o.now = 0; M.step(o)
    check(cp.expands == 1 and #cp.moves == 0, "r window moves deferred " .. #cp.moves)
    tin[N.items][2][N.slot] = 5
    o.now = 1; M.step(o)
    check(#cp.moves == 1 and cp.moves[1] == "20>2:34:false", "r one move per step " .. table.concat(cp.moves, " "))
    o.now = 2; M.step(o)
    check(cp.moves[2] == "21>2:5:false", "r move uses live slot " .. table.concat(cp.moves, " "))
    for t = 3, 8 do o.now = t; M.step(o) end
    check(#cp.moves == 4, "r two passes then done " .. #cp.moves)
end

do
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }), item(11, 1, 0, 4, { da = "DA_AmmoTin", sub = 3 }) }), grid(2, 6, 5, {}), grid(3, 6, 5, {}) })
    cp.IsValid = cp.IsValid or function() return true end
    local pawn = { IsValid = function() return true end, GetComponentByClass = function() return cp end }
    local o = { find_all = function() return {} end, names = function() return N end, log = function() end, state = { added = {} }, interval = 15, watch = true, pawns = { pawn }, jig = "cls", extra_ms = 0 }
    local function at(t) o.now = t; M.step(o) end
    at(0); at(1)
    check(cp.expands == 1, "s first pawn container after 1 s stable " .. cp.expands)
    at(1)
    check(cp.expands == 2, "s next container on the next tick " .. cp.expands)
end

do
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }), item(11, 1, 0, 4, { da = "DA_AmmoTin", sub = 3 }) }), grid(2, 6, 5, {}), grid(3, 6, 5, {}) })
    cp.IsValid = cp.IsValid or function() return true end
    local pawn = { IsValid = function() return true end, GetComponentByClass = function() return cp end }
    local o = { find_all = function() return {} end, names = function() return N end, log = function() end, state = { added = {} }, interval = 15, watch = true, pawns = { pawn }, jig = "cls", extra_ms = 1000 }
    o.now = 0; M.step(o); o.now = 1; M.step(o)
    check(cp.expands == 2, "x pawn containers share one tick within budget " .. cp.expands)
end

do
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), grid(2, 6, 5, { item(20, 4, 3, 6), item(21, 0, 0, 6) }) }, { scramble = true })
    cp.IsValid = cp.IsValid or function() return true end
    local pawn = { IsValid = function() return true end, GetComponentByClass = function() return cp end }
    local o = { find_all = function() return {} end, names = function() return N end, log = function() end, state = { added = {} }, interval = 15, watch = true, pawns = { pawn }, jig = "cls" }
    o.now = 0; M.step(o)
    o.now = 2
    check(M.step(o) == "stop", "t fatal failure in pawn path stops migration")
end

do
    local tin = grid(2, 6, 5, { item(20, 4, 3, 6, { rot = true }), item(21, 0, 0, 6) })
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin })
    local NR = {}
    for k, v in pairs(N) do NR[k] = v end
    NR.rot = nil
    M.run({ find_all = function() return { cp } end, names = function() return NR end, log = function() end, state = {} })
    check(cp.expands == 1 and #cp.moves == 0, "u no window moves without rotation field " .. #cp.moves)
end

do
    local cp = component({ main({ item(11, 0, 0, 4) }), grid(5, 6, 5, {}) })
    local st = {}
    local o = { find_all = function() return { cp } end, names = function() return N end, log = function() end, state = st }
    M.run(o)
    cp.MainJigContainers[1] = main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) })
    cp.MainJigContainers[2] = grid(2, 6, 5, {})
    M.run(o)
    check(cp.expands == 1, "v swapped grid of same size is migrated " .. cp.expands)
end

do
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2, noname = true }) }), grid(2, 6, 5, {}) })
    cp.IsValid = cp.IsValid or function() return true end
    local pawn = { IsValid = function() return true end, GetComponentByClass = function() return cp end }
    local o = { find_all = function() return {} end, names = function() return N end, log = function() end, state = { added = {} }, interval = 15, watch = true, pawns = { pawn }, jig = "cls" }
    local function at(t) o.now = t; M.step(o) end
    at(0); at(2)
    check(cp.expands == 0, "w unreadable item not migrated")
    cp.MainJigContainers[1][N.items][1] = item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 })
    at(3); at(4); at(5)
    check(cp.expands == 1, "w pawn kept after pending visit " .. cp.expands)
end

do
    local cp = component({ main({}) })
    cp.IsValid = cp.IsValid or function() return true end
    local pawn = { IsValid = function() return true end, GetComponentByClass = function() return cp end }
    local logs = {}
    local o = { find_all = function() return {} end, names = function() return N end, log = function(m) logs[#logs + 1] = m end, state = { added = {} }, interval = 15, watch = true, pawns = { pawn }, jig = "cls" }
    local function at(t) o.now = t; M.step(o) end
    at(0); at(1); at(2)
    table.insert(cp.MainJigContainers[1][N.items], item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }))
    table.insert(cp.MainJigContainers, grid(2, 6, 5, {}))
    at(3); at(4)
    check(cp.expands == 1, "y pawn still watched after clean partial load " .. cp.expands)
    check(table.concat(logs, "\n"):find("migrate DA_AmmoTin ok", 1, true), "y log")
end

do
    local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), grid(2, 6, 5, {}) })
    cp.IsValid = cp.IsValid or function() return true end
    local pawn = { IsValid = function() return true end, GetComponentByClass = function() return cp end }
    local o = { find_all = function() return {} end, names = function() return N end, log = function() end, state = { added = {} }, interval = 15, watch = true, pawns = { pawn }, jig = "cls", extra_ms = 0 }
    local function at(t) o.now = t; M.step(o) end
    at(0); at(1)
    check(cp.expands == 1, "z first migrated " .. cp.expands)
    table.insert(cp.MainJigContainers[1][N.items], item(11, 1, 0, 4, { da = "DA_AmmoTin", sub = 3 }))
    table.insert(cp.MainJigContainers, grid(3, 6, 5, {}))
    at(1)
    check(cp.expands == 1, "z grid arriving after a migration waits to settle " .. cp.expands)
    at(2); at(3)
    check(cp.expands == 2, "z settled grid migrated " .. cp.expands)
end

do
    local function logs(debug)
        local tin = grid(2, 6, 5, { item(20, 4, 3, 6) })
        local cp = component({ main({ item(10, 0, 0, 4, { da = "DA_AmmoTin", sub = 2 }) }), tin })
        cp.IsValid = cp.IsValid or function() return true end
        local pawn = { IsValid = function() return true end, GetComponentByClass = function() return cp end }
        local out = {}
        local o = { find_all = function() return { cp } end, names = function() return N end, log = function(m) out[#out + 1] = m end, state = { added = {} }, interval = 15, watch = true, pawns = { pawn }, jig = "cls", debug = debug }
        for t = 0, 3 do o.now = t; M.step(o) end
        for t = 20, 21 do o.now = t; M.step(o) end
        return table.concat(out, "\n")
    end
    local on, off = logs(true), logs(false)
    check(not off:find("debug:", 1, true), "dbg off is quiet")
    for _, want in ipairs({ "debug: pawn component found", "debug: pawn data changed", "debug: visit BP_PlayerCharacter_C", "debug: window refresh done", "debug: cycle start", "debug: cycle done" }) do
        check(on:find(want, 1, true), "dbg log has " .. want .. "\n" .. on)
    end
end

do
    local hooks, world, loop, finds = {}, {}, nil, 0
    local saved = { FindAllOf, RegisterLoadMapPreHook, LoopInGameThreadWithDelay, StaticFindObject, M.step, M.log }
    FindAllOf = function(c) return c == "BP_PlayerCharacter_C" and world or nil end
    RegisterLoadMapPreHook = function(fn) hooks[#hooks + 1] = fn end
    LoopInGameThreadWithDelay = function(_, fn) loop = fn end
    StaticFindObject = function() finds = finds + 1; return { IsValid = function() return true end } end
    local seen
    M.step = function(o) seen = o end
    M.log = function() end
    package.loaded.main = nil
    dofile("main.lua")
    world = { "old pawn" }
    loop()
    check(#seen.pawns == 1 and seen.pawns[1] == "old pawn" and seen.watch == false, "m pawns polled on the game thread, no component watch")
    seen.state.known = { "old component" }
    check(#hooks == 1, "m load-map hook registered " .. #hooks)
    if hooks[1] then hooks[1]() end
    world = { "new pawn" }
    loop()
    check(seen.state.known == nil and #seen.state.added == 0, "m old components dropped on map load")
    check(#seen.pawns == 1 and seen.pawns[1] == "new pawn", "m old pawns dropped on map load")
    check(finds == 2, "m jig class resolved again after map load " .. finds)
    FindAllOf, RegisterLoadMapPreHook, LoopInGameThreadWithDelay, StaticFindObject, M.step, M.log = table.unpack(saved)
end

for _, n in ipairs({ "main.lua" }) do
    local f = assert(io.open(n, "rb"))
    local s = f:read("*a")
    f:close()
    for _, p in ipairs({ "LoopAsync", "ExecuteWithDelay", "ExecuteInGameThread%(%s*function" }) do
        assert(not s:find(p), n .. " runs Lua off the game thread or passes an inline callback: " .. p)
    end
end

if fails > 0 then error(fails .. " selftest failures") end
print("ok")
