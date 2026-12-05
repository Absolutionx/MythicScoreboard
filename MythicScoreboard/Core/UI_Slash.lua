-- The /sb (and /mscoreboard) commands, and /sb lang and /sb demo. They work
-- before the window is first opened (it's built then).

local _slower = string.lower
local _smatch = string.match
local _fmt    = string.format

local MS = _G["MythicScoreboard"]
local L = MS.L
local UI = MS.UI
local DoClearHistory = UI.DoClearHistory
local DEMO_TIMES, DemoRun, ForeverDemoRun = UI.DEMO_TIMES, UI.DemoRun, UI.ForeverDemoRun

-- Each language by its own name (/sb lang).
local LANG_NAMES = {
    enUS = "English", deDE = "Deutsch", frFR = "Français", esES = "Español (EU)", esMX = "Español (AL)",
    ptBR = "Português", itIT = "Italiano", ruRU = "Русский", koKR = "한국어", zhCN = "简体中文", zhTW = "繁體中文",
}

-- /sb lang [code]: shows the addon in another language from the next
-- /reload, to check a translation without changing the game's language.
-- ── /sb cpu: which addon is busy when the group changes ───────────────────
-- For the next group changes (a 40-player battleground, say): every
-- addon's time over the two seconds after each, the slowest frame, and how
-- much of it addons account for. A diagnostic, in English.
local cpu = { on = false }
local G = function(n) return rawget(_G, n) end
local function AddOnNames()
    local CA = rawget(_G, "C_AddOns")
    local num = (CA and CA.GetNumAddOns) or rawget(_G, "GetNumAddOns")
    local info = (CA and CA.GetAddOnInfo) or rawget(_G, "GetAddOnInfo")
    local loaded = (CA and CA.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
    local out = {}
    for i = 1, (num and num() or 0) do
        local name = info(i)
        if name and loaded and loaded(name) then out[#out + 1] = name end
    end
    return out
end
local function CPUReport()
    local w = cpu.window
    cpu.window = nil
    if not w then return end
    local rows = {}
    local sum = 0
    for name, ms in pairs(w.by) do
        if ms >= 0.05 then rows[#rows + 1] = { name = name, ms = ms } end
        sum = sum + ms
    end
    -- (this check's own reading of every addon, every frame, counts as ours:
    -- taken off, and said)
    local mine = rows and w.by["MythicScoreboard"]
    if mine then w.by["MythicScoreboard"] = math.max(0, mine - w.selfMs); sum = sum - math.min(mine, w.selfMs) end
    for _, r in ipairs(rows) do if r.name == "MythicScoreboard" then r.ms = w.by["MythicScoreboard"] end end
    table.sort(rows, function(a, b) return a.ms > b.ms end)
    local secs = w.secs or 2
    if w.label then
        -- (a timed look: per second, so a 30 s and a 2 min one compare)
        MS.Say(_fmt("%s, %d s: slowest frame %.0f ms; addons %.2f ms a second (%.0f in all, %d frames).",
            w.label, secs, w.slowest, sum / secs, sum, w.frames))
        for i = 1, math.min(8, #rows) do MS.Say(_fmt("   %s: %.2f ms a second", rows[i].name, rows[i].ms / secs)) end
    else
        MS.Say(_fmt("Group change: slowest frame %.0f ms; addons %.1f ms over %d frames (2 s).",
            w.slowest, sum, w.frames))
        for i = 1, math.min(6, #rows) do MS.Say(_fmt("   %s: %.1f ms", rows[i].name, rows[i].ms)) end
    end
    if #rows == 0 then MS.Say("   (no addon took any time to speak of: the game itself)") end
    MS.Say(_fmt("   (this check itself: %.1f ms, not counted)", w.selfMs))
    -- Ours, by event.
    local evs = {}
    for ev, e in pairs(MS._eventTimer or {}) do
        local before = w.events[ev]
        local ms, n = e.ms - (before and before.ms or 0), e.n - (before and before.n or 0)
        if n > 0 then evs[#evs + 1] = { ev = ev, ms = ms, n = n } end
    end
    table.sort(evs, function(a, b) return a.ms > b.ms end)
    local evSum = 0
    for _, e in ipairs(evs) do evSum = evSum + e.ms end
    if evs[1] then
        MS.Say("   MythicScoreboard by event:")
        for i = 1, math.min(8, #evs) do MS.Say(_fmt("      %s: %.1f ms (%d times)", evs[i].ev, evs[i].ms, evs[i].n)) end
    end
    -- (the rest of ours: what runs every frame or on a timer, not on events)
    local ours = w.by["MythicScoreboard"]
    if ours then MS.Say(_fmt("   MythicScoreboard otherwise (frame updates, timers): %.1f ms", math.max(0, ours - evSum))) end
    if w.label and w.onUpdates then
        MS.Say(_fmt("   (our frames updating every frame now: %s)", w.onUpdates))
    end
    if w.after then w.after() end
end
local cpuFrame = CreateFrame("Frame", nil, UIParent)
cpuFrame:Hide()
local lastFrameAt
cpuFrame:SetScript("OnUpdate", function()
    local w = cpu.window
    if not w then cpuFrame:Hide(); return end
    local now = G("debugprofilestop")()
    if lastFrameAt then w.slowest = math.max(w.slowest, now - lastFrameAt) end
    lastFrameAt = now
    w.frames = w.frames + 1
    local P = rawget(_G, "C_AddOnProfiler")
    if P and P.GetAddOnMetric and Enum and Enum.AddOnProfilerMetric then
        for _, name in ipairs(cpu.names) do
            local ok, ms = pcall(P.GetAddOnMetric, name, Enum.AddOnProfilerMetric.LastTime)
            if ok and type(ms) == "number" then w.by[name] = (w.by[name] or 0) + ms end
        end
    end
    w.selfMs = w.selfMs + (G("debugprofilestop")() - now)
    if GetTime() >= w.untilT then
        if not (P and P.GetAddOnMetric) and G("UpdateAddOnCPUUsage") then
            -- (the older way: totals since the last look, with scriptProfile on)
            G("UpdateAddOnCPUUsage")()
            for _, name in ipairs(cpu.names) do
                local now2 = G("GetAddOnCPUUsage")(name) or 0
                w.by[name] = now2 - (w.start[name] or 0)
            end
        end
        CPUReport()
        cpuFrame:Hide()
    end
end)
MS:On("GROUP_ROSTER_UPDATE", function()
    if not cpu.on or cpu.window then return end
    local w = { by = {}, start = {}, slowest = 0, frames = 0, untilT = GetTime() + 2, selfMs = 0, events = {} }
    for ev, e in pairs(MS._eventTimer or {}) do w.events[ev] = { ms = e.ms, n = e.n } end
    local P = rawget(_G, "C_AddOnProfiler")
    if not (P and P.GetAddOnMetric) and G("UpdateAddOnCPUUsage") then
        G("UpdateAddOnCPUUsage")()
        for _, name in ipairs(cpu.names) do w.start[name] = G("GetAddOnCPUUsage")(name) or 0 end
    end
    cpu.window, lastFrameAt = w, nil
    cpuFrame:Show()
end)
-- Our frames running a script every frame right now: those whose name
-- says they're ours (a hint for the report; unnamed ones aren't counted).
local function OurOnUpdates()
    local enum = G("EnumerateFrames")
    if not enum then return "?" end
    local names, n = {}, 0
    local f = enum()
    while f do
        local okS, s = pcall(f.GetScript, f, "OnUpdate")
        if okS and s and f:IsVisible() then
            local okD, dn = pcall(f.GetDebugName, f)
            local name = okD and type(dn) == "string" and dn or ""
            if name:find("MythicScoreboard") then
                n = n + 1
                if #names < 6 then names[#names + 1] = (name:gsub("^MythicScoreboard%.?", "")) end
            end
        end
        f = enum(f)
    end
    return n == 0 and "none" or (n .. ": " .. table.concat(names, ", "))
end

-- /sb cpu 30: a timed look, anywhere (open world, a dungeon): every addon's
-- time a second over the next N seconds, and ours by event.
local function TimedLook(secs)
    if cpu.window then MS.Say("A check's already running."); return end
    local P = rawget(_G, "C_AddOnProfiler")
    if not (P and P.GetAddOnMetric) and not (G("GetCVar") and G("GetCVar")("scriptProfile") == "1") then
        MS.Say("This client measures addons only with script profiling: type /console scriptProfile 1, then /reload, then /sb cpu " .. secs .. " again. (Turn it off after: /console scriptProfile 0 and /reload.)")
        return
    end
    cpu.names = AddOnNames()
    local keep = MS._eventTimer
    MS._eventTimer = keep or {}
    local where = MS.inDungeon and "In a dungeon" or "Out in the world"
    local w = { by = {}, start = {}, slowest = 0, frames = 0, untilT = GetTime() + secs, selfMs = 0, events = {},
                secs = secs, label = where, onUpdates = OurOnUpdates() }
    w.after = function() if not cpu.on then MS._eventTimer = keep end end
    if not (P and P.GetAddOnMetric) then
        G("UpdateAddOnCPUUsage")()
        for _, name in ipairs(cpu.names) do w.start[name] = G("GetAddOnCPUUsage")(name) or 0 end
    end
    cpu.window, lastFrameAt = w, nil
    cpuFrame:Show()
    MS.Say(_fmt("Measuring for %d s: play as you normally would.", secs))
end

local function CPUCommand(arg)
    local secs = tonumber(arg)
    if secs then return TimedLook(math.max(5, math.min(300, math.floor(secs)))) end
    cpu.on = not cpu.on
    MS._eventTimer = cpu.on and {} or nil
    if not cpu.on then MS.Say("CPU check off."); return end
    cpu.names = AddOnNames()
    local P = rawget(_G, "C_AddOnProfiler")
    if P and P.GetAddOnMetric then
        MS.Say("CPU check on: the next group changes are measured (each addon's time over the next 2 s). /sb cpu again to stop.")
    elseif G("GetCVar") and G("GetCVar")("scriptProfile") == "1" then
        MS.Say("CPU check on (script profiling): the next group changes are measured. /sb cpu again to stop.")
    else
        MS.Say("This client measures addons only with script profiling: type /console scriptProfile 1, then /reload, then /sb cpu again. (Turn it off after: /console scriptProfile 0 and /reload, as it slows everything a little.)")
        cpu.on = false
        MS._eventTimer = nil
    end
end
MS._CPUCommand = CPUCommand                   -- for tests

local function LangCommand(arg)
    local say = MS.Say
    local acc = MS.AccountDB()
    if arg == "" then
        say(_fmt(L["Language: %s"], LANG_NAMES[MS.Locale] or MS.Locale)
            .. ((MS.Locale ~= MS.ClientLocale) and ("  |cff888888(" .. L["preview"] .. ")|r") or ""))
        say(_fmt(L["Preview another with /sb lang <code>: %s"], table.concat(MS.LOCALES, " ")))
        if acc and acc.previewLocale then say(L["Back to the game's language: /sb lang off"]) end
        return
    end
    local pick
    if arg == "off" or arg == "reset" then pick = MS.ClientLocale
    else
        for _, code in ipairs(MS.LOCALES) do
            if code:lower() == arg then pick = code end
        end
    end
    if not pick then say(_fmt(L["Unknown language: %s"], arg)); return end
    acc = acc or MS.AccountDB(true)
    acc.previewLocale = (pick ~= MS.ClientLocale) and pick or nil
    say(_fmt(L["Type /reload to see the addon in %s."], LANG_NAMES[pick] or pick))
end


-- /sb demo [0-3]: a made-up finished key, to see how a key looks (the
-- diamonds, your rating gain, the +3/+2/+1 marks, specializations) without
-- running one. Shown only; never saved to history or stats. The number is
-- the upgrade it got (0 = over time; 2 if left out). On WoW Forever: a
-- made-up run of one of its own dungeons near your level instead (ForeverDemoRun);
-- /sb demo 10 there: a ten-player one; /sb demo brd: a long, crowded
-- Blackrock Depths (the timeline at its busiest); /sb demo signup: the
-- group sign-up box, with a made-up group (Send only prints the whisper).

local function DemoCommand(arg)
    if arg == "signup" and UI.SignUpDemo then UI.SignUpDemo(); return end
    local up = tonumber(arg)
    if not (up and DEMO_TIMES[up]) then up = 2 end
    MS:ShowScoreboard()
    if UI.statsOpen then UI.CloseStats() end
    -- (/sb demo 10 on WoW Forever: a ten-player run)
    MS.displayRun = MS.Flavor.progressStats and ForeverDemoRun(arg == "10", arg == "brd") or DemoRun(up)
    MS:RefreshOverview()
    MS.Say(MS.Flavor.progressStats and L["A sample run, not saved. Pick a run from history to go back."]
        or L["A sample key, not saved. Pick a run from history to go back."])
end

-- Slash commands work before the window is first opened (it is built then).
SLASH_MYTHICSCOREBOARD1 = "/sb"
SLASH_MYTHICSCOREBOARD2 = "/mscoreboard"
SlashCmdList["MYTHICSCOREBOARD"] = function(msg)
    local cmd = _slower(_smatch(msg or "", "^%s*(.-)%s*$"))
    local langArg = _smatch(cmd, "^lang%s*(.*)$")
    local demoArg = _smatch(cmd, "^demo%s*(.*)$")
    local compactArg = _smatch(cmd, "^compact%s*(.*)$")
    local raidArg = _smatch(cmd, "^raid%s*(.*)$")
    local groupsArg = _smatch(cmd, "^groups%s*(.*)$")
    if langArg then
        LangCommand(langArg)
    elseif demoArg then
        DemoCommand(demoArg)
    elseif compactArg then
        MS:CompactCommand(compactArg)
    elseif raidArg and MS.RaidCommand then
        MS:RaidCommand(raidArg)
    elseif groupsArg and MS.GroupsCommand then
        MS:GroupsCommand(groupsArg)
    elseif _smatch(cmd, "^removeloot") then
        -- /sb removeloot [item]: Shift-click the item into the line.
        local link = _smatch(msg or "", "|H(item:[%-%d:]+)") or _smatch(msg or "", "(item:%d+)")
        local n = link and MS:RemoveLootItem(link)
        if not link then
            MS.Say(L["Type /sb removeloot, then Shift-click the item into the line."])
        elseif n and n > 0 then
            MS.Say(MS.Plural(n, "Removed from %d run.", "Removed from %d runs."))
            MS:RefreshOverview()
        else
            MS.Say(L["That item isn't on any of your runs from the last day."])
        end
    elseif cmd == "cpu" or _smatch(cmd, "^cpu %d+$") then
        CPUCommand(_smatch(cmd, "^cpu (%d+)$"))
    elseif cmd == "" then
        if MS.OpenBoard then MS:OpenBoard() else MS:ShowScoreboard() end
    elseif cmd == "stats" then
        MS:ShowScoreboard()
        UI.OpenStats()
    elseif cmd == "abandon" then
        if not MS:AbandonRun() then
            MS.Say(L["No run in progress to abandon."])
        end
    elseif cmd == "help" then
        MS.Say("v" .. MS.version
            .. "  " .. L["Commands:"] .. " /sb, /sb stats, /sb abandon, /sb clear, /sb autoreset, /sb lang,"
            .. " /sb demo, /sb compact, /sb removeloot, "
            .. (MS.SayInstanceLimit and "/sb limit, " or "")
            .. (MS.RaidCommand and "/sb raid, " or "")
            .. (MS.GroupsCommand and "/sb groups, " or "")
            .. (MS.ShowBlacklist and "/sb blacklist, " or "") .. "/sb help")
    elseif cmd == "autoreset" then
        local newVal = not MS:GetAutoResetMeter()
        MS:SetAutoResetMeter(newVal)
        MS.Say(L["Reset meter on zone-in:"] .. " "
            .. (newVal and ("|cff00ff00" .. L["on"] .. "|r") or ("|cffff4444" .. L["off"] .. "|r")))
    elseif cmd == "clear" then
        DoClearHistory()
    elseif cmd == "killdebug" and MS.KillDebug then
        MS:KillDebug()
    elseif cmd == "wingdebug" and MS.WingDebug then
        MS:WingDebug(true)
    elseif cmd == "limit" and MS.SayInstanceLimit then
        MS:SayInstanceLimit()
    elseif (cmd == "limit test" or cmd == "limit preview") and MS.ToggleInstanceLimitPreview then
        MS:ToggleInstanceLimitPreview()
    elseif (cmd == "blacklist" or cmd == "bl") and MS.ShowBlacklist then
        MS:ShowBlacklist()
    elseif cmd == "bosses" and MS.BossNpcReport and MS.Flavor.bossProgress then
        MS:BossNpcReport()
    elseif cmd == "bosses check" and MS.CheckBossNpcs and MS.Flavor.bossProgress then
        MS:CheckBossNpcs()
    elseif cmd == "dumptravel" and MS.DumpTravel then
        MS:DumpTravel()
    elseif cmd == "routedebug" and MS.RouteDebug then
        local t = MS.NavigationTarget and MS:NavigationTarget()
        if t and t.spot then MS:RouteDebug(t.spot, t.name)
        else MS.Say("routedebug: click a dungeon marker first") end
    else
        MS.Say(L["Unknown command. Type /sb help for a list."])
    end
end
