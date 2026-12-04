-- Where the boss medallions go on the timeline.
--
-- Pure layout: given each boss's spot on the track (mx) and how wide its
-- label is (full and compact), it returns where its medallion sits. Nothing
-- here draws or measures, so it can be tested on its own.
--
-- Rows: the top and bottom ones, and when a run is too crowded for a full
-- name on either (a long dungeon with many bosses close together), a third
-- above them: the timeline then grows to hold it (UI.SetTimelineTall).
--
-- Hard rules: nothing on a row touches (labels and medallions 10px apart), no
-- stem runs through a label, a top-row stem never hides behind a bottom-row
-- medallion, and no bent stem crosses another stem. Within those, in order of
-- preference: a full label, the medallion moved aside on a bent stem, a
-- compact label (the name on two lines; times are in the tooltip), and last,
-- no name. Worked out left to right with a beam search; partial layouts that
-- leave the same space free for what's still to come are merged, keeping the
-- cheapest. A quick search runs first, the thorough one only when a name
-- would otherwise lose its "Killed at" line.
--
-- The thorough search can take a while on a crowded run (a long dungeon with
-- many bosses close together). It gets a few milliseconds a frame: if it
-- isn't done in the first slice, the quick layout is drawn and the timeline
-- is redrawn once the thorough one is ready (only if it's better). Plans for
-- the last few runs are kept, so each is worked out once.

local MS = _G["MythicScoreboard"]
local UI = MS.UI
local _floor, _max, _min = math.floor, math.max, math.min
local FRAME_W = UI.FRAME_W

-- Timeline geometry, shared with UI_Timeline.lua.
local TL = {
    TRACK_Y   = 76,
    TRACK_H   = 14,
    MED_R     = 17,
    MED_ROWS  = { 162, 122, 202, 242 },   -- medallion centres: top row, bottom row, then for crowded runs a third and a fourth
    ROW3_COST = 60,             -- per row above the second (dearer than moving aside, cheaper than losing a name)
    TALL_EXTRA = 40,            -- how much taller the timeline is for each row above the second
    DEATH_Y   = 58,             -- centre of death diamonds
    INT_BASE  = 34,             -- baseline of the interrupt bar chart
    INT_MAXH  = 11,
    COMPACT_W = 88,             -- width of a compact (two-line) name
}
UI.TL = TL

-- ── A crowded run, spread out ─────────────────────────────────────────────
-- Each boss's fight needs room for its medallion and name. Where bosses come
-- close together (BRD's Grim Guzzler, say), long trash stretches elsewhere
-- are drawn shorter and the room given to them, so each sits right over its
-- own fight. Only for runs where several pairs are crowded; the rest stay to
-- scale. Returns the knots { t, u } (time, place on the track) or nil.
TL.SPREAD_GAP   = 78     -- px between two bosses' fights, at least, once spread
TL.SPREAD_PAIRS = 3      -- crowded pairs before a run is spread
function TL.Spread(run, totalDur, W)
    if not (totalDur and totalDur > 0 and W and W > 0) then return nil end
    local mids = {}
    for _, b in ipairs(run.bosses or {}) do
        local pull, kill = b.pullTime, MS.FightEnd and MS.FightEnd(b) or b.killTime
        if pull and kill and kill <= totalDur then mids[#mids + 1] = (pull + kill) / 2 end
    end
    table.sort(mids)
    -- (as much as there's room for: many bosses share the track)
    local G = _min(TL.SPREAD_GAP, W * 0.92 / _max(1, #mids))
    local crowded = 0
    for i = 2, #mids do
        if (mids[i] - mids[i - 1]) / totalDur * W < G then crowded = crowded + 1 end
    end
    if crowded < TL.SPREAD_PAIRS then return nil end
    -- The gaps: start to first boss, boss to boss, last boss to the end.
    local ts = { 0 }
    for _, m in ipairs(mids) do if m > ts[#ts] then ts[#ts + 1] = m end end
    if totalDur > ts[#ts] then ts[#ts + 1] = totalDur end
    local n = #ts - 1
    local gap, least = {}, {}
    local sum, minSum = 0, 0
    for k = 1, n do
        local d = (ts[k + 1] - ts[k]) / totalDur * W
        local edge = (k == 1 or k == n)
        least[k] = edge and _min(d, G / 2) or G
        gap[k] = _max(d, least[k])
        sum, minSum = sum + gap[k], minSum + least[k]
    end
    if minSum > W then return nil end                 -- no room even so: to scale
    -- Too long now: the room taken back from the stretches with room to spare.
    local over = sum - W
    if over > 0 then
        local spare = sum - minSum
        for k = 1, n do gap[k] = gap[k] - over * (gap[k] - least[k]) / spare end
    end
    local knots, u = { { t = 0, u = 0 } }, 0
    for k = 1, n do
        u = u + gap[k]
        knots[#knots + 1] = { t = ts[k + 1], u = _min(W, u) }
        -- (squeezed to under half its true length: marked on the axis)
        local true_ = (ts[k + 1] - ts[k]) / totalDur * W
        knots[#knots].squeezed = gap[k] < true_ * 0.5
    end
    return knots
end
local TRACK_Y, TRACK_H, MED_R, MED_ROWS = TL.TRACK_Y, TL.TRACK_H, TL.MED_R, TL.MED_ROWS

-- medInfo[id] = { mx = track x, lblW = full label width, compW = compact width }
-- order       = ids by priority (the run's last kill first)
-- runKey      = identifies the run, for the cache
-- Returns plan[id] = { row, cx, elbow, mode = { left, compact, bare }, x1, x2, ... }.
local PLAN_CACHE = 12     -- runs whose medallion plans are kept
local SLICE_MS   = 4      -- thorough search time per frame
-- Cheapest first; equal costs in the order they were found, so the result
-- never depends on how the sort happened to shuffle ties.
local function ByScore(a, b)
    if a.score ~= b.score then return a.score < b.score end
    return a.ord < b.ord
end
local _profile = rawget(_G, "debugprofilestop")
local function NowMs() return _profile and _profile() or GetTime() * 1000 end
local _slice = 0          -- when the current slice of thorough search began

local CIRCLE = MED_R * 2 + 6
local SHIFTS = { 0, CIRCLE, -CIRCLE, 2 * CIRCLE, -2 * CIRCLE }
local MODES = {
    { left = false }, { left = true },
    { left = false, compact = true }, { left = true, compact = true },
    { bare = true },
}
local CLASH = 1e6
-- An upper-row line may not pass behind a lower-row medallion (it would
-- look as if that boss had no line).
local HIDE_RULE = true

-- Each stem is drawn as line segments: straight up from the fight, or up
-- to its own elbow height, across, and up to the medallion. Bends get
-- different elbow heights so two of them can pass without touching.
local TOP = TRACK_Y + TRACK_H
local ELBOWS = { TOP + 4, TOP + 8, TOP + 12 }
-- lo/hi (Geo, below): the x range the stem covers, padded past every margin
-- BendHits uses, so two stems whose ranges don't meet can't cross.

-- A spot's keys, made once (not a new string for every spot of every boss:
-- a long run made megabytes of them).
local KEYS, KEYSHIFT = {}, {}
for row = 1, 4 do
    for mi, mode in ipairs(MODES) do
        local key = row .. tostring(mode.left) .. tostring(mode.compact) .. tostring(mode.bare)
        KEYS[row * 10 + mi] = key
        for si, shift in ipairs(SHIFTS) do KEYSHIFT[(row * 10 + mi) * 10 + si] = key .. shift end
    end
end

-- A spot's stem, in plain numbers, worked out the first time it's needed
-- (as Segments draws it; no tables: a crowded long run checks thousands).
local function Geo(c)
    if c.lo then return end
    c.bottom = MED_ROWS[c.row] - MED_R
    c.lo, c.hi = _min(c.mx, c.cx) - 5, _max(c.mx, c.cx) + 5
    c.bent = math.abs(c.cx - c.mx) >= 1
end
local function VHit(h, x1, x2, vx, vy1, vy2)
    return vx > x1 - 3 and vx < x2 + 3 and h > vy1 - 2 and h < vy2 + 2
end
-- Whether a's bend runs into b's stem (Crosses, for the plain numbers).
local function BendHits(a, b)
    if not a.bent then return false end
    local h, x1, x2 = a.elbow, _min(a.mx, a.cx), _max(a.mx, a.cx)
    if not b.bent then return VHit(h, x1, x2, b.mx, TOP, b.bottom) end
    if VHit(h, x1, x2, b.mx, TOP, b.elbow) or VHit(h, x1, x2, b.cx, b.elbow, b.bottom) then return true end
    return math.abs(h - b.elbow) < 3 and _min(x2, _max(b.mx, b.cx)) - _max(x1, _min(b.mx, b.cx)) > -4
end

-- Every spot a boss could take (row, side, label size, shift, elbow),
-- worked out once per boss.
local function Shapes(info)
    local out = {}
    local mx = info.mx
    for pass = 1, 2 do
        for si, shift in ipairs(SHIFTS) do
            for row = 1, 4 do
                for mi = (pass == 1 and 1 or 3), (pass == 1 and 2 or 5) do
                    local mode = MODES[mi]
                    for ei, elbow in ipairs(ELBOWS) do
                        if shift == 0 and ei > 1 then break end
                        local cx = mx + shift
                        local w = mode.compact and info.compW or info.lblW
                        local x1 = mode.bare and (cx - MED_R) or mode.left and (cx - MED_R - 8 - w) or (cx - MED_R)
                        local x2 = mode.bare and (cx + MED_R) or mode.left and (cx + MED_R) or (cx + MED_R + 8 + w)
                        if x1 >= 4 and x2 <= FRAME_W - 6 then
                            local l1, l2
                            if not mode.bare then
                                if mode.left then l1, l2 = x1, cx - MED_R - 2 else l1, l2 = cx + MED_R + 2, x2 end
                            end
                            local k = row * 10 + mi
                            out[#out + 1] = {
                                full = (pass == 1), shift = shift, ei = ei,
                                key = KEYS[k], keyShift = KEYSHIFT[k * 10 + si],
                                row = row, mode = mode, x1 = x1, x2 = x2, l1 = l1, l2 = l2, cx = cx, mx = mx,
                                elbow = elbow, far = _max(x2, cx, mx),
                                cost = (mode.bare and 300 or mode.compact and 150 or 0)
                                     + (shift ~= 0 and (20 + math.abs(shift) * 0.3) or 0)
                                     + (row >= 3 and TL.ROW3_COST * (row - 2) or (row - 1) * 0.5)
                                     + (mode.left and 0.25 or 0) + ei * 0.01,
                            }
                        end
                    end
                end
            end
        end
    end
    -- For stopping early: the cheapest spot from here to the end, and the
    -- spots the boss could take without moving.
    local low = math.huge
    for i = #out, 1, -1 do
        low = _min(low, out[i].cost)
        out[i].restMin = low
    end
    out.own = {}
    for _, c in ipairs(out) do
        if c.shift == 0 and c.full then out.own[#out.own + 1] = c end
    end
    return out
end

-- Whether a spot is free, given what's placed nearby. The second result
-- says whether only the stem's bend was in the way (another elbow
-- height might do).
-- A line passing behind a lower row's name (drawn broken there): tried, and
-- it looked broken. Off: a line never crosses a name (nil = never; a number
-- = allowed at that price).
TL.CROSS_COST = nil
local function Fits(near, c)
    local row, x1, x2, cx, l1, l2 = c.row, c.x1, c.x2, c.cx, c.l1, c.l2
    local extra = 0
    for _, o in ipairs(near) do
        if o.row == row then
            if _min(x2, o.x2 + 10) - _max(x1, o.x1 - 10) > 0 then return false, false end
        elseif MED_ROWS[row] > MED_ROWS[o.row] then
            -- (this one higher: its stem passes the other's row)
            if o.l1 and cx > o.l1 - 4 and cx < o.l2 + 4 then
                if not TL.CROSS_COST then return false, false end
                extra = extra + TL.CROSS_COST
            end
            -- nor hidden behind a lower-row medallion
            if HIDE_RULE and math.abs(cx - o.cx) < MED_R + 4 then return false, false end
        else
            if l1 and o.cx > l1 - 4 and o.cx < l2 + 4 then
                if not TL.CROSS_COST then return false, false end
                extra = extra + TL.CROSS_COST
            end
            if HIDE_RULE and math.abs(o.cx - cx) < MED_R + 4 then return false, false end
        end
    end
    Geo(c)
    for _, o in ipairs(near) do
        Geo(o)
        if c.hi >= o.lo and o.hi >= c.lo
                and (BendHits(c, o) or BendHits(o, c)) then return false, true end
    end
    return true, false, extra
end

-- Nowhere clean at all (very crowded): every state's least-bad bare medallion.
local function CrowdedFallback(states, info, bi)
    local nextStates = {}
    -- The spots, the same for every state: made once.
    local spots = {}
    for k = -10, 10 do
        for row = 1, 4 do
            -- Inside the window, as every other spot is (a crowded long
            -- run pushed medallions past its edges).
            local cx = _min(_max(info.mx + k * CIRCLE, 4 + MED_R), FRAME_W - 6 - MED_R)
            spots[#spots + 1] = { row = row, mode = MODES[5], x1 = cx - MED_R, x2 = cx + MED_R, cx = cx, mx = info.mx,
                                  elbow = ELBOWS[2],
                                  far = _max(cx + MED_R, info.mx),
                                  cost = 300 + math.abs(k) * 20 + (row >= 3 and TL.ROW3_COST * (row - 2) or 0) }
        end
    end
    for _, st in ipairs(states) do
        for _, c in ipairs(spots) do
            do
                local row, cx = c.row, c.cx
                local clashes = 0
                for _, o in ipairs(st.near) do
                    if o.row == row and _min(c.x2, o.x2 + 6) - _max(c.x1, o.x1 - 6) > 0 then
                        clashes = clashes + 1
                    end
                    if MED_ROWS[row] > MED_ROWS[o.row] and o.l1 and cx > o.l1 - 2 and cx < o.l2 + 2 then
                        clashes = clashes + 1
                    end
                end
                nextStates[#nextStates + 1] = { parent = st, bi = bi, c = c, score = st.score + c.cost + clashes * CLASH,
                                                ord = #nextStates + 1 }
            end
        end
    end
    return nextStates
end

-- The best states (up to BEAM), one of any that agree on everything near
-- the edge (the same choice from here on). Each keeps what's near as .near.
local function KeepDistinct(nextStates, edge, bound, BEAM)
    local seen, kept = {}, {}
    local function Sig(o)
        if not o.sig then
            o.sig = o.row .. ":" .. _floor(o.x1) .. ":" .. _floor(o.x2) .. ":" .. _floor(o.cx)
                .. ":" .. (o.l1 and _floor(o.l1) or "-") .. ":" .. (o.elbow or 0)
        end
        return o.sig
    end
    for _, ns in ipairs(nextStates) do
        local near = {}
        for _, o in ipairs(ns.parent.near) do
            if o.far > edge then near[#near + 1] = o end
        end
        if ns.c.far > edge then near[#near + 1] = ns.c end
        local parts = {}
        for i, o in ipairs(near) do parts[i] = Sig(o) end
        local sig = table.concat(parts, "|")
        if bound and ns.score >= bound then break end   -- sorted: the rest cost more
        if not seen[sig] then
            seen[sig] = true
            ns.near = near
            kept[#kept + 1] = ns
            if #kept >= BEAM then break end
        end
    end
    return kept
end

local function Search(seq, medInfo, shapeCache, BEAM, bound, sliced)
    local states = { { near = {}, plan = {}, score = 0 } }
    for si, bi in ipairs(seq) do
        local info = medInfo[bi]
        -- After a long gap the choices so far can't matter to what follows:
        -- settle on the best and carry on from there.
        if si > 1 and info.mx - medInfo[seq[si - 1]].mx > 300 then states = { states[1] } end
        -- Anything ending well before the next boss can't affect it or what
        -- follows: it's dropped from the comparison (and from the checks).
        local nextBi = seq[si + 1]
        local edge = (nextBi and medInfo[nextBi].mx or info.mx) - 290
        local shapes = shapeCache[bi] or Shapes(info)
        shapeCache[bi] = shapes
        local nextStates = {}
        local nextGap = nextBi and (medInfo[nextBi].mx - info.mx) or math.huge
        for _, st in ipairs(states) do
            if sliced and NowMs() - _slice > SLICE_MS then coroutine.yield() end
            local fullFits = false
            local lastKey
            -- With a bound, a spot that already costs it can't be part of a
            -- better answer: it isn't tried. (Exact: any spot it would rule
            -- out costs at least as much.)
            local room = bound and (bound - st.score) or math.huge
            -- Which spots fit without moving: moving only helps when it
            -- makes room for a boss coming up close behind (a move left), or
            -- when the boss's own spot is taken.
            local ownFits = {}
            for _, c in ipairs(shapes.own) do
                if c.cost < room then
                    local ok, _, extra = Fits(st.near, c)
                    -- (its own spot only by crossing a name: moving may still be better)
                    if ok and extra == 0 then ownFits[c.key] = true end
                end
            end
            for _, c in ipairs(shapes) do
                if c.restMin >= room then break end       -- nothing left is cheap enough
                local useful = c.cost < room
                if useful and c.shift ~= 0 and ownFits[c.key] then
                    useful = c.shift < 0 and nextGap < 260
                end
                if useful and (c.full or not fullFits) then
                    -- a bend takes the lowest elbow that fits
                    local key = c.keyShift
                    if key ~= lastKey or c.ei == 1 then
                        local ok, bendOnly, extra = Fits(st.near, c)
                        if ok then
                            nextStates[#nextStates + 1] = { parent = st, bi = bi, c = c, score = st.score + c.cost + extra,
                                                            ord = #nextStates + 1 }
                            if c.full then fullFits = true end
                            lastKey = key
                        elseif not bendOnly then
                            lastKey = key               -- no other elbow will help
                        end
                    end
                end
            end
        end
        if #nextStates == 0 then nextStates = CrowdedFallback(states, info, bi) end
        -- Anything at or over the bound can't win: dropped before sorting.
        if bound then
            local n = 0
            for i = 1, #nextStates do
                local ns = nextStates[i]
                if ns.score < bound then n = n + 1; nextStates[n] = ns end
            end
            for i = #nextStates, n + 1, -1 do nextStates[i] = nil end
        end
        table.sort(nextStates, ByScore)
        local kept = KeepDistinct(nextStates, edge, bound, BEAM)
        -- Bounded and nothing left cheaper than the bound: no better answer.
        if #kept == 0 then return nil end
        nextStates = kept
        states = {}
        for i = 1, #nextStates do
            local ns = nextStates[i]
            local plan = setmetatable({ [ns.bi] = ns.c }, { __index = ns.parent.plan })
            states[i] = { near = ns.near, plan = plan, score = ns.score }
        end
    end
    return states[1].plan, states[1].score
end

function UI.PlaceMedallions(medInfo, order, runKey)
    local seq = {}
    for _, bi in ipairs(order) do seq[#seq + 1] = bi end
    table.sort(seq, function(a, b) return medInfo[a].mx < medInfo[b].mx end)
    local shapeCache = {}
    local cacheKey = runKey .. ":" .. #seq
    for _, bi in ipairs(seq) do
        cacheKey = cacheKey .. ":" .. _floor(medInfo[bi].mx) .. ":" .. _floor(medInfo[bi].lblW)
    end
    -- The last few runs' plans are kept, so going back and forth through
    -- history doesn't work them out again each time.
    local lru = UI._medPlanLRU
    if not lru then lru = {}; UI._medPlanLRU = lru end
    for i, hit in ipairs(lru) do
        if hit.key == cacheKey then
            if i > 1 then table.remove(lru, i); table.insert(lru, 1, hit) end
            return hit.plan
        end
    end
    local plan, score = Search(seq, medInfo, shapeCache, 10)
    local entry = { key = cacheKey, plan = plan }
    table.insert(lru, 1, entry)
    if #lru > PLAN_CACHE then table.remove(lru) end
    if score < 150 then return plan end

    -- Thorough: everything cheaper than the quick answer stays in play.
    local co = coroutine.create(function() return Search(seq, medInfo, shapeCache, 400, score, true) end)
    local function Step()
        _slice = NowMs()
        local ok, better = coroutine.resume(co)
        if not ok then entry.pending = nil; return true end        -- (keep the quick plan)
        if coroutine.status(co) ~= "dead" then return false end
        entry.pending = nil
        if better then entry.plan = better end
        return true
    end
    if Step() then return entry.plan end
    -- Not done in one slice: the quick layout now, the better one shortly.
    entry.pending = true
    local function Continue()
        if not Step() then C_Timer.After(0, Continue); return end
        if entry.plan ~= plan and UI.RebuildTimeline then UI.RebuildTimeline(true) end
    end
    C_Timer.After(0, Continue)
    return plan
end
