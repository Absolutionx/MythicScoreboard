-- Raids (WoW Forever): each raid you're in, recorded as you go, in the shape
-- the raid window and the in-run frame draw (UI_Raid.lua, UI_RaidFrame.lua):
--
--   run = { id, raid (its key in ForeverData.RAIDS), name, size, bosses,
--           bossNames, startedAt, lastAt, time, killed, wipes, resetAt,
--           pulls = { { s, e, kill, name, encounter, pull, stats, at } },
--           players = { { name, class, role, group, guid, me, damage,
--                         healing, taken, kicks, dispels, deaths,
--                         deathLog = { { t, by } } } },
--           loot = { { link, who, boss, t } }, live }
--
-- Times (s, e, t) are seconds from the run's start. A pull's stats are each
-- player's numbers in that fight: the damage meter's totals at its end less
-- those at its start. Kept per character, newest first (MythicScoreboardDB
-- .raidRuns, as many as Raids to keep says). Going back into the same raid before it resets
-- (and within CONTINUE_WITHIN) carries on the same run.
--
-- Also: the raids you're saved to this week (MS:RaidLockouts), whether you
-- carry what a raid needs to enter (MS:RaidAttuned), and raid entrances
-- learned as you walk in (MS:RaidDoors).

local MS = _G["MythicScoreboard"]
local Secret = MS.IsSecret or function() return false end
local Readable, Num = MS.Readable, MS.ReadableNumber
local _floor, _max, _ins = math.floor, math.max, table.insert
local function G(n) return rawget(_G, n) end

local CONTINUE_WITHIN = 6 * 3600       -- seconds: back in the same raid within this, the same run
local METER_EVERY     = 5              -- seconds between damage meter readings
local TICK            = 1              -- seconds between looks at who's dead, while in a raid
local BOSS_WINDOW     = 120            -- seconds after a kill that loot is that boss's
local DOOR_NEAR       = 0.01           -- two learned entrances closer than this are one

local RAIDS = MS.ForeverData and MS.ForeverData.RAIDS or {}
local TYPE = { damage = 0, healing = 2, kicks = 5, dispels = 6, taken = 7 }
local FIELDS = { "damage", "healing", "taken", "kicks", "dispels" }

-- ── Which raid ─────────────────────────────────────────────────────────────
-- A raid's key from its name (or one of its other names) or instance ID.
function MS:RaidKeyFor(name, instanceID)
    for key, def in pairs(RAIDS) do
        if instanceID and def.instanceID == instanceID then return key end
        if name == def.name then return key end
        for _, a in ipairs(def.aka or {}) do if name == a then return key end end
    end
end

-- The raid you're in: its name, size and instance ID, or nil.
local function Here()
    local ok, name, kind, _, _, maxPlayers, _, _, instanceID = pcall(GetInstanceInfo)
    if not ok or kind ~= "raid" or type(name) ~= "string" or Secret(name) or name == "" then return nil end
    return name, tonumber(maxPlayers), tonumber(instanceID)
end
MS._RaidHereInfo = Here                      -- (for tests)

local Reconcile                             -- (below: a run's bosses as the raid's are now)
local reconciled = false                    -- (done once a session, on the first look)
function MS:RaidRuns()
    local db = rawget(_G, "MythicScoreboardDB")
    if type(db) ~= "table" then return {} end
    db.raidRuns = db.raidRuns or {}
    if not reconciled then
        reconciled = true
        for _, run in ipairs(db.raidRuns) do pcall(Reconcile, run) end
    end
    return db.raidRuns
end

