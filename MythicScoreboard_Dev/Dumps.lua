-- Dumps: everything the game says about one subject, written down in full
-- and saved. Each is a button in the window and /msdev dump <kind>:
--   instance  where you are, the bosses up, saved instances, the raid data
--   journal   the encounter journal: every tier's raids and dungeons, their
--             bosses with encounter IDs
--   lfg       the group finder: categories, activities, every result with
--             its players, your listing and applicants
--   api       which functions and events this client has, and which values
--             come back secret
--   catalog   every C_ namespace and its functions
--   addon     Mythic Scoreboard's own state
--   all       all but the catalog, in one
-- And /msdev find <words>: a sweep of the game's data (achievements, the
-- journal, maps, zones) for anything with those words in its name.

local Dev = _G.MythicScoreboardDev
local G, Show, MS = Dev.G, Dev.Show, Dev.MS
local _fmt, _sort, _min = string.format, table.sort, math.min

local function Try(out, label, fn)
    local ok, err = pcall(fn)
    if not ok then out:Add("(" .. label .. " failed: " .. tostring(err) .. ")") end
end

-- ── Where you are ──────────────────────────────────────────────────────────
local function Instance(out)
    out:H("Client")
    out:Add(Dev.Client())
    out:Call("GetBuildInfo()", G("GetBuildInfo"))
    out:KV("WOW_PROJECT_ID", G("WOW_PROJECT_ID"))
    out:KV("MythicScoreboard flavor", MS and MS.FLAVOR)

    out:H("Where you are")
    out:Call("GetInstanceInfo()  [1 name, 2 type, 3 difficultyID, 4 difficultyName, 5 maxPlayers, 6 dynamicDifficulty, 7 isDynamic, 8 instanceID, 9 groupSize, 10 LFGDungeonID]", G("GetInstanceInfo"))
    out:Call("IsInInstance()", G("IsInInstance"))
    out:Call("GetRealZoneText()", G("GetRealZoneText"))
    out:Call("GetZoneText()", G("GetZoneText"))
    out:Call("GetSubZoneText()", G("GetSubZoneText"))
    out:Call("IsEncounterInProgress()", G("IsEncounterInProgress"))
    local Map = G("C_Map")
    if Map and Map.GetBestMapForUnit then
        local ok, id = pcall(Map.GetBestMapForUnit, "player")
        out:KV("C_Map.GetBestMapForUnit(player)", ok and id or nil)
        if ok and id and not Dev.IsSecret(id) then
            out:T("C_Map.GetMapInfo(" .. tostring(id) .. ")", select(2, pcall(Map.GetMapInfo, id)), 2)
            if Map.GetPlayerMapPosition then
                local okP, pos = pcall(Map.GetPlayerMapPosition, id, "player")
                if okP and pos and pos.GetXY then out:Call("position (x, y)", function() return pos:GetXY() end)
                else out:Add("position: not given here") end
            end
        end
    end
    local GI, GD = G("GetInstanceInfo"), G("GetDifficultyInfo")
    if GI and GD then
        local okI, _, _, diff = pcall(GI)
        if okI and diff and not Dev.IsSecret(diff) then out:Call("GetDifficultyInfo(" .. tostring(diff) .. ")", GD, diff) end
    end

    out:H("Bosses on the boss frames, and your target")
    local lines = Dev.BossLines()
    if #lines == 0 then out:Add("(none)") end
    for _, l in ipairs(lines) do out:Add(l) end

    out:H("Saved instances (lockouts)")
    local N, SI, SE = G("GetNumSavedInstances"), G("GetSavedInstanceInfo"), G("GetSavedInstanceEncounterInfo")
    local okN, n = false, 0
    if N then okN, n = pcall(N) end
    out:KV("GetNumSavedInstances()", okN and n or nil)
    for i = 1, (okN and type(n) == "number" and n or 0) do
        local r = Dev.Pack(pcall(SI, i))
        out:Add(_fmt("%d: %s", i, Dev.Returns(SI, i)))
        local encounters = tonumber(r[12])            -- (11th return: how many encounters)
        for j = 1, (encounters or 0) do
            out:Add(_fmt("    boss %d: %s", j, SE and Dev.Returns(SE, i, j) or "(no GetSavedInstanceEncounterInfo)"))
        end
    end

    out:H("Mythic Scoreboard's raid data")
    local D = MS and MS.ForeverData
    if D and D.RAIDS then
        out:T("RAIDS", D.RAIDS, 4)
        out:T("RAID_ENTRANCES", D.RAID_ENTRANCES, 3)
    else
        out:Add("(none on this client)")
    end
    local acc = G("MythicScoreboardAccountDB")
    out:T("learned encounter IDs (MythicScoreboardAccountDB.raidEncounters)", acc and acc.raidEncounters, 2)
    if MS and MS.CurrentRaid then out:T("the raid run going now", MS:CurrentRaid(), 2) end
