local M = {}

local ZERO = "0:0:0:0"
local DA_PATTERN = "/(DA_[%w_]+)%.DA_"
local DAS = {
    DA_AmmoTin = { vc = 6, vr = 5, tc = 10, tr = 10 },
    DA_LargeToolbox = { vc = 7, vr = 5, tc = 10, tr = 10 },
    DA_LunchBox = { vc = 6, vr = 4, tc = 10, tr = 10 },
    DA_MedBag = { vc = 6, vr = 7, tc = 10, tr = 10 },
    DA_MilitarySecureContainer = { vc = 6, vr = 3, tc = 10, tr = 20 },
    DA_WeaponsCase = { vc = 10, vr = 4, tc = 10, tr = 20 },
}

local S = {}

function M.log(m) print("[SD-KranesBiggerContainers] " .. m .. "\n") end
local function g4(g) return string.format("%s:%s:%s:%s", g.A, g.B, g.C, g.D) end

local function propName(st, prefix)
    local r
    st:ForEachProperty(function(p) local n = p:GetFName():ToString(); if n:find("^" .. prefix) then r = n end end)
    return r
end

function M.names(cp)
    local n = {}
    cp:GetClass():ForEachProperty(function(p)
        if p:GetFName():ToString() ~= "MainJigContainers" then return end
        local gst = p:GetInner():GetStruct()
        n.cols = propName(gst, "Columns")
        n.rows = propName(gst, "Rows")
        n.ruid = propName(gst, "ReplicationUID")
        n.items = propName(gst, "ContainerItems")
        n.slots = propName(gst, "ContainerSlots")
        gst:ForEachProperty(function(q)
            local qn = q:GetFName():ToString()
            if qn == n.items then
                local ist = q:GetInner():GetStruct()
                n.uid = propName(ist, "UniqueServerID")
                n.slot = propName(ist, "SlotIndex")
                n.isc = propName(ist, "IsContainer")
                n.sub = propName(ist, "SubContainers")
                n.info = propName(ist, "ItemInfo_")
                n.rot = propName(ist, "Rotated_")
                ist:ForEachProperty(function(s)
                    local sn = s:GetFName():ToString()
                    if sn == n.sub then n.subuid = propName(s:GetInner():GetStruct(), "UniqueID")
                    elseif sn == n.info then n.id = propName(s:GetStruct(), "ItemID_") end
                end)
            elseif qn == n.slots then
                local sst = q:GetInner():GetStruct()
                n.host = propName(sst, "HostingUID")
            end
        end)
    end)
    for _, k in ipairs({ "cols", "rows", "ruid", "items", "slots", "uid", "slot", "isc", "sub", "subuid", "host", "info", "id" }) do
        if not n[k] then return nil, k end
    end
    return n
end

local function find(cp, n, key)
    local live = cp.MainJigContainers
    for j = 1, #live do if g4(live[j][n.ruid]) == key then return j end end
end

local function order(cp, n)
    local r, live = {}, cp.MainJigContainers
    for j = 1, #live do r[j] = g4(live[j][n.ruid]) end
    return table.concat(r, ",")
end

