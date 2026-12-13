-- WoW Forever: the groups in the game's Looking For Group list, read for the
-- addon's own group finder (UI_GroupFinder.lua). Each listing: its dungeon
-- (with the level range from Data/ForeverDungeons.lua), who's in it (class,
-- level, role), the open slots, the comment and how long ago it was listed;
-- and what the addon knows that the game doesn't show: whether it fits your
-- level, your instance limit there, people you've played with, your record
-- there, how far away it is and anyone from your blacklist.
--
-- The game decides what an addon may do with the list: reading it is open;
-- searching needs a click (so MS:GroupFinderSearch is only called from the
-- Refresh button); signing up asks the leader for an invite; listing a
-- group is left to the game's own window. MS:GroupFinderDump() records
-- what this client offers.

local MS = _G["MythicScoreboard"]
local L = MS.L
local _fmt, _ins, _sort, _max, _min = string.format, table.insert, table.sort, math.max, math.min
local R, RN = MS.Readable, MS.ReadableNumber
-- True for a yes the game lets be read, else nil (a "secret" one, hidden
-- in combat, can't even be compared).
local function Yes(v)
    if MS.IsSecret and MS.IsSecret(v) then return nil end
    return v == true or nil
end
local function G(name) return rawget(_G, name) end
local function LFG() return G("C_LFGList") end

local GROUP_SIZE = 5
-- The usual five: a tank, a healer and three damage.
local SLOTS = { "TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER" }
-- Which roles each class can play (the "needs a role I can play" filter).
local CAN = {
    WARRIOR = { TANK = true, DAMAGER = true },
    PALADIN = { TANK = true, HEALER = true, DAMAGER = true },
    DRUID   = { TANK = true, HEALER = true, DAMAGER = true },
    PRIEST  = { HEALER = true, DAMAGER = true },
    SHAMAN  = { HEALER = true, DAMAGER = true },
}
function MS:RolesICanPlay()
    local _, class = UnitClass("player")
    return CAN[class or ""] or { DAMAGER = true }
end

-- ── Which dungeon ──────────────────────────────────────────────────────────
-- (kept: the same names are flattened over and over, as the search is typed)
local flatCache, flatN = {}, 0
local function Flat(s)
    s = tostring(s or "")
    local f = flatCache[s]
    if f then return f end
    f = s:lower():gsub("\226\128\153", "'"):gsub("[^%w]", "")
    if flatN > 4000 then flatCache, flatN = {}, 0 end
    flatCache[s], flatN = f, flatN + 1
    return f
end
local byFlat
local function Entrance(name)
    if not byFlat then
        byFlat = {}
        for _, e in ipairs(MS.ForeverData and MS.ForeverData.ENTRANCES or {}) do byFlat[Flat(e[1])] = e end
    end
    local f = Flat(name)
    if byFlat[f] then return byFlat[f] end
    -- An instance with wings ("Dire Maul"): its first wing's door.
    for _, e in ipairs(MS.ForeverData and MS.ForeverData.ENTRANCES or {}) do
        if f ~= "" and Flat(e[1]):sub(1, #f) == f then return e end
    end
end

-- An activity's name and dungeon: by its instance (any language), or by its
-- name (the longest dungeon name it holds: "Scarlet Monastery: Library").
local actCache = {}
-- Stratholme's two ways in, as the game's list names them: the Main Gate
-- is the living side (the Scarlet Crusade, Balnazzar), the Service Gate
-- the undead one (the Baron). Each is its own dungeon to the addon (its
-- door, bosses and record), as a run inside is.
local GATES = { { "maingate", "Stratholme: Living" }, { "service", "Stratholme: Undead" } }

local function Activity(id)
    if not id then return nil end
    if actCache[id] then return actCache[id] end
    local C = LFG()
    local info
    if C and C.GetActivityInfoTable then
        local ok, t = pcall(C.GetActivityInfoTable, id)
        if ok and type(t) == "table" then info = t end
    end
    local full = info and (R(info.fullName) or R(info.shortName)) or nil
    local dungeon
    local ids = MS.ForeverData and MS.ForeverData.INSTANCE_IDS or {}
    local map = info and RN(info.mapID)
    if map and ids[map] then dungeon = ids[map] end
    if full then
        local f, best = Flat(full), nil
        for _, e in ipairs(MS.ForeverData and MS.ForeverData.ENTRANCES or {}) do
            local n = Flat(e[1])
            if n ~= "" and f:find(n, 1, true) and (not best or #n > #Flat(best)) then best = e[1] end
        end
        dungeon = best or dungeon
        if not dungeon or dungeon == "Stratholme" then
            for _, w in ipairs(GATES) do if f:find(w[1], 1, true) then dungeon = w[2]; break end end
        end
    end
    -- (how many it's for, as the game says: five, or ten for a ten-player one)
    local size = info and RN(info.maxNumPlayers)
    local a = { id = id, name = dungeon or full or "?", dungeon = dungeon, info = info,
                size = (size and size > 0) and size or GROUP_SIZE }
    if dungeon then
        local e = Entrance(dungeon)
        a.lo, a.hi = MS.DungeonLevels(dungeon, e and e.levels)
    end
    if not a.lo and info then a.lo, a.hi = RN(info.minLevel), RN(info.maxLevel or info.maxLevelSuggestion) end
    actCache[id] = a
    return a
end
MS._GroupActivity = Activity           -- for tests

-- ── Fit, limit, history, distance ──────────────────────────────────────────
-- "fits", "stretch" (a few levels under), "high" or "low" (you're above it).
function MS.LevelFit(lo, hi, level)
    level = level or UnitLevel("player") or 0
    if not (lo and hi) then return "fits" end
    if level >= lo and level <= hi then return "fits" end
    if level < lo then return level >= lo - 3 and "stretch" or "high" end
    return "low"
end

local function AtLimit(dungeon)
    if not (dungeon and MS.InstanceLimit) then return false end
    local info = MS:InstanceLimit(dungeon)
    if info.locked or (info.used or 0) >= (info.limit or 99) then return true, info.nextFree end
    return false
end

-- Runs with each player, from your own history: { [name] = { runs, cleared } }.
local matesFrom, matesMap
local function Mates()
    local ok, s = pcall(MS.StatsOverview, MS)
    s = ok and s or nil
    if s and s == matesFrom then return matesMap end
    local out = {}
    for _, m in ipairs(s and s.mates or {}) do out[m.name] = m end
    matesFrom, matesMap = s, out
    return out
end

-- Your record in a dungeon: clears and best clear time.
local function Records()
    local ok, s = pcall(MS.StatsOverview, MS)
    local out = {}
    for _, d in ipairs(ok and s and s.dungeons or {}) do out[d.name] = d end
    return out
end

-- Roughly how long to get to a dungeon's entrance, in seconds (the
-- directions' own estimate). A route search takes a millisecond or two, and
-- a list can hold thirty dungeons, so they're never all worked out at once:
-- each is asked for when its group is drawn, worked out a few at a time
-- over the next frames, and kept for two minutes or until you've moved a
-- couple of hundred yards. Until then the last known time is shown (or none).
local travelCache, travelQueue, travelQueued = {}, {}, {}
local TRAVEL_KEEP = 120
local function Bucket(here) return here and _fmt("%s:%d:%d", tostring(here.c), (here.x or 0) * 50, (here.y or 0) * 50) end
local function TravelSecs(dungeon, here)
    if not (dungeon and here) then return nil end
    local key, hit = Bucket(here), travelCache[dungeon]
    if hit and hit.key == key and GetTime() - hit.at < TRAVEL_KEEP then return hit.secs or nil end
    if not travelQueued[dungeon] then
        travelQueued[dungeon] = true
        travelQueue[#travelQueue + 1] = { dungeon = dungeon, here = here, key = key }
        if MS._TravelWorkerWake then MS._TravelWorkerWake() end
    end
    return hit and hit.secs or nil
end
-- The queue, worked through a little each frame (about 1 ms: a route each);
-- shown only while there's something in it, so idle it costs nothing.
local travelWorker = CreateFrame("Frame", nil, UIParent)
travelWorker:Hide()
MS._TravelWorkerWake = function() travelWorker:Show() end
travelWorker:SetScript("OnUpdate", function(self)
    if #travelQueue == 0 then self:Hide(); return end
    local clock = G("debugprofilestop")
    local t0 = clock and clock()
    local n = 0
    repeat
        n = n + 1
        local job = table.remove(travelQueue, 1)
        travelQueued[job.dungeon] = nil
        local secs = MS._GroupTravelNow(job.dungeon, job.here)
        travelCache[job.dungeon] = { key = job.key, at = GetTime(), secs = secs or false }
    until #travelQueue == 0 or not t0 or clock() - t0 > 1
    if MS._groupTrace and t0 then
        local spent = clock() - t0
        MS._gfWork.travel = MS._gfWork.travel + spent
        print(_fmt("|cffd4a85aMS trace|r travel times: %d in %.1f ms, %d left", n, spent, #travelQueue))
    end
    if #travelQueue == 0 then
        self:Hide()
        if MS.OnGroupTravel then MS.OnGroupTravel() end
    end
end)
-- A group's travel time (asked for when it's drawn).
function MS:GroupTravel(g)
    if not (g and g.dungeon) then return nil end
    local c, x, y
    if MS.PlayerSpot then c, x, y = MS:PlayerSpot() end
    g.travel = TravelSecs(g.dungeon, x and { c = c, x = x, y = y })
    return g.travel
end
function MS._GroupTravelReset() travelCache, travelQueue, travelQueued = {}, {}, {} end
function MS._GroupTravelPending() return #travelQueue end

-- How far, as the crow flies (for the order: cheap, and doesn't wait for
-- routes): on another continent, a long way.
local function Distance(dungeon, here)
    local e = dungeon and Entrance(dungeon)
    if not (e and here and MS.OnContinent) then return nil end
    local c, x, y = MS:OnContinent(e.map, e.x, e.y)
    if not c then return nil end
    if c ~= here.c then return 10 end
    return math.sqrt((x - here.x) ^ 2 + (y - here.y) ^ 2)
end
-- A raid's ways in, by its name (Barrow Deeps has more than one): those
-- out in the world (not the one inside another dungeon).
local function RaidDoorsNamed(name)
    local out, f = {}, Flat(name)
    if f == "" or not MS.RaidEntrances then return out end
    for _, e in ipairs(MS:RaidEntrances()) do
        if not e.inside and Flat(e[1]) == f then out[#out + 1] = e end
    end
    return out
end
MS._GroupRaidDoorsNamed = RaidDoorsNamed      -- (for UI_GroupFinder.lua and tests)
-- The way there: a dungeon's door, or (a raid) the nearest of its doors.
function MS._GroupTravelNow(dungeon, here)
    if not (dungeon and here and MS.OnContinent and MS.PlanRoute) then return nil end
    local e = Entrance(dungeon)
    local doors = e and { e } or RaidDoorsNamed(dungeon)
    local best
    for _, d in ipairs(doors) do
        local c, x, y = MS:OnContinent(d.map, d.x, d.y)
        if c then
            local ok, legs, secs = pcall(MS.PlanRoute, MS, here, { c = c, x = x, y = y, name = d[1] })
            if ok and legs and secs and (not best or secs < best) then best = secs end
        end
    end
    return best
end

-- ── The listings ───────────────────────────────────────────────────────────
local ROLE_OF = { TANK = "TANK", HEALER = "HEALER", DAMAGER = "DAMAGER", DPS = "DAMAGER", DAMAGE = "DAMAGER" }
local function MemberRole(m)
    local r = R(m.assignedRole) or R(m.role)
    if r and ROLE_OF[r:upper()] then return ROLE_OF[r:upper()] end
    if m.isTank then return "TANK" end
    if m.isHealer then return "HEALER" end
    if m.isDamage or m.isDPS then return "DAMAGER" end
    return nil
end

-- Every role a player put themselves down for (one looking for a group can
-- pick tank, healer and damage at once): whatever true flags the game gives
-- for them, under any of the names it uses (lfgRoles = { tank = true ... },
-- isTank ...). Nil when it says nothing; listed in the usual order.
local function MemberRoles(a)
    if type(a) ~= "table" then return nil end
    local set = {}
    local function Take(k, v)
        if type(k) ~= "string" then return end
        local okV, yes = pcall(function() return v == true or v == 1 end)
        if not (okV and yes) then return end
        k = k:lower()
        if k:find("tank") then set.TANK = true
        elseif k:find("heal") then set.HEALER = true
        elseif k:find("dps") or k:find("damage") then set.DAMAGER = true end
    end
    pcall(function()
        for k, v in pairs(a) do
            if type(v) == "table" and type(k) == "string" and k:lower():find("role") then
                for k2, v2 in pairs(v) do Take(k2, v2) end
            else
                Take(k, v)
            end
        end
    end)
    local out = {}
    for _, r in ipairs({ "TANK", "HEALER", "DAMAGER" }) do if set[r] then out[#out + 1] = r end end
    return #out > 0 and out or nil
end
MS._MemberRoles = MemberRoles

local function Members(C, id, info)
    local out = {}
    local n = RN(info.numMembers) or 1
    local get = C.GetSearchResultPlayerInfo or C.GetSearchResultMemberInfo
    if get then
        for i = 1, _min(n, 40) do
            local ok, a, b = pcall(get, id, i)
            if ok and type(a) == "table" then
                _ins(out, { name = R(a.name), class = R(a.classFilename) or R(a.class), level = RN(a.level),
                            role = MemberRole(a), leader = a.isLeader and true or nil,
                            zone = R(a.areaName), spec = R(a.specName), leaver = Yes(a.isLeaver),
                            roles = MemberRoles(a) })
            elseif ok and a ~= nil then
                -- (older shape: role, class, classLocalized, ...)
                _ins(out, { role = ROLE_OF[tostring(a):upper()], class = R(b), nameless = true })
            end
        end
    end
    if #out == 0 then
        local leader = R(info.leaderName)
        _ins(out, { name = leader, leader = true })
    end
    -- The leader first.
    local leader = R(info.leaderName)
    for i, m in ipairs(out) do
        if (m.leader or (leader and m.name == leader)) and i > 1 then
            table.remove(out, i); _ins(out, 1, m); break
        end
    end
    if leader and out[1] and not out[1].name then out[1].name = leader end
    return out
end

-- The open slots: the usual five less those filled (by role where known).
local function Open(members, size)
    size = size or GROUP_SIZE
    local need, left = {}, {}
    for i, r in ipairs(SLOTS) do left[i] = r end
    local unknown = 0
    for _, m in ipairs(members) do
        local found = false
        if m.role then
            for i, r in ipairs(left) do if r == m.role then table.remove(left, i); found = true; break end end
        end
        if not found then unknown = unknown + 1 end
    end
    -- Members of unknown role (or a second tank) fill damage slots first.
    for _ = 1, unknown do
        local idx
        for i = #left, 1, -1 do if left[i] == "DAMAGER" then idx = i; break end end
        idx = idx or #left
        if idx and idx > 0 then table.remove(left, idx) end
    end
    for i = 1, _max(0, size - #members) do need[i] = left[i] or "DAMAGER" end
    return need
end
MS._GroupOpenSlots = Open              -- for tests

-- The roles in a listing, from the game's own counts (cheap: no member
-- records): { TANK, HEALER, DAMAGER, NOROLE }.
local function Counts(C, id)
    if not C.GetSearchResultMemberCounts then return nil end
    local ok, t = pcall(C.GetSearchResultMemberCounts, id)
    if not (ok and type(t) == "table") then return nil end
    return { TANK = RN(t.TANK) or 0, HEALER = RN(t.HEALER) or 0, DAMAGER = RN(t.DAMAGER) or 0, NOROLE = RN(t.NOROLE) or 0 }
end

-- The open slots from the counts: a tank, a healer, three damage.
local function OpenFromCounts(n, size)
    local need = {}
    if n.TANK < 1 then need[#need + 1] = "TANK" end
    if n.HEALER < 1 then need[#need + 1] = "HEALER" end
    local filled = n.TANK + n.HEALER + n.DAMAGER + n.NOROLE
    local dmg = _max(0, (size or GROUP_SIZE) - filled - #need)
    for _ = 1, dmg do need[#need + 1] = "DAMAGER" end
    -- (never more open slots than places left)
    while #need > _max(0, (size or GROUP_SIZE) - filled) do table.remove(need) end
    return need
end
MS._GroupOpenFromCounts = OpenFromCounts   -- for tests

-- One listing, read cheaply (no member records: MS:GroupDetails reads those
-- for what's on screen). Only dungeons the addon knows, unless anyActivity.
local function ReadListing(C, id, ctx, anyActivity)
    local okI, info = pcall(C.GetSearchResultInfo, id)
    if not (okI and type(info) == "table") or info.isDelisted then return nil end
    local acts = {}
    for _, aid in ipairs(type(info.activityIDs) == "table" and info.activityIDs or { info.activityID }) do
        local act = Activity(RN(aid))
        if act then _ins(acts, act) end
    end
    local act
    for _, one in ipairs(acts) do if one.dungeon then act = one; break end end
    if not act then
        if not anyActivity then return nil end
        act = acts[1] or { name = R(info.name) or "?" }
    end
    local n = RN(info.numMembers) or 1
    -- (the group's size: the largest of what it's listed for)
    local size = GROUP_SIZE
    for _, one in ipairs(acts) do if (one.size or 0) > size then size = one.size end end
    -- (a listing for something else, quests or a battleground: its own title
    -- when it has one, as the game's window shows it)
    local other = not act.dungeon or nil
    local title = other and R(info.name)
    local g = {
        id = id, activity = act, activities = acts, dungeon = act.dungeon, other = other,
        name = (title and title ~= "" and title) or act.name, size = size,
        lo = act.lo, hi = act.hi, comment = info.comment, age = RN(info.age), leader = R(info.leaderName),
        numMembers = n, solo = n == 1, seenAt = GetTime(),
        mine = Yes(info.hasSelf), newFriendly = Yes(info.newPlayerFriendly),
    }
    -- On their own: every role they're down for (tank, healer, damage...),
    -- for the Has tank / Has healer filters and their row.
    if g.solo then
        local get = C.GetSearchResultPlayerInfo or C.GetSearchResultMemberInfo
        local okP, a = pcall(get or error, id, 1)
        g.soloRoles = okP and MemberRoles(a) or nil
    end
    -- How the group plays ("Relaxed"...), as the game words it (asked once
    -- for each of the few there are, not once a listing).
    -- The play style: the game's words for it where it gives them, else the
    -- same four the List a group page offers (Learning, Relaxed...).
    local style = RN(info.generalPlaystyle) or RN(info.playstyle)
    if style and style > 0 then
        local said = ctx.styles[style]
        if said == nil then
            local okS, text = false, nil
            if C.GetPlaystyleString then okS, text = pcall(C.GetPlaystyleString, style, act.info) end
            text = okS and R(text) or nil
            if not text or text == "" then
                local key = MS.GROUP_PLAYSTYLES and MS.GROUP_PLAYSTYLES[style]
                text = key and L[key] or nil
            end
            said = text or false
            ctx.styles[style] = said
        end
        g.playstyle = said or nil
        g.styleId = style
    end
    g.counts = Counts(C, id)
    if g.counts then g.open = OpenFromCounts(g.counts, size) else MS:GroupDetails(g) end
    g.full = #g.open == 0
    g.fit = MS.LevelFit(g.lo, g.hi, ctx.level)
    -- (worked out once per dungeon a search, not once per group: many
    -- groups are for the same few dungeons)
    local dk = g.dungeon or ""
    local lim = ctx.limits[dk]
    if not lim then lim = { AtLimit(g.dungeon) }; ctx.limits[dk] = lim end
    g.atLimit, g.nextFree = lim[1], lim[2]
    if ctx.dists[dk] == nil then ctx.dists[dk] = Distance(g.dungeon, ctx.here) or false end
    g.dist = ctx.dists[dk] or nil
    local rec = g.dungeon and ctx.records[g.dungeon]
    g.record = rec and { clears = rec.cleared or 0, best = rec.best, runs = rec.runs or 0 } or { clears = 0, runs = 0 }
    g.needsMe = false
    for _, r in ipairs(g.open) do if ctx.can[r] then g.needsMe = true end end
    local k = g.counts
    g.hasTank = k and k.TANK > 0 or nil
    g.hasHealer = k and k.HEALER > 0 or nil
    -- On their own: the roles the game counts them under belong with the
    -- ones they're down for, so the filters and their icons agree.
    if g.solo and k then
        local set = {}
        for _, r in ipairs(g.soloRoles or {}) do set[r] = true end
        for _, r in ipairs({ "TANK", "HEALER", "DAMAGER" }) do if (k[r] or 0) > 0 then set[r] = true end end
        local out = {}
        for _, r in ipairs({ "TANK", "HEALER", "DAMAGER" }) do if set[r] then out[#out + 1] = r end end
        g.soloRoles = #out > 0 and out or g.soloRoles
    end
    for _, r in ipairs(g.soloRoles or {}) do
        if r == "TANK" then g.hasTank = true elseif r == "HEALER" then g.hasHealer = true end
    end
    return g
end

local function Context()
    local c, x, y
    if MS.PlayerSpot then c, x, y = MS:PlayerSpot() end
    return { level = UnitLevel("player") or 0, records = Records(), here = x and { c = c, x = x, y = y },
             can = MS:RolesICanPlay(), limits = {}, dists = {}, styles = {} }
end

-- Every dungeon listing the game's last search found.
local lastListings = {}
function MS:GroupListings()
    local C = LFG()
    local out = {}
    lastListings = out
    if not (C and C.GetSearchResults and C.GetSearchResultInfo) then return out end
    local ok, a, b = pcall(C.GetSearchResults)
    local ids = ok and (type(a) == "table" and a or type(b) == "table" and b) or {}
    local ctx = Context()
    -- (another category picked, quests or battlegrounds: whatever it has)
    local any = MS:GroupCategory() ~= nil
    for _, id in ipairs(ids) do
        local g = ReadListing(C, id, ctx, any)
        if g then _ins(out, g) end
    end
    return out
end

-- One listing (any activity), with its members: for the details panel.
function MS:GroupListing(id)
    local C = LFG()
    if not (id and C and C.GetSearchResultInfo) then return nil end
    local g = ReadListing(C, id, Context(), true)
    return g and MS:GroupDetails(g) or nil
end

-- Who's in a listing (for a card on screen): members, open slots, people
-- you've played with, anyone from your blacklist. Read once per listing.
-- (A member's name can come from the server a moment after the rest: a
-- listing still missing one is "partial", and read again until it's whole,
-- for a few seconds at most: a name the game never gives (an older client
-- gives members' roles and classes only) isn't waited for.)
local PARTIAL_TRIES = 15
function MS:GroupDetails(g)
    if g.members and not g.partial then return g end
    local C = LFG()
    local okI, info = pcall(C.GetSearchResultInfo, g.id)
    g.members = Members(C, g.id, okI and type(info) == "table" and info or { numMembers = g.numMembers, leaderName = g.leader })
    g.partial = nil
    g._tries = (g._tries or 0) + 1
    if g._tries < PARTIAL_TRIES then
        for _, m in ipairs(g.members) do if not m.name and not m.nameless then g.partial = true end end
    end
    if not g.counts then
        g.open = Open(g.members, g.size)
        local t, h = false, false
        for _, m in ipairs(g.members) do
            if m.role == "TANK" then t = true elseif m.role == "HEALER" then h = true end
            if g.solo then
                for _, r in ipairs(m.roles or {}) do
                    if r == "TANK" then t = true elseif r == "HEALER" then h = true end
                end
            end
        end
        g.hasTank, g.hasHealer = t, h
    end
    local mates = Mates()
    g.played, g.blacklisted = {}, {}
    for _, m in ipairs(g.members) do
        if m.level then
            g.minLevel = math.min(g.minLevel or m.level, m.level)
            g.maxLevel = math.max(g.maxLevel or m.level, m.level)
        end
        if m.name then
            local short = m.name:match("^([^%-]+)") or m.name
            local mate = mates[m.name] or mates[short]
            if mate then _ins(g.played, { name = m.name, runs = mate.runs, cleared = mate.cleared }) end
            if MS.BlacklistEntry and MS:BlacklistEntry(m.name) then _ins(g.blacklisted, m.name) end
        end
    end
    return g
end

-- ── Filters and order ──────────────────────────────────────────────────────
MS.GROUP_FILTERS = { "fitsMe", "needsMe", "hasTank", "hasHealer", "hideLimit", "hideSolo",
                     "noMyClass", "noDupes", "noMyArmor" }
local FILTER_DEFAULTS = { fitsMe = true, needsMe = false, hasTank = false, hasHealer = false,
                          hideLimit = false, hideSolo = false, noMyClass = false, noDupes = false,
                          noMyArmor = false }

-- The classes in a group: whether yours is among them, and whether any is
-- there twice. (Needs its members: read only with one of these filters on,
-- and only for groups the other filters keep. A member whose class the game
-- hasn't said yet doesn't count.)
-- The armor a class wears: hunters and shamans leather, warriors and
-- paladins mail, until level 40.
local ARMOR = { MAGE = "cloth", PRIEST = "cloth", WARLOCK = "cloth", ROGUE = "leather", DRUID = "leather",
                MONK = "leather", DEMONHUNTER = "leather", HUNTER = "mail", SHAMAN = "mail", EVOKER = "mail",
                WARRIOR = "plate", PALADIN = "plate", DEATHKNIGHT = "plate" }
local BELOW_40 = { HUNTER = "leather", SHAMAN = "leather", WARRIOR = "mail", PALADIN = "mail" }
local function ArmorOf(class, level)
    if level and level < 40 and BELOW_40[class or ""] then return BELOW_40[class] end
    return ARMOR[class or ""]
end
MS.ArmorOf = ArmorOf

-- Someone in the group of your class (mine), a class twice (dupes), or in
-- the armor you wear (armor).
local function ClassClash(g, mine, dupes, armor)
    MS:GroupDetails(g)
    local seen = {}
    for _, m in ipairs(g.members or {}) do
        local c = m.class
        if c then
            if mine and c == mine then return true end
            if armor and ArmorOf(c, m.level) == armor then return true end
            if dupes and seen[c] then return true end
            seen[c] = true
        end
    end
    return false
end
function MS:GetGroupFilter(key)
    local t = self:GetSetting("groupFilters")
    local v
    if type(t) == "table" then v = t[key] end
    if v == nil then return FILTER_DEFAULTS[key] end
    return v
end
function MS:SetGroupFilter(key, on)
    local t = self:GetSetting("groupFilters")
    t = type(t) == "table" and t or {}
    t[key] = on and true or false
    self:SetSetting("groupFilters", t)
end

local FIT_RANK = { fits = 0, stretch = 1, high = 2, low = 3 }
-- The listings to show, best first: right for your level, needing a role
-- you can play, close by, newest; those you can't join this hour last.
-- Whether a listing fits what's typed in the search box: its dungeons, or
-- the leader's name (any part, any case, punctuation ignored).
-- Which of a listing's dungeons the search names (to show that one first), or nil.
-- (by the addon's name for it, "Stratholme", or the game's full one,
-- "Stratholme (Main Gate)", as the Dungeons list puts in the search)
-- (and the short names players use, as the map's search knows them: "brd",
-- "ubrs", "strat ud", "live")
local function ActivityMatches(a, q)
    if Flat(a.name):find(q, 1, true) then return true end
    for _, s in ipairs(a.dungeon and MS.DUNGEON_SHORT and MS.DUNGEON_SHORT[a.dungeon] or {}) do
        if s:sub(1, #q) == q then return true end
    end
    local full = a.info and R(a.info.fullName)
    return full and Flat(full):find(q, 1, true) and true or false
end
function MS.GroupMatchedActivity(g, query)
    local q = Flat(query)
    if q == "" then return nil end
    for _, a in ipairs(g.activities or {}) do
        if ActivityMatches(a, q) then return a end
    end
    return nil
end

-- (another category: by its title, leader or comment as well)
local function OtherMatches(g, query)
    local q = Flat(query)
    if q == "" then return true end
    for _, s in ipairs({ g.name, g.leader, g.comment }) do
        local r = R(s)
        if r and Flat(r):find(q, 1, true) then return true end
    end
    return false
end
MS._GroupOtherMatches = OtherMatches

function MS.GroupMatches(g, query)
    local q = Flat(query)
    if q == "" then return true end
    for _, a in ipairs(g.activities or {}) do
        if ActivityMatches(a, q) then return true end
    end
    if Flat(g.name):find(q, 1, true) then return true end
    if g.leader and Flat(g.leader):find(q, 1, true) then return true end
    return false
end

-- Returns the list, and how many listings there were before filtering.
-- (all: the listings already read, to filter again without asking the game;
-- query: what's typed in the search box.)
-- ── Your own group ─────────────────────────────────────────────────────────
-- How many of you there are, whether you lead (or may invite), the roles
-- you play where they're known (unknown ones as NONE), and the classes of
-- those whose role isn't. On your own: n = 1.
-- Known: yours, from the role you picked (one); another's tank or healer as
-- the game has it. The game's "damage" isn't taken as known: on WoW Forever
-- it's what anyone who hasn't picked a role in its own group finder has (a
-- healer friend came out as "damage").
local ROLE_KEYS = { TANK = true, HEALER = true, DAMAGER = true }

-- The roles each class can play (WoW Forever: the nine classic classes). A
-- class not here (none known) may play any.
local CLASS_ROLES = {
    WARRIOR = { "TANK", "DAMAGER" },
    PALADIN = { "TANK", "HEALER", "DAMAGER" },
    DRUID   = { "TANK", "HEALER", "DAMAGER" },
    PRIEST  = { "HEALER", "DAMAGER" },
    SHAMAN  = { "HEALER", "DAMAGER" },
    ROGUE   = { "DAMAGER" }, MAGE = { "DAMAGER" }, WARLOCK = { "DAMAGER" }, HUNTER = { "DAMAGER" },
}
local ALL_ROLES = { "TANK", "HEALER", "DAMAGER" }
function MS.ClassRoles(classFile) return CLASS_ROLES[classFile or ""] or ALL_ROLES end
local function CanPlay(classFile, role)
    for _, r in ipairs(MS.ClassRoles(classFile)) do if r == role then return true end end
    return false
end

-- Roles you set for others in the sign-up box (and yours), remembered by
-- name: { [name] = role } (a setting, the account's).
function MS:RememberedRole(name)
    local t = name and self:GetSetting("groupRoles")
    return type(t) == "table" and ROLE_KEYS[t[name] or ""] and t[name] or nil
end
function MS:RememberRoles(members)
    local t = self:GetSetting("groupRoles")
    t = type(t) == "table" and t or {}
    for _, m in ipairs(members) do
        if m.name and m.role and m.src ~= "class" then t[m.name] = m.role end
    end
    self:SetSetting("groupRoles", t)
end

-- Counts a party's roles (unknown ones as NONE) and lists the classes of
-- those whose role isn't known, from its members.
function MS.PartyCount(members)
    local roles, unknown = { TANK = 0, HEALER = 0, DAMAGER = 0, NONE = 0 }, {}
    for _, m in ipairs(members) do
        local r = ROLE_KEYS[m.role or ""] and m.role or "NONE"
        roles[r] = roles[r] + 1
        if r == "NONE" then unknown[#unknown + 1] = m.class or "?" end
    end
    return roles, unknown
end

-- How many of you there are, whether you lead (or may invite), and each of
-- you: { unit, name, class, classFile, role (or nil, not known), src }.
-- src, where the role came from: "mine" (the one role you picked), "game"
-- (a tank or healer as the game has it), "remembered" (set in the sign-up
-- box before), "class" (the only role the class plays). The game's
-- "damage" isn't taken as known: on WoW Forever it's what anyone who hasn't
-- picked a role in its own group finder has (a healer friend came out as
-- "damage"). Also roles (counted, unknown ones as NONE) and unknown (their
-- classes). On your own: n = 1.
-- On your own, or leading your group: whether listing it is yours to do.
-- (out of the group: the listing it had is no longer yours to show)
MS:On("GROUP_ROSTER_UPDATE", function()
    local inGroup = G("IsInGroup")
    if not (inGroup and inGroup()) then MS.groupLastListing = nil end
end)

function MS:LeadsOwnGroup()
    local inGroup, isLeader = G("IsInGroup"), G("UnitIsGroupLeader")
    if not (inGroup and inGroup()) then return true end
    return not isLeader or isLeader("player") and true or false
end

function MS:MyParty()
    local inGroup = G("IsInGroup")
    local n = (inGroup and inGroup() and GetNumGroupMembers and GetNumGroupMembers()) or 0
    if n <= 1 then return { n = 1, leader = true, canInvite = true } end
    local isLeader = G("UnitIsGroupLeader")
    local leader = isLeader and isLeader("player") and true or false
    local inRaid, assist = G("IsInRaid"), G("UnitIsGroupAssistant")
    local canInvite = leader or (inRaid and inRaid() and assist and assist("player") and true) or false
    local getRole, getClass, isUnit = G("UnitGroupRolesAssigned"), G("UnitClass"), G("UnitIsUnit")
    local raid = inRaid and inRaid()
    local members = {}
    for i = 1, n do
        local unit = raid and ("raid" .. i) or (i == n and "player" or ("party" .. i))
        local isMe = unit == "player" or (raid and isUnit and isUnit(unit, "player")) or false
        local okC, cname, cfile = pcall(getClass or error, unit)
        cname, cfile = okC and R(cname) or nil, okC and R(cfile) or nil
        local okN, name = pcall(self.UnitPlayerName, self, unit)
        name = okN and name or nil
        local game = getRole and R(getRole(unit))
        local r, src
        if isMe then
            local mine, one = self:MyRoles(), nil
            for k, on in pairs(mine) do if on then one = (one == nil) and k or false end end
            if one and CanPlay(cfile, one) then r, src = one, "mine" end
        end
        if not r and (game == "TANK" or game == "HEALER") and CanPlay(cfile, game) then r, src = game, "game" end
        if not r then
            local m = self:RememberedRole(name)
            if m and CanPlay(cfile, m) then r, src = m, "remembered" end
        end
        if not r then
            local can = MS.ClassRoles(cfile)
            if #can == 1 then r, src = can[1], "class" end
        end
        members[#members + 1] = { unit = unit, name = name, class = cname or "?", classFile = cfile,
                                  role = r, src = src, me = isMe }
    end
    local roles, unknown = MS.PartyCount(members)
    return { n = n, leader = leader, canInvite = canInvite, roles = roles, unknown = unknown, members = members }
end

-- Whether a group has room for all of you: a slot for each role you know,
-- and for each of the rest one they can play (those with fewest choices
-- first).
local function RoomFor(g, party)
    local open = { TANK = 0, HEALER = 0, DAMAGER = 0 }
    for _, r in ipairs(g.open or {}) do open[r] = (open[r] or 0) + 1 end
    for r in pairs(ROLE_KEYS) do
        if party.roles[r] > open[r] then return false end
        open[r] = open[r] - party.roles[r]
    end
    local rest = {}
    if party.members then
        for _, m in ipairs(party.members) do
            if not ROLE_KEYS[m.role or ""] then rest[#rest + 1] = MS.ClassRoles(m.classFile) end
        end
    else
        for _ = 1, party.roles.NONE or 0 do rest[#rest + 1] = ALL_ROLES end
    end
    table.sort(rest, function(a, b) return #a < #b end)
    for _, can in ipairs(rest) do
        local best
        for _, r in ipairs(can) do if open[r] > 0 and (not best or open[r] > open[best]) then best = r end end
        if not best then return false end
        open[best] = open[best] - 1
    end
    return true
end
MS._GroupRoomFor = RoomFor                 -- (for tests)

-- Returns the list, how many listings there are, and how many of those
-- (dungeons matching the search box) the filters hide.
function MS:GroupFinderList(all, query)
    local list, hidden = {}, 0
    all = all or self:GroupListings()
    -- (in a group: whether each group has room for all of you)
    local party = self:MyParty()
    self.groupParty = party
    for _, g in ipairs(all) do
        g.noRoom = (party.n > 1 and not g.solo and not g.full and not RoomFor(g, party)) or nil
    end
    local noMine, noDupes = self:GetGroupFilter("noMyClass"), self:GetGroupFilter("noDupes")
    -- (your blacklist: their groups left out altogether, a setting; needs the
    -- members, so read only when there's anyone on it)
    local noBlack = self:GetBlacklistHide() and MS.BlacklistHasAnyone and MS.BlacklistHasAnyone()
    local myClass = noMine and select(2, UnitClass("player"))
    local myArmor = self:GetGroupFilter("noMyArmor") and ArmorOf(select(2, UnitClass("player")), UnitLevel("player"))
    local F = {}                                  -- (the filters, read once, not per group)
    for _, k in ipairs({ "fitsMe", "needsMe", "hideLimit", "hideSolo", "hasTank", "hasHealer" }) do
        F[k] = self:GetGroupFilter(k)
    end
    for _, g in ipairs(all) do
        local keep = true
        local listed = g.dungeon or g.other
        local skip = noBlack and listed and ((g.leader and self:BlacklistEntry(g.leader))
            or (self:GroupDetails(g) and #(g.blacklisted or {}) > 0))
        if skip then keep = nil end
        -- (a full group, or one without room for yours: never shown)
        if g.full or g.noRoom then keep = nil end
        if F.fitsMe and (g.fit == "high" or g.fit == "low") then keep = false end
        if F.needsMe and not g.needsMe and not g.solo then keep = false end
        if F.hideLimit and g.atLimit then keep = false end
        if F.hideSolo and g.solo then keep = false end
        -- (a player on their own has no tank or healer: those filters are for groups)
        if F.hasTank and not g.hasTank then keep = false end
        if F.hasHealer and not g.hasHealer then keep = false end
        if keep and listed and (noMine or noDupes or myArmor)
            and ClassClash(g, noMine and myClass, noDupes, myArmor) then keep = false end
        if listed and keep ~= nil and (MS.GroupMatches(g, query) or (g.other and OtherMatches(g, query))) then
            if keep then _ins(list, g) else hidden = hidden + 1 end
        end
    end
    _sort(list, function(a, b)
        if (a.atLimit and 1 or 0) ~= (b.atLimit and 1 or 0) then return not a.atLimit end
        local xa, xb = (a.full or a.noRoom) and 1 or 0, (b.full or b.noRoom) and 1 or 0
        if xa ~= xb then return xa < xb end
        local fa, fb = FIT_RANK[a.fit] or 4, FIT_RANK[b.fit] or 4
        if fa ~= fb then return fa < fb end
        if a.needsMe ~= b.needsMe then return a.needsMe end
        local ta, tb = a.dist or 1e9, b.dist or 1e9
        if ta ~= tb then return ta < tb end
        return (a.age or 0) < (b.age or 0)
    end)
    return list, #all, hidden
end

-- ── What needs a click ─────────────────────────────────────────────────────
-- The game's Looking For Group window, loaded if it isn't yet.
local function Browse()
    local f = G("LFGBrowseFrame")
    if f then return f end
    local A = G("C_AddOns")
    local load = (A and A.LoadAddOn) or G("LoadAddOn")
    if load then pcall(load, "Blizzard_GroupFinder_VanillaStyle") end
    return G("LFGBrowseFrame")
end

-- Opens the game's window (on its group listing tab, if asked).
-- ── The game's own window, kept quiet while ours is open ──────────────────
-- Hidden, it still rebuilds its whole list of results on every search (on
-- WoW Forever about 20 MB of the game's memory, most of a hitch). While our
-- window is open and the game's closed, its frames don't hear the results;
-- they hear them again as soon as it opens or ours closes (it reads the
-- results afresh when it opens).
local LFG_HEARD = { "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_RESULT_UPDATED", "LFG_LIST_SEARCH_FAILED" }
local quieted

-- Looking through every frame (25,000+ on WoW Forever) is done once, and
-- again only after an addon has loaded since (the game's own windows come
-- in addons of their own): the frames found are kept (weakly) and checked
-- each time instead.
local addonsLoaded = 0
MS:On("ADDON_LOADED", function() addonsLoaded = addonsLoaded + 1 end)
local function Scanned(cache, keep)
    if cache.at == addonsLoaded and cache.found then return cache.found end
    local found = setmetatable({}, { __mode = "k" })
    local enum = G("EnumerateFrames")
    local f = enum and enum()
    while f do
        if keep(f) then found[f] = true end
        f = enum(f)
    end
    cache.found, cache.at = found, addonsLoaded
    return found
end
local function Hears(f, ev)
    if not (f and f.IsEventRegistered) then return false end
    local okR, was = pcall(f.IsEventRegistered, f, ev)
    return okR and not (MS.IsSecret and MS.IsSecret(was)) and was == true
end
local function IsGameLFG(f)
    local okN, name = pcall(f.GetName, f)
    -- (the queue status panel too: it rebuilds on every one of a search's updates)
    if okN and type(name) == "string" and (name:find("^LFG") or name:find("^QueueStatusFrame")) then return true end
    local parent = G("LFGParentFrame")
    local p, depth = f, 0
    while parent and p and depth < 8 do
        if p == parent then return true end
        local ok, up = pcall(p.GetParent, p)
        p, depth = ok and up or nil, depth + 1
    end
    return false
end
MS._lfgScan = {}
function MS:QuietGameGroupFinder(on, own)
    if not on then
        for f, evs in pairs(quieted or {}) do
            -- (heard again from the next search on. Their own handlers aren't
            -- called from here: game code run by an addon "taints" what it
            -- touches, and the game then blocks its own actions in combat)
            for _, ev in ipairs(evs) do pcall(f.RegisterEvent, f, ev) end
        end
        quieted = nil
        return
    end
    local parent = G("LFGParentFrame")
    if quieted or (parent and parent:IsShown()) then return end
    quieted = {}
    local function Quiet(f)
        if not f or f == own or quieted[f] or not f.IsEventRegistered then return end
        for _, ev in ipairs(LFG_HEARD) do
            local okR, was = pcall(f.IsEventRegistered, f, ev)
            if okR and not (MS.IsSecret and MS.IsSecret(was)) and was == true and pcall(f.UnregisterEvent, f, ev) then
                quieted[f] = quieted[f] or {}
                _ins(quieted[f], ev)
            end
        end
    end
    -- (the known ones by name first: there can be more frames than a scan reaches)
    Quiet(G("LFGBrowseFrame")); Quiet(G("QueueStatusFrame"))
    -- (the game's window and what's in it, each time: a short walk)
    local function Walk(f, depth)
        Quiet(f)
        if depth >= 8 or not f.GetChildren then return end
        local ok, kids = pcall(function() return { f:GetChildren() } end)
        for _, k in ipairs(ok and kids or {}) do Walk(k, depth + 1) end
    end
    if parent then Walk(parent, 0) end
    for f in pairs(Scanned(MS._lfgScan, IsGameLFG)) do Quiet(f) end
    -- (opened some other way: it hears them again first)
    if parent and parent.HookScript and not parent._msQuietHook then
        parent._msQuietHook = true
        parent:HookScript("OnShow", function() MS:QuietGameGroupFinder(false) end)
    end
end

-- /sb groups listeners: every frame that hears a search's results, and
-- whether it's kept quiet now (to find what's busy when results arrive).
function MS:GroupListeners()
    local enum = G("EnumerateFrames")
    local out = {}
    local parent = G("LFGParentFrame")
    out[#out + 1] = _fmt("game's window: %s; kept quiet: %s", parent and (parent:IsShown() and "shown" or "hidden") or "none",
        quieted and "yes" or "no")
    local f, n = enum and enum(), 0
    while f do
        n = n + 1
        local hears = {}
        for _, ev in ipairs(LFG_HEARD) do
            local okR, was = pcall(f.IsEventRegistered, f, ev)
            if okR and not (MS.IsSecret and MS.IsSecret(was)) and was == true then hears[#hears + 1] = ev:gsub("LFG_LIST_SEARCH_", "") end
        end
        if #hears > 0 or (quieted and quieted[f]) then
            local okD, dn = pcall(f.GetDebugName, f)
            local okN, nm = pcall(f.GetName, f)
            local name = (okD and type(dn) == "string" and dn ~= "" and dn) or (okN and nm) or "(no name)"
            out[#out + 1] = _fmt("  %s: %s%s", name, #hears > 0 and table.concat(hears, ", ") or "-",
                quieted and quieted[f] and " (kept quiet)" or "")
        end
        f = enum(f)
    end
    out[#out + 1] = _fmt("  (%d frames looked at)", n)
    local ER = G("EventRegistry")
    local tables = ER and ER.callbackTables
    if type(tables) == "table" then
        for _, kind in pairs(tables) do
            for _, ev in ipairs(LFG_HEARD) do
                local cbs = type(kind) == "table" and kind[ev]
                if type(cbs) == "table" then
                    local c = 0
                    for _ in pairs(cbs) do c = c + 1 end
                    if c > 0 then out[#out + 1] = _fmt("  EventRegistry: %s x%d", ev, c) end
                end
            end
        end
    end
    for _, line in ipairs(out) do print("|cffd4a85aMS|r " .. line) end
end

-- /sb groups listeners all: for every event the addon itself sets off, who
-- else hears it (a frame that rebuilds on each one, hidden or not, is a stutter).
local WE_CAUSE = {
    "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_RESULT_UPDATED", "LFG_LIST_SEARCH_FAILED",
    "LFG_LIST_ACTIVE_ENTRY_UPDATE", "LFG_LIST_APPLICANT_LIST_UPDATED", "LFG_LIST_APPLICANT_UPDATED",
    "LFG_LIST_APPLICATION_STATUS_UPDATED", "GET_ITEM_INFO_RECEIVED", "WHO_LIST_UPDATE", "INSPECT_READY",
}
function MS:AllListeners()
    local enum = G("EnumerateFrames")
    if not enum then return end
    local by = {}
    for _, ev in ipairs(WE_CAUSE) do by[ev] = {} end
    local f, n = enum(), 0
    while f do
        n = n + 1
        if f.IsEventRegistered then
            local name
            for _, ev in ipairs(WE_CAUSE) do
                local okR, was = pcall(f.IsEventRegistered, f, ev)
                if okR and not (MS.IsSecret and MS.IsSecret(was)) and was == true then
                    if not name then
                        local okD, dn = pcall(f.GetDebugName, f)
                        local okN, nm = pcall(f.GetName, f)
                        name = (okD and type(dn) == "string" and dn ~= "" and dn) or (okN and nm) or "(no name)"
                        local okS, shown = pcall(f.IsShown, f)
                        if okS and shown == false then name = name .. " (hidden)" end
                    end
                    _ins(by[ev], name)
                end
            end
        end
        f = enum(f)
    end
    print(_fmt("|cffd4a85aMS|r %d frames; quiet now: %s", n, quieted and "yes" or "no"))
    for _, ev in ipairs(WE_CAUSE) do
        print(_fmt("|cffd4a85aMS|r %s (%d): %s", ev, #by[ev], table.concat(by[ev], ", ")))
    end
end

function MS:OpenGameGroupFinder(listing)
    self:QuietGameGroupFinder(false)
    Browse()
    local parent = G("LFGParentFrame")
    if not parent then return false end
    if not parent:IsShown() then
        -- Shown as it is, not through the game's window manager: called from
        -- an addon, that leaves the manager "tainted", and the game then
        -- blocks its own windows in combat (the world map's quest markers,
        -- say). Where it hasn't a place yet, where the game puts such windows.
        if parent.GetNumPoints and parent:GetNumPoints() == 0 then
            parent:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
        end
        parent:Show()
    end
    if listing then
        local tab = G("LFGParentFrameTab1")
        if tab and tab.Click then pcall(tab.Click, tab) end
    end
    return true
end

-- A cheap mark of the game's current results (how many, the first and
-- last): it changes when a search comes back, whoever searched.
function MS:GroupResultsMark()
    local C = LFG()
    if not (C and C.GetSearchResults) then return "" end
    local ok, a, b = pcall(C.GetSearchResults)
    local ids = ok and (type(a) == "table" and a or type(b) == "table" and b) or {}
    return _fmt("%d:%s:%s", #ids, tostring(ids[1]), tostring(ids[#ids]))
end

-- The game's dungeon category (the one holding the most dungeons the addon
-- knows) and all its activities, as the game's own window searches them.
-- Worked out once.
local dungeonSearch
local function DungeonSearch()
    if dungeonSearch ~= nil then return dungeonSearch or nil end
    dungeonSearch = false
    local C = LFG()
    if not (C and C.GetAvailableCategories and C.GetAvailableActivities) then return nil end
    local okC, cats = pcall(C.GetAvailableCategories)
    local bestKnown = 0
    for _, cat in ipairs(okC and type(cats) == "table" and cats or {}) do
        local okA, acts = pcall(C.GetAvailableActivities, cat)
        local ids, known = {}, 0
        for _, id in ipairs(okA and type(acts) == "table" and acts or {}) do
            ids[#ids + 1] = id
            local a = Activity(id)
            if a and a.dungeon then known = known + 1 end
        end
        if known > bestKnown then bestKnown, dungeonSearch = known, { category = cat, ids = ids } end
    end
    return dungeonSearch or nil
end
MS._GroupDungeonSearch = DungeonSearch      -- for tests
function MS._GroupResetSearch() dungeonSearch = nil end

-- Which dungeons to ask for: all of them, or with "Fits my level" on, only
-- those in reach (the game sends at most a couple of hundred groups a
-- search, so asking for fewer leaves room for the ones that matter).
-- With something typed that names dungeons ("strat", "dire maul"): only
-- those (the game sends at most a couple of hundred groups a search, so
-- asking for one dungeon gets all of its groups, as the game's window does).
-- Returns the category, the activities, and whether it's narrowed by what's typed.
-- ── Categories ─────────────────────────────────────────────────────────────
-- The game's own: Dungeons, Quests & Zones, Battlegrounds, Custom, named as
-- it names them. The dungeons are the default; another can be picked.
local pickedCategory
function MS:GroupCategories()
    local C = LFG()
    local out = {}
    if not (C and C.GetAvailableCategories) then return out end
    local ds = DungeonSearch()
    local okC, cats = pcall(C.GetAvailableCategories)
    for _, cat in ipairs(okC and type(cats) == "table" and cats or {}) do
        local name
        if C.GetLfgCategoryInfo then
            local ok, t = pcall(C.GetLfgCategoryInfo, cat)
            name = ok and type(t) == "table" and R(t.name) or nil
        end
        if not name and C.GetCategoryInfo then
            local ok, n = pcall(C.GetCategoryInfo, cat)
            name = ok and R(n) or nil
        end
        out[#out + 1] = { id = cat, name = name or ("#" .. tostring(cat)), dungeons = ds ~= nil and ds.category == cat }
    end
    return out
end
-- The category picked, or nil for the dungeons.
function MS:GroupCategory() return pickedCategory end
function MS:SetGroupCategory(cat)
    local ds = DungeonSearch()
    pickedCategory = (cat and not (ds and ds.category == cat)) and cat or nil
end

function MS:GroupSearchIDs(query)
    local ds = DungeonSearch()
    -- (another category: all it has, or those whose name has what's typed)
    if pickedCategory then
        local C = LFG()
        local okA, acts = pcall(C.GetAvailableActivities, pickedCategory)
        local all, some = {}, {}
        local q = Flat(query)
        for _, id in ipairs(okA and type(acts) == "table" and acts or {}) do
            all[#all + 1] = id
            local a = Activity(id)
            local full = a and a.info and R(a.info.fullName)
            if q ~= "" and full and Flat(full):find(q, 1, true) then some[#some + 1] = id end
        end
        if #some > 0 then return pickedCategory, some, true end
        return pickedCategory, all, false
    end
    if not ds then return nil end
    local q = Flat(query)
    if q ~= "" then
        local ids = {}
        for _, id in ipairs(ds.ids) do
            local a = Activity(id)
            local info = a and a.info or {}
            if (a and Flat(a.name):find(q, 1, true)) or Flat(R(info.fullName)):find(q, 1, true) then ids[#ids + 1] = id end
        end
        if #ids > 0 then return ds.category, ids, true end
    end
    if not self:GetGroupFilter("fitsMe") then return ds.category, ds.ids end
    local level, ids = UnitLevel("player") or 0, {}
    for _, id in ipairs(ds.ids) do
        local a = Activity(id)
        local fit = a and MS.LevelFit(a.lo, a.hi, level)
        if not (a and a.dungeon) or fit == "fits" or fit == "stretch" then ids[#ids + 1] = id end
    end
    return ds.category, (#ids > 0 and ids or ds.ids)
end

-- Searches (from the Refresh button only: the game wants a click). Asked
-- the way the game's own window asks: category, no filters, no language
-- choice, not cross-faction, then the activities. If the game won't take
-- that, its own window's Refresh (whatever's picked there). Returns how.
-- The game skips searches that come too fast (a few in a row go through,
-- then it quietly stops answering for a while): a few at a time, then a
-- wait, said on the Refresh button.
local SEARCH_BURST, SEARCH_WINDOW = 3, 10
local searchTimes = {}
function MS:GroupSearchReadyIn()
    local now = GetTime()
    for i = #searchTimes, 1, -1 do
        if now - searchTimes[i] >= SEARCH_WINDOW then table.remove(searchTimes, i) end
    end
    if #searchTimes < SEARCH_BURST then return 0 end
    return math.ceil(SEARCH_WINDOW - (now - searchTimes[1]))
end
function MS._GroupSearchReset() searchTimes = {} end
function MS:GroupFinderSearch(query)
    if self:GroupSearchReadyIn() > 0 then return false, nil, "soon" end
    searchTimes[#searchTimes + 1] = GetTime()
    local C = LFG()
    local cat, ids, narrowed = self:GroupSearchIDs(query)
    if cat and C and C.Search and pcall(C.Search, cat, 0, 0, nil, false, nil, ids) then return "direct", narrowed end
    local b = Browse()
    local btn = b and b.RefreshButton
    if btn and btn.Click and pcall(btn.Click, btn) then return "game" end
    return false
end

-- ── Your own listing ───────────────────────────────────────────────────────
-- Listed the way the game's List Self button lists: the dungeons, the play
-- style (1 Learning, 2 Relaxed, 3 Competitive, 4 Carry Offered), new
-- players welcome or not, no voice chat; and the comment. Roles are the
-- game's own (the ones ticked in its window, shared with the dungeon finder).
MS.GROUP_PLAYSTYLES = { MS.LK("Learning"), MS.LK("Relaxed"), MS.LK("Competitive"), MS.LK("Carry Offered") }

-- The dungeons that can be listed, as the game's own listing window has
-- them: every activity in its dungeon category, with the game's name
-- ("Stratholme (Main Gate)") and suggested levels, in the game's order.
-- { id, name, lo, hi, fit }.
function MS:ListableDungeons()
    local ds = DungeonSearch()
    local out = {}
    if not ds then return out end
    local level = UnitLevel("player") or 0
    for i, id in ipairs(ds.ids) do
        local a = Activity(id)
        local info = a and a.info or {}
        local lo = RN(info.minLevelSuggestion) or 0
        local hi = RN(info.maxLevelSuggestion) or 0
        if lo <= 0 or hi <= 0 then lo, hi = a and a.lo, a and a.hi end
        if lo and lo <= 0 then lo = nil end
        out[#out + 1] = { id = id, name = R(info.fullName) or R(info.shortName) or (a and a.name) or tostring(id),
                          lo = lo, hi = hi, fit = MS.LevelFit(lo, hi, level),
                          order = RN(info.orderIndex) or 0, at = i }
    end
    _sort(out, function(x, y)
        if (x.hi or 0) ~= (y.hi or 0) then return (x.hi or 0) > (y.hi or 0) end
        if (x.lo or 0) ~= (y.lo or 0) then return (x.lo or 0) > (y.lo or 0) end
        if x.order ~= y.order then return x.order < y.order end
        return x.at < y.at
    end)
    return out
end

-- What can be listed for in a category of the game's: its dungeons (the
-- default, as above), or whatever another category has (quests, zones,
-- battlegrounds, custom), in the game's order.
function MS:ListableActivities(cat)
    local ds = DungeonSearch()
    if cat == nil or (ds and ds.category == cat) then return self:ListableDungeons() end
    local C = LFG()
    local out = {}
    local okA, acts = pcall(C.GetAvailableActivities, cat)
    local level = UnitLevel("player") or 0
    for i, id in ipairs(okA and type(acts) == "table" and acts or {}) do
        local a = Activity(id)
        local info = a and a.info or {}
        local lo, hi = RN(info.minLevelSuggestion) or RN(info.minLevel), RN(info.maxLevelSuggestion) or RN(info.maxLevel)
        if lo and lo <= 0 then lo = nil end
        if hi and hi <= 0 then hi = nil end
        out[#out + 1] = { id = id, name = R(info.fullName) or R(info.shortName) or tostring(id),
                          lo = lo, hi = hi or lo, fit = lo and MS.LevelFit(lo, hi or lo, level) or "fits",
                          order = RN(info.orderIndex) or 0, at = i }
    end
    _sort(out, function(x, y)
        if x.order ~= y.order then return x.order < y.order end
        return x.at < y.at
    end)
    return out
end
-- The category an activity is in (the game's), or nil for the dungeons'.
function MS:ActivityCategory(id)
    local a = Activity(id)
    local cat = a and a.info and RN(a.info.categoryID)
    local ds = DungeonSearch()
    if not cat or (ds and ds.category == cat) then return nil end
    return cat
end
-- An activity's name, as the game gives it.
function MS:ActivityName(id)
    local a = Activity(id)
    local info = a and a.info or {}
    return R(info.fullName) or R(info.shortName) or (a and a.name) or tostring(id)
end

-- Your listing as the game has it, or nil. (While the game hides its
-- details, in combat: the last ones read, hidden = true.)
local lastMine
function MS:MyListing()
    local C = LFG()
    if not (C and C.HasActiveEntryInfo and C.GetActiveEntryInfo) then return nil end
    local okH, has = pcall(C.HasActiveEntryInfo)
    if MS.IsSecret(has) then has = lastMine ~= nil end
    if not (okH and has) then lastMine = nil; return nil end
    local ok, e = pcall(C.GetActiveEntryInfo)
    if not (ok and type(e) == "table") then return nil end
    local ids = {}
    for _, id in ipairs(type(e.activityIDs) == "table" and e.activityIDs or { e.activityID }) do ids[#ids + 1] = RN(id) end
    -- (in combat the game hides its details from addons: "secret" values,
    -- which can't be compared or stored. Each read only when it can be;
    -- `hidden` says some weren't. The comment can still be shown, as given:
    -- shownComment.)
    local S = MS.IsSecret
    local hidden = S(e.comment) or S(e.generalPlaystyle) or S(e.newPlayerFriendly) or S(e.duration) or nil
    local out = { ids = ids, playstyle = RN(e.generalPlaystyle) or 0, comment = R(e.comment) or "",
             newFriendly = not S(e.newPlayerFriendly) and e.newPlayerFriendly == true, duration = RN(e.duration),
             hidden = hidden, shownComment = S(e.comment) and e.comment or nil }
    if not hidden then
        lastMine = out
        MS.groupLastListing = out             -- (kept after it's taken down, while you're in the group)
    elseif lastMine then
        out.playstyle, out.comment, out.newFriendly = lastMine.playstyle, lastMine.comment, lastMine.newFriendly
        out.duration = out.duration or lastMine.duration
        if #ids == 0 then out.ids = lastMine.ids end
        if out.comment ~= "" then out.shownComment = nil end
    end
    return out
end

-- How long you've been listed, in seconds (nil if you aren't). Counted
-- from when the addon first saw the listing (changes don't restart it); a
-- listing from before a /reload: from the game's time left (listings run
-- 30 minutes).
local listedAt
local savedListedAt                       -- (kept over a /reload: see Keep below)
function MS:ListedFor()
    local mine = self:MyListing()
    if not mine then listedAt, savedListedAt = nil, nil; return nil end
    if not listedAt and savedListedAt then listedAt, savedListedAt = savedListedAt, nil end
    if not listedAt then
        local left = mine.duration
        listedAt = time() - ((left and left > 0 and left <= 1800) and (1800 - left) or 0)
    end
    return math.max(0, time() - listedAt)
end
function MS._GroupResetListedAt() listedAt, savedListedAt = nil, nil end


-- Your roles, as the game keeps them: { TANK, HEALER, DAMAGER }.
function MS:MyRoles()
    local get = G("GetLFGRoles")
    local out = { TANK = false, HEALER = false, DAMAGER = false }
    if get then
        local ok, _, t, h, d = pcall(get)
        if ok then out.TANK, out.HEALER, out.DAMAGER = Yes(t) or false, Yes(h) or false, Yes(d) or false end
    end
    return out
end
function MS:SetMyRole(role, on)
    local get, set = G("GetLFGRoles"), G("SetLFGRoles")
    if not (get and set) then return false end
    local ok, lead, t, h, d = pcall(get)
    if not ok then return false end
    if role == "TANK" then t = on elseif role == "HEALER" then h = on else d = on end
    return (pcall(set, lead and true or false, t and true or false, h and true or false, d and true or false))
end

-- What you listed last time (to start from next time).
function MS:LastListing()
    local t = self:GetSetting("groupListing")
    return type(t) == "table" and t or { ids = {}, playstyle = 2, comment = "", newFriendly = false }
end

-- The comment box in the game's own listing window, and the frame round
-- it. The game takes a listing's comment from what was typed there (not
-- from what's sent with it, nor text an addon puts in the box), so the
-- addon's listing page borrows that box for you to type in.
function MS:GameCommentBox()
    Browse()
    local f = G("LFGListingFrame")
    local holder = f and f.ActivityView and f.ActivityView.Comment
    local box = holder and holder.EditBox
    if not (box and box.GetText and holder.SetParent) then return nil end
    return holder, box
end

-- Lists you (from a button: the game wants a click). t: { ids, playstyle,
-- comment, newFriendly } (the comment is sent too, though the game takes
-- the one typed in its own box). Already listed: changed in place, as the game's
-- own window changes it. Returns whether the game took it, and "listed"
-- or "updated".
function MS:PostListing(t)
    local C = LFG()
    if not (C and C.CreateListing) or #(t.ids or {}) == 0 then return false end
    local comment = t.comment or ""
    local data = { activityIDs = t.ids, generalPlaystyle = t.playstyle or 2,
                   newPlayerFriendly = t.newFriendly and true or false, voiceMode = 0, comment = comment }
    self:SetSetting("groupListing", { ids = t.ids, playstyle = data.generalPlaystyle, comment = comment,
                                      newFriendly = data.newPlayerFriendly })
    if self:MyListing() and C.UpdateListing then
        return (pcall(C.UpdateListing, data)), "updated"
    end
    return (pcall(C.CreateListing, data)), "listed"
end

function MS:RemoveMyListing()
    local C = LFG()
    return C and C.RemoveListing and (pcall(C.RemoveListing)) or false
end

-- Signs up for a group: asks its leader for an invite, as the game's own
-- "Group Invite" button does (a player on their own: invites them). In a
-- group of your own: only its leader signs up, by asking the other leader
-- (a whisper) whether there's room for you all; and only a leader (or a
-- raid assistant) invites. g: the listing, for its dungeon and room.
local function Party(name) local P = G("C_PartyInfo"); return (P and P[name]) or G(name) end
function MS:GroupFinderSignUp(leader, solo, g, direct)
    if not leader then return false end
    -- (a raid you can't enter without an item you don't carry: said first)
    local needKey = self:RaidNeedingFor(g)
    if needKey and self.RaidAttuned and self:RaidAttuned(needKey) == false then
        local def = self.ForeverData and self.ForeverData.RAIDS and self.ForeverData.RAIDS[needKey]
        MS.Say(_fmt(L["You don't carry the %s: you can't enter %s without it."], self:AttunementName(needKey) or "?",
            def and def.name or "?"))
    end
    local party = self:MyParty()
    if party.n > 1 then
        if solo and not party.canInvite then
            MS.Say(L["Only your group's leader can invite."])
            return false
        end
        if not solo and not party.leader then
            -- (it's your leader's to sign up; a whisper to theirs opened, to ask yourself)
            MS.Say(_fmt(L["You're in a group, so your leader signs up. A whisper to %s is open, to ask yourself."], leader))
            self:GroupFinderMessage(leader)
            return false
        end
        if not solo then
            if g and (g.noRoom or g.full) then
                MS.Say(_fmt(L["No room there for all %d of you."], party.n))
                return false
            end
            -- (the sign-up box first, to check everyone's role; sent from there)
            if not direct and MS.signUpBox and MS.signUpBox(leader, party, g) then
                return true
            end
            return self:GroupSignUpSend(leader, party, g)
        end
    end
    local fn = Party(solo and "InviteUnit" or "RequestInviteFromUnit")
    if fn and pcall(fn, leader) then
        MS.Say(_fmt(solo and L["Invited %s."] or L["Asked %s for an invite."], leader))
        return true
    end
    MS:OpenGameGroupFinder()
    MS.Say(L["Sign up in the game's Looking For Group window for now."])
    return false
end

-- The whisper asking a group's leader about room for your party: how many
-- of you, the roles known, and the classes of the rest.
function MS:GroupSignUpMessage(party, g)
    local words, r = {}, party.roles
    if r.TANK > 0 then words[#words + 1] = MS.Plural(r.TANK, "%d tank", "%d tanks") end
    if r.HEALER > 0 then words[#words + 1] = MS.Plural(r.HEALER, "%d healer", "%d healers") end
    if r.DAMAGER > 0 then words[#words + 1] = MS.Plural(r.DAMAGER, "%d damage", "%d damage") end
    for _, cname in ipairs(party.unknown or {}) do words[#words + 1] = cname end
    return _fmt(L["Hi! There are %d of us (%s). Room for us in %s?"], party.n,
        #words > 0 and table.concat(words, ", ") or "?", (g and (g.name or g.dungeon)) or "your group")
        .. " " .. L["We'll leave our group when you're ready to invite."]
end
function MS:GroupSignUpSend(leader, party, g)
    local send = G("SendChatMessage")
    if send and pcall(send, self:GroupSignUpMessage(party, g), "WHISPER", nil, leader) then
        MS.Say(_fmt(L["Asked %s if there's room for your group."], leader))
        -- (waiting for their yes: then We're joining, JoinTheirGroup)
        self.pendingJoin = { leader = leader, party = party, g = g, at = GetTime() }
        return true
    end
    return false
end

-- A whisper to the leader, in the chat box.
function MS:GroupFinderMessage(leader)
    if not leader then return false end
    local CU = G("ChatFrameUtil")
    local tell = (CU and CU.SendTell) or G("ChatFrame_SendTell")
    return tell ~= nil and (pcall(tell, leader))
end

-- Directions to a listing's dungeon.
function MS:GroupFinderDirections(dungeon)
    local e = dungeon and Entrance(dungeon)
    if not (e and MS.NavigateTo) then
        MS.Say(_fmt(L["No directions to %s yet."], tostring(dungeon)))
        return false
    end
    MS:NavigateTo({ name = e[1], map = e.map, x = e.x, y = e.y })
    MS.Say(_fmt(L["Directions to %s."], e[1]))
    return true
end

-- ── /sb groups dump ────────────────────────────────────────────────────────
-- What this client's Looking For Group offers: its functions and frames,
-- and the shape (keys and types, not the values) of a listing and a member,
-- saved for the next /reload (MythicScoreboardAccountDB.groupDump).
local function Shape(t)
    local out = {}
    if type(t) ~= "table" then return type(t) end
    for k, v in pairs(t) do out[tostring(k)] = type(v) end
    return out
end
function MS:GroupFinderDump()
    local dump = { at = time(), funcs = {}, globals = {}, frames = {} }
    local C = LFG()
    for k, v in pairs(C or {}) do if type(v) == "function" then _ins(dump.funcs, k) end end
    _sort(dump.funcs)
    for _, n in ipairs({ "LFGBrowseFrame", "LFGListingFrame", "LFGParentFrame", "PVEFrame", "LFGListApplicationDialog",
                         "LFGListApplicationDialog_Show", "ToggleLFGParentFrame", "PVEFrame_ToggleFrame",
                         "LFGBrowse_DoSearch", "LFGBrowseFrame_UpdateResults", "LFGBrowseSearchEntry_Update" }) do
        dump.globals[n] = type(G(n))
    end
    local b = Browse()
    if type(b) == "table" then
        for k, v in pairs(b) do
            if type(v) == "table" and v.GetObjectType then dump.frames[tostring(k)] = v:GetObjectType() end
        end
    end
    if C and C.GetSearchResults then
        local ok, a, bb = pcall(C.GetSearchResults)
        local ids = ok and (type(a) == "table" and a or type(bb) == "table" and bb) or {}
        dump.results = #ids
        local id = ids[1]
        if id then
            local okI, info = pcall(C.GetSearchResultInfo, id)
            dump.info = okI and Shape(info) or "error"
            if okI and type(info) == "table" then
                local aid = type(info.activityIDs) == "table" and info.activityIDs[1] or info.activityID
                if aid and C.GetActivityInfoTable then
                    local okA, act = pcall(C.GetActivityInfoTable, aid)
                    dump.activity = okA and Shape(act) or "error"
                    dump.activityName = okA and type(act) == "table" and R(act.fullName) or nil
                end
            end
            local get = C.GetSearchResultPlayerInfo or C.GetSearchResultMemberInfo
            if get then
                local okP, p = pcall(get, id, 1)
                dump.member = okP and Shape(p) or "error"
            end
            if C.GetSearchResultLeaderInfo then
                local okL, li = pcall(C.GetSearchResultLeaderInfo, id)
                dump.leaderInfo = okL and Shape(li) or "error"
            end
        end
    end
    -- The window's layout (to dress it): each piece's kind, size and place,
    -- and one listing row's pieces. No text, so no names.
    local function Layout(f)
        if type(f) ~= "table" or not f.GetObjectType then return nil end
        local out = { type = f:GetObjectType(), w = f.GetWidth and _fmt("%.0f", f:GetWidth() or 0),
                      h = f.GetHeight and _fmt("%.0f", f:GetHeight() or 0), keys = {} }
        if f.GetPoint then
            local okP, pt, rel, rp, x, y = pcall(f.GetPoint, f, 1)
            if okP and pt then
                out.point = _fmt("%s %s %s %.0f %.0f", pt, rel and rel.GetName and (rel:GetName() or "?") or "-", rp or "", x or 0, y or 0)
            end
        end
        for k, v in pairs(f) do
            if type(k) == "string" and type(v) == "table" and v.GetObjectType then
                local okT, t = pcall(v.GetObjectType, v)
                if okT then
                    local w = v.GetWidth and _fmt("%.0f", v:GetWidth() or 0) or "?"
                    local h = v.GetHeight and _fmt("%.0f", v:GetHeight() or 0) or "?"
                    local shown = v.IsShown and (v:IsShown() and "shown" or "hidden") or ""
                    out.keys[k] = _fmt("%s %sx%s %s", t, w, h, shown)
                end
            end
        end
        return out
    end
    dump.layout = { parent = Layout(G("LFGParentFrame")), browse = Layout(b), listing = Layout(G("LFGListingFrame")) }
    local box = type(b) == "table" and b.ScrollBox
    if box and box.GetFrames then
        local okF, frames = pcall(box.GetFrames, box)
        if okF and type(frames) == "table" and frames[1] then dump.layout.entry = Layout(frames[1]) end
    end
    dump.at = time()                         -- (cleared a day later: Persist.lua)
    MS.AccountDB(true).groupDump = dump
    MS.Say(_fmt("Group finder: %d functions, %d results noted. /reload to save them.", #dump.funcs, dump.results or 0))
    return dump
end

-- ── Who wants in ───────────────────────────────────────────────────────────
-- While you're listed: whispers (people asking for an invite), people asking
-- to join through the group finder, and invites to you; newest first, for
-- the listing page. { kind = "whisper" | "asks" | "invited", name, text,
-- guid, at }. Kept for half an hour, twenty at most.
MS.groupRequests = {}
local KEEP = 1800
-- (the first name: before the dash, or the space a whisper's sender can
-- carry on Forever, "First Surname")
local function Short(name) return name and (name:match("^([^%- ]+)") or name) or nil end
local function Changed() if MS.OnGroupRequests then MS.OnGroupRequests() end end

function MS:GroupRequests()
    local now, out = time(), {}
    for _, r in ipairs(self.groupRequests) do
        if now - (r.at or 0) < KEEP then out[#out + 1] = r end
    end
    self.groupRequests = out
    return out
end

-- Someone on your blacklist: their invite or ask to join turned down (a
-- setting), said in chat, and kept on the Requests tab as a line saying so
-- (who, when, your note) with Undo: for an ask to join, inviting them; for
-- an invite, asking them for one. (test: only the line, nothing turned down.)
local function TurnDown(kind, name, guid, test)
    if not test then
        if kind == "invited" then
            local decline = G("DeclineGroup")
            if decline then pcall(decline) end
        elseif kind == "asks" then
            local respond = G("RespondToInviteConfirmation")
            if guid and respond then pcall(respond, guid, false) end
        end
        -- (the game's popups for it, put away once they're up)
        local function Away()
            local hide = G("StaticPopup_Hide")
            if hide then pcall(hide, "PARTY_INVITE"); pcall(hide, "GROUP_INVITE_CONFIRMATION") end
            local popup, special = G("LFGInvitePopup"), G("StaticPopupSpecial_Hide")
            if popup and popup.IsShown and popup:IsShown() then
                if not (special and pcall(special, popup)) then pcall(popup.Hide, popup) end
            end
        end
        Away()
        if C_Timer then C_Timer.After(0, Away) end
        MS.Say(_fmt(kind == "invited" and L["Turned down an invite from %s: they're on your blacklist."]
            or L["Turned down %s's ask to join: they're on your blacklist."], Short(name)))
    end
    local list = MS.groupRequests
    for i = #list, 1, -1 do
        if list[i].kind == "declined" and Short(list[i].name) == Short(name) then table.remove(list, i) end
    end
    local r = { kind = "declined", was = kind, name = name, guid = guid, at = time(), test = test }
    MS:GroupRequestInfo(r)
    _ins(list, 1, r)
    while #list > 20 do table.remove(list) end
    Changed()
    return r
end
MS._GroupTurnDown = TurnDown

-- Undo a turned-down one: invite them (they'd asked to join), or ask them
-- for an invite (they'd invited you). From a button: the game wants a click.
function MS:GroupRequestUndo(r)
    if r.test then
        MS.Say(_fmt(r.was == "asks" and L["(Test) Would invite %s."] or L["(Test) Would ask %s for an invite."], r.name))
        self:DropGroupRequest(r)
        return true
    end
    local fn = Party(r.was == "asks" and "InviteUnit" or "RequestInviteFromUnit")
    local ok = fn and pcall(fn, r.name)
    if ok then
        MS.Say(_fmt(r.was == "asks" and L["Invited %s."] or L["Asked %s for an invite."], r.name))
        self:DropGroupRequest(r)
    end
    return ok
end

-- How many want in (the turned-down lines aren't counted).
function MS:GroupRequestCount()
    local n = 0
    for _, r in ipairs(self:GroupRequests()) do if r.kind ~= "declined" then n = n + 1 end end
    return n
end

function MS:AddGroupRequest(kind, name, text, guid)
    name = R(name)
    if not name or name == "" then return end
    if MS.BlacklistEntry and MS:BlacklistEntry(name) then
        if (kind == "invited" or kind == "asks") and self:GetBlacklistDecline() then TurnDown(kind, name, guid); return end
        if self:GetBlacklistHide() then return end
    end
    local list = self.groupRequests
    local kept
    for i = #list, 1, -1 do
        if Short(list[i].name) == Short(name) then
            kept = kept or (list[i].attRaid and list[i])
            if list[i].kind == kind then table.remove(list, i) end
        end
    end
    local r = { kind = kind, name = name, text = text and R(text) or nil, guid = guid, at = time() }
    if kept then
        r.attRaid, r.att, r.attBy, r.attAsked, r.attReply = kept.attRaid, kept.att, kept.attBy, kept.attAsked, kept.attReply
    end
    MS:GroupRequestInfo(r)
    if kind == "whisper" or kind == "asks" then MS:GroupRequestAttunement(r) end
    _ins(list, 1, r)
    while #list > 20 do table.remove(list) end
    Changed()
    return r
end

-- ── A raid that needs an item to enter ─────────────────────────────────────
-- Onyxia's Lair: every raider carries the Drakefire Amulet. Listed for it,
-- each who wants in is asked whether they carry it: their addon answers by
-- itself (a hidden message), and anyone else is asked with a click (Ask
-- about the amulet, a whisper). Their reply is read: the amulet linked, or a
-- yes ("yes", "yep", "got it"...), and Invite glows; a no is marked too.
-- r.attRaid (the raid's key), r.att ("yes" | "no"), r.attBy ("addon" |
-- "reply"), r.attAsked (when they were whispered).
local ATT_ASK, ATT_ANSWER = "A?|", "A|"

-- The raid your listing is for, if it needs an item: its key.
function MS:ListedRaidNeeding()
    local mine = self:MyListing()
    if not (mine and self.RaidKeyFor and self.RaidAttunement) then return nil end
    for _, id in ipairs(mine.ids) do
        local a = Activity(id)
        for _, name in ipairs({ a and a.name, a and a.info and R(a.info.fullName) }) do
            local key = name and self:RaidKeyFor(name)
            if key and self:RaidAttunement(key) then return key end
        end
    end
    return nil
end

-- A listing's raid that needs an item (for your own sign-up), or nil.
function MS:RaidNeedingFor(g)
    if not (g and self.RaidKeyFor and self.RaidAttunement) then return nil end
    for _, name in ipairs({ g.name, g.dungeon, g.other }) do
        local key = type(name) == "string" and self:RaidKeyFor(name)
        if key and self:RaidAttunement(key) then return key end
    end
    for _, a in ipairs(g.activities or {}) do
        local key = a.name and self:RaidKeyFor(a.name)
        if key and self:RaidAttunement(key) then return key end
    end
    return nil
end

-- The item's name, as the game has it (your language), or the addon's.
function MS:AttunementName(key)
    local need = key and self:RaidAttunement(key)
    if not need then return nil end
    local C = G("C_Item")
    local get = (C and C.GetItemInfo) or G("GetItemInfo")
    if get then
        local ok, name = pcall(get, need.item)
        if ok and type(name) == "string" and not MS.IsSecret(name) and name ~= "" then return name end
    end
    return need.name
end

function MS:GroupRequestAttunement(r)
    local key = self:ListedRaidNeeding()
    if not key then return end
    r.attRaid = key
    if r.att or r.attPinged or r.test then return end
    r.attPinged = true
    local C = G("C_ChatInfo")
    if C and C.SendAddonMessage then pcall(C.SendAddonMessage, MS.JOIN_PREFIX, ATT_ASK .. key, "WHISPER", r.name) end
end

function MS:GroupRequestAskAttunement(r)
    local name = r and r.attRaid and self:AttunementName(r.attRaid)
    if not name then return false end
    r.attAsked = time()
    if r.test then MS.Say(_fmt("(Test) " .. L["Do you have the %s?"], name)); Changed(); return true end
    local send = G("SendChatMessage")
    local ok = send and pcall(send, _fmt(L["Do you have the %s?"], name), "WHISPER", nil, r.name)
    Changed()
    return ok and true or false
end

-- A reply, read: the item linked, or yes or no in words (English: other
-- languages are left to the link). nil: neither.
local YES_FIRST = { yes = true, yep = true, yeah = true, ye = true, y = true, ya = true, yup = true, yea = true,
    ofc = true, sure = true, yah = true, yesh = true, yessir = true, aye = true }
local YES_PHRASES = { "got it", "have it", "i do", "i have", "of course", "got the", "have the", "on me" }
local NO_PHRASES = { "don't", "dont", "do not", "not yet", "nope", "nah", "haven't", "havent", "no amulet" }
function MS.ReadAttunementReply(text, item)
    if type(text) ~= "string" or MS.IsSecret(text) then return nil end
    if item and text:find("|Hitem:" .. item .. ":", 1, true) then return "yes" end
    local t = " " .. text:lower():gsub("[%p%c]", function(c) return c == "'" and "'" or " " end) .. " "
    for _, ph in ipairs(NO_PHRASES) do if t:find(" " .. ph .. " ", 1, true) or t:find(" " .. ph, 1, true) then return "no" end end
    local first = t:match("^%s*(%S+)")
    if first == "no" or first == "n" then return "no" end
    if first and YES_FIRST[first] then return "yes" end
    for _, ph in ipairs(YES_PHRASES) do if t:find(" " .. ph .. " ", 1, true) then return "yes" end end
    return nil
end

local function SetAttunement(name, answer, by)
    local any = false
    for _, r in ipairs(MS.groupRequests) do
        if r.attRaid and Short(r.name) == Short(name) and (by == "addon" or (r.attAsked and not r.att)) then
            r.att, r.attBy = answer, by
            any = true
        end
    end
    if any then Changed() end
    return any
end
MS._GroupSetAttunement = SetAttunement

-- ── Who they are ───────────────────────────────────────────────────────────
-- What the game and the addon know about someone who wants in, worked out
-- when they ask: their class and race (from the player ID the game sends),
-- their own listing if they're listed on their own (level, role, dungeons),
-- your runs together, your blacklist, and whether they're a friend or in
-- your guild. r.info = { class, classText, race, level, role, listedFor,
-- comment, played = { runs, cleared }, black = entry, friend, guild }.
local function IsFriend(name, guid)
    local FL = G("C_FriendList")
    if guid and FL and FL.IsFriend then
        local ok, yes = pcall(FL.IsFriend, guid)
        if ok and yes then return true end
    end
    if guid then
        local BN = G("C_BattleNet")
        if BN and BN.GetAccountInfoByGUID then
            local ok, acc = pcall(BN.GetAccountInfoByGUID, guid)
            if ok and acc then return true end
        end
    end
    if FL and FL.GetNumFriends and FL.GetFriendInfoByIndex then
        local okN, n = pcall(FL.GetNumFriends)
        for i = 1, (okN and n or 0) do
            local ok, f = pcall(FL.GetFriendInfoByIndex, i)
            if ok and type(f) == "table" and f.name and Short(f.name) == Short(name) then return true end
        end
    end
    return false
end
local function InGuild(name, guid)
    local isMember = G("IsGuildMember")
    if guid and isMember then
        local ok, yes = pcall(isMember, guid)
        if ok and yes then return true end
    end
    local num, info = G("GetNumGuildMembers"), G("GetGuildRosterInfo")
    if not (num and info) then return false end
    local okN, n = pcall(num)
    for i = 1, (okN and n or 0) do
        local ok, who = pcall(info, i)
        if ok and who and Short(who) == Short(name) then return true end
    end
    return false
end
function MS:GroupRequestInfo(r)
    local info = {}
    local byGuid = G("GetPlayerInfoByGUID")
    if r.guid and byGuid then
        local ok, classText, class, race = pcall(byGuid, r.guid)
        if ok then info.classText, info.class, info.race = R(classText), R(class), R(race) end
    end
    -- Listed on their own, in the last search: what they listed.
    for _, g in ipairs(lastListings) do
        if g.solo and g.leader and Short(g.leader) == Short(r.name) then
            MS:GroupDetails(g)
            local m = g.members and g.members[1]
            info.level = m and m.level
            info.role = m and m.role
            info.class = info.class or (m and m.class)
            local names = {}
            for _, a in ipairs(g.activities or {}) do names[#names + 1] = a.name end
            info.listedFor = table.concat(names, ", ")
            if type(g.comment) == "string" and g.comment ~= "" then info.comment = g.comment end
            break
        end
    end
    local mate = Mates()[r.name] or Mates()[Short(r.name)]
    if mate then info.played = { runs = mate.runs or 0, cleared = mate.cleared or 0 } end
    info.black = MS.BlacklistEntry and MS:BlacklistEntry(r.name) or nil
    info.friend = IsFriend(r.name, r.guid)
    info.guild = InGuild(r.name, r.guid)
    r.info = info
    return info
end

-- Your own group, as the game has it: each member's name, class, level,
-- role, zone, whether they're online or dead, who leads, and what's known of
-- them (Friend, Guild, runs together, your blacklist). The leader first,
-- then tanks, healers and damage, by name.
local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }
function MS:MyGroupMembers()
    local n = G("GetNumGroupMembers") and GetNumGroupMembers() or 0
    local roster = G("GetRaidRosterInfo")
    local out = {}
    if n == 0 or not roster then return out end
    for i = 1, n do
        local ok, name, rank, _, level, _, class, zone, online, dead, _, _, role = pcall(roster, i)
        name = ok and R(name)
        if name then
            local okG, guid = pcall(G("UnitGUID") or function() end, name)
            local m = { name = name, guid = okG and R(guid) or nil, class = R(class), level = RN(level),
                zone = R(zone), online = online ~= false, dead = dead and true or false,
                leader = rank == 2, assist = rank == 1,
                role = (R(role) and role ~= "NONE") and role or nil }
            MS:GroupRequestInfo(m)
            m.class = m.class or (m.info and m.info.class)
            out[#out + 1] = m
        end
    end
    table.sort(out, function(a, b)
        if a.leader ~= b.leader then return a.leader end
        local ra, rb = ROLE_ORDER[a.role or "DAMAGER"] or 3, ROLE_ORDER[b.role or "DAMAGER"] or 3
        if ra ~= rb then return ra < rb end
        return a.name < b.name
    end)
    return out
end

-- /who for one of them (from a button: the game wants a click): their
-- level, guild and where they are, a moment later. r.who = { level, guild,
-- zone, class } or { offline = true }. The game shows a /who's answer in its
-- own window (on WoW Forever, the Looking For Group window's people tab):
-- the windows that do are kept from hearing this one, and put back after.
local whoFor, watchFrame
local WHO_WINDOWS = { "LFGParentFrame", "LFGBrowseFrame", "LFGWhoListFrame", "FriendsFrame", "WhoFrame" }
-- Every frame of the game's listening for /who answers (found by looking
-- through them all: which ones do differs by client) is kept from hearing
-- them from a lookup until a while after the last one
-- (a late or second answer would otherwise still open the game's window).
local muffled, guardUntil = nil, 0
local GUARD = 8
local function Unmuffle()
    if not muffled then return end
    for _, w in ipairs(muffled) do pcall(w.RegisterEvent, w, "WHO_LIST_UPDATE") end
    muffled = nil
end
local function Muffle()
    guardUntil = GetTime() + GUARD
    if C_Timer then
        C_Timer.After(GUARD + 0.1, function() if GetTime() >= guardUntil then Unmuffle() end end)
    end
    muffled = muffled or {}
    local enum = G("EnumerateFrames")
    local own = { [watchFrame or false] = true }
    -- (the known ones by name, then those a look through every frame found
    -- listening: done once, see Scanned)
    local function Muf(w)
        if w and not own[w] and Hears(w, "WHO_LIST_UPDATE") and pcall(w.UnregisterEvent, w, "WHO_LIST_UPDATE") then
            muffled[#muffled + 1] = w
        end
    end
    for _, name in ipairs(WHO_WINDOWS) do Muf(G(name)) end
    if not enum then return end
    for w in pairs(Scanned(MS._whoScan, function(f) return Hears(f, "WHO_LIST_UPDATE") end)) do Muf(w) end
end
MS._whoScan = {}
MS._GroupWhoUnmuffle = Unmuffle                    -- for tests

-- One /who at a time, for anyone (a request, or a member of a group): the
-- answer kept by name (MS.whoCache) for ten minutes, and on the request if
-- it was for one.
MS.whoCache = {}
-- (kept by the whole name: on Forever many share a first name, "Jay
-- Breezy" and "Jay Ironhide", the surname after a dash or a space)
local function WhoKey(name) return name and (name:gsub(" ", "-")) or nil end
-- Whether a /who line is them: the whole name when both carry a second part
-- (a surname, or a realm); the first name when either doesn't (a /who on
-- your own realm leaves the realm off).
local function WhoIsThem(whoName, name)
    if not (whoName and name) then return false end
    local a, b = WhoKey(whoName), WhoKey(name)
    if a == b then return true end
    if a:find("-", 1, true) and b:find("-", 1, true) then return false end
    return Short(a) == Short(b)
end
MS._GroupWhoIsThem = WhoIsThem                    -- (for tests)
function MS:WhoFor(name)
    local w = name and MS.whoCache[WhoKey(name)]
    if w and not w.pending and GetTime() - (w.at or 0) > 600 then return nil end
    return w
end
-- (the game answers a /who only every few seconds: one sooner comes back
-- empty, so the buttons wait it out, and say how long)
local WHO_GAP, lastWho = 5, -100
function MS:WhoReadyIn()
    local left = WHO_GAP - (GetTime() - lastWho)
    return left > 0 and math.ceil(left) or 0
end
-- The game turned a /who down as too soon ("You must wait N seconds..."):
-- the lookup undone (not "not found"), and the buttons wait that long.
function MS._GroupWhoTooSoon(secs)
    local job = whoFor
    if not job then return end
    whoFor = nil
    lastWho = GetTime() - WHO_GAP + (secs or 1)
    MS.whoCache[WhoKey(job.name)] = nil
    if job.r then job.r.who = nil end
    MS.Say(_fmt(L["The game wants a moment between lookups: try Who again in %d s."], secs or 1))
    Changed()
    if MS.OnWhoResult then MS.OnWhoResult(job.name) end
end
function MS:WhoLookup(name, r)
    local FL = G("C_FriendList")
    if not (name and FL and FL.SendWho) then return false end
    local wait = self:WhoReadyIn()
    if wait > 0 then
        MS.Say(_fmt(L["Who is ready again in %d s."], wait))
        return false
    end
    lastWho = GetTime()
    if FL.SetWhoToUi then pcall(FL.SetWhoToUi, true) end
    local shown = {}
    for _, wn in ipairs(WHO_WINDOWS) do
        local w = G(wn)
        if w and w.IsShown then shown[wn] = w:IsShown() end
    end
    whoFor = { name = name, r = r, at = GetTime(), shown = shown }
    Muffle()
    local pending = { pending = true, at = GetTime() }
    MS.whoCache[WhoKey(name)] = pending
    if r then r.who = pending end
    local ok = pcall(FL.SendWho, _fmt('n-"%s"', Short(name)))
    if not ok then
        whoFor = nil
        MS.whoCache[WhoKey(name)] = nil
        if r then r.who = nil end
    end
    -- (no answer in a few seconds: the windows hear /who again regardless)
    local job = whoFor
    if job and C_Timer then
        C_Timer.After(5, function()
            if whoFor == job then
                whoFor = nil
                local none = { offline = true, at = GetTime() }
                MS.whoCache[WhoKey(name)] = none
                if r then r.who = none end
                Changed()
                if MS.OnWhoResult then MS.OnWhoResult(name) end
            end
        end)
    end
    Changed()
    if MS.OnWhoResult then MS.OnWhoResult(name) end
    return ok
end
function MS:GroupRequestWho(r) return self:WhoLookup(r.name, r) end

local function WhoArrived()
    local job = whoFor
    if not job then return end
    whoFor = nil
    local FL = G("C_FriendList")
    local found
    local okN, n = pcall(FL.GetNumWhoResults)
    for i = 1, (okN and n or 0) do
        local ok, w = pcall(FL.GetWhoInfo, i)
        if ok and type(w) == "table" and type(w.fullName) == "string" and not MS.IsSecret(w.fullName)
            and WhoIsThem(w.fullName, job.name) then found = w; break end
    end
    local who = found and { level = RN(found.level), guild = R(found.fullGuildName), zone = R(found.area),
                            class = R(found.filename), classText = R(found.classStr), race = R(found.raceStr), at = GetTime() }
        or { offline = true, at = GetTime() }
    MS.whoCache[WhoKey(job.name)] = who
    local r = job.r
    if r then
        r.who = who
        if found then
            r.info = r.info or {}
            r.info.class = r.info.class or who.class
            r.info.level = r.info.level or who.level
        end
    end
    -- (and if one opened anyway, put away again if it wasn't open before:
    -- hidden as it is, not through the game's window manager, see
    -- OpenGameGroupFinder)
    for _, wn in ipairs(WHO_WINDOWS) do
        local w = G(wn)
        if w and w.IsShown and w:IsShown() and not job.shown[wn] then pcall(w.Hide, w) end
    end
    Changed()
    if MS.OnWhoResult then MS.OnWhoResult(job.name) end
end

-- Roughly how long from somewhere in a zone (as /who names it) to a
-- dungeon's entrance, in seconds: from the middle of the zone, by the
-- directions' own estimate (your flight paths, not theirs: a rough idea).
-- nil when the zone isn't known; 0 when it's the dungeon itself.
local zoneMaps, zoneTravel, placesFlat = nil, {}, nil
local function PlacesFlat()
    local places = MS.ForeverData and MS.ForeverData.PLACES
    if places and not placesFlat then
        placesFlat = {}
        for name, map in pairs(places) do placesFlat[Flat(name)] = map end
    end
    return placesFlat
end
-- (/sb groups trace: the addon's own time each frame, by part, for the
-- slow-frame watcher in UI_GroupFinder.lua)
MS._gfWork = { read = 0, draw = 0, travel = 0, details = 0, updates = 0, scan = 0 }
local function ZoneMap(zone)
    if not zoneMaps then
        local sc = MS._groupTrace and rawget(_G, "debugprofilestop")
        local s0 = sc and sc()
        zoneMaps = {}
        local M = G("C_Map")
        if M and M.GetMapInfo then
            for id = 1, 3200 do
                local ok, info = pcall(M.GetMapInfo, id)
                if ok and type(info) == "table" and info.name and (info.mapType == 3 or info.mapType == 2) then
                    zoneMaps[Flat(info.name)] = zoneMaps[Flat(info.name)] or id
                end
            end
        end
        if s0 then MS._gfWork.scan = MS._gfWork.scan + (sc() - s0) end
    end
    if not zone then return nil end
    -- (a town or named area: the zone it's in, from the shipped list)
    PlacesFlat()
    local learned = MS.AccountDB and MS.AccountDB(false)
    learned = learned and learned.places
    local map = (placesFlat and placesFlat[Flat(zone)]) or (learned and learned[Flat(zone)]) or zoneMaps[Flat(zone)]
    if map then return map end
    return MS._GroupPlaceMore(zone)
end
-- (the further list: by zone name, some with a spot in the zone)
local moreFlat
function MS._GroupPlaceMore(place)
    local more = MS.ForeverData and MS.ForeverData.PLACES_MORE
    if not more then return nil end
    if not moreFlat then
        moreFlat = {}
        for name, e in pairs(more) do moreFlat[Flat(name)] = e end
    end
    local e = moreFlat[Flat(place)]
    local map = e and zoneMaps and zoneMaps[Flat(e[1])]
    if not map then return nil end
    return map, e[2] and e[2] / 100, e[3] and e[3] / 100
end

-- Places learned as you go: the area you're in, and the zone it's in, kept
-- (for the whole account) when the shipped list doesn't have it.
local learner = CreateFrame("Frame")
for _, ev in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do pcall(learner.RegisterEvent, learner, ev) end
learner:SetScript("OnEvent", function()
    local sub, M = G("GetSubZoneText"), G("C_Map")
    local name = sub and sub()
    if not (name and name ~= "" and M and M.GetBestMapForUnit and MS.AccountDB) then return end
    local ok, map = pcall(M.GetBestMapForUnit, "player")
    local okI, info = pcall(M.GetMapInfo, ok and map or 0)
    if not (ok and map and okI and type(info) == "table" and info.mapType == 3) then return end
    -- (known already: in the shipped lists, learned, or the zone's own
    -- name. Without the full list of the game's maps: that's a long look,
    -- left for when a distance is wanted.)
    local f = Flat(name)
    local pf = PlacesFlat()
    if (pf and pf[f]) or Flat(info.name or "") == f then return end
    local more = MS.ForeverData and MS.ForeverData.PLACES_MORE
    if more and more[name] then return end
    local learnedNow = MS.AccountDB(false)
    if learnedNow and learnedNow.places and learnedNow.places[f] then return end
    if zoneMaps and zoneMaps[f] then return end
    local acc = MS.AccountDB(true)
    acc.places = acc.places or {}
    acc.places[Flat(name)] = map
end)
function MS:TravelFromZone(zone, dungeon)
    if not (zone and dungeon) then return nil end
    if Flat(zone):find(Flat(dungeon), 1, true) or Flat(dungeon):find(Flat(zone), 1, true) then return 0 end
    local key = zone .. "|" .. dungeon
    local hit = zoneTravel[key]
    if hit ~= nil then return hit or nil end
    local map, px, py = ZoneMap(zone)
    local c, x, y
    if map and MS.OnContinent then c, x, y = MS:OnContinent(map, px or 0.5, py or 0.5) end
    local secs = c and MS._GroupTravelNow(dungeon, { c = c, x = x, y = y }) or nil
    zoneTravel[key] = secs or false
    return secs
end
MS._GroupZoneMap = ZoneMap                 -- for tests

-- /sb groups where <place>: how a place is worked out, step by step (for
-- places that show no distance).
function MS:GroupWhereCheck(place)
    local out = {}
    local function P(...) out[#out + 1] = _fmt(...) end
    local map, px, py = ZoneMap(place)
    P("%s: map %s%s", place, tostring(map), px and _fmt(" at %.2f, %.2f", px, py) or "")
    local M = G("C_Map")
    local info = map and M and M.GetMapInfo and M.GetMapInfo(map)
    if info then P("  %s, type %s, parent %s", tostring(info.name), tostring(info.mapType), tostring(info.parentMapID)) end
    if map and MS.OnContinent then
        local c, x, y = MS:OnContinent(map, px or 0.5, py or 0.5)
        P("  on continent: %s %s %s", tostring(c), tostring(x), tostring(y))
    end
    -- every map whose name holds the place (or its zone's) name
    local more = MS.ForeverData and MS.ForeverData.PLACES_MORE
    local e = more and more[place]
    local want = Flat(e and e[1] or place)
    if M and M.GetMapInfo then
        for id = 1, 3200 do
            local ok, i = pcall(M.GetMapInfo, id)
            if ok and type(i) == "table" and i.name and Flat(i.name):find(want, 1, true) then
                P("  map %d: %s, type %s, parent %s", id, i.name, tostring(i.mapType), tostring(i.parentMapID))
            end
        end
    end
    for _, line in ipairs(out) do print("|cffd4a85aMS|r " .. line) end
end
function MS._GroupZoneReset() zoneMaps, zoneTravel = nil, {} end

-- ── Trying it out: /sb groups test ─────────────────────────────────────────
-- Requests from people you know, to see the extra details: someone from
-- your run history, a friend, a guildmate, and someone on your blacklist
-- (whoever there is of each). Marked as tests: their buttons only say what
-- they'd do; Who is real.
function MS:GroupRequestTests()
    local made = {}
    local function Add(kind, name, text, why)
        local r = self:AddGroupRequest(kind, name, text)
        if r then r.test = true; made[#made + 1] = _fmt("%s (%s)", Short(name), why) end
    end
    local ok, s = pcall(MS.StatsOverview, MS)
    local best
    for _, m in ipairs(ok and s and s.mates or {}) do
        if m.name and m.name ~= UnitName("player") and (not best or (m.runs or 0) > (best.runs or 0)) then best = m end
    end
    if best then Add("whisper", best.name, "inv? have key", L["your run history"]) end
    local FL = G("C_FriendList")
    if FL and FL.GetNumFriends and FL.GetFriendInfoByIndex then
        local okN, n = pcall(FL.GetNumFriends)
        if okN and n and n > 0 then
            local okF, f = pcall(FL.GetFriendInfoByIndex, 1)
            if okF and type(f) == "table" and f.name then Add("asks", f.name, nil, L["a friend"]) end
        end
    end
    local num, info = G("GetNumGuildMembers"), G("GetGuildRosterInfo")
    if num and info then
        local okN, n = pcall(num)
        for i = 1, (okN and n or 0) do
            local okI, who = pcall(info, i)
            if okI and who and Short(who) ~= UnitName("player") then Add("whisper", who, "need a dps?", L["your guild"]); break end
        end
    end
    -- Your blacklist: what happens when one of them invites you (said, not done).
    local entries = MS.BlacklistEntries and MS:BlacklistEntries() or {}
    local black = entries[1] and (entries[1].entry.name or entries[1].key) or "Blacklistexample"
    local tr = TurnDown("invited", black, nil, true)
    if not entries[1] then tr.info.black = { note = L["(test) not really on your blacklist"] } end
    made[#made + 1] = _fmt("%s (%s)", Short(black), L["turned down: your blacklist"])
    if #made == 0 then MS.Say(L["No one to test with: no run history, friends, guild or blacklist yet."])
    else MS.Say(_fmt(L["Test requests added: %s. Their buttons only say what they'd do; Who is real."], table.concat(made, ", "))) end
    return #made
end

-- The Blacklist button on a request: on your blacklist (with a note, the
-- way the right-click menus ask), or off it again. Once they're on it, the
-- request goes the way the blacklist settings say (an invite or ask to
-- join turned down, with Undo; anything else left out when they're hidden).
function MS:GroupRequestBlacklist(r)
    if self:BlacklistEntry(r.name) then
        self:RemoveFromBlacklist(r.name)
        return false
    end
    r.blackAsk = true
    local cls = (r.info and r.info.class) or (r.who and r.who.class)
    self:AskBlacklistNote(r.name, nil, cls)
    return true
end
if MS.OnBlacklistChanged then
    MS:OnBlacklistChanged(function()
        local list = MS.groupRequests or {}
        for i = #list, 1, -1 do
            local r = list[i]
            MS:GroupRequestInfo(r)
            if r.blackAsk and r.info.black then
                r.blackAsk = nil
                if (r.kind == "invited" or r.kind == "asks") and MS:GetBlacklistDecline() then
                    table.remove(list, i)
                    TurnDown(r.kind, r.name, r.guid, r.test)
                elseif r.kind ~= "declined" and MS:GetBlacklistHide() then
                    table.remove(list, i)
                end
            end
        end
        Changed()
    end)
end

function MS:DropGroupRequest(r)
    for i, x in ipairs(self.groupRequests) do
        if x == r then table.remove(self.groupRequests, i); break end
    end
    Changed()
end

-- Answers (from buttons). Inviting someone; taking up or turning down an
-- invite to you; letting in, or not, someone asking to join.
function MS:GroupRequestInvite(r)
    if r.test then MS.Say(_fmt(L["(Test) Would invite %s."], r.name)); self:DropGroupRequest(r); return true end
    local fn = Party("InviteUnit")
    local ok = fn and pcall(fn, r.name)
    if ok then MS.Say(_fmt(L["Invited %s."], r.name)); self:DropGroupRequest(r) end
    return ok
end
-- An invite to you comes with the game's role popup (LFGInvitePopup): your
-- roles (as on the listing page) ticked in it, then its own Accept pressed,
-- so it goes exactly as if you'd answered it there.
local POPUP_ROLES = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }
local function AnswerRolePopup(yes)
    local popup = G("LFGInvitePopup")
    if not (popup and popup.IsShown and popup:IsShown()) then return nil end
    if not yes then
        local decline = G("LFGInvitePopupDeclineButton")
        if decline and decline.Click and pcall(decline.Click, decline) then return true end
        return nil
    end
    local want, any = MS:MyRoles(), false
    for role, part in pairs(POPUP_ROLES) do
        local b = G("LFGInvitePopupRoleButton" .. part)
        local check = b and b.checkButton
        if check and check.GetChecked and (not check.IsEnabled or check:IsEnabled()) then
            if (check:GetChecked() and true or false) ~= want[role] then pcall(check.Click, check) end
            if check:GetChecked() then any = true end
        end
    end
    if not any then
        MS.Say(L["Pick your role in the invite (or on your listing page) first."])
        return false
    end
    local accept = G("LFGInvitePopupAcceptButton")
    if accept and accept.Click and (not accept.IsEnabled or accept:IsEnabled()) and pcall(accept.Click, accept) then
        return true
    end
    return nil
end

function MS:GroupRequestAnswer(r, yes)
    if r.test then
        MS.Say(_fmt(yes and L["(Test) Would let %s in."] or L["(Test) Would turn %s down."], r.name))
        self:DropGroupRequest(r)
        return true
    end
    local ok
    if r.kind == "invited" then
        ok = AnswerRolePopup(yes)
        if ok == false then return false end
        if ok == nil then
            -- (no role popup: the plain invite)
            local fn = G(yes and "AcceptGroup" or "DeclineGroup")
            ok = fn and pcall(fn)
            local hide = G("StaticPopup_Hide")
            if ok and hide then pcall(hide, "PARTY_INVITE") end
        end
    elseif r.kind == "asks" then
        local respond = G("RespondToInviteConfirmation")
        if r.guid and respond then ok = pcall(respond, r.guid, yes and true or false) end
        if not ok and yes then return self:GroupRequestInvite(r) end
        local hide = G("StaticPopup_Hide")
        if ok and hide then pcall(hide, "GROUP_INVITE_CONFIRMATION") end
    end
    if ok or not yes then self:DropGroupRequest(r) end
    return ok
end

-- ── Joining another group with yours ──────────────────────────────────────
-- The game won't invite anyone already in a group, so a group that signs
-- up leaves and is invited one by one. We're joining (you, the leader, once
-- theirs says yes): their leader is whispered the names to invite, your
-- group told in its chat, the others running this addon asked (a hidden
-- message) to leave; you leave. For a few minutes after, an invite from
-- that leader is accepted for you (and for those who left too).
local JOIN_PREFIX, JOIN_WAIT, ASK_LASTS = "MSJoin", 300, 900
MS.JOIN_PREFIX = JOIN_PREFIX
-- (by first name: the game gives a name as "First", "First-Surname" or
-- "First Surname", depending on where it comes from)
local function First(n) return (n:match("^([^%-%s]+)") or n):lower() end
local function SameName(a, b)
    return type(a) == "string" and type(b) == "string" and First(a) == First(b)
end
-- The sign-up you're waiting on an answer to (for ASK_LASTS), or nil.
function MS:PendingJoin(leader)
    local p = self.pendingJoin
    if not p or GetTime() - p.at > ASK_LASTS then self.pendingJoin = nil; return nil end
    if leader and not SameName(leader, p.leader) then return nil end
    return p
end
local function Leave()
    local leave = Party("LeaveParty")
    return leave ~= nil and (pcall(leave))
end
-- An invite is matched to the leader by their player ID where it's known
-- (from their whisper back, passed on to your group), else by first name.
local function AcceptFrom(leader, guid) MS.joining = { leader = leader, guid = guid, untilT = GetTime() + JOIN_WAIT } end
function MS:AcceptsInviteFrom(name, guid)
    local j = self.joining
    if j and GetTime() > j.untilT then self.joining = nil; return false end
    if not j then return false end
    if j.any then return true end                -- (/sb groups test accept)
    if j.guid and guid then return j.guid == guid end
    return SameName(name, j.leader)
end
-- The inviter's player ID in an invite's details: the 7th of them, or (WoW
-- Forever, and later clients, which put another detail before it) the 8th.
local function InviterGUID(...)
    for i = 7, 8 do
        local v = select(i, ...)
        if type(v) == "string" and not (MS.IsSecret and MS.IsSecret(v)) and v:find("^Player%-") then return v end
    end
    return nil
end
MS._InviterGUID = InviterGUID                -- (for tests)
function MS:JoinTheirGroup()
    local p = self:PendingJoin()
    local party = self:MyParty()
    if not p or party.n <= 1 then return false end
    local names = {}
    -- (both of a WoW Forever name's parts, as people write them: "Jay Breezy")
    for _, m in ipairs(party.members) do names[#names + 1] = m.name and MS.DisplayName(m.name) or "?" end
    local send = G("SendChatMessage")
    if send then
        pcall(send, _fmt(L["Please invite: %s"], table.concat(names, ", ")), "WHISPER", nil, p.leader)
        local ch = (G("IsInRaid") and G("IsInRaid")()) and "RAID" or "PARTY"
        pcall(send, _fmt(L["Joining %s's group: leave the group and accept their invite."], Short(p.leader)), ch)
        local C = G("C_ChatInfo")
        if C and C.SendAddonMessage then pcall(C.SendAddonMessage, JOIN_PREFIX, "J|" .. p.leader .. "|" .. (p.guid or ""), ch) end
    end
    AcceptFrom(p.leader, p.guid)
    self.pendingJoin = nil
    Leave()
    MS.Say(_fmt(L["Left your group. %s's invite is accepted for you for the next 5 minutes."], Short(p.leader)))
    return true
end
-- Asked by your leader (We're joining): Leave group leaves, and the other
-- leader's invite is accepted for you.
function MS:LeaveToJoin(leader, guid)
    AcceptFrom(leader, guid)
    Leave()
    MS.Say(_fmt(L["Left your group. %s's invite is accepted for you for the next 5 minutes."], Short(leader)))
    return true
end

-- ── /sb groups test: the joining pieces, tried for real ───────────────────
-- On your own: which of the game's functions are there, how your name comes
-- back, and whether a hidden message and a whisper to yourself arrive (with
-- the sender's player ID). /sb groups test invite: the next invite anyone
-- sends you in 10 minutes is shown, detail by detail (not accepted).
-- /sb groups test accept: the next invite from anyone in 2 minutes accepted.
local joinTest                               -- { got = {}, whisper = }
local TEST_WHISPER = "MythicScoreboard test whisper (ignore)"
local function TP(fmt, ...) print("|cffd4a85aMS|r " .. _fmt(fmt, ...)) end
local function YesNo(v) return v and "|cff40ff40yes|r" or "|cffff4040no|r" end
function MS:GroupJoinTest(arg)
    if arg == "accept" then
        -- (the next invite, from anyone, accepted as a join accepts it)
        self.joining = { any = true, untilT = GetTime() + 120 }
        TP("The next invite from anyone in the next 2 minutes is accepted, as joining a group would accept it.")
        return
    end
    if arg == "invite" then
        self._inviteProbe = GetTime() + 600
        TP("Watching the next invite for 10 minutes: have anyone invite you. Its details are shown here; it isn't accepted.")
        return
    end
    TP("Joining test:")
    for _, path in ipairs({ "C_PartyInfo.LeaveParty", "LeaveParty", "AcceptGroup", "StaticPopup_Hide",
                            "C_ChatInfo.SendAddonMessage", "C_ChatInfo.RegisterAddonMessagePrefix",
                            "SendChatMessage", "UnitGroupRolesAssigned", "GetLFGRoles", "UnitClass" }) do
        local t, field = path:match("^(.-)%.(.+)$")
        local v = t and G(t) and G(t)[field] or (not t and G(path))
        TP("  %s: %s", path, YesNo(type(v) == "function"))
    end
    local first, second = UnitName("player")
    local kept = self:UnitPlayerName("player")
    TP("  Your name: the game gives %q and %q; kept as %q, shown as %q", tostring(first), tostring(second),
        tostring(kept), tostring(kept and MS.DisplayName(kept)))
    local _, cfile = UnitClass("player")
    TP("  Your class: %s, which plays %s", tostring(cfile), table.concat(MS.ClassRoles(cfile), ", "))
    joinTest = { got = {} }
    local C, send = G("C_ChatInfo"), G("SendChatMessage")
    local okB, errB
    if C and C.SendAddonMessage then
        -- (to your full name: WoW Forever finds no one by a first name alone)
        okB, errB = pcall(C.SendAddonMessage, JOIN_PREFIX, "T|full", "WHISPER", kept or first)
    end
    -- (WoW Forever: a whisper to a first name alone finds no one; the full name does)
    local okW = send and pcall(send, TEST_WHISPER, "WHISPER", nil, kept or first)
    -- The sign-up whisper and the names to invite, as your group (or, on
    -- your own, a sample group of four) would send them: whispered to you.
    local party = self:MyParty()
    local sample = party.n <= 1
    if sample then
        local mine
        for k, on in pairs(self:MyRoles()) do if on then mine = (mine == nil) and k or false end end
        local can = MS.ClassRoles(cfile)
        local members = {
            { name = kept or first, class = cfile, classFile = cfile, role = (#can == 1 and can[1]) or mine or nil },
            { name = "Lumina-Brightwater", class = "Priest", classFile = "PRIEST", role = "HEALER" },
            { name = "Shadestep-Ravenshadow", class = "Rogue", classFile = "ROGUE", role = "DAMAGER" },
            { name = "Aldric-Stonehelm", class = "Paladin", classFile = "PALADIN", role = "TANK" },
        }
        party = { n = #members, members = members }
        party.roles, party.unknown = MS.PartyCount(members)
    end
    local signUp = self:GroupSignUpMessage(party, { name = "Upper Blackrock Spire" })
    local names = {}
    for _, m in ipairs(party.members or {}) do names[#names + 1] = m.name and MS.DisplayName(m.name) or "?" end
    local invite = _fmt(L["Please invite: %s"], table.concat(names, ", "))
    TP("  The sign-up whisper (%s, %d characters of 255): whispered to you", sample and "a sample group of four" or "your group", #signUp)
    if send then pcall(send, signUp, "WHISPER", nil, kept or first) end
    TP("  Please invite (%d characters of 255): whispered to you", #invite)
    if send then pcall(send, invite, "WHISPER", nil, kept or first) end
    TP("  Sent yourself a hidden message and a whisper; results in 4 seconds...")
    C_Timer.After(4, function()
        local t = joinTest
        joinTest = nil
        if not t then return end
        TP("  Hidden message to %q: %s%s", tostring(kept or first), YesNo(t.got["T|full"]),
            okB == false and (" (" .. tostring(errB) .. ")") or (t.got["T|full"] and (", from " .. t.got["T|full"]) or ""))
        local w = t.whisper
        TP("  Whisper to yourself: %s%s", YesNo(w), okW and "" or " (not sent)")
        if w then
            TP("    from %q; its player ID: %s (%s)", tostring(w.sender), YesNo(w.guid), tostring(w.guid))
            TP("    that name matches yours: %s", YesNo(SameName(w.sender, kept or first)))
        end
        -- (the ask your group would see, from the hidden message's path: a sample)
        local from = t.got["T|full"]
        if from and MS.onJoinAsked then MS.onJoinAsked(from, "Test Leader", nil, true) end
        TP("  For invites: /sb groups test invite, then have anyone invite you.")
    end)
end

local watch = CreateFrame("Frame")
watchFrame = watch
-- ── Kept over a /reload ────────────────────────────────────────────────────
-- When you've been listed and who wants in, saved as the game logs out or
-- reloads (MythicScoreboardDB.groupFinder = { savedAt, listedAt, requests }),
-- and taken back on the way in if that was moments ago (a /reload or a
-- quick relog): an older save is from a listing long gone.
local KEEP_OVER = 600
local KEPT_FIELDS = { "kind", "name", "text", "guid", "at", "was", "test",
    "attRaid", "att", "attBy", "attAsked", "attReply", "attPinged" }
local function SaveGroupFinder()
    local db = G("MythicScoreboardDB")
    if type(db) ~= "table" then return end
    local reqs = {}
    for _, r in ipairs(MS.groupRequests) do
        local c = {}
        for _, k in ipairs(KEPT_FIELDS) do
            local v = r[k]
            if type(v) ~= "table" and not MS.IsSecret(v) then c[k] = v end
        end
        reqs[#reqs + 1] = c
    end
    db.groupFinder = { savedAt = time(), listedAt = MS:MyListing() and listedAt or nil,
        requests = #reqs > 0 and reqs or nil }
end
local function LoadGroupFinder()
    local db = G("MythicScoreboardDB")
    local kept = type(db) == "table" and db.groupFinder
    if type(db) == "table" then db.groupFinder = nil end
    if type(kept) ~= "table" or type(kept.savedAt) ~= "number" then return end
    if time() - kept.savedAt > KEEP_OVER then return end
    if type(kept.listedAt) == "number" then savedListedAt = kept.listedAt end
    if type(kept.requests) == "table" and #MS.groupRequests == 0 then
        for _, c in ipairs(kept.requests) do
            if type(c) == "table" and type(c.name) == "string" and type(c.kind) == "string" then
                MS:GroupRequestInfo(c)
                MS.groupRequests[#MS.groupRequests + 1] = c
            end
        end
        if #MS.groupRequests > 0 then Changed() end
    end
end
MS._GroupSave, MS._GroupLoad = SaveGroupFinder, LoadGroupFinder      -- (for tests)

for _, ev in ipairs({ "CHAT_MSG_WHISPER", "PARTY_INVITE_REQUEST", "GROUP_INVITE_CONFIRMATION", "GROUP_ROSTER_UPDATE",
                      "PARTY_INVITE_CANCEL", "WHO_LIST_UPDATE", "CHAT_MSG_SYSTEM", "LFG_LIST_ACTIVE_ENTRY_UPDATE",
                      "CHAT_MSG_ADDON", "PLAYER_LOGIN", "PLAYER_LOGOUT" }) do
    pcall(watch.RegisterEvent, watch, ev)
end
local wasListed
watch:SetScript("OnEvent", function(_, event, a1, a2, ...)
    if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
        -- No longer listed (taken down, run out, or the group filled): the
        -- requests it brought in are done with.
        local now = MS:MyListing() ~= nil
        if wasListed and not now and #MS.groupRequests > 0 then
            for i = #MS.groupRequests, 1, -1 do MS.groupRequests[i] = nil end
            Changed()
        end
        wasListed = now
    elseif event == "CHAT_MSG_WHISPER" then
        -- (the 12th of the whisper's details is the sender's player ID)
        local guid = select(10, ...)
        -- (a reply about the amulet, from someone asked: read before it's
        -- kept as a request, so the answer goes with it)
        -- (not listed: a test request about a raid stands in, so a whisper
        -- to yourself can be tried)
        local key = MS:ListedRaidNeeding()
        if not key then
            for _, r in ipairs(MS.groupRequests) do
                if r.test and r.attRaid then key = r.attRaid; break end
            end
        end
        local need = key and MS:RaidAttunement(key)
        if need then
            -- (what they said back, kept to show: read as yes or no or not)
            if type(a1) == "string" and not MS.IsSecret(a1) and not MS.IsSecret(a2) then
                local any = false
                for _, r in ipairs(MS.groupRequests) do
                    if r.attRaid and r.attAsked and Short(r.name) == Short(a2) then r.attReply = a1; any = true end
                end
                if any then Changed() end
            end
            local answer = MS.ReadAttunementReply(a1, need.item)
            if answer then SetAttunement(a2, answer, "reply") end
        end
        if MS:MyListing() then MS:AddGroupRequest("whisper", a2, a1, guid) end
        -- (the leader you signed up with, answering: the We're joining box)
        if joinTest and a1 == TEST_WHISPER then joinTest.whisper = { sender = a2, guid = guid }; return end
        local p = MS:PendingJoin(a2)
        if p then
            if type(guid) == "string" and guid:find("^Player%-") then p.guid = guid end
            if MS.onJoinReply then MS.onJoinReply() end
        end
    elseif event == "PLAYER_LOGIN" then
        local C = G("C_ChatInfo")
        if C and C.RegisterAddonMessagePrefix then pcall(C.RegisterAddonMessagePrefix, JOIN_PREFIX) end
        LoadGroupFinder()
    elseif event == "PLAYER_LOGOUT" then
        -- (a /reload too: what's kept for the way back in)
        SaveGroupFinder()
    elseif event == "CHAT_MSG_ADDON" then
        -- Your leader's We're joining: asked whether to leave.
        local sender = select(2, ...)
        if a1 ~= JOIN_PREFIX or type(a2) ~= "string" or type(sender) ~= "string" then return end
        if MS.IsSecret and (MS.IsSecret(a2) or MS.IsSecret(sender)) then return end
        if joinTest and a2:find("^T|") then joinTest.got[a2] = sender; return end
        -- (a leader asking whether you carry a raid's item; your answer)
        local askKey = a2:match("^A%?|(%w+)$")
        if askKey then
            local carried = MS.RaidAttuned and MS:RaidAttuned(askKey)
            local C = G("C_ChatInfo")
            if carried ~= nil and C and C.SendAddonMessage then
                pcall(C.SendAddonMessage, JOIN_PREFIX, ATT_ANSWER .. askKey .. "|" .. (carried and "1" or "0"), "WHISPER", sender)
            end
            return
        end
        local ansKey, ans = a2:match("^A|(%w+)|([01])$")
        if ansKey then SetAttunement(sender, ans == "1" and "yes" or "no", "addon"); return end
        local leader, guid = a2:match("^J|([^|]+)|?(.*)$")
        if leader and not SameName(sender, MS:UnitPlayerName("player")) and MS.onJoinAsked then
            MS.onJoinAsked(sender, leader, guid ~= "" and guid or nil)
        end
    elseif event == "PARTY_INVITE_REQUEST" then
        -- (from the leader you're joining: accepted)
        local inviter = InviterGUID(a1, a2, ...)
        if MS._inviteProbe and GetTime() < MS._inviteProbe then
            -- (/sb groups test invite: its details, as they came)
            MS._inviteProbe = nil
            local all = { a1, a2, ... }
            TP("Invite details:")
            for i = 1, select("#", a1, a2, ...) do
                local v = all[i]
                local note = (type(v) == "string" and v:find("^Player%-")) and "  <- a player ID" or ""
                TP("  %d: %s (%s)%s", i, tostring(v), type(v), note)
            end
            TP("  read as the inviter's player ID: %s", tostring(inviter))
        end
        if MS:AcceptsInviteFrom(a1, inviter) then
            local accept, hide = G("AcceptGroup"), G("StaticPopup_Hide")
            if accept and pcall(accept) then
                if hide then pcall(hide, "PARTY_INVITE") end
                MS.joining = nil
                MS.Say(_fmt(L["Joined %s's group."], Short(a1)))
                return
            end
        end
        MS:AddGroupRequest("invited", a1, nil, inviter)
    elseif event == "WHO_LIST_UPDATE" then
        WhoArrived()
    elseif event == "CHAT_MSG_SYSTEM" then
        -- (only while a lookup's out: the game's "wait N seconds" for /who)
        if whoFor and type(a1) == "string" and a1:find("/who", 1, true) then
            local secs = tonumber(a1:match("(%d+)"))
            if secs then MS._GroupWhoTooSoon(secs) end
        end
    elseif event == "GROUP_INVITE_CONFIRMATION" then
        local nextOne, info = G("GetNextPendingInviteConfirmation"), G("GetInviteConfirmationInfo")
        local guid = nextOne and select(2, pcall(nextOne))
        if guid and info then
            local ok, _, name = pcall(info, guid)
            if ok and name then MS:AddGroupRequest("asks", name, nil, guid) end
        end
    elseif event == "PARTY_INVITE_CANCEL" then
        -- (the invite answered in the game's popup, or taken back)
        for i = #MS.groupRequests, 1, -1 do
            if MS.groupRequests[i].kind == "invited" then table.remove(MS.groupRequests, i) end
        end
        Changed()
    elseif event == "GROUP_ROSTER_UPDATE" then
        -- Someone who's joined is no longer waiting.
        local changed = false
        for i = #MS.groupRequests, 1, -1 do
            local r = MS.groupRequests[i]
            local inParty = G("UnitInParty")
            local inGroup = inParty and (inParty(Short(r.name)) or inParty(r.name))
            if inGroup then table.remove(MS.groupRequests, i); changed = true end
        end
        if changed then Changed() end
    end
end)
