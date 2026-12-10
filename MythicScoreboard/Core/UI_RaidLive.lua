local MS = _G["MythicScoreboard"]
local L, UI = MS.L, MS.UI
local P, Text, Outline = UI.P, UI.Text, UI.Outline
local _fmt, _floor, _max, _min, _ceil = string.format, math.floor, math.max, math.min, math.ceil

-- ── Real raids in the raid views ───────────────────────────────────────────
-- The raids recorded by RaidRun.lua, shown in the raid window (UI_Raid.lua)
-- and the in-run frame (UI_RaidFrame.lua) in the shape they draw: a view of
-- each run, made again when the run has changed (each with its own rev, so
-- the windows know to build again). In a raid, the in-run frame shows by
-- itself (unless the in-run frame is turned off) and follows the raid; an
-- open raid window showing it is brought up to date between pulls.

local FRAME_EVERY  = 1.5     -- seconds: the in-run frame, at most this often
local WINDOW_EVERY = 5       -- the raid window, at most this often (its timeline going on)
local SHOW_BOSSES  = 9       -- more than this: kills folded into one line, the rest shortened

local function Clock(s)
    s = _floor(s or 0)
    if s >= 3600 then return _fmt("%d:%02d:%02d", _floor(s / 3600), _floor((s % 3600) / 60), s % 60) end
    return _fmt("%d:%02d", _floor(s / 60), s % 60)
end