end

-- ── The encounter journal ──────────────────────────────────────────────────
-- EJ_GetEncounterInfoByIndex returns, in order: name, description,
-- journalEncounterID, rootSectionID, link, journalInstanceID,
-- dungeonEncounterID (what ENCOUNTER_START reports), instanceID.
local function JournalInstance(out, jid, seen)
    if seen[jid] then return end
    seen[jid] = true
    local EI, EE, SI = G("EJ_GetInstanceInfo"), G("EJ_GetEncounterInfoByIndex"), G("EJ_SelectInstance")
    local info = Dev.Pack(pcall(EI, jid))
    out:Add("")
    out:Add(_fmt("journal instance %s: %s", tostring(jid), Show(info[2])))
    out:Add("  EJ_GetInstanceInfo: " .. Dev.Returns(function() return select(2, unpack(info, 1, info.n)) end))
    if SI then pcall(SI, jid) end
    for j = 1, 40 do
        local r = Dev.Pack(pcall(EE, j, jid))
        if not r[1] or r[2] == nil then break end
        out:Add(_fmt("  boss %d: %s  journalEncounterID=%s  dungeonEncounterID=%s  instanceID=%s  rootSection=%s",
            j, Show(r[2]), Show(r[4]), Show(r[8]), Show(r[9]), Show(r[5])))
    end
end

local function Journal(out)
    out:H("Encounter journal")
    local NT, ST, TI, IB = G("EJ_GetNumTiers"), G("EJ_SelectTier"), G("EJ_GetTierInfo"), G("EJ_GetInstanceByIndex")
    if not NT then out:Add("(this client has no encounter journal)") return end
    local seen = {}
    local okT, tiers = pcall(NT)
    out:KV("EJ_GetNumTiers()", okT and tiers or nil)
    for tier = 1, (okT and type(tiers) == "number" and tiers or 0) do
        pcall(ST, tier)
        out:H("Tier " .. tier .. ": " .. (TI and Dev.Returns(TI, tier) or ""))
        for _, raid in ipairs({ true, false }) do
            out:Add(raid and "-- raids" or "-- dungeons")
            for i = 1, 80 do
                local ok, jid = pcall(IB, i, raid)
                if not ok or not jid then break end
                JournalInstance(out, jid, seen)
            end
        end
    end
    local CI, FM = G("EJ_GetCurrentInstance"), G("EJ_GetInstanceForMap")
    out:H("Here")
    out:Call("EJ_GetCurrentInstance()", CI)
    local Map = G("C_Map")
    if FM and Map and Map.GetBestMapForUnit then
        local ok, id = pcall(Map.GetBestMapForUnit, "player")
        if ok and id then out:Call("EJ_GetInstanceForMap(" .. tostring(id) .. ")", FM, id) end
    end
end

