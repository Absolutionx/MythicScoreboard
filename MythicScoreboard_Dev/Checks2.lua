-- More live checks: the game's own lists against the add-on's data, combat
-- tracking, the chat messages the add-on reads, taint, saved data, and the
-- rest of what the add-on leans on (flight paths, portraits, the language).
-- Checks that can only run in a fight are in Fights.lua.

local Dev = _G.MythicScoreboardDev
local G, Show, MS = Dev.G, Dev.Show, Dev.MS
local _fmt, _concat, _sort = string.format, table.concat, table.sort

local function Check(group, name, fn) Dev.CHECKS[#Dev.CHECKS + 1] = { group = group, name = name, fn = fn } end
local function Forever() return MS and MS.FLAVOR == "forever" end
local function Data() return MS and MS.ForeverData end
local function List(t, max)
    _sort(t)
    if #t <= (max or 12) then return _concat(t, ", ") end
    local out = {}
    for i = 1, max or 12 do out[i] = t[i] end
    return _concat(out, ", ") .. _fmt(" and %d more", #t - (max or 12))
end

-- ── 1. The game's lists against the add-on's data ──────────────────────────
-- The group finder's dungeon category: the one whose activities the add-on
-- recognises most often.
local function DungeonActivities()
    local C = G("C_LFGList")
    if not (C and C.GetAvailableCategories and MS._GroupActivity) then return nil end
    local ok, cats = pcall(C.GetAvailableCategories)
    if not ok or type(cats) ~= "table" then return nil end
    local best, bestHits, bestActs = nil, -1, nil
    for _, cat in ipairs(cats) do
        local okA, acts = pcall(C.GetAvailableActivities, cat)
        acts = okA and type(acts) == "table" and acts or {}
        local hits = 0
        for _, id in ipairs(acts) do
            local a = MS._GroupActivity(id)
            if a and a.dungeon then hits = hits + 1 end
        end
        if hits > bestHits then best, bestHits, bestActs = cat, hits, acts end
    end
    return best, bestActs
end

Check("Game vs data", "every group finder dungeon is one the add-on knows", function()
    if not Forever() then return "skip", "WoW Forever only" end
    local cat, acts = DungeonActivities()
    if not cat then return "skip", "the group finder isn't readable here" end
    local unknown = {}
    for _, id in ipairs(acts) do
        local a = MS._GroupActivity(id)
        if not (a and a.dungeon) then
            local okI, info = pcall(G("C_LFGList").GetActivityInfoTable, id)
            unknown[#unknown + 1] = _fmt("%s (#%d)", okI and type(info) == "table" and tostring(info.fullName) or "?", id)
        end
    end
    if #unknown == 0 then return "pass", #acts .. " activities, all known" end
    return "warn", #unknown .. " the add-on doesn't know: " .. List(unknown)
end)

Check("Game vs data", "every dungeon the add-on knows is in the group finder", function()
    if not Forever() then return "skip", "WoW Forever only" end
    local D = Data()
    local cat, acts = DungeonActivities()
    if not (cat and D and D.ENTRANCES) then return "skip", "nothing to compare here" end
    local listed = {}
    for _, id in ipairs(acts) do
        local a = MS._GroupActivity(id)
        if a and a.dungeon then listed[a.dungeon] = true end
    end
    local missing, n = {}, 0
    for _, e in ipairs(D.ENTRANCES) do
        local name = e[1]
        if type(name) == "string" then
            n = n + 1
            local found = listed[name]
            for d in pairs(listed) do
                if d:sub(1, #name + 1) == name .. ":" or name:sub(1, #d + 1) == d .. ":" then found = true end
            end
            if not found then missing[#missing + 1] = name end
        end
    end
    if #missing == 0 then return "pass", n .. " dungeons, each with a group finder entry" end
    return "warn", #missing .. " with no entry: " .. List(missing) .. " (the game lists only your faction's: a Horde character sees no Stockade)"
end)

local function MapsOK(list, label)
    local Map = G("C_Map")
    if not (Map and Map.GetMapInfo) then return "skip", "no C_Map here" end
    local bad, n = {}, 0
    for _, e in ipairs(list) do
        if type(e) == "table" and type(e.map) == "number" then
            n = n + 1
            local ok, mi = pcall(Map.GetMapInfo, e.map)
            if not (ok and mi) then bad[#bad + 1] = _fmt("%s (map %d)", tostring(e[1] or e.name or "?"), e.map) end
        end
    end
    if n == 0 then return "skip", "no " .. label .. " with maps" end
    if #bad == 0 then return "pass", n .. " " .. label .. ", every map known to the game" end
    return "fail", "unknown maps: " .. List(bad)
end

Check("Game vs data", "dungeon entrance maps exist", function()
    local D = Data()
    if not (D and D.ENTRANCES) then return "skip", "no dungeon data here" end
    return MapsOK(D.ENTRANCES, "entrances")
end)

Check("Game vs data", "flight master maps exist", function()
    local D = Data()
    if not (D and D.FLIGHT_MASTERS) then return "skip", "no travel data here" end
    local list = {}
    for k, v in pairs(D.FLIGHT_MASTERS) do
        if type(v) == "table" then list[#list + 1] = v.map and v or { k, map = v[2] } end
    end
    return MapsOK(list, "flight masters")
end)

Check("Game vs data", "instance IDs name the right zones", function()
    local D = Data()
    local Z = G("GetRealZoneText")
    if not (D and D.INSTANCE_IDS and Z) then return "skip", "nothing to compare here" end
    if (MS.ClientLocale or "enUS") ~= "enUS" then return "skip", "names are compared in English only" end
    local bad, n = {}, 0
    for id, name in pairs(D.INSTANCE_IDS) do
        n = n + 1
        local ok, z = pcall(Z, id)
        z = ok and z or nil
        if type(z) ~= "string" or Dev.IsSecret(z) then bad[#bad + 1] = _fmt("#%d %s: nothing", id, name)
        elseif z ~= name and not z:find(name, 1, true) and not name:find(z, 1, true)
            and (D.INSTANCE_ALIASES or {})[z] ~= name then
            bad[#bad + 1] = _fmt("#%d %s: the game says %s", id, name, z)
        end
    end
    if #bad == 0 then return "pass", n .. " instance IDs, all match" end
    return "warn", _concat(bad, "; ")
end)

-- ── 2. Combat tracking ─────────────────────────────────────────────────────
-- Combat log events since login, counted (nothing else done with them).
local seenCLEU = 0
local cl = CreateFrame("Frame")
local cleuOK = pcall(cl.RegisterEvent, cl, "COMBAT_LOG_EVENT_UNFILTERED")
-- (enough heard to say it works: no more listening, in a raid it's hundreds
-- a second)
cl:SetScript("OnEvent", function(self)
    seenCLEU = seenCLEU + 1
    if seenCLEU >= 200 then self:UnregisterAllEvents() end
end)

-- (the add-on doesn't use it: it reads the game's damage meter. Said for
-- what it's worth, never a failure.)
Check("Combat", "the combat log (not used by the add-on)", function()
    if not cleuOK then return "skip", "add-ons can't listen to COMBAT_LOG_EVENT_UNFILTERED here" end
    if not G("CombatLogGetCurrentEventInfo") then return "skip", "no CombatLogGetCurrentEventInfo on this client" end
    if seenCLEU == 0 then return "warn", "listening, nothing heard yet (fight something)" end
    return "pass", seenCLEU .. " events heard since login"
end)

Check("Combat", "the game's damage meter", function()
    local DM = G("C_DamageMeter")
    if not DM then return Forever() and "warn" or "fail", "no C_DamageMeter on this client" end
    if not DM.IsDamageMeterAvailable then return "warn", "C_DamageMeter without IsDamageMeterAvailable" end
    local ok, avail, why = pcall(DM.IsDamageMeterAvailable)
    if not ok then return "fail", tostring(avail) end
    if avail then return "pass", "available" end
    return "warn", "not available: " .. Show(why)
end)

Check("Combat", "the meter reads a session", function()
    local DM = G("C_DamageMeter")
    if not (DM and DM.GetAvailableCombatSessions) then return "skip", "no meter sessions here" end
    local ok, list = pcall(DM.GetAvailableCombatSessions)
    if not ok then return "fail", tostring(list) end
    if type(list) ~= "table" or #list == 0 then return "warn", "no sessions yet (fight something)" end
    return "pass", #list .. " sessions"
end)

-- ── 3. The chat messages the add-on reads ──────────────────────────────────
local LOOT_GLOBALS = { "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM",
    "LOOT_ITEM_MULTIPLE", "LOOT_ITEM_PUSHED", "INSTANCE_RESET_SUCCESS", "TRANSFER_ABORT_TOO_MANY_INSTANCES" }

Check("Chat formats", "the game's message texts exist", function()
    local miss = {}
    for _, g in ipairs(LOOT_GLOBALS) do
        local v = G(g)
        if type(v) ~= "string" or v == "" then miss[#miss + 1] = g end
    end
    if #miss == 0 then return "pass", #LOOT_GLOBALS .. " present" end
    return "fail", "missing: " .. _concat(miss, ", ")
end)

local function Roundtrip(name, fmtArgs, parse, want)
    local fmt = G(name)
    if type(fmt) ~= "string" then return nil, name .. " missing" end
    local okF, text = pcall(string.format, fmt, unpack(fmtArgs))
    if not okF then return nil, name .. ": can't be filled in (" .. tostring(text) .. ")" end
    local got = { parse(text) }
    for i, w in ipairs(want) do
        if got[i] ~= w then return false, _fmt("%s: \"%s\" read as %s", name, text, Show(got[i])) end
    end
    return true
end

Check("Chat formats", "your loot line is read", function()
    if not (MS and MS._ParseOwnLoot) then return "skip", "no loot reading here" end
    local item = "|cff1eff00|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|r"
    local ok, why = Roundtrip("LOOT_ITEM_SELF", { item }, function(t) return MS:_ParseOwnLoot(t) end, { item })
    if ok == nil then return "skip", why end
    if not ok then return "fail", why end
    return "pass", "\"You receive loot\" read back to its item"
end)

Check("Chat formats", "someone else's loot line is read", function()
    if not (MS and MS._ParseLootMessage) then return "skip", "no loot reading here" end
    local item = "|cff1eff00|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|r"
    local ok, why = Roundtrip("LOOT_ITEM", { "Tester", item }, function(t) return MS:_ParseLootMessage(t) end, { "Tester", item })
    if ok == nil then return "skip", why end
    if not ok then return "fail", why end
    return "pass", "who and what read back"
end)

Check("Chat formats", "an instance reset is read", function()
    if not (MS and MS.FormatPattern and MS.MatchFormat) then return "skip", "no pattern reading here" end
    local fp = MS.FormatPattern(G("INSTANCE_RESET_SUCCESS"))
    if not fp then return "fail", "INSTANCE_RESET_SUCCESS can't be turned into a pattern" end
    local ok, why = Roundtrip("INSTANCE_RESET_SUCCESS", { "Stratholme" }, function(t) return MS.MatchFormat(t, fp) end, { "Stratholme" })
    if ok == nil then return "skip", why end
    if not ok then return "fail", why end
    return "pass", "\"Stratholme has been reset\" read back"
end)

-- ── 4. Taint ───────────────────────────────────────────────────────────────
local TAINT_WATCH = { "WorldMapFrame", "LFGParentFrame", "UIParent", "GameTooltip", "ChatFrame1", "StaticPopupDialogs",
    "UIPanelWindows", "UISpecialFrames", "Minimap", "PlayerFrame" }

Check("Taint", "blocked actions since login", function()
    if not Dev.Loaded() then return "skip", "not loaded yet" end
    local since = Dev.loginAt or 0
    local ours, others = {}, 0
    for _, e in ipairs(Dev.DB().log) do
        if e.t >= since and (e.line:find("ADDON_ACTION_BLOCKED", 1, true) or e.line:find("ADDON_ACTION_FORBIDDEN", 1, true)) then
            if e.line:find("MythicScoreboard", 1, true) then ours[#ours + 1] = e.line:match("ADDON_ACTION_%u+%s+(.*)$") or e.line
            else others = others + 1 end
        end
    end
    if #ours > 0 then return "fail", #ours .. " blamed on Mythic Scoreboard: " .. _concat(ours, "; ") end
    if others > 0 then return "warn", others .. " blamed on other add-ons, none on Mythic Scoreboard" end
    return "pass", "none"
end)

Check("Taint", "the game's own frames are untouched", function()
    local sec = G("issecurevariable")
    if not sec then return "skip", "no issecurevariable here" end
    local tainted = {}
    for _, name in ipairs(TAINT_WATCH) do
        if G(name) ~= nil then
            local ok, secure, by = pcall(sec, name)
            if ok and not secure then tainted[#tainted + 1] = name .. " (by " .. tostring(by) .. ")" end
        end
    end
    if #tainted == 0 then return "pass", #TAINT_WATCH .. " watched, all secure" end
    for _, t in ipairs(tainted) do
        if t:find("MythicScoreboard", 1, true) then return "fail", _concat(tainted, ", ") end
    end
    return "warn", "tainted by others: " .. _concat(tainted, ", ")
end)

-- ── 5. Saved data ──────────────────────────────────────────────────────────
-- Roughly how big a table is once saved: text, numbers and keys counted,
-- stopping at a quarter of a million entries.
local function Size(t)
    local bytes, nodes, stack, seen = 0, 0, { t }, {}
    while #stack > 0 and nodes < 250000 do
        local v = table.remove(stack)
        if type(v) == "table" and not seen[v] then
            seen[v] = true
            for k, x in pairs(v) do
                nodes = nodes + 1
                bytes = bytes + (type(k) == "string" and #k + 4 or 6)
                if type(x) == "string" then bytes = bytes + #x + 4
                elseif type(x) == "table" then bytes = bytes + 4; stack[#stack + 1] = x
                else bytes = bytes + 8 end
            end
        end
    end
    return bytes, nodes >= 250000
end

Check("Saved data", "sizes", function()
    local out, big = {}, false
    for _, name in ipairs({ "MythicScoreboardDB", "MythicScoreboardAccountDB", "MythicScoreboardPortraitsDB", "MythicScoreboardDevDB" }) do
        local t = G(name)
        if type(t) == "table" then
            local b, capped = Size(t)
            if b > 20 * 1024 * 1024 then big = true end
            out[#out + 1] = _fmt("%s %s%.1f MB", name:gsub("^MythicScoreboard", ""), capped and "over " or "", b / 1048576)
        end
    end
    return big and "warn" or "pass", _concat(out, ", ")
end)

Check("Saved data", "data versions up to date", function()
    if not MS then return "skip", "not loaded" end
    local db, acc = G("MythicScoreboardDB"), G("MythicScoreboardAccountDB")
    local bad = {}
    if MS.DATA_VERSION and type(db) == "table" and (db.dataVersion or 0) < MS.DATA_VERSION then
        bad[#bad + 1] = _fmt("this character %s of %d", tostring(db.dataVersion), MS.DATA_VERSION)
    end
    local n = 0
    for key, c in pairs(type(acc) == "table" and type(acc.chars) == "table" and acc.chars or {}) do
        if type(c) == "table" and type(c.archive) == "table" then
            n = n + 1
            if MS.ARCHIVE_VERSION and (c.archive.v or 1) < MS.ARCHIVE_VERSION then
                bad[#bad + 1] = _fmt("%s's archive %s of %d", tostring(key), tostring(c.archive.v), MS.ARCHIVE_VERSION)
            end
        end
    end
    if #bad == 0 then return "pass", _fmt("character data %s; %d archives current", tostring(db and db.dataVersion), n) end
    return "warn", _concat(bad, "; ") .. " (brought up to date at the character's next login)"
end)

Check("Saved data", "no broken entries", function()
    local db, acc = G("MythicScoreboardDB"), G("MythicScoreboardAccountDB")
    local bad, n = {}, 0
    local function Each(label, list, need)
        if type(list) ~= "table" then return end
        for i, r in pairs(list) do
            n = n + 1
            if type(r) ~= "table" then bad[#bad + 1] = _fmt("%s[%s] is a %s", label, tostring(i), type(r))
            elseif need and r[need] == nil then bad[#bad + 1] = _fmt("%s[%s] has no %s", label, tostring(i), need) end
        end
    end
    Each("raid runs", type(db) == "table" and db.raidRuns, "raid")
    for key, c in pairs(type(acc) == "table" and type(acc.chars) == "table" and acc.chars or {}) do
        if type(c) == "table" then
            Each(tostring(key) .. " history", c.history)
            Each(tostring(key) .. " archive", type(c.archive) == "table" and c.archive.runs)
        end
    end
    if #bad == 0 then return "pass", n .. " saved runs, all whole" end
    return "fail", #bad .. " broken: " .. List(bad, 6)
end)

-- ── 6. The rest the add-on leans on ────────────────────────────────────────
Check("Other", "flight paths for directions", function()
    if not Forever() then return "skip", "directions are WoW Forever's" end
    local miss = {}
    for _, f in ipairs({ "NumTaxiNodes", "TaxiNodeName", "TaxiNodeGetType", "TakeTaxiNode", "UnitOnTaxi" }) do
        if not G(f) then miss[#miss + 1] = f end
    end
    local D = Data()
    local n = 0
    for _ in pairs(D and D.FLIGHT_MASTERS or {}) do n = n + 1 end
    if #miss > 0 then return "fail", "missing: " .. _concat(miss, ", ") end
    return "pass", n .. " flight masters in the data, the game's taxi functions present"
end)

Check("Other", "boss portraits", function()
    if not G("SetPortraitTextureFromCreatureDisplayID") then return "warn", "no SetPortraitTextureFromCreatureDisplayID: portraits fall back" end
    local D = Data()
    local n = 0
    for _, b in pairs(D and D.BOSSES or {}) do if type(b) == "table" and b.display then n = n + 1 end end
    return "pass", n > 0 and (n .. " bosses with portraits") or "the game can draw portraits"
end)

Check("Other", "the game's language is translated", function()
    if not MS then return "skip", "not loaded" end
    local loc = MS.ClientLocale or "?"
    if loc == "enUS" then return "pass", "English" end
    local has = MS.LocaleData and MS.LocaleData[loc]
    if has or (MS.Translations and next(MS.Translations)) then return "pass", loc .. ", shown as " .. tostring(MS.Locale) end
    return "warn", loc .. " has no translation: shown in English"
end)