-- ── Bosses ─────────────────────────────────────────────────────────────────
-- The boss an encounter is: by its ID (the raid's list, or one learned), or
-- by its name. An encounter not in the list is learned (account-wide), so
-- the next time it's known by its ID whatever language it's reported in.
local function Learned()
    local acc = MS.AccountDB(true)
    acc.raidEncounters = acc.raidEncounters or {}
    return acc.raidEncounters
end
local function BossFor(run, encounterID, name)
    local def = RAIDS[run.raid]
    encounterID = Num(encounterID)
    if type(name) ~= "string" or Secret(name) then name = nil end
    for _, b in ipairs(def and def.bosses or {}) do
        if encounterID and b.encounter == encounterID then return b.name end
    end
    local known = encounterID and Learned()[encounterID]
    if known then return known end
    if not name then return nil end
    local lower, found = name:lower(), name
    for _, b in ipairs(def and def.bosses or {}) do
        if b.name:lower() == lower then found = b.name end
    end
    if encounterID then Learned()[encounterID] = found end
    return found
end

local function BossIndex(run, name)
    for i, n in ipairs(run.bossNames) do if n == name then return i end end
    _ins(run.bossNames, name)                -- (one not in the list: it's a boss here too)
    run.bosses = _max(run.bosses or 0, #run.bossNames)
    return #run.bossNames
end

-- ── The run ────────────────────────────────────────────────────────────────
local function ResetIn()
    local D = G("C_DateAndTime")
    local ok, s = false, nil
    if D and D.GetSecondsUntilWeeklyReset then ok, s = pcall(D.GetSecondsUntilWeeklyReset) end
    s = ok and Num(s)
    return s and s > 0 and s or 7 * 86400
end

local current                               -- the run being recorded, while in its raid

-- Whether a run is cleared: every boss down; or, in a raid with bosses
-- behind a locked door (locked = true: Barrow Deeps' last three), every one
-- before the door down, while none behind it has been fought this run.
local function Cleared(run)
    local def = RAIDS[run.raid]
    local killed, fought = {}, {}
    for _, p in ipairs(run.pulls or {}) do
        if p.name then fought[p.name] = true end
        if p.kill and p.name then killed[p.name] = true end
    end
    local all, open, anyLocked, lockedFought = true, true, false, false
    for _, name in ipairs(run.bossNames or {}) do
        if not killed[name] then all = false end
    end
    for _, b in ipairs(def and def.bosses or {}) do
        if b.locked then
            anyLocked = true
            if fought[b.name] then lockedFought = true end
        elseif not killed[b.name] then
            open = false
        end
    end
    if #(run.bossNames or {}) == 0 then return false end
    return all or (anyLocked and open and not lockedFought)
end
MS._RaidCleared = Cleared                    -- (for tests)

-- A run's boss list as the raid's is now (a run kept from when the list
-- had more, or fewer: Barrow Deeps was taken for five bosses in 2.26.2, it
-- has eight), with any boss fought there that isn't on it kept. Cleared:
-- its time stops at the last kill.
function Reconcile(run)
    local def = RAIDS[run.raid]
    if not def then return end
    local names, seen = {}, {}
    for _, b in ipairs(def.bosses or {}) do names[#names + 1] = b.name; seen[b.name] = true end
    local killedNames = {}
    for _, p in ipairs(run.pulls or {}) do
        if p.name and not seen[p.name] then names[#names + 1] = p.name; seen[p.name] = true end
        if p.kill and p.name then killedNames[p.name] = true end
    end
    run.bossNames, run.bosses = names, #names
    local killed, lastKill = 0, nil
    for _ in pairs(killedNames) do killed = killed + 1 end
    for _, p in ipairs(run.pulls or {}) do
        if p.kill and p.e and (not lastKill or p.e > lastKill) then lastKill = p.e end
    end
    run.killed = killed
    if lastKill and Cleared(run) then
        run.clearedAt = run.clearedAt or lastKill
        run.time = run.clearedAt
    else
        run.clearedAt = nil
    end
end
MS._RaidReconcile = Reconcile                -- (for tests)

local function NewRun(key, name, size)
    local def = RAIDS[key]
    local names = {}
    for i, b in ipairs(def and def.bosses or {}) do names[i] = b.name end
    local now = time()
    local run = {
        id = now .. "-" .. math.random(1000, 9999), raid = key, name = def and def.name or name,
        size = (def and def.size) or size or 10, bosses = #names, bossNames = names,
        startedAt = now, lastAt = now, time = 0, killed = 0, wipes = 0, resetAt = now + ResetIn(),
        pulls = {}, players = {}, loot = {},
        -- (as for dungeons, with "Start the clock on the first pull": the
        -- clock waits for the first pull, trash or boss)
        waiting = MS.GetStartOnPull and MS:GetStartOnPull() and true or nil,
    }
    local runs = MS:RaidRuns()
    _ins(runs, 1, run)
    MS:TrimRaids()
    return run
end

-- Raids kept: the setting's number (Raids to keep), the oldest go. The raid
-- you're in stays whatever the number.
function MS:TrimRaids()
    local runs, keep = self:RaidRuns(), self:GetRaidHistoryLimit()
    local i = #runs
    while #runs > keep and i >= 1 do
        if runs[i] ~= current then table.remove(runs, i) end
        i = i - 1
    end
end

-- The run to carry on in this raid, or nil: the latest of this raid, if
-- it's recent, before its reset, and not cleared.
local function Continuing(key, name)
    local now = time()
    for _, run in ipairs(MS:RaidRuns()) do
        if (key and run.raid == key) or (not key and run.name == name) then
            -- (cleared or not: the same lockout's the same run, a /reload after
            -- the last boss included)
            if now - (run.lastAt or 0) <= CONTINUE_WITHIN and now < (run.resetAt or 0) then
                return run
            end
            return nil
        end
    end
end

local function Now(run) return time() - run.startedAt end
-- The raid's time: up to its last boss once they're all down (the clock
-- stops there, though you stay in), else counting while you're in it.
local function Elapsed(run) return run.clearedAt or Now(run) end
function MS.RaidElapsed(run)
    if run.clearedAt then return run.clearedAt end
    -- (waiting for the first pull: held at 0. Tick keeps moving startedAt
    -- up while it waits, so anything counting from startedAt on its own
    -- would run ahead of it)
    if run.waiting then return 0 end
    if run.live and run.startedAt then return time() - run.startedAt end
    return run.time or 0
end

-- Raid changes have listeners of their own (the raid window, the in-run
-- frame, the map): MS:Changed would redraw the dungeon views too.
local listeners = {}
function MS:OnRaidChanged(fn) listeners[#listeners + 1] = fn end
local function RaidChanged(what)
    for _, fn in ipairs(listeners) do pcall(fn, what) end
end

-- ── Players ────────────────────────────────────────────────────────────────
-- Everyone in the raid, added as they come (kept when they leave). A role:
-- a tank or healer the game knows, a main tank, one set in the group
-- finder's sign-up box, the class's only role; else healer if they heal
-- more than they hit, damage otherwise (looked at again on each reading).
local byName, byGUID = {}, {}
local function Index(run)
    byName, byGUID = {}, {}
    for _, p in ipairs(run.players) do
        byName[p.name] = p
        if p.guid then byGUID[p.guid] = p end
    end
end

local function Units()
    local out = {}
    local n = (G("GetNumGroupMembers") and GetNumGroupMembers()) or 0
    if G("IsInRaid") and IsInRaid() then
        for i = 1, n do out[#out + 1] = "raid" .. i end
    else
        out[1] = "player"
        for i = 1, _max(0, n - 1) do out[#out + 1] = "party" .. i end
    end
    return out
end

local function GuessRole(p)
    if p.roleKnown then return p.roleKnown end
    if (p.healing or 0) > (p.damage or 0) then return "HEALER" end
    return "DAMAGER"
end

-- (a name the game hasn't loaded yet: "Unknown", in the client's language)
local function Unnamed(name)
    return name == nil or name == "" or name == G("UNKNOWNOBJECT") or name == "Unknown"
end

local function Roster(run)
    local raid = G("IsInRaid") and IsInRaid()
    -- Kept from before as "Unknown" with nothing to them: let go (they're
    -- added again by name once the game has it).
    for i = #run.players, 1, -1 do
        local p = run.players[i]
        if Unnamed(p.name) and (p.damage or 0) == 0 and (p.healing or 0) == 0 and (p.taken or 0) == 0
                and (p.deaths or 0) == 0 then
            if byName[p.name] == p then byName[p.name] = nil end
            if p.guid and byGUID[p.guid] == p then byGUID[p.guid] = nil end
            table.remove(run.players, i)
        end
    end
    -- (who's in the group now: marked again each look; those who've left
    -- keep their numbers, but aren't counted among the raid's roles)
    for _, p in ipairs(run.players) do p.inGroup = false end
    for i, unit in ipairs(Units()) do
        local name = MS:UnitPlayerName(unit)
        if Unnamed(name) then name = nil end     -- (not yet: the next look)
        if name then
            local guid = MS.UnitGUIDReadable and MS.UnitGUIDReadable(unit)
            local p = (guid and byGUID[guid]) or byName[name]
            -- (written down as "Unknown" before the game had their name:
            -- named now)
            if p and Unnamed(p.name) then
                if byName[p.name] == p then byName[p.name] = nil end
                p.name = name; byName[name] = p
            end
            if not p then
                p = { name = name, class = "UNKNOWN", role = "DAMAGER", damage = 0, healing = 0, taken = 0,
                      kicks = 0, dispels = 0, deaths = 0, deathLog = {} }
                _ins(run.players, p)
                byName[name] = p
            end
            if guid then p.guid = guid; byGUID[guid] = p end
            p.inGroup = true
            local okC, _, cfile = pcall(UnitClass, unit)
            cfile = okC and Readable(cfile)
            if cfile then p.class = cfile end
            p.me = (unit == "player" or (G("UnitIsUnit") and UnitIsUnit(unit, "player"))) or nil
            local known
            local okR, r = pcall(G("UnitGroupRolesAssigned") or error, unit)
            r = okR and Readable(r)
            if r == "TANK" or r == "HEALER" then known = r end
            if raid and G("GetRaidRosterInfo") then
                local ok, _, _, sub, _, _, _, _, _, _, rrole = pcall(G("GetRaidRosterInfo"), i)
                if ok then
                    p.group = Num(sub) or p.group
                    if not known and Readable(rrole) == "MAINTANK" then known = "TANK" end
                end
            end
            known = known or (MS.RememberedRole and MS:RememberedRole(name))
            if not known and MS.ClassRoles then
                local can = MS.ClassRoles(p.class)
                if #can == 1 then known = can[1] end
            end
            p.roleKnown = known
            p.role = GuessRole(p)
        end
    end
end

-- ── The damage meter ───────────────────────────────────────────────────────
-- Everyone's totals from the meter's overall session. What the meter held
-- before the run (or before it started over) is each player's base: kept
-- off, so only this raid counts.
local function Sessions()
    local C = G("C_DamageMeter")
    if not (C and C.GetCombatSessionFromType) then return nil end
    if C.IsDamageMeterAvailable and not C.IsDamageMeterAvailable() then return nil end
    local overall = (G("Enum") and Enum.DamageMeterSessionType and Enum.DamageMeterSessionType.Overall) or 0
    local out = {}
    for field, t in pairs(TYPE) do
        local ok, s = pcall(C.GetCombatSessionFromType, overall, t)
        if ok and type(s) == "table" then out[field] = s end
    end
    if out.damage and MS.IsMeterHidden and MS:IsMeterHidden(out.damage) then return nil end
    return out
end

-- Each player's meter totals now: { [player] = { damage =, ... } }.
local function MeterTotals(run, s)
    local shim = { players = byName }
    local out = {}
    for field, session in pairs(s) do
        for _, src in ipairs(session.combatSources or {}) do
            local amt = Num(src.totalAmount) or 0
            local p = MS:PlayerForMeterSource(src, shim)
                or (MS.PetOwnerForSource and MS:PetOwnerForSource(src, shim))
            if p then
                out[p] = out[p] or {}
                out[p][field] = (out[p][field] or 0) + amt
                -- (the meter's own per second, as the dungeon scoreboard and
                -- the game's meter show it)
                local aps = Num(src.amountPerSecond)
                if aps then out[p][field .. "PS"] = (out[p][field .. "PS"] or 0) + aps end
            end
        end
    end
    return out
end

local function ReadMeter(run)
    local s = Sessions()
    if not s then return nil end
    local dur = s.damage and Num(s.damage.duration) or 0
    local totals = MeterTotals(run, s)
    -- (the meter started over: what was counted stays, the new totals go on top)
    local over = run._meterDur and dur + 2 < run._meterDur
    if over then
        for _, p in ipairs(run.players) do
            p.base = p.base or {}
            for _, f in ipairs(FIELDS) do p.base[f] = p[f] or 0 end
        end
    end
    -- Time in combat this raid (run.inCombat; run.combat, counted wrongly
    -- from the session's duration by a test build, is left alone), as the meter counts it: the
    -- rates are over it, as the game's own meter has them, not over the
    -- whole night with its walking and waiting. The session's duration is
    -- the time since the meter started, so the meter's time in combat is
    -- read from its own rates instead: anyone's total over their per second
    -- (the same time for everyone in the session). Counted from what it was
    -- at the first reading (and again after a /reload, or the meter
    -- starting over), on top of what was counted before.
    local ct
    local best = 0
    for _, src in ipairs(s.damage and s.damage.combatSources or {}) do
        local amt, aps = Num(src.totalAmount) or 0, Num(src.amountPerSecond) or 0
        if aps > 0 and amt > best then best, ct = amt, amt / aps end
    end
    local changed = false
    if ct then
        if run._ctBase == nil or run._rebase or over then
            run._combatBase, run._ctBase = run.inCombat or 0, (over and 0) or ct
            -- (a raid kept from before this was counted: the meter's time is
            -- all of it if it's no longer than the raid itself, the meter
            -- started with the raid)
            if run.inCombat == nil and not over and run.startedAt and ct <= time() - run.startedAt then run._ctBase = 0 end
        end
        local combat = (run._combatBase or 0) + _max(0, ct - run._ctBase)
        changed = combat ~= run.inCombat
        run.inCombat = combat
    end
    run._meterDur = dur
    for _, p in ipairs(run.players) do
        local t = totals[p] or {}
        if not p.base or run._rebase then
            -- (new to the run, or back in it: what the meter has now that
            -- isn't counted yet isn't this raid's)
            p.base = {}
            for _, f in ipairs(FIELDS) do p.base[f] = (p[f] or 0) - (t[f] or 0) end
        end
        for _, f in ipairs(FIELDS) do
            local v = _max(0, (p.base[f] or 0) + (t[f] or 0))
            if v ~= (p[f] or 0) then changed = true end
            p[f] = v
        end
        -- Per second, as the dungeons have it: the meter's own figure, when
        -- everything the meter has for them is this raid's (nothing from
        -- before it to leave out); otherwise worked out over the time in
        -- combat, in the window.
        for _, f in ipairs({ "damage", "healing" }) do
            local ps = t[f .. "PS"]
            local own = math.abs(p.base[f] or 0) < 1
            local v = (own and ps) or nil
            if v ~= p[f .. "PS"] then changed = true end
            p[f .. "PS"] = v
        end
        p.role = GuessRole(p)
    end
    run._rebase = nil
    return true, changed
end

local function Snapshot(run)
    local out = {}
    for _, p in ipairs(run.players) do
        out[p.name] = { p.damage or 0, p.healing or 0, p.taken or 0, p.kicks or 0, p.dispels or 0 }
    end
    return out
end

-- ── Deaths ─────────────────────────────────────────────────────────────────
-- Looked at each second while in the raid: someone dead who wasn't.
local wasDead = {}
local function LookAtDeaths(run, prime)
    for _, unit in ipairs(Units()) do
        local name = MS:UnitPlayerName(unit)
        local p = name and byName[name]
        if p then
            local ok, dead = pcall(UnitIsDeadOrGhost, unit)
            dead = ok and not Secret(dead) and dead and true or false
            -- (only deaths in the raid: not someone in the group dying out in
            -- the world, nor before the first pull)
            local here = unit == "player" or not MS.InDungeonWithMe or MS:InDungeonWithMe(unit)
            if dead and not wasDead[name] and not prime and here and not run.waiting then
                p.deaths = (p.deaths or 0) + 1
                p.deathLog = p.deathLog or {}
                _ins(p.deathLog, { t = Now(run) })
                RaidChanged("run")
            end
            wasDead[name] = dead
        end
    end
end

-- ── Fights ─────────────────────────────────────────────────────────────────
local fight                                 -- the pull going on: { pull, before }
local ToPhase

local function PullCount(run, name)
    local n = 0
    for _, p in ipairs(run.pulls) do if p.name == name then n = n + 1 end end
    return n
end

-- The boss being fought now: a boss frame's unit; where a fight has none
-- (WoW Forever's Onyxia), the boss itself as someone targets it: yours,
-- your focus, or anyone's in the raid. A boss is a skull (level -1) or the
-- game's "worldboss": an add targeted is never taken for her.
local function IsBoss(u)
    local ok, e = pcall(UnitExists, u)
    if not (ok and e) or Secret(e) then return false end
    if G("UnitCanAttack") and not UnitCanAttack("player", u) then return false end
    local okC, cls = pcall(G("UnitClassification") or error, u)
    if okC and not Secret(cls) and cls == "worldboss" then return true end
    local okL, lvl = pcall(G("UnitLevel") or error, u)
    return okL and not Secret(lvl) and lvl == -1
end
function MS.RaidBossUnit()
    for i = 1, 5 do
        local u = "boss" .. i
        if UnitExists(u) then return u end
    end
    if IsBoss("target") then return "target" end
    if IsBoss("focus") then return "focus" end
    local raid = G("IsInRaid") and IsInRaid()
    for i = 1, (raid and 40 or 4) do
        local u = (raid and "raid" or "party") .. i .. "target"
        if IsBoss(u) then return u end
    end
end

-- Her health in percent, where the game lets it be read (nil if not).
local function BossHealth()
    local u = MS.RaidBossUnit()
    if not u then return nil end
    local ok, hp = pcall(G("UnitHealth"), u)
    local ok2, max = pcall(G("UnitHealthMax"), u)
    if ok and ok2 and not Secret(hp) and not Secret(max) and type(hp) == "number"
            and type(max) == "number" and max > 0 then
        return _floor(hp / max * 100 + 0.5)
    end
    -- (hidden: the game's own percent, if that can be read)
    local UHP = G("UnitHealthPercent")
    if UHP then
        local cc = G("CurveConstants")
        local okP, pct = pcall(UHP, u, true, cc and cc.ScaleTo100)
        if okP and type(pct) == "number" and not Secret(pct) then
            return _floor((pct <= 1 and pct * 100 or pct) + 0.5)
        end
    end
    return nil
end
MS._RaidBossHealth = BossHealth              -- (the in-run frame shows it)

-- Pulls over whose numbers aren't in yet (p.before): worked out once out of
-- combat and the meter reads. True if any was.
local function Settle(run)
    local waiting = false
    for _, p in ipairs(run.pulls) do if p.before and p.e then waiting = true break end end
    if not waiting then return false end
    local InCombat = G("InCombatLockdown")
    if (InCombat and InCombat()) or (G("UnitAffectingCombat") and UnitAffectingCombat("player")) then return false end
    if not ReadMeter(run) then return false end
    for _, p in ipairs(run.pulls) do
        if p.before and p.e then
            local before = p.before
            p.stats = {}
            for _, pl in ipairs(run.players) do
                local b = before[pl.name] or { 0, 0, 0, 0, 0 }
                local d = { _max(0, (pl.damage or 0) - b[1]), _max(0, (pl.healing or 0) - b[2]), _max(0, (pl.taken or 0) - b[3]),
                            _max(0, (pl.kicks or 0) - b[4]), _max(0, (pl.dispels or 0) - b[5]) }
                if d[1] > 0 or d[2] > 0 or d[3] > 0 or d[4] > 0 or d[5] > 0 then p.stats[pl.name] = d end
            end
            p.before = nil
        end
    end
    RaidChanged("run")
    return true
end

local function FightStart(encounterID, name)
    local run = current
    if not run then return end
    -- (a boss as the first pull: the clock starts with it)
    if run.waiting then run.waiting, run.startedAt = nil, time() end
    local boss = BossFor(run, encounterID, name)
    if not boss then return end
    BossIndex(run, boss)
    ReadMeter(run)
    -- (a boss behind the locked door, fought after those before it were down:
    -- not cleared after all, the clock going again)
    if run.clearedAt then
        for _, b in ipairs((RAIDS[run.raid] or {}).bosses or {}) do
            if b.locked and b.name == boss then run.clearedAt = nil end
        end
    end
    local p = { s = Now(run), name = boss, encounter = Num(encounterID), pull = PullCount(run, boss) + 1, phase = 1 }
    -- (who was in the raid for it: its list shows them, not those gone)
    Roster(run)
    p.roster = {}
    for _, pl in ipairs(run.players) do if pl.inGroup then p.roster[pl.name] = true end end
    _ins(run.pulls, p)
    fight = { pull = p, before = Snapshot(run) }
    run.lastAt = time()
    RaidChanged("run")
end

local function FightEnd(encounterID, name, success)
    local run = current
    if not run or not fight then return end
    local p = fight.pull
    p.e = _max(p.s, Now(run))
    p.kill = success == 1 or nil
    -- That fight's numbers: the totals once the meter can be read again, less
    -- those at the pull. (The fight ends while everyone's still in combat,
    -- and the game hides the meter's numbers then: read now, they'd be the
    -- same as at the pull and the fight would show nothing.) Until then the
    -- pull shows no numbers; kept over a /reload (p.before).
    p.before = fight.before
    p.stats = {}
    Settle(run)
    if p.kill then
        local first = true
        for _, q in ipairs(run.pulls) do if q ~= p and q.kill and q.name == p.name then first = false end end
        if first then run.killed = (run.killed or 0) + 1 end
        -- (the last boss down, or the last before a locked door: the raid's
        -- time stops at this kill)
        if not run.clearedAt and Cleared(run) then run.clearedAt = p.e end
        run.lastKill, run.lastKillAt = p.name, GetTime()
    else
        p.at = run._pct
        run.wipes = (run.wipes or 0) + 1
    end
    run._pct = nil
    fight = nil
    run.lastAt, run.time = time(), Elapsed(run)
    RaidChanged("run")
end
MS._RaidFightStart, MS._RaidFightEnd = FightStart, FightEnd      -- (for tests)

-- ── Loot ───────────────────────────────────────────────────────────────────
-- Everyone's loot from chat (and the game's loot event): gear of uncommon
-- or better, with the boss killed in the two minutes before.
local recentLoot = {}
local function Looted(who, link)
    local run = current
    if not run or type(who) ~= "string" or type(link) ~= "string" or Secret(who) or Secret(link) then return end
    -- (gear from green up; anything else from blue up: Onyxia's head, a
    -- bag, a sack of gems; not the greys and the white trade goods)
    local q = MS._LootQuality and MS._LootQuality(link)
    local gear = not MS._LootIsGear or MS._LootIsGear(link)
    if q and q < (gear and 2 or 3) then return end
    if not q and not gear then return end
    local p = MS:PlayerByName(who, { players = byName })
    local name = p and p.name or who
    local key = name .. (link:match("item:(%d+)") or link)       -- (the game's line and chat's: one item)
    if recentLoot[key] and GetTime() - recentLoot[key] < 15 then return end
    recentLoot[key] = GetTime()
    local boss = run.lastKillAt and GetTime() - run.lastKillAt <= BOSS_WINDOW and run.lastKill or nil
    _ins(run.loot, { link = link, who = name, boss = boss, t = Now(run) })
    RaidChanged("run")
end
MS._RaidLooted = Looted                      -- (for tests)

-- ── Entrances ──────────────────────────────────────────────────────────────
-- Where you stood before the loading screen into a raid: its entrance,
-- learned account-wide (Barrow Deeps has three).
function MS:RaidDoors()
    local acc = MS.AccountDB()
    return acc and acc.raidDoors or {}
end
-- Every raid entrance: those known (ForeverData.RAID_ENTRANCES) and those
-- learned, a learned one left out where the same raid has a known one on
-- that map (the spot before the loading screen is a few steps from it, or
-- down the cave it's in).
function MS:RaidEntrances()
    local D = MS.ForeverData or {}
    local out = {}
    for _, e in ipairs(D.RAID_ENTRANCES or {}) do out[#out + 1] = e end
    for _, d in ipairs(MS:RaidDoors()) do
        local dup = false
        for _, e in ipairs(D.RAID_ENTRANCES or {}) do
            if e.raid == d.raid and e.map == d.map then dup = true end
        end
        if not dup then out[#out + 1] = { d.name, raid = d.raid, map = d.map, x = d.x, y = d.y } end
    end
    return out
end

local function LearnDoor(key, name)
    local door = MS.ForeverDoorJustUsed and MS.ForeverDoorJustUsed()
    if not door then return end
    local acc = MS.AccountDB(true)
    acc.raidDoors = acc.raidDoors or {}
    for _, d in ipairs(acc.raidDoors) do
        if d.map == door.map and (d.x - door.x) ^ 2 + (d.y - door.y) ^ 2 <= DOOR_NEAR ^ 2 then return end
    end
    _ins(acc.raidDoors, { name = (RAIDS[key] and RAIDS[key].name) or name, raid = key,
                          map = door.map, x = door.x, y = door.y })
    RaidChanged("doors")
end

-- ── In a raid, or not ──────────────────────────────────────────────────────
local ticker, meterAt = nil, 0
-- The pull going on moved on to a phase (never back).
ToPhase = function(run, phase)
    local p = fight and fight.pull
    if not p or phase <= (p.phase or 1) then return end
    p.phaseAt = p.phaseAt or {}
    for k = (p.phase or 1) + 1, phase do p.phaseAt[k] = Now(run) end
    p.phase = phase
    RaidChanged("run")
end

local function Tick()
    local run = current
    if not run then return end
    -- Waiting for the first pull: the clock held at 0 until someone in the
    -- raid is in combat (trash or a boss).
    if run.waiting then
        if fight or (MS.GroupInCombat and MS:GroupInCombat()) then
            run.waiting = nil
            RaidChanged("run")
        else
            run.startedAt = time()
        end
    end
    run.lastAt, run.time = time(), Elapsed(run)
    LookAtDeaths(run)
    if fight then
        local pct = BossHealth()
        run._pct = pct or run._pct
        -- A boss with phases (Onyxia): the phase she's in, by her health, and
        -- when each began.
        local def = RAIDS[run.raid]
        if pct and def and def.phases then
            local phase = 1
            for _, at in ipairs(def.phases) do if pct <= at then phase = phase + 1 end end
            ToPhase(run, phase)
        end
    end
    -- (a pull's numbers, as soon as out of combat: not waiting for the next reading)
    if not fight and Settle(run) then meterAt = GetTime() end
    if GetTime() - meterAt >= METER_EVERY then
        meterAt = GetTime()
        -- (new numbers: the raid window drawn again with them)
        local _, changed = ReadMeter(run)
        if changed then RaidChanged("meter") end
    end
end

local function Stop()
    if ticker then ticker:Cancel(); ticker = nil end
    if current then
        if fight then FightEnd(nil, nil, 0) end
        pcall(Settle, current)                -- (a pull's numbers, if they can be read now; else next time in)
        current.live = nil
        current.lastAt, current.time = time(), Elapsed(current)
        current = nil
        RaidChanged("run")
    end
end

-- A raid whose run you deleted while in it: not recorded again until you leave.
local deletedIn

function MS:CheckRaid()
    local name, size, instanceID = Here()
    if not name then deletedIn = nil end
    if not name or self:GetSetting("raidTracking") == false then Stop(); return nil end
    local key = self:RaidKeyFor(name, instanceID)
    if current and ((key and current.raid == key) or (not key and current.name == name)) then return current end
    if deletedIn and deletedIn == (key or name) then return nil end
    Stop()
    local run = Continuing(key, name)
    if not run then
        if self.AutoResetMeter then self:AutoResetMeter() end
        run = NewRun(key, name, size)
        LearnDoor(key, name)
    else
        if not run.live then LearnDoor(key, name) end
        run._rebase = true                   -- (the meter may have counted elsewhere since)
    end
    current = run
    run.live = true
    Index(run)
    Roster(run)
    -- A pull left open (a /reload or a disconnect in the fight): still going,
    -- it carries on (its numbers from now); over, it's closed as a wipe.
    local last = run.pulls[#run.pulls]
    if last and not last.e then
        local busy = G("IsEncounterInProgress")
        if busy and busy() then
            fight = { pull = last, before = Snapshot(run) }
        else
            last.e = _max(last.s, (run.lastAt or time()) - run.startedAt)
            run.wipes = (run.wipes or 0) + 1
        end
    end
    wipe(wasDead)
    LookAtDeaths(run, true)                  -- (dead coming in: not a new death)
    meterAt = 0
    ticker = ticker or C_Timer.NewTicker(TICK, function() pcall(Tick) end)
    RaidChanged("run")
    return run
end

-- Deleting a raid from the history (the one going on too: then nothing more
-- is recorded in that raid until you leave it).
function MS:DeleteRaidRun(run)
    local runs = self:RaidRuns()
    if run == current then
        if ticker then ticker:Cancel(); ticker = nil end
        fight, current = nil, nil
        local name, _, instanceID = Here()
        deletedIn = name and (self:RaidKeyFor(name, instanceID) or name)
    end
    for i = #runs, 1, -1 do if runs[i] == run then table.remove(runs, i) end end
    RaidChanged("run"); RaidChanged("history")
end

-- All of it (a raid going on carries on, as the dungeons' history).
function MS:ClearRaidHistory()
    local runs = self:RaidRuns()
    for i = #runs, 1, -1 do
        if runs[i] ~= current then self:DeleteRaidRun(runs[i]) end
    end
end

-- The raid being recorded now (you're in it), or nil.
function MS:CurrentRaid() return current end

local function Check() pcall(MS.CheckRaid, MS) end
MS:OnSettingChanged("raidTracking", Check)
MS:OnSettingChanged("raidHistoryLimit", function() MS:TrimRaids(); RaidChanged("history") end)          -- (off: stops now; on: starts if you're in one)
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
    MS:On(ev, function() C_Timer.After(1, Check); C_Timer.After(4, Check) end)
end
MS:On("GROUP_ROSTER_UPDATE", function() if current then Roster(current) end end)
-- (a name the game had as "Unknown" when they joined, loaded now)
MS:On("UNIT_NAME_UPDATE", function(_, unit)
    if current and type(unit) == "string" and (unit:find("^raid%d") or unit:find("^party%d")) then Roster(current) end
end)
MS:On("ENCOUNTER_START", function(_, encounterID, name) if current then FightStart(encounterID, name) end end)
MS:On("ENCOUNTER_END", function(_, encounterID, name, _, _, success)
    if current then FightEnd(encounterID, name, success) end
end)
-- A boss's yell as a phase begins (Onyxia: "...from above!", "It seems
-- you'll need another lesson").
-- When the game hides what's said (in a boss fight, often), what comes is
-- still a sign, but a weak one: any monster's yell or emote, and Onyxia may
-- say more in phase 1 than her pull. So: only her own (when who said it can
-- be read), and none taken as a new phase in a pull's first PHASE_SIGN_AFTER
-- seconds (her phase 2, at 65%, is never that soon). Each one is noted on the
-- pull (p.signs: { t, kind, from }) to see what a fight really sends.
local PHASE_SIGN_AFTER = 40
local function Sign(kind, text, from)
    if not (current and fight) then return nil end
    local def = RAIDS[current.raid]
    if not def then return nil end
    local p = fight.pull
    local t = Now(current) - (p.s or 0)
    local who = (type(from) == "string" and not Secret(from) and from ~= "") and from or nil
    p.signs = p.signs or {}
    if #p.signs < 40 then
        p.signs[#p.signs + 1] = { t = t, kind = kind, from = who or "?",
            said = (type(text) == "string" and not Secret(text)) and text:sub(1, 60) or nil }
    end
    -- (someone else's: not hers)
    if who and p.name and who ~= p.name then return nil end
    return def, p, t
end

MS:On("CHAT_MSG_MONSTER_YELL", function(_, text, from)
    local def, _, t = Sign("yell", text, from)
    if not def then return end
    if type(text) == "string" and not Secret(text) then
        for phase, words in pairs(def.phaseYells or {}) do
            if text:find(words, 1, true) then ToPhase(current, phase) end
        end
        return
    end
    -- (the words hidden by the game: her yells counted instead, after the
    -- first moments of the pull)
    local order = def.phaseByYellCount
    if not order then return end
    fight.yells = (fight.yells or 0) + 1
    -- (past the list: its last, so a yell held back early still counts later)
    local phase = order[math.min(fight.yells, #order)]
    if phase and (phase <= 1 or t >= PHASE_SIGN_AFTER) then ToPhase(current, phase) end
end)
-- A boss's emote that comes only in one phase (Onyxia's Deep Breath, in the
-- air): that phase at least, its words hidden or not; hers, and not in the
-- pull's first moments.
MS:On("CHAT_MSG_MONSTER_EMOTE", function(_, text, from)
    local def, _, t = Sign("emote", text, from)
    if def and def.phaseByEmote and t >= PHASE_SIGN_AFTER then ToPhase(current, def.phaseByEmote) end
end)
-- You feared, in a fight whose boss fears only in one phase (Onyxia's
-- Bellowing Roar, once she's landed): that phase at least. Known from the
-- game's loss of control (its kind, when it can be read), or else from its
-- "while fleeing" errors as you try to act; not in the pull's first moments.
local function Feared()
    if not (current and fight) then return end
    local def = RAIDS[current.raid]
    if not (def and def.phaseByFear) then return end
    local t = Now(current) - (fight.pull.s or 0)
    if t < PHASE_SIGN_AFTER then return end
    ToPhase(current, def.phaseByFear)
end
local FEAR_KINDS = { FEAR = true, FEAR_MECHANIC = true }
MS:On("LOSS_OF_CONTROL_ADDED", function(_, unit, index)
    if unit and unit ~= "player" then return end
    local LOC = G("C_LossOfControl")
    if not (LOC and LOC.GetActiveLossOfControlData) then return end
    local ok, e = pcall(LOC.GetActiveLossOfControlData, index or 1)
    local kind = ok and type(e) == "table" and e.locType
    if type(kind) == "string" and not Secret(kind) and FEAR_KINDS[kind] then Feared() end
end)
MS:On("UI_ERROR_MESSAGE", function(_, _, text)
    if type(text) ~= "string" or Secret(text) then return end
    for _, k in ipairs({ "SPELL_FAILED_FLEEING", "ERR_ATTACK_FLEEING" }) do
        local s = G(k)
        if type(s) == "string" and s ~= "" and text == s then Feared(); return end
    end
end)

-- A boss's casts, timed: start to end. The game hides which spell a boss
-- casts in its fight, but not that a cast started and finished, so a phase
-- whose change comes with a cast of its own length is known by that length
-- (phaseByCast: { during = phase, min, max seconds, to = phase }). Only a
-- boss's (its level shown as "??", one you can attack). One cast can come
-- on several units at once (her target, a nameplate, the raid's targets):
-- each a cast bar of its own, started together; they're kept as one cast.
local castStart, castDone, lastCastAt = {}, {}, nil
local function IsBossUnit(unit)
    if type(unit) ~= "string" then return false end
    local okL, level = pcall(G("UnitLevel"), unit)
    if not (okL and level == -1) then return false end
    local okA, can = pcall(G("UnitCanAttack"), "player", unit)
    return okA and can == true
end
local function CastRules()
    if not (current and fight) then return nil end
    local def = RAIDS[current.raid]
    return def and def.phaseByCast
end
MS:On("UNIT_SPELLCAST_START", function(_, unit, _, _, bar)
    if bar == nil or Secret(bar) or not CastRules() or not IsBossUnit(unit) then return end
    if castStart[bar] then return end
    local now = GetTime()
    -- (the same cast on another unit: started with the last one)
    if lastCastAt and now - lastCastAt < 0.8 then castStart[bar] = lastCastAt; return end
    lastCastAt = now
    castStart[bar] = now
end)
local function CastOver(bar)
    if bar == nil or Secret(bar) then return nil end
    local s = castStart[bar]
    castStart[bar] = nil
    return s
end
MS:On("UNIT_SPELLCAST_SUCCEEDED", function(_, _, _, _, bar)
    local s = CastOver(bar)
    local rules = CastRules()
    if not (s and rules) or castDone[s] then return end
    castDone[s] = true
    local took = GetTime() - s
    local phase = fight.pull.phase or 1
    for _, r in ipairs(rules) do
        if phase == r.during and took >= r.min and took < r.max then ToPhase(current, r.to) end
    end
end)
MS:On("UNIT_SPELLCAST_STOP", function(_, _, _, _, bar) CastOver(bar) end)
MS:On("UNIT_SPELLCAST_INTERRUPTED", function(_, _, _, _, bar) CastOver(bar) end)
MS:On("ENCOUNTER_START", function() castStart, castDone, lastCastAt = {}, {}, nil end)

MS:On("CHAT_MSG_LOOT", function(_, text)
    if not current or not MS._ParseLootMessage then return end
    local ok, who, item = pcall(MS._ParseLootMessage, MS, text)
    if ok and who and item then Looted(who, item) end
end)
MS:On("ENCOUNTER_LOOT_RECEIVED", function(_, _, _, link, _, who) if current then Looted(who, link) end end)

-- ── Lockouts ───────────────────────────────────────────────────────────────
-- The raids you're saved to this week: { [key or name] = { name, reset
-- (seconds left), killed, total, bosses = { { name, killed } } } }.
local lockouts, lockoutsAt = {}, 0
local function ReadLockouts()
    local out = {}
    local n = G("GetNumSavedInstances") and Num(G("GetNumSavedInstances")()) or 0
    for i = 1, n do
        local ok, name, _, reset, _, locked, extended, _, isRaid, _, _, numEnc, progress = pcall(G("GetSavedInstanceInfo"), i)
        if ok and type(name) == "string" and not Secret(name) and isRaid and (locked or extended) then
            local e = { name = name, reset = Num(reset) or 0, killed = Num(progress) or 0, total = Num(numEnc) or 0,
                        bosses = {}, at = GetTime() }
            for j = 1, e.total do
                local okB, bname, _, isKilled = pcall(G("GetSavedInstanceEncounterInfo") or error, i, j)
                if okB and type(bname) == "string" and not Secret(bname) then
                    _ins(e.bosses, { name = bname, killed = isKilled and true or false })
                end
            end
            out[MS:RaidKeyFor(name) or name] = e
        end
    end
    lockouts, lockoutsAt = out, GetTime()
end
MS:On("UPDATE_INSTANCE_INFO", function() pcall(ReadLockouts); RaidChanged("lockouts") end)
MS:On("PLAYER_ENTERING_WORLD", function() if G("RequestRaidInfo") then pcall(G("RequestRaidInfo")) end end)
MS:On("BOSS_KILL", function() if G("RequestRaidInfo") then C_Timer.After(2, function() pcall(G("RequestRaidInfo")) end) end end)

function MS:RaidLockouts()
    if lockoutsAt == 0 then pcall(ReadLockouts) end
    return lockouts
end
-- A raid's lockout ({ ..., reset counted down to now }), or nil if you're not saved.
function MS:RaidLockout(key)
    local e = self:RaidLockouts()[key]
    if not e then return nil end
    local left = e.reset - (GetTime() - e.at)
    if left <= 0 then return nil end
    return { name = e.name, reset = left, killed = e.killed, total = e.total, bosses = e.bosses }
end

-- ── Attunement ─────────────────────────────────────────────────────────────
-- Whether you carry what a raid needs to enter: true, false, or nil when it
-- needs nothing. (Onyxia's Lair: the Drakefire Amulet, in your bags.)
function MS:RaidAttuned(key)
    local a = RAIDS[key] and RAIDS[key].attunement
    if not a then return nil end
    local count = G("GetItemCount") or (G("C_Item") and C_Item.GetItemCount)
    if not count then return nil end
    local ok, n = pcall(count, a.item)
    return ok and (Num(n) or 0) > 0
end
-- The item a raid needs, or nil.
function MS:RaidAttunement(key) return RAIDS[key] and RAIDS[key].attunement end

-- What a raid needs to enter, as a line on the tooltip showing: green if
-- you carry it, red if not. Nothing for a raid that needs nothing.
local GREEN, RED = { 0.47, 0.78, 0.42 }, { 0.95, 0.35, 0.3 }
function MS:AddRaidAttunementLine(key)
    local need = key and self:RaidAttunement(key)
    if not need then return end
    local L = MS.L
    local name = (((G("C_Item") and C_Item.GetItemInfo) or G("GetItemInfo") or function() end)(need.item)) or need.name
    local has = self:RaidAttuned(key)
    local c = has and GREEN or RED
    GameTooltip:AddLine(string.format(has and L["You carry %s"] or L["You need %s to enter"], name), c[1], c[2], c[3])
end