-- ── The group finder ───────────────────────────────────────────────────────
local MAX_RESULTS = 60
local function Lfg(out)
    local C = G("C_LFGList")
    out:H("C_LFGList")
    if not C then out:Add("(this client has no C_LFGList)") return end
    local names = {}
    for k, v in pairs(C) do if type(v) == "function" then names[#names + 1] = k end end
    _sort(names)
    out:Add(#names .. " functions: " .. table.concat(names, ", "))

    out:H("Categories and activities")
    local okC, cats = pcall(C.GetAvailableCategories)
    if okC and type(cats) == "table" then
        for _, cat in ipairs(cats) do
            local info = C.GetLfgCategoryInfo and select(2, pcall(C.GetLfgCategoryInfo, cat))
                or C.GetCategoryInfo and Dev.Returns(C.GetCategoryInfo, cat)
            out:T("category " .. tostring(cat), info, 2)
            local okA, acts = pcall(C.GetAvailableActivities, cat)
            for _, id in ipairs(okA and type(acts) == "table" and acts or {}) do
                out:T("  activity " .. tostring(id), select(2, pcall(C.GetActivityInfoTable, id)), 2, "  ")
            end
        end
    else
        out:Add("GetAvailableCategories: " .. Dev.Returns(C.GetAvailableCategories))
    end

    out:H("Play styles")
    for s = 1, 4 do out:Call("GetPlaystyleString(" .. s .. ")", C.GetPlaystyleString, s) end

    out:H("Search results (the last search)")
    local ok, total, list = pcall(C.GetSearchResults)
    out:KV("total", ok and total or nil)
    list = ok and type(list) == "table" and list or {}
    out:Add(_fmt("in the list: %d (the first %d in full)", #list, _min(#list, MAX_RESULTS)))
    for i = 1, _min(#list, MAX_RESULTS) do
        local id = list[i]
        local okI, info = pcall(C.GetSearchResultInfo, id)
        out:T("result " .. tostring(id), okI and info or ("(error " .. tostring(info) .. ")"), 3)
        if C.GetSearchResultMemberCounts then out:T("  member counts", select(2, pcall(C.GetSearchResultMemberCounts, id)), 2, "  ") end
        local n = okI and type(info) == "table" and tonumber(info.numMembers) or 0
        for m = 1, _min(n, 40) do
            if C.GetSearchResultPlayerInfo then
                out:T(_fmt("  player %d (GetSearchResultPlayerInfo)", m), select(2, pcall(C.GetSearchResultPlayerInfo, id, m)), 2, "  ")
            end
            if C.GetSearchResultMemberInfo then
                out:Add(_fmt("  member %d (GetSearchResultMemberInfo): %s", m, Dev.Returns(C.GetSearchResultMemberInfo, id, m)))
            end
        end
        if C.GetSearchResultLeaderInfo then out:T("  leader", select(2, pcall(C.GetSearchResultLeaderInfo, id)), 2, "  ") end
    end

    out:H("Your listing and applicants")
    out:Call("HasActiveEntryInfo()", C.HasActiveEntryInfo)
    if C.GetActiveEntryInfo then out:T("GetActiveEntryInfo()", select(2, pcall(C.GetActiveEntryInfo)), 3) end
    if C.GetApplicants then
        local okA, apps = pcall(C.GetApplicants)
        for _, a in ipairs(okA and type(apps) == "table" and apps or {}) do
            out:T("applicant " .. tostring(a), C.GetApplicantInfo and select(2, pcall(C.GetApplicantInfo, a)), 2)
            for m = 1, 5 do
                local r = C.GetApplicantMemberInfo and Dev.Returns(C.GetApplicantMemberInfo, a, m)
                if not r or r:find("^%(") then break end
                out:Add(_fmt("  member %d: %s", m, r))
            end
        end
    end
    if C.GetApplications then
        local okA, apps = pcall(C.GetApplications)
        for _, a in ipairs(okA and type(apps) == "table" and apps or {}) do
            out:Add(_fmt("application %s: %s", tostring(a), C.GetApplicationInfo and Dev.Returns(C.GetApplicationInfo, a) or "?"))
        end
    end
end

-- ── Which functions this client has, and what's secret ─────────────────────
Dev.API_PROBES = {
    -- secrets (retail 12.x)
    "issecretvalue", "C_Secrets",
    -- instances and fights
    "GetInstanceInfo", "IsInInstance", "GetDifficultyInfo", "IsEncounterInProgress", "GetNumSavedInstances",
    "GetSavedInstanceInfo", "GetSavedInstanceEncounterInfo", "RequestRaidInfo", "EJ_GetNumTiers", "EJ_GetInstanceInfo",
    "EJ_GetEncounterInfoByIndex", "EJ_GetInstanceForMap", "C_EncounterJournal", "C_ChallengeMode", "C_MythicPlus",
    "C_Scenario", "C_ScenarioInfo", "C_DamageMeter", "UnitHealthPercent",
    -- maps
    "C_Map", "C_Map.GetBestMapForUnit", "C_Map.GetMapInfo", "C_Map.GetPlayerMapPosition", "C_Map.SetUserWaypoint",
    "C_Map.ClearUserWaypoint", "C_SuperTrack", "C_SuperTrack.SetSuperTrackedUserWaypoint", "UiMapPoint",
    "C_TaxiMap", "WorldMapFrame",
    -- items and loot
    "C_Item", "C_Item.GetItemInfo", "C_Item.GetItemInfoInstant", "C_Item.GetItemIconByID", "GetItemInfo",
    "GetNumLootItems", "GetLootSlotInfo", "GetLootSlotLink", "C_LootHistory",
    -- the group finder and the group
    "C_LFGList", "C_LFGList.Search", "C_LFGList.GetSearchResults", "C_LFGList.GetSearchResultInfo",
    "C_LFGList.GetSearchResultPlayerInfo", "C_LFGList.GetSearchResultMemberInfo", "C_LFGList.GetSearchResultLeaderInfo",
    "C_LFGList.GetSearchResultMemberCounts", "C_LFGList.GetActivityInfoTable", "C_LFGList.GetAvailableActivities",
    "C_LFGList.GetAvailableCategories", "C_LFGList.GetLfgCategoryInfo", "C_LFGList.GetCategoryInfo",
    "C_LFGList.GetPlaystyleString", "C_LFGList.CreateListing", "C_LFGList.UpdateListing", "C_LFGList.RemoveListing",
    "C_LFGList.HasActiveEntryInfo", "C_LFGList.GetActiveEntryInfo", "C_LFGList.GetApplicants",
    "C_LFGList.InviteApplicant", "C_LFGList.ApplyToGroup", "C_PartyInfo", "C_PartyInfo.InviteUnit",
    "C_PartyInfo.LeaveParty", "AcceptGroup", "DeclineGroup", "GetLFGRoles", "SetLFGRoles", "UnitGroupRolesAssigned",
    "UnitIsGroupLeader", "IsInGroup", "IsInRaid", "GetNumGroupMembers", "LFGBrowseFrame", "LFGListingFrame",
    "LFGInvitePopup", "GetMouseFoci", "GetMouseFocus",
    -- chat and units
    "C_ChatInfo", "C_ChatInfo.SendChatMessage", "SendChatMessage", "C_ChatInfo.SendAddonMessage", "ChatFrame_SendTell",
    "GetPlayerInfoByGUID", "GetNormalizedRealmName", "RAID_CLASS_COLORS", "CLASS_ICON_TCOORDS", "C_ClassColor",
    "GetQuestDifficultyColor", "RaidNotice_AddMessage", "RaidWarningFrame", "PlaySound", "SOUNDKIT",
    -- add-ons, settings, the UI
    "C_AddOns", "C_AddOns.GetAddOnMetadata", "GetAddOnMetadata", "C_CVar", "GetCVar", "SetCVar",
    "Menu", "MenuUtil", "EventRegistry", "TooltipDataProcessor", "C_TooltipInfo", "Settings", "InterfaceOptions_AddCategory",
}

function Dev.Has(path)
    local v = _G
    for part in path:gmatch("[^%.]+") do
        if type(v) ~= "table" then return nil end
        v = rawget(v, part)
        if v == nil then return nil end
    end
    return v
end

local function Api(out)
    out:H("Client")
    out:Add(Dev.Client())
    out:H("Functions and tables")
    local missing = {}
    for _, name in ipairs(Dev.API_PROBES) do
        local v = Dev.Has(name)
        if v == nil then missing[#missing + 1] = name end
        out:Add(_fmt("%-46s %s", name, v == nil and "MISSING" or type(v)))
    end
    out:Add("")
    out:Add("missing on this client: " .. (#missing > 0 and table.concat(missing, ", ") or "none"))

    out:H("Events the recorder listens for")
    out:Add("registered: " .. table.concat(Dev.registered or {}, ", "))
    out:Add("not on this client: " .. (#(Dev.notRegistered or {}) > 0 and table.concat(Dev.notRegistered, ", ") or "none"))

    out:H("Secret values (retail keeps some from add-ons)")
    out:KV("issecretvalue exists", G("issecretvalue") ~= nil)
    local probes = {
        { "UnitName(player)", "UnitName", "player" }, { "UnitHealth(player)", "UnitHealth", "player" },
        { "UnitHealthMax(player)", "UnitHealthMax", "player" }, { "UnitGUID(player)", "UnitGUID", "player" },
        { "UnitName(target)", "UnitName", "target" }, { "UnitHealth(target)", "UnitHealth", "target" },
        { "UnitGUID(target)", "UnitGUID", "target" }, { "UnitHealth(boss1)", "UnitHealth", "boss1" },
        { "GetInstanceInfo() name", "GetInstanceInfo" }, { "InCombatLockdown()", "InCombatLockdown" },
    }
    for _, p in ipairs(probes) do
        local fn = G(p[2])
        if fn then
            local ok, v = pcall(fn, p[3])
            out:Add(_fmt("%-26s %s%s", p[1], ok and Show(v) or "(error)", Dev.IsSecret(v) and "   <- secret" or ""))
        else
            out:Add(_fmt("%-26s (no such function)", p[1]))
        end
    end
end

-- ── Every C_ namespace and its functions ───────────────────────────────────
local function Catalog(out)
    out:H("C_ namespaces")
    local spaces = {}
    for k, v in pairs(_G) do
        if type(k) == "string" and k:sub(1, 2) == "C_" and type(v) == "table" then spaces[#spaces + 1] = k end
    end
    _sort(spaces)
    local total = 0
    for _, ns in ipairs(spaces) do
        local fns = {}
        for k, v in pairs(_G[ns]) do if type(v) == "function" then fns[#fns + 1] = k end end
        _sort(fns)
        total = total + #fns
        out:Add(_fmt("%s (%d): %s", ns, #fns, table.concat(fns, ", ")))
    end
    out:Add("")
    out:Add(_fmt("%d namespaces, %d functions", #spaces, total))
    out:H("Enum")
    local E = G("Enum")
    if type(E) == "table" then
        local names = {}
        for k in pairs(E) do names[#names + 1] = tostring(k) end
        _sort(names)
        out:Add(#names .. " enums: " .. table.concat(names, ", "))
    end
end

-- ── Mythic Scoreboard's own state ──────────────────────────────────────────
local function Sizes(out, name, t)
    if type(t) ~= "table" then out:KV(name, t) return end
    out:Add(name .. ":")
    local ks = {}
    for k in pairs(t) do ks[#ks + 1] = tostring(k) end
    _sort(ks)
    for _, k in ipairs(ks) do
        local v = t[k]
        if v == nil then v = t[tonumber(k)] end
        local n = 0
        if type(v) == "table" then for _ in pairs(v) do n = n + 1 end end
        out:Add(_fmt("  %-28s %s", k, type(v) == "table" and ("table, " .. n .. " entries") or Show(v)))
    end
end

local function Addon(out)
    out:H("Mythic Scoreboard")
    if not MS then out:Add("(not loaded)") return end
    out:KV("version", MS.version)
    out:KV("flavor", MS.FLAVOR)
    Sizes(out, "MythicScoreboardDB (this character)", G("MythicScoreboardDB"))
    Sizes(out, "MythicScoreboardAccountDB (account)", G("MythicScoreboardAccountDB"))
    local db = G("MythicScoreboardDB")
    out:T("settings", db and db.settings, 2)
    if MS.InstanceLimit then out:H("Instance limit"); Try(out, "InstanceLimit", function() out:T("MS:InstanceLimit()", MS:InstanceLimit(), 3) end) end
    if MS.GroupRequests then out:H("Group finder"); Try(out, "GroupRequests", function()
        out:T("requests", MS:GroupRequests(), 3)
        out:T("your group (MS:MyParty())", MS.MyParty and MS:MyParty(), 3)
        if MS.LeadsOwnGroup then out:KV("you lead it (MS:LeadsOwnGroup())", MS:LeadsOwnGroup()) end
        local f = {}
        for _, k in ipairs(MS.GROUP_FILTERS or {}) do f[k] = MS:GetGroupFilter(k) end
        out:T("filters", f, 1)
    end) end
    out:H("The run going now")
    out:T("MS.currentRun", MS.currentRun, 2)
    if MS.CurrentRaid then out:T("MS:CurrentRaid()", MS:CurrentRaid(), 2) end
end

-- ── The list, and running one ──────────────────────────────────────────────
Dev.DUMPS = {
    { key = "instance", label = "Instance & raid",   fn = Instance },
    { key = "journal",  label = "Encounter journal", fn = Journal },
    { key = "lfg",      label = "Group finder",      fn = Lfg },
    { key = "api",      label = "Game API",          fn = Api },
    { key = "catalog",  label = "API catalogue",     fn = Catalog },
    { key = "addon",    label = "Addon state",       fn = Addon },
}

function Dev.RunDump(key)
    local out
    if key == "all" or key == "everything" then
        out = Dev.NewOut("all", "Everything")
        for _, d in ipairs(Dev.DUMPS) do
            if d.key ~= "catalog" then
                out:Add(""); out:Add("######## " .. d.label .. " ########")
                Try(out, d.label, function() d.fn(out) end)
            end
        end
    else
        for _, d in ipairs(Dev.DUMPS) do
            if d.key == key then out = Dev.NewOut(d.key, d.label); Try(out, d.label, function() d.fn(out) end) end
        end
    end
    if not out then Dev.Say("No dump called " .. tostring(key) .. ".") return nil end
    return Dev.Save(out)
end

-- ── Finding a name in the game's data ──────────────────────────────────────
-- Achievements (each one and its criteria), the encounter journal, map IDs
-- (C_Map.GetMapInfo) and zone names by ID (GetRealZoneText). Achievements
-- are read a slice a frame so the game doesn't stall; the dump is saved when
-- it's done.
function Dev.Find(words)
    local want = tostring(words):lower()
    local function Hit(...)
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if type(v) == "string" and not Dev.IsSecret(v) and v:lower():find(want, 1, true) then return true end
        end
        return false
    end
    local out = Dev.NewOut("find", "Find: " .. tostring(words))
    Dev.Say("Looking through the game's data for \"" .. tostring(words) .. "\"...")
    local GAI, NC, CI = G("GetAchievementInfo"), G("GetAchievementNumCriteria"), G("GetAchievementCriteriaInfo")
    out:H("Achievements")
    local found = 0

    local function Rest()
        out:H("Encounter journal")
        local NT, ST, IB, EI = G("EJ_GetNumTiers"), G("EJ_SelectTier"), G("EJ_GetInstanceByIndex"), G("EJ_GetInstanceInfo")
        if NT then
            local seen, any = {}, false
            local okT, tiers = pcall(NT)
            for tier = 1, (okT and type(tiers) == "number" and tiers or 0) do
                pcall(ST, tier)
                for _, raid in ipairs({ true, false }) do
                    for i = 1, 80 do
                        local ok, jid, name = pcall(IB, i, raid)
                        if not ok or not jid then break end
                        if Hit(name) then any = true; JournalInstance(out, jid, seen) end
                    end
                end
            end
            -- (and by ID, for instances no tier lists)
            for jid = 1, 3000 do
                local ok, name = pcall(EI, jid)
                if ok and Hit(name) and not seen[jid] then any = true; JournalInstance(out, jid, seen) end
            end
            if not any then out:Add("(nothing)") end
        else
            out:Add("(no encounter journal on this client)")
        end
        out:H("Maps (C_Map.GetMapInfo)")
        local Map = G("C_Map")
        local maps = 0
        if Map and Map.GetMapInfo then
            for id = 1, 5000 do
                local ok, mi = pcall(Map.GetMapInfo, id)
                if ok and type(mi) == "table" and Hit(mi.name) then
                    maps = maps + 1
                    out:Add(_fmt("map %d: %s  type=%s parent=%s", id, Show(mi.name), Show(mi.mapType), Show(mi.parentMapID)))
                end
            end
        end
        if maps == 0 then out:Add("(nothing)") end
        out:H("Zones by instance ID (GetRealZoneText)")
        local Z, zones = G("GetRealZoneText"), 0
        if Z then
            for id = 1, 5000 do
                local ok, name = pcall(Z, id)
                if ok and Hit(name) then zones = zones + 1; out:Add(_fmt("instance %d: %s", id, Show(name))) end
            end
        end
        if zones == 0 then out:Add("(nothing)") end
        local e = Dev.Save(out)
        Dev.Say(_fmt("Found: %d achievements, %d maps, %d zones (%d lines saved). /reload to write them to disk.",
            found, maps, zones, #e.lines))
        if Dev.OnFindDone then Dev.OnFindDone(e) end
    end

    if not GAI then out:Add("(no achievements on this client)"); Rest() return end
    local id, LAST, STEP = 1, 100000, 4000
    local function Slice()
        for i = id, _min(LAST, id + STEP - 1) do
            local ok, aid, name, _, _, _, _, _, desc = pcall(GAI, i)
            if ok and aid then
                local crit, any = {}, Hit(name, desc)
                local okN, n = false, 0
                if NC then okN, n = pcall(NC, i) end
                for c = 1, (okN and type(n) == "number" and n or 0) do
                    local r = Dev.Returns(CI, i, c)
                    crit[c] = r
                    any = any or Hit(r)
                end
                if any then
                    found = found + 1
                    out:Add(_fmt("achievement %d: %s  (%s)", aid, Show(name), Show(desc)))
                    for c, r in ipairs(crit) do out:Add(_fmt("  criteria %d: %s", c, r)) end
                end
            end
        end
        id = id + STEP
        if id <= LAST then C_Timer.After(0, Slice) else Rest() end
    end
    Slice()
end