-- An item from its link: name, quality, item level and icon (what the game
-- has of it now; asked again next time if it hadn't it yet).
-- (the item lookups where the game keeps them now, else the old names)
local CItem = rawget(_G, "C_Item")
local GetInfo = (CItem and CItem.GetItemInfo) or rawget(_G, "GetItemInfo")
local GetInstant = (CItem and CItem.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
local GetIcon = (CItem and CItem.GetItemIconByID) or rawget(_G, "GetItemIcon")

local function Item(e)
    local out = { link = e.link, who = e.who, boss = e.boss }
    local ok, name, _, q, ilvl, _, _, _, _, _, tex = pcall(GetInfo or error, e.link)
    if ok and name then
        out.name, out.q, out.ilvl, out.tex = name, q, ilvl, tex
    else
        out.name = e.link:match("%[(.-)%]") or "?"
        out.q = MS._LootQuality and MS._LootQuality(e.link) or 2
        out.waiting = true                   -- (asked again when the game has it)
    end
    -- (the icon's always there, from the item's own number)
    if not out.tex and GetInstant then
        local okI, _, _, _, _, icon = pcall(GetInstant, e.link)
        if okI then out.tex = icon end
    end
    local id = tonumber(e.link:match("item:(%d+)") or "")
    if not out.tex and GetIcon and id then
        local okG, icon = pcall(GetIcon, id)
        if okG then out.tex = icon end
    end
    -- (and the item level of this one, upgrades and all, when the game says)
    local lvl = CItem and CItem.GetDetailedItemLevelInfo or rawget(_G, "GetDetailedItemLevelInfo")
    if lvl then
        local okL, il = pcall(lvl, e.link)
        if okL and type(il) == "number" and il > 0 then out.ilvl = il end
    end
    -- (an item level is for gear: not on a quest item or a bag)
    if MS._LootIsGear and not MS._LootIsGear(e.link) then out.ilvl = nil end
    return out
end

local function Alive(size)
    local n, units = 0, {}
    local count = GetNumGroupMembers and GetNumGroupMembers() or 0
    if IsInRaid and IsInRaid() then
        for i = 1, count do units[#units + 1] = "raid" .. i end
    else
        units[1] = "player"
        for i = 1, _max(0, count - 1) do units[#units + 1] = "party" .. i end
    end
    for _, u in ipairs(units) do
        local ok, dead = pcall(UnitIsDeadOrGhost, u)
        if ok and not MS.IsSecret(dead) and not dead then n = n + 1 end
    end
    return _min(n, size)
end

local function BossIndex(run, name)
    for i, n in ipairs(run.bossNames or {}) do if n == name then return i end end
end

-- The in-run frame's part: the moment (a fight, or between pulls), the
-- bosses, deaths, and the lockout.
local function FrameOf(run, v)
    local now = run.live and (time() - run.startedAt) or run.time
    local fr = { clock = now, at = run.live and time() or nil, killedNow = run.killed or 0, wipes = run.wipes or 0, list = {} }
    local last = run.pulls[#run.pulls]
    local deaths = 0
    for _, p in ipairs(run.players) do deaths = deaths + (p.deaths or 0) end
    fr.deaths = deaths
    fr.alive = run.live and Alive(run.size) or run.size
    local def = MS.ForeverData.RAIDS and MS.ForeverData.RAIDS[run.raid or ""]
    if run.live and last and not last.e and def and def.phases then
        -- A boss with phases (Onyxia): the phase, its health, each phase's time.
        fr.mode = "phases"
        fr.pull, fr.phase, fr.fightTime = last.pull or 1, last.phase or 1, _max(0, now - last.s)
        fr.health = MS._RaidBossHealth and MS._RaidBossHealth() or nil
        fr.nextPhaseAt = def.phases[fr.phase]
        fr.phases = {}
        local at = last.phaseAt or {}
        local from = last.s
        for k = 2, fr.phase do
            fr.phases[k - 1] = (at[k] or from) - from
            from = at[k] or from
        end
        local n = 0
        for _, p in ipairs(run.players) do
            for _, d in ipairs(p.deathLog or {}) do if d.t >= last.s then n = n + 1 end end
        end
        fr.pullDeaths = n
    elseif run.live and last and not last.e then
        fr.mode = "fight"
        fr.fightBoss, fr.fightPull, fr.fightTime = BossIndex(run, last.name), last.pull or 1, _max(0, now - last.s)
        fr.health = MS._RaidBossHealth and MS._RaidBossHealth() or 100
        for _, q in ipairs(run.pulls) do
            if q ~= last and q.name == last.name and not q.kill and q.at then fr.lastWipeAt = q.at end
        end
        fr.pullDeaths = {}
        for _, p in ipairs(run.players) do
            for _, d in ipairs(p.deathLog or {}) do
                if d.t >= last.s then fr.pullDeaths[#fr.pullDeaths + 1] = { p.name, Clock(d.t - last.s), t = d.t } end
            end
        end
        table.sort(fr.pullDeaths, function(a, b) return a.t < b.t end)
    else
        fr.mode = "rest"
        for i = #run.pulls, 1, -1 do
            local q = run.pulls[i]
            if q.kill then fr.lastKill = { boss = BossIndex(run, q.name), t = Clock(q.e), pull = q.pull or 1 }; break end
        end
    end
    -- The bosses: kills (in order, with their times), the one being fought,
    -- then the rest. A long list folds the kills and shortens what's left.
    local killedAt, order = {}, {}
    for _, q in ipairs(run.pulls) do
        if q.kill and q.e and not killedAt[q.name] then killedAt[q.name] = q.e; order[#order + 1] = q.name end
    end
    local fighting = fr.mode == "fight" and last.name
    local kills, rest = {}, {}
    for _, n in ipairs(order) do kills[#kills + 1] = { boss = BossIndex(run, n), t = Clock(killedAt[n]) } end
    local now1
    for i, n in ipairs(run.bossNames or {}) do
        if not killedAt[n] then
            if n == fighting then now1 = { boss = i, fighting = true } else rest[#rest + 1] = { boss = i } end
        end
    end
    local long = #run.bossNames > SHOW_BOSSES
    if long and #kills > 3 then
        fr.list[1] = { folded = #kills, list = kills }
    else
        for _, e in ipairs(kills) do fr.list[#fr.list + 1] = e end
    end
    if now1 then fr.list[#fr.list + 1] = now1 end
    if long and #rest > 5 then
        for i = 1, 4 do fr.list[#fr.list + 1] = rest[i] end
        local more = {}
        for i = 5, #rest do more[#more + 1] = rest[i] end
        fr.list[#fr.list + 1] = { more = #more, list = more }
    else
        for _, e in ipairs(rest) do fr.list[#fr.list + 1] = e end
    end
    -- A raid of one boss: its pulls instead of a list of bosses.
    if #(run.bossNames or {}) == 1 then
        fr.list, fr.tries = nil, {}
        for _, q in ipairs(run.pulls) do
            if not q.e then fr.tries[#fr.tries + 1] = { pull = q.pull or 1, fighting = true }
            elseif q.kill then fr.tries[#fr.tries + 1] = { pull = q.pull or 1, kill = true, t = Clock(q.e) }
            else fr.tries[#fr.tries + 1] = { pull = q.pull or 1, phase = q.phase, at = q.at } end
        end
    end
    local lock = MS.RaidLockout and MS:RaidLockout(run.raid)
    if lock then fr.resetDays = _max(1, _ceil(lock.reset / 86400)) end
    return fr
end

-- A run's view: the shape the windows draw, made again when it's changed.
local views, rev = {}, 0
local stale = {}
function UI.RaidView(run)
    local v = views[run.id]
    if v and not stale[run.id] then return v end
    stale[run.id] = nil
    rev = rev + 1
    local time_ = _max(1, run.live and (time() - run.startedAt) or run.time or 1)
    v = { key = "raid:" .. run.id, rev = rev, run = run, raid = run.raid, name = run.name, size = run.size,
          bosses = _max(1, run.bosses or #(run.bossNames or {})), killed = run.killed or 0, time = time_,
          combat = run.inCombat,
          wipes = run.wipes or 0, bossNames = run.bossNames, live = run.live, startedAt = run.startedAt,
          pulls = {}, players = {}, loot = {} }
    -- (copies: the views write their own numbers on them, which aren't saved)
    -- (the raid's players: those in it now, and anyone gone who did
    -- something or got loot; not someone who left with nothing to them)
    local looted = {}
    for _, e in ipairs(run.loot or {}) do if e.who then looted[e.who] = true end end
    for _, p in ipairs(run.players) do
        local any = (p.damage or 0) > 0 or (p.healing or 0) > 0 or (p.taken or 0) > 0 or (p.deaths or 0) > 0
            or (p.kicks or 0) > 0 or (p.dispels or 0) > 0 or looted[p.name]
        if p.inGroup ~= false or any then
        v.players[#v.players + 1] = { name = p.name, class = p.class, role = p.role, group = p.group, me = p.me,
                         damage = p.damage or 0, healing = p.healing or 0, taken = p.taken or 0,
                         kicks = p.kicks or 0, dispels = p.dispels or 0, deaths = p.deaths or 0,
                         deathLog = p.deathLog or {}, damagePS = p.damagePS, healingPS = p.healingPS }
        end
    end
    for _, p in ipairs(run.pulls) do
        if p.e then                          -- (a fight going on shows in the in-run frame)
            v.pulls[#v.pulls + 1] = { s = p.s, e = p.e, kill = p.kill, name = p.name, pull = p.pull, roster = p.roster,
                                      stats = p.stats, at = _min(1, p.e / time_), t = p.kill and Clock(p.e) or nil }
        end
    end
    -- (the fight going on, up to now: the timeline draws it as it goes)
    local lp = run.pulls[#run.pulls]
    if run.live and lp and lp.s and not lp.e then v.livePull = { s = lp.s, e = _max(lp.s, time_), name = lp.name } end
    for i, e in ipairs(run.loot or {}) do v.loot[i] = Item(e) end
    v.frame = FrameOf(run, v)
    views[run.id] = v
    return v
end

-- The raid you're in, as a view, or nil.
function UI.RaidCurrentView()
    local run = MS.CurrentRaid and MS:CurrentRaid()
    return run and UI.RaidView(run) or nil
end

-- The saved raids, newest first (the samples, until there are any).
local samples = UI.RaidHistory
function UI.RaidHistory()
    local out = {}
    for _, run in ipairs(MS.RaidRuns and MS:RaidRuns() or {}) do out[#out + 1] = UI.RaidView(run) end
    if #out == 0 and samples then return samples() end
    return out
end

-- ── The window's tag: your lockout ─────────────────────────────────────────
local function Tag(f, anchor, text, col, tip)
    local t = CreateFrame("Frame", nil, f)
    local s = Text(t, "semibold", 13, col)
    s:SetPoint("LEFT", 9, 0); s:SetText(text)
    t:SetSize((s:GetStringWidth() or 60) + 18, 22)
    t:SetPoint("LEFT", anchor, "RIGHT", 16, 0)
    Outline(t, col, 0.9)
    t:EnableMouse(true)
    t:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT"); tip(); GameTooltip:Show() end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return t
end

local function Left(sec)
    if sec >= 86400 then return MS.Plural(_ceil(sec / 86400), "%d day", "%d days") end
    return _fmt(L["%d h"], _max(1, _ceil(sec / 3600)))
end

-- Whether a raid's window has tags of its own to show.
function UI.RaidHasStatus(r)
    local key = r.raid or r.key
    return MS.RaidLockout and MS:RaidLockout(key) ~= nil
end

function UI.RaidStatusTags(f, r, after)
    f.statusTags = {}
    local key = r.raid or r.key                  -- (a sample's key is its raid's)
    local lock = MS.RaidLockout and MS:RaidLockout(key)
    if lock then
        local t = Tag(f, after, _fmt(L["Saved, resets in %s"], Left(lock.reset)), P.verd, function()
            GameTooltip:SetText(_fmt(L["%d of %d bosses"], lock.killed, lock.total), 1, 1, 1)
            for _, b in ipairs(lock.bosses) do
                local c = b.killed and P.verd or P.ash
                GameTooltip:AddDoubleLine(b.name, b.killed and L["Killed"] or L["Not killed"], 0.85, 0.82, 0.75, c[1], c[2], c[3])
            end
        end)
        f.statusTags[#f.statusTags + 1] = t
    end
end

-- ── Before you go: lockouts and what a raid needs ──────────────────────────
-- (what a raid needs to enter, a tooltip line: MS:AddRaidAttunementLine)
UI.RaidAttunementLine = function(key) MS:AddRaidAttunementLine(key) end
-- Each raid, this week: saved (and when it resets) or not; and what it needs.
function UI.RaidsSummary()
    GameTooltip:AddLine(" ")
    for _, key in ipairs(MS.ForeverData.RAID_ORDER or {}) do
        local def = MS.ForeverData.RAIDS[key]
        local lock = MS:RaidLockout(key)
        local right = lock and (_fmt(L["%d of %d bosses"], lock.killed, lock.total) .. "  ·  " .. _fmt(L["Saved, resets in %s"], Left(lock.reset)))
            or L["Not saved"]
        local c = lock and P.verd or P.ash
        GameTooltip:AddDoubleLine(def.name, right, 0.85, 0.82, 0.75, c[1], c[2], c[3])
        UI.RaidAttunementLine(key)
    end
end

-- ── Keeping up with the raid ───────────────────────────────────────────────
local frameDue, windowDue, lastFrame, lastWindow = false, false, 0, 0
local autoShown, refreshing = false, false

local function FrameWanted()
    return MS:GetSetting("raidFrame") ~= false
end

local function RefreshFrame()
    frameDue = false
    refreshing = true
    lastFrame = GetTime()
    local v = UI.RaidCurrentView()
    if not v then
        if autoShown and not UI.RaidWindowShown() then UI.HideRaidFrame() end
        autoShown = false
    else
        local win = UI.RaidWindowShown()
        if win and win.run and (win.run.base or win.run).run == v.run then
            UI.ShowRaidFrame(v, win)
        elseif not win and FrameWanted() then
            UI.ShowRaidFrame(v, nil)
            autoShown = true
        end
    end
    refreshing = false
end

local again = false
local pump
local function RefreshWindow()
    windowDue = false
    local win = UI.RaidWindowShown()
    local cur = MS.CurrentRaid and MS:CurrentRaid()
    if not (win and cur and win.run and (win.run.base or win.run).run == cur) then return end
    lastWindow = GetTime()
    -- (as dungeons: the time and the timeline go on, a fight included: drawn
    -- again in a few seconds while it's open on the raid you're in)
    stale[cur.id] = true
    if not again then
        again = true
        C_Timer.After(WINDOW_EVERY, function()
            again = false
            if MS:CurrentRaid() and UI.RaidWindowShown() then windowDue = true; pump:Show() end
        end)
    end
    local v = UI.RaidView(cur)
    if win.run == v then return end
    local pt, rel, rp, x, y = win:GetPoint()
    local tab
    for i, t in ipairs(win.tabs or {}) do if t == win.selected then tab = i end end
    -- (where the list was scrolled to: kept)
    local sc = win.views and win.views.overview and win.views.overview.scroll
    local at = sc and sc.GetVerticalScroll and sc:GetVerticalScroll()
    local f = UI.OpenRaidWindow(v, true)
    if f and pt then f:ClearAllPoints(); f:SetPoint(pt, rel, rp, x, y) end
    if f and tab and f.tabs[tab] and f.tabs[tab]:GetScript("OnClick") then f.tabs[tab]:GetScript("OnClick")(f.tabs[tab]) end
    local sc2 = f and f.views and f.views.overview and f.views.overview.scroll
    if sc2 and at and at > 0 then
        if sc2.UpdateRange then pcall(sc2.UpdateRange) end
        if sc2.scrollBar then pcall(sc2.scrollBar.SetValue, sc2.scrollBar, at) end
        pcall(sc2.SetVerticalScroll, sc2, at)
    end
end

pump = CreateFrame("Frame", nil, UIParent)
pump:SetScript("OnUpdate", function(self)
    local now = GetTime()
    if frameDue and now - lastFrame >= FRAME_EVERY then
        local ok, err = pcall(RefreshFrame)
        refreshing = false
        if not ok then MS:ReportError("Raid", err) end
    end
    if windowDue and now - lastWindow >= WINDOW_EVERY then pcall(RefreshWindow) end
    if not frameDue and not windowDue then self:Hide() end
end)
pump:Hide()

if MS.OnRaidChanged then
    -- (the run just left, too: its view was made while it was going, with
    -- the time then, and the window would draw that once it stopped)
    local lastCur
    MS:OnRaidChanged(function(what)
        local cur = MS:CurrentRaid()
        if cur then stale[cur.id] = true end
        if lastCur and lastCur ~= cur then stale[lastCur.id] = true end
        lastCur = cur
        for id in pairs(views) do if what == "lockouts" then stale[id] = true end end
        if what ~= "meter" then frameDue = true end            -- (the in-run frame has no numbers)
        if what ~= "doors" then windowDue = true end
        pump:Show()
    end)
end
-- The window closing in a raid: the in-run frame stays, on its own.
local hideFrame = UI.HideRaidFrame
UI.HideRaidFrame = function(...)
    hideFrame(...)
    if not refreshing and MS.CurrentRaid and MS:CurrentRaid() then frameDue = true; pump:Show() end
end
MS:OnSettingChanged("raidFrame", function(on)
    if not on and autoShown and not UI.RaidWindowShown() then UI.HideRaidFrame(); autoShown = false end
    frameDue = true; pump:Show()
end)
-- (the in-run frame's size: the raid frame follows it too)
MS:OnSettingChanged("compactScale", function() frameDue = true; pump:Show() end)
-- An item the game didn't have yet when a raid was drawn: drawn again.
local itemsFor = CreateFrame("Frame", nil, UIParent)
pcall(itemsFor.RegisterEvent, itemsFor, "GET_ITEM_INFO_RECEIVED")
local itemsDue = false
itemsFor:SetScript("OnEvent", function()
    if itemsDue then return end
    itemsDue = true
    C_Timer.After(1, function()
        itemsDue = false
        for id, v in pairs(views) do
            for _, e in ipairs(v.loot or {}) do if e.waiting then stale[id] = true end end
        end
        windowDue = true; pump:Show()
    end)
end)
UI._RaidLiveRefresh = function() RefreshFrame(); RefreshWindow() end     -- (for tests)
