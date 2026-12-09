-- Live checks: run against the real game, one click (or /msdev test). Each
-- says pass, fail, note (something to know, such as data still to learn)
-- or skip (nothing to check here, such as no search results yet). The last
-- run is saved with the client it ran on.

local Dev = _G.MythicScoreboardDev
local G, Show, MS = Dev.G, Dev.Show, Dev.MS
local _fmt = string.format

local CHECKS = {}
local function Check(group, name, fn) CHECKS[#CHECKS + 1] = { group = group, name = name, fn = fn } end
Dev.CHECKS = CHECKS

local function Forever() return MS and MS.FLAVOR == "forever" end
local function Missing(list)
    local out = {}
    for _, name in ipairs(list) do if Dev.Has(name) == nil then out[#out + 1] = name end end
    return out
end

-- ── The client and the add-on ──────────────────────────────────────────────
Check("Client", "Mythic Scoreboard is loaded", function()
    if not MS then return "fail", "MythicScoreboard isn't loaded" end
    return "pass", _fmt("v%s, %s", tostring(MS.version), tostring(MS.FLAVOR))
end)

Check("Client", "the client says its build", function()
    local GB = G("GetBuildInfo")
    if not GB then return "fail", "no GetBuildInfo" end
    return "pass", Dev.Client()
end)

Check("Client", "the add-on's flavour matches the client", function()
    local id, classic = G("WOW_PROJECT_ID"), G("WOW_PROJECT_MAINLINE")
    if id == nil or classic == nil then return "skip", "no WOW_PROJECT_ID here" end
    local mainline = id == classic
    local want = mainline and "retail" or "forever"
    if MS.FLAVOR == want or (mainline and MS.FLAVOR ~= "forever") then return "pass", "project " .. tostring(id) end
    return "warn", _fmt("project %s, add-on thinks %s", tostring(id), tostring(MS.FLAVOR))
end)

-- ── Game functions the add-on relies on ────────────────────────────────────
local COMMON = {
    "C_Timer.After", "C_Timer.NewTicker", "GetInstanceInfo", "IsInInstance", "UnitGUID", "UnitClass", "UnitLevel",
    "C_Map.GetBestMapForUnit", "C_Map.GetMapInfo", "GetRealZoneText", "IsInGroup", "UnitIsGroupLeader",
    "GetNumGroupMembers", "UnitGroupRolesAssigned", "InCombatLockdown", "PlaySound", "RaidNotice_AddMessage",
}
local FOREVER = {
    "C_LFGList.Search", "C_LFGList.GetSearchResults", "C_LFGList.GetSearchResultInfo",
    "C_LFGList.GetSearchResultMemberCounts", "C_LFGList.GetActivityInfoTable", "C_LFGList.GetAvailableActivities",
    "C_LFGList.GetAvailableCategories", "C_LFGList.CreateListing", "C_LFGList.UpdateListing",
    "C_LFGList.RemoveListing", "C_LFGList.HasActiveEntryInfo", "C_LFGList.GetActiveEntryInfo",
    "C_Map.SetUserWaypoint", "C_SuperTrack.SetSuperTrackedUserWaypoint", "UiMapPoint.CreateFromCoordinates",
    "AcceptGroup", "DeclineGroup", "GetNumSavedInstances", "GetSavedInstanceInfo",
}
local RETAIL = { "issecretvalue", "C_DamageMeter", "C_ChallengeMode.GetActiveKeystoneInfo", "C_MythicPlus" }

Check("Game API", "everyday functions present", function()
    local m = Missing(COMMON)
    if #m == 0 then return "pass", #COMMON .. " present" end
    return "fail", "missing: " .. table.concat(m, ", ")
end)

Check("Game API", "this client's own functions present", function()
    local list = Forever() and FOREVER or RETAIL
    local m = Missing(list)
    if #m == 0 then return "pass", #list .. " present" end
    return "fail", "missing: " .. table.concat(m, ", ")
end)

Check("Game API", "a player's info by member (one of the two names)", function()
    if not Forever() then return "skip", "the group finder is WoW Forever's" end
    local C = G("C_LFGList")
    if not C then return "fail", "no C_LFGList" end
    if C.GetSearchResultPlayerInfo or C.GetSearchResultMemberInfo then
        return "pass", C.GetSearchResultPlayerInfo and "GetSearchResultPlayerInfo" or "GetSearchResultMemberInfo"
    end
    return "fail", "neither GetSearchResultPlayerInfo nor GetSearchResultMemberInfo"
end)

Check("Game API", "item lookups (C_Item or the old globals)", function()
    if Dev.Has("C_Item.GetItemInfo") or G("GetItemInfo") then return "pass", Dev.Has("C_Item.GetItemInfo") and "C_Item" or "GetItemInfo" end
    return "fail", "no way to look up an item"
end)

Check("Game API", "add-on metadata (C_AddOns or the old global)", function()
    if Dev.Has("C_AddOns.GetAddOnMetadata") or G("GetAddOnMetadata") then return "pass" end
    return "fail", "neither"
end)

Check("Game API", "secret values", function()
    local f = G("issecretvalue")
    if not f then return Forever() and "pass" or "warn", "no issecretvalue: nothing is kept secret here" end
    local ok, v = pcall(G("UnitHealth"), "player")
    if not ok then return "warn", "UnitHealth(player) failed: " .. tostring(v) end
    if Dev.IsSecret(v) then return "warn", "your own health reads secret right now" end
    return "pass", "issecretvalue present; your health reads as " .. Show(v)
end)

-- ── What the game hands over ───────────────────────────────────────────────
Check("Shapes", "GetInstanceInfo gives an instance ID (8th)", function()
    local r = Dev.Pack(pcall(G("GetInstanceInfo")))
    if not r[1] then return "fail", tostring(r[2]) end
    local id = r[9]
    if Dev.IsSecret(id) then return "warn", "secret" end
    if type(id) == "number" then return "pass", _fmt("%s (#%d), %d values", Show(r[2]), id, r.n - 1) end
    return "fail", "8th is " .. Show(id)
end)

local function FirstResult()
    local C = G("C_LFGList")
    if not (C and C.GetSearchResults) then return nil end
    local ok, _, list = pcall(C.GetSearchResults)
    if not ok or type(list) ~= "table" or not list[1] then return nil end
    return C, list[1], #list
end

Check("Shapes", "a search result's fields", function()
    if not Forever() then return "skip", "WoW Forever only" end
    local C, id = FirstResult()
    if not C then return "skip", "no search results yet: search in the group finder first" end
    local ok, info = pcall(C.GetSearchResultInfo, id)
    if not ok or type(info) ~= "table" then return "fail", "GetSearchResultInfo: " .. Show(info) end
    local want = { "numMembers", "age", "comment", "leaderName", "generalPlaystyle" }
    local miss = {}
    for _, k in ipairs(want) do if info[k] == nil then miss[#miss + 1] = k end end
    if not (info.activityIDs or info.activityID) then miss[#miss + 1] = "activityIDs/activityID" end
    if #miss == 0 then return "pass", "all there" end
    return "warn", "not given: " .. table.concat(miss, ", ") .. " (some are left out when empty)"
end)

Check("Shapes", "a player's role fields", function()
    if not Forever() then return "skip", "WoW Forever only" end
    local C, id = FirstResult()
    if not C then return "skip", "no search results yet" end
    local get = C.GetSearchResultPlayerInfo or C.GetSearchResultMemberInfo
    local ok, a = pcall(get, id, 1)
    if not ok then return "fail", tostring(a) end
    if type(a) ~= "table" then return "warn", "not a table: " .. Dev.Returns(get, id, 1) end
    local keys = {}
    for k, v in pairs(a) do
        if type(k) == "string" and (k:lower():find("role") or k:lower():find("tank") or k:lower():find("heal")
            or k:lower():find("dps") or k:lower():find("damage")) then keys[#keys + 1] = k .. "=" .. Show(type(v) == "table" and "{table}" or v) end
    end
    table.sort(keys)
    return "pass", #keys > 0 and table.concat(keys, ", ") or "no role fields (only assignedRole?)"
end)

Check("Shapes", "activities have full names", function()
    if not Forever() then return "skip", "WoW Forever only" end
    local C = G("C_LFGList")
    if not C then return "fail", "no C_LFGList" end
    local ok, cats = pcall(C.GetAvailableCategories)
    if not ok or type(cats) ~= "table" then return "fail", "GetAvailableCategories: " .. Show(cats) end
    local n, unnamed = 0, 0
    for _, cat in ipairs(cats) do
        local okA, acts = pcall(C.GetAvailableActivities, cat)
        for _, a in ipairs(okA and type(acts) == "table" and acts or {}) do
            n = n + 1
            local okI, info = pcall(C.GetActivityInfoTable, a)
            if not (okI and type(info) == "table" and info.fullName) then unnamed = unnamed + 1 end
        end
    end
    if n == 0 then return "warn", "no activities" end
    if unnamed == 0 then return "pass", n .. " activities in " .. #cats .. " categories" end
    return "fail", unnamed .. " of " .. n .. " have no fullName"
end)

-- ── The add-on itself ──────────────────────────────────────────────────────
Check("Add-on", "the instance limit reads", function()
    if not (MS and MS.InstanceLimit) then return "skip", "none here" end
    local info = MS:InstanceLimit()
    if type(info) ~= "table" or type(info.limit) ~= "number" then return "fail", Show(info) end
    return "pass", _fmt("%s: %d of %d used (counted %s)", Show(info.dungeon), info.used or 0, info.limit,
        tostring(info.scope))
end)

Check("Add-on", "your group reads", function()
    if not (MS and MS.MyParty and MS.LeadsOwnGroup) then return "skip", "none here" end
    local p = MS:MyParty()
    if type(p) ~= "table" or type(p.n) ~= "number" then return "fail", Show(p) end
    return "pass", _fmt("%d in it; you lead it: %s", p.n, tostring(MS:LeadsOwnGroup()))
end)

Check("Add-on", "group finder short names", function()
    if not Forever() then return "skip", "WoW Forever only" end
    local S = MS.DUNGEON_SHORT
    if type(S) ~= "table" then return "fail", "MS.DUNGEON_SHORT missing" end
    local n = 0
    for _ in pairs(S) do n = n + 1 end
    return "pass", n .. " dungeons with short names"
end)

Check("Data", "raid bosses with encounter IDs", function()
    local D = MS and MS.ForeverData
    if not (D and D.RAIDS) then return "skip", "no raid data on this client" end
    local acc = G("MythicScoreboardAccountDB")
    local learned = {}
    for id, name in pairs(acc and acc.raidEncounters or {}) do learned[name] = id end
    local miss, known = {}, 0
    for _, raid in pairs(D.RAIDS) do
        for _, b in ipairs(raid.bosses or {}) do
            if b.encounter or learned[b.name] then known = known + 1
            else miss[#miss + 1] = (raid.name or "?") .. ": " .. b.name end
        end
    end
    table.sort(miss)
    if #miss == 0 then return "pass", known .. " bosses, all known" end
    return "warn", _fmt("%d known, %d still to learn: %s", known, #miss, table.concat(miss, "; "))
end)

Check("Data", "raid NPC IDs", function()
    local D = MS and MS.ForeverData
    if not (D and D.RAIDS) then return "skip", "no raid data on this client" end
    local miss = {}
    for _, raid in pairs(D.RAIDS) do
        for _, b in ipairs(raid.bosses or {}) do if not b.npc then miss[#miss + 1] = (raid.name or "?") .. ": " .. b.name end end
    end
    table.sort(miss)
    if #miss == 0 then return "pass", "all bosses have one" end
    return "warn", #miss .. " without: " .. table.concat(miss, "; ")
end)

Check("Data", "raid instance IDs", function()
    local D = MS and MS.ForeverData
    if not (D and D.RAIDS) then return "skip", "no raid data on this client" end
    local miss = {}
    for _, raid in pairs(D.RAIDS) do if not raid.instanceID then miss[#miss + 1] = raid.name or "?" end end
    table.sort(miss)
    if #miss == 0 then return "pass", "all raids have one" end
    return "warn", "still to learn: " .. table.concat(miss, ", ")
end)

Check("Data", "raid entrance maps exist", function()
    local D = MS and MS.ForeverData
    local Map = G("C_Map")
    if not (D and D.RAID_ENTRANCES and Map and Map.GetMapInfo) then return "skip", "nothing to check here" end
    local bad, n = {}, 0
    local function Look(name, e)
        if type(e) ~= "table" then return end
        local map = e.map or e.mapID or e[1]
        if type(map) == "number" then
            n = n + 1
            local ok, mi = pcall(Map.GetMapInfo, map)
            if not (ok and mi) then bad[#bad + 1] = tostring(name) .. " (map " .. map .. ")" end
        else
            for k, v in pairs(e) do if type(v) == "table" then Look(name .. "/" .. tostring(k), v) end end
        end
    end
    for i, e in ipairs(D.RAID_ENTRANCES) do Look(type(e) == "table" and e[1] or i, e) end
    if n == 0 then return "skip", "no entrances with maps yet" end
    if #bad == 0 then return "pass", n .. " entrances, every map known to the game" end
    return "fail", "unknown maps: " .. table.concat(bad, ", ")
end)

-- ── Running them ───────────────────────────────────────────────────────────
function Dev.RunChecks()
    local results, tally = {}, { pass = 0, fail = 0, warn = 0, skip = 0 }
    for _, c in ipairs(CHECKS) do
        local ok, status, detail = pcall(c.fn)
        if not ok then status, detail = "fail", "the check itself failed: " .. tostring(status) end
        status = tally[status] and status or "fail"
        tally[status] = tally[status] + 1
        results[#results + 1] = { group = c.group, name = c.name, status = status, detail = detail and tostring(detail) or "" }
    end
    local run = { at = time(), date = date("%Y-%m-%d %H:%M:%S"), client = Dev.Client(), results = results,
                  pass = tally.pass, fail = tally.fail, warn = tally.warn, skip = tally.skip }
    if Dev.Loaded() then Dev.DB().checks = run end
    if Dev.OnChanged then Dev.OnChanged("checks") end
    return run
end