local function prepare(cp, n, j, tc, tr)
    local c = cp.MainJigContainers[j]
    local oc, orr = c[n.cols], c[n.rows]
    if tc < oc or tr < orr then return nil, "target smaller than current" end
    local arr = c[n.slots]
    if #arr ~= oc * orr then return nil, "cells " .. #arr .. " vs " .. oc * orr end
    local old = {}
    for i = 1, #arr do old[i - 1] = g4(arr[i][n.host]) end
    local its, owned, nonzero = {}, {}, 0
    local items = c[n.items]
    for k = 1, #items do
        local u = items[k][n.uid]
        local it = { uid = g4(u), a = u.A, b = u.B, c = u.C, d = u.D, slot = items[k][n.slot], fp = {} }
        for idx = 0, oc * orr - 1 do
            if old[idx] == it.uid then
                it.fp[#it.fp + 1] = { idx % oc - it.slot % oc, idx // oc - it.slot // oc }
                owned[idx] = true
            end
        end
        if #it.fp == 0 then return nil, "item without cells" end
        its[k] = it
    end
    for idx = 0, oc * orr - 1 do
        if old[idx] ~= ZERO then
            nonzero = nonzero + 1
            if not owned[idx] then return nil, "orphan cell" end
        end
    end
    return { key = g4(c[n.ruid]), oc = oc, orr = orr, tc = tc, tr = tr, old = old, its = its, nonzero = nonzero }
end

local function apply(cp, n, s)
    local j = find(cp, n, s.key)
    if not j then return false, "grid vanished" end
    local g = cp.MainJigContainers[j][n.ruid]
    local ok, err = pcall(function() cp:ServerFuncExpandContainer({ A = g.A, B = g.B, C = g.C, D = g.D }, s.tc - s.oc, s.tr - s.orr) end)
    j = find(cp, n, s.key)
    if not j then return false, "grid vanished after expand", true end
    local c = cp.MainJigContainers[j]
    local arr = c[n.slots]
    local nc, nr = c[n.cols], c[n.rows]
    if not ok or nc ~= s.tc or nr ~= s.tr or #arr ~= nc * nr then
        return false, string.format("expand failed (ok=%s %s) now %dx%d cells=%d", tostring(ok), tostring(err or ""), nc, nr, #arr), true
    end
    local newItems = c[n.items]
    if #newItems ~= #s.its then return false, "item count changed by expand", true end
    for k = 1, #s.its do
        if g4(newItems[k][n.uid]) ~= s.its[k].uid then return false, "item order changed by expand", true end
    end
    for i = 1, #arr do local h = arr[i][n.host]; h.A = 0; h.B = 0; h.C = 0; h.D = 0 end
    for k = 1, #s.its do
        local it = s.its[k]
        local col, row = it.slot % s.oc, it.slot // s.oc
        newItems[k][n.slot] = col + row * nc
        for _, o in ipairs(it.fp) do
            local h = arr[(row + o[2]) * nc + (col + o[1]) + 1][n.host]
            h.A = it.a; h.B = it.b; h.C = it.c; h.D = it.d
        end
    end
    local bad, nnz = 0, 0
    for idx = 0, s.oc * s.orr - 1 do
        if g4(arr[(idx // s.oc) * nc + idx % s.oc + 1][n.host]) ~= s.old[idx] then bad = bad + 1 end
    end
    for i = 1, #arr do if g4(arr[i][n.host]) ~= ZERO then nnz = nnz + 1 end end
    for k = 1, #s.its do
        local want = (s.its[k].slot % s.oc) + (s.its[k].slot // s.oc) * nc
        if newItems[k][n.slot] ~= want then bad = bad + 1 end
    end
    if bad > 0 or nnz ~= s.nonzero then return false, string.format("verify failed mismatches=%d nonzero %d vs %d", bad, nnz, s.nonzero), true end
    s.uids = {}
    for k = 1, #newItems do s.uids[k] = g4(newItems[k][n.uid]) end
    return true, string.format("%dx%d -> %dx%d items=%d", s.oc, s.orr, nc, nr, #newItems)
end

local function component(cx, cp, n, full)
    local st, log, once = cx.st, cx.log, cx.once
    local class = full:match("^(%S+)")
    local pending = false
    local live = cp.MainJigContainers
    local todo = {}
    for j = 1, #live do
        local items = live[j][n.items]
        for k = 1, #items do
            local it = items[k]
            if it[n.isc] then
                local subs = it[n.sub]
                local known = #subs == 1 and st.da[g4(subs[1][n.subuid])]
                if known then
                    todo[#todo + 1] = { da = known, a = DAS[known], key = g4(subs[1][n.subuid]) }
                elseif #subs > 0 then
                    local ok, name, obj = pcall(function() local o = it[n.info][n.id]; return o:GetFullName(), o end)
                    if not ok then
                        pending = true
                        once("unreadable" .. tostring(name), "item data asset unreadable: " .. tostring(name))
                    else
                        local da = name:match(DA_PATTERN)
                        local a = da and DAS[da]
                        if a then
                            if #subs == 1 then
                                local okd, x, y = pcall(function() local d = obj.ContainerDimensions[1]; return d.X, d.Y end)
                                if okd and x == a.tc and y == a.tr then
                                    local key = g4(subs[1][n.subuid])
                                    st.da[key] = da
                                    todo[#todo + 1] = { da = da, a = a, key = key }
                                elseif okd and x == a.vc and y == a.vr then
                                    once("pak" .. da, "pak not loaded for " .. da .. ", left unchanged")
                                else
                                    local seen = okd and tostring(x) .. "x" .. tostring(y) or "unreadable " .. tostring(x)
                                    once("dims" .. da .. seen, "unexpected dimensions for " .. da .. ": " .. seen .. ", skipped")
                                end
                            else
                                once("subs" .. da .. #subs, "skip " .. da .. " sub-containers=" .. #subs .. " owner=" .. class)
                            end
                        end
                    end
                end
            end
        end
    end
    cx.tracked = cx.tracked + #todo
    if cx.debug then cx.dbg("visit " .. class .. " grids=" .. #live .. " tracked=" .. #todo .. " pending=" .. tostring(pending)) end
    for _, t in ipairs(todo) do
        local tag = " owner=" .. class .. " grid=" .. t.key
        local j = find(cp, n, t.key)
        if not j then
            pending = true
            once("missing" .. t.key, "grid missing for " .. t.da .. tag)
        else
            local c, r = cp.MainJigContainers[j][n.cols], cp.MainJigContainers[j][n.rows]
            if c == t.a.vc and r == t.a.vr and cx.one and cx.migrated and not (cx.till and os.clock() < cx.till) then
                pending = true
            elseif c == t.a.vc and r == t.a.vr then
                local before = order(cp, n)
                local okp, s, msg = pcall(prepare, cp, n, j, t.a.tc, t.a.tr)
                if not okp then s, msg = nil, tostring(s) end
                if not s then
                    pending = true
                    cx.dbg("prepare failed " .. t.da .. " " .. tostring(msg) .. tag)
                    once("fail" .. t.key, "migrate " .. t.da .. " FAILED " .. tostring(msg) .. tag)
                else
                    cx.migrated = true
                    if cx.extra and not cx.till then cx.till = os.clock() + cx.extra / 1000 end
                    local okA, ok, m, fatal = pcall(apply, cp, n, s)
                    if not okA then ok, m, fatal = false, tostring(ok), true end
                    if ok then
                        log("migrate " .. t.da .. " ok " .. m .. tag)
                    else
                        cx.failed = true
                        once("applyfail" .. t.key .. m, "migrate " .. t.da .. " FAILED " .. m .. tag)
                    end
                    if ok and not n.rot then once("norot", "rotation field not found, open windows refresh on reload") end
                    if ok and s.uids and n.rot then st.q[#st.q + 1] = { cp = cp, n = n, key = t.key, uids = s.uids, pass = 1, k = 1 } end
                    if fatal then return "stop" end
                    if not ok then pending = true end
                    if ok then
                        if order(cp, n) == before then
                            cx.dbg("order kept in " .. class)
                        else
                            cx.dbg("order changed in " .. class)
                        end
                    end
                end
            elseif c ~= t.a.tc or r ~= t.a.tr then
                once("skip" .. t.da .. c .. "x" .. r, "skip " .. t.da .. " " .. c .. "x" .. r .. tag)
            end
        end
    end
    return pending
end

local function sig(cp, n)
    local live, t = cp.MainJigContainers, 0
    local u = 0
    for j = 1, #live do local c = live[j]; t = t + c[n.cols] * c[n.rows]; u = u + c[n.ruid].A end
    return #live .. ":" .. t .. ":" .. u
end

local function ctx(opts)
    local st = opts.state or S
    st.seen = st.seen or {}
    st.da = st.da or {}
    st.clean = st.clean or {}
    local log = opts.log or M.log
    st.q = st.q or {}
    local cx = { st = st, log = log, comps = 0, tracked = 0, names = opts.names or M.names }
    function cx.once(key, msg) if not st.seen[key] then st.seen[key] = true; log(msg) end end
    cx.debug = opts.debug == true
    function cx.dbg(msg) if cx.debug then log("debug: " .. msg) end end
    return cx
end

local function visit(cx, cp)
    if not cp:IsValid() then return "gone" end
    local st = cx.st
    local n, missing = st.n, nil
    if not n then
        n, missing = cx.names(cp)
        st.n = n
    end
    if not n then cx.once("field" .. tostring(missing), "field not found: " .. tostring(missing)); return "halt" end
    local addr = cp:GetAddress()
    local s = sig(cp, n)
    if st.clean[addr] == s then return end
    st.clean[addr] = nil
    local o = cp:GetOwner()
    if not (o and o:IsValid()) then return end
    local full = o:GetFullName()
    if full:find("Default__", 1, true) or full:find("REINST_", 1, true) or full:find("SKEL_", 1, true) then st.clean[addr] = s; return end
    local okA, auth = pcall(function() return o:HasAuthority() end)
    if not okA then cx.once("auth", "HasAuthority unavailable, migration disabled: " .. tostring(auth)); return "halt" end
    if auth ~= true then st.clean[addr] = s; return end
    cx.comps = cx.comps + 1
    local okC, r = pcall(component, cx, cp, n, full)
    if not okC then cx.once("err" .. tostring(r), "error: " .. tostring(r)); return end
    if r == "stop" then return "stop" end
    if not r then st.clean[addr] = sig(cp, n) end
end

local function drain(cx, ms)
    local st = cx.st
    local t0 = os.clock()
    while #st.q > 0 do
        local e = st.q[1]
        local n = e.n
        local ok, done = pcall(function()
            if not e.cp:IsValid() then return true end
            local j = find(e.cp, n, e.key)
            if not j then return true end
            local c = e.cp.MainJigContainers[j]
            local items, want = c[n.items], e.uids[e.k]
            for k = 1, #items do
                local it = items[k]
                local u = it[n.uid]
                if g4(u) == want then
                    local g = c[n.ruid]
                    e.cp:HandleClientMoveItemToIndex({ A = u.A, B = u.B, C = u.C, D = u.D }, { A = g.A, B = g.B, C = g.C, D = g.D }, it[n.slot], n.rot ~= nil and it[n.rot] == true)
                    break
                end
            end
            e.k = e.k + 1
            if e.k > #e.uids then e.k, e.pass = 1, e.pass + 1 end
            return e.pass > 2
        end)
        if not ok then cx.once("drain" .. tostring(done), "window refresh failed: " .. tostring(done)) end
        if not ok or done then
            table.remove(st.q, 1)
            cx.dbg("window refresh done grid=" .. e.key .. " items=" .. #e.uids .. " ok=" .. tostring(ok) .. " queue=" .. #st.q)
        end
        if ms and (os.clock() - t0) * 1000 >= ms then return end
    end
end

local function summary(cx)
    cx.dbg("cycle done: " .. cx.comps .. " components visited, " .. cx.tracked .. " tracked containers")
    if cx.tracked > 0 then cx.once("scan", "scan: " .. cx.comps .. " components, " .. cx.tracked .. " tracked containers") end
end

function M.run(opts)
    opts = opts or {}
    local cx = ctx(opts)
    for _, cp in ipairs((opts.find_all or FindAllOf)("BP_JigComponent_C") or {}) do
        local r = visit(cx, cp)
        if r == "stop" then return "stop" end
        if r == "halt" then return end
    end
    drain(cx)
    summary(cx)
end

local function early(cx, opts, now)
    local st = cx.st
    st.pw = st.pw or {}
    for _, pawn in ipairs(opts.pawns or {}) do
        local p = st.pw[pawn]
        if not p then
            p = { first = now }
            st.pw[pawn] = p
        end
        if not p.cp and now - p.first <= 120 then
            local ok, cp = pcall(function() return pawn:IsValid() and pawn:GetComponentByClass(opts.jig) end)
            p.cp = ok and cp and cp:IsValid() and cp or nil
            if cx.debug then cx.dbg("pawn component " .. (p.cp and "found" or "missing: " .. tostring(cp))) end
        end
        if p.cp and now - p.first <= 120 then
            local function psig()
                if not p.cp:IsValid() then p.first = -math.huge; error("pawn component gone") end
                local n = st.n or cx.names(p.cp)
                if not n then p.first = -math.huge; error("field names unresolved") end
                st.n = n
                local live, k = p.cp.MainJigContainers, 0
                for j = 1, #live do k = k + #live[j][n.items] end
                return sig(p.cp, n) .. ":" .. k
            end
            local ok, s = pcall(psig)
            if not ok then
                p.since = now
                cx.dbg("pawn data unreadable: " .. tostring(s))
            elseif s ~= p.sig then
                cx.dbg("pawn data changed " .. tostring(p.sig) .. " -> " .. s)
                p.sig, p.since, p.skip = s, now, nil
            elseif p.skip or (now - p.since >= 1 and p.done ~= s) then
                p.skip = nil
                cx.migrated = false
                cx.extra = opts.extra_ms or 8
                local okV, r = pcall(visit, cx, p.cp)
                cx.extra, cx.till = nil, nil
                if okV and r == "stop" then return "stop" end
                if cx.migrated then
                    local okS, s2 = pcall(psig)
                    p.sig, p.skip = okS and s2 or nil, (okS and not cx.failed) or nil
                    return true
                end
                local okA, a = pcall(function() return p.cp:GetAddress() end)
                if okV and okA and st.clean[a] then p.done = s else p.since = now end
                cx.dbg("pawn visit " .. (okV and tostring(r) or "error " .. tostring(r)) .. " clean=" .. tostring(p.done == s))
            end
        end
    end
end

function M.step(opts)
    local cx = ctx(opts)
    local st = cx.st
    local now = opts.now or os.time()
    st.added = st.added or {}
    drain(cx, opts.drain_ms or 12)
    cx.one = true
    local e = early(cx, opts, now)
    if e then return e == "stop" and "stop" or nil end
    if not st.list or st.i > #st.list then
        if st.at and now - st.at < (opts.interval or 15) then return end
        if not opts.watch or not st.known or now - (st.full_at or 0) >= (opts.full or 300) then
            st.known = (opts.find_all or FindAllOf)("BP_JigComponent_C") or {}
            st.full_at = now
            st.added = {}
        else
            local kept = {}
            for _, cp in ipairs(st.added) do kept[#kept + 1] = cp end
            for _, cp in ipairs(st.known) do if not st.gone or not st.gone[cp] then kept[#kept + 1] = cp end end
            st.known = kept
            st.added = {}
        end
        st.gone = {}
        st.list, st.i, st.at = st.known, 1, now
        cx.dbg("cycle start: " .. #st.known .. " components, queue=" .. #st.q)
        st.cx = { comps = 0, tracked = 0 }
    end
    cx.comps, cx.tracked = st.cx.comps, st.cx.tracked
    cx.one = true
    local last = math.min(#st.list, st.i + (opts.budget or 50) - 1)
    for i = st.i, last do
        local cp = st.list[i]
        local comps, tracked = cx.comps, cx.tracked
        local okV, r = pcall(visit, cx, cp)
        if cx.migrated and not (okV and r == "stop") then
            local okD, a = pcall(function() return cp:GetAddress() end)
            if okD and st.clean[a] then
                st.i = i + 1
                st.cx.comps, st.cx.tracked = cx.comps, cx.tracked
                if st.i > #st.list then summary(cx) end
            else
                st.i = i
                st.cx.comps, st.cx.tracked = comps, tracked
            end
            return
        end
        if okV and r == "gone" then st.gone[cp] = true end
        if okV and r == "stop" then return "stop" end
        if okV and r == "halt" then st.i = #st.list + 1; return end
    end
    st.i = last + 1
    st.cx.comps, st.cx.tracked = cx.comps, cx.tracked
    if st.i > #st.list then summary(cx) end
end

return M
