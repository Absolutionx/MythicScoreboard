-- usage: lua5.1 groupfinder_tests.lua DIR TOC   (WoW Forever: the addon's group finder)
table.unpack = table.unpack or unpack
local M = dofile("wowmock.lua")
M.LoadTOC(arg[1], arg[2])
local MS = rawget(_G, "MythicScoreboard")
local UI = MS.UI
local fails, passes = 0, 0
local function check(name, cond, detail)
    if cond then passes = passes + 1 else fails = fails + 1; io.stdout:write("FAIL ", name, "  ", tostring(detail or ""), "\n") end
end
if MS.FLAVOR ~= "forever" then io.stdout:write("retail: 0 passed, 0 failed (WoW Forever only)\n"); os.exit(0) end
M.Fire("ADDON_LOADED", "MythicScoreboard"); M.RunTimers(4)
-- (on your own here, but in the group tests near the end)
local inGroup0 = IsInGroup
IsInGroup = function() return false end
-- (searches aren't held for going too fast here, but in their own test)
local realReady = MS.GroupSearchReadyIn
MS.GroupSearchReadyIn = function() return 0 end
rawset(_G, "UnitLevel", function() return 24 end)

-- The game's list, as C_LFGList gives it.
local ACT = { [1] = { fullName = "Shadowfang Keep", mapID = 33 }, [2] = { fullName = "Ruins of Lordaeron" },
              [3] = { fullName = "Blackfathom Deeps", mapID = 48 }, [4] = { fullName = "Scholomance", mapID = 289 },
              [9101] = { fullName = "Stratholme (Main Gate)", mapID = 329 }, [9102] = { fullName = "Stratholme (Service Gate)", mapID = 329 } }
local RES = {
    [11] = { info = { activityIDs = { 1 }, leaderName = "Corvan", numMembers = 3, comment = "chill run", age = 120 },
             members = { { name = "Corvan", classFilename = "WARRIOR", level = 25, assignedRole = "TANK", isLeader = true },
                         { name = "Ysmera", classFilename = "MAGE", level = 24, assignedRole = "DAMAGER" },
                         { name = "Sefira", classFilename = "ROGUE", level = 23, assignedRole = "DAMAGER" } } },
    [12] = { info = { activityIDs = { 2 }, leaderName = "Davena", numMembers = 5, age = 300 },
             members = { { name = "Davena", classFilename = "PALADIN", level = 22, assignedRole = "TANK" },
                         { name = "Calla", classFilename = "DRUID", level = 20, assignedRole = "HEALER" },
                         { name = "A", classFilename = "MAGE", level = 21 }, { name = "B", classFilename = "MAGE", level = 21 },
                         { name = "C", classFilename = "MAGE", level = 21 } } },
    [13] = { info = { activityIDs = { 3 }, leaderName = "Gideon", numMembers = 2, age = 60 },
             members = { { name = "Gideon", classFilename = "WARRIOR", level = 26, assignedRole = "DAMAGER" },
                         { name = "Grimy", classFilename = "ROGUE", level = 25, assignedRole = "DAMAGER" } } },
    [14] = { info = { activityIDs = { 4 }, leaderName = "Old", numMembers = 2, age = 30 },
             members = { { name = "Old", classFilename = "PRIEST", level = 60 }, { name = "Older", classFilename = "MAGE", level = 60 } } },
    [15] = { info = { activityIDs = { 1 }, leaderName = "Solo", numMembers = 1, age = 10 },
             members = { { name = "Solo", classFilename = "SHAMAN", level = 24 } } },
}
local asked, invited
rawset(_G, "C_PartyInfo", { RequestInviteFromUnit = function(n) asked = n end, InviteUnit = function(n) invited = n end })
local told
rawset(_G, "ChatFrame_SendTell", function(n) told = n end)
rawset(_G, "C_LFGList", {
    GetSearchResults = function() local ids = {}; for id in pairs(RES) do ids[#ids + 1] = id end; table.sort(ids); return #ids, ids end,
    GetSearchResultInfo = function(id) local r = RES[id]; return r and r.info end,
    GetSearchResultPlayerInfo = function(id, i) local r = RES[id]; return r and r.members[i] end,
    GetActivityInfoTable = function(id) return ACT[id] end,
})

-- ── The data ───────────────────────────────────────────────────────────────
local all = MS:GroupListings()
check("all listings read", #all == 5, #all)
local by = {}
for _, g in ipairs(all) do by[g.id] = g end
check("dungeon by instance and name", by[11].dungeon == "Shadowfang Keep" and by[12].dungeon == "Ruins of Lordaeron")
local slo, shi = MS.DungeonLevels("Shadowfang Keep")
check("level range from the addon's data", slo and by[11].lo == slo and by[11].hi == shi, tostring(by[11].lo))
check("fits / above / below", by[11].fit == "fits" and by[14].fit == "high" and by[12].fit == "low", by[12].fit)
check("open slots by role", table.concat(by[11].open, ",") == "HEALER,DAMAGER", table.concat(by[11].open, ","))
check("full group", by[12].full and #by[12].open == 0)
check("a player on their own", by[15].solo and not by[11].solo)
check("leader first", by[11].members[1].name == "Corvan")
-- A member's name the game never gives: read again a few times, then not.
do
    RES[18] = { info = { activityIDs = { 1 }, leaderName = "Lead", numMembers = 2, age = 5 },
                members = { { name = "Lead", classFilename = "MAGE", level = 25 }, { classFilename = "ROGUE", level = 25 } } }
    local g = { id = 18, numMembers = 2, leader = "Lead", size = 5 }
    local reads = 0
    for _ = 1, 40 do if not g.members or g.partial then reads = reads + 1 end; MS:GroupDetails(g) end
    check("a name never given: given up on", not g.partial and reads <= 16, reads)
    RES[18] = nil
end
-- A ten-player dungeon (the game says so): five isn't full.
do
    ACT[5] = { fullName = "Upper Blackrock Spire", maxNumPlayers = 10 }
    local mem = {}
    for i = 1, 5 do mem[i] = { name = "U" .. i, classFilename = "MAGE", level = 60, assignedRole = i == 1 and "TANK" or i == 2 and "HEALER" or "DAMAGER" } end
    RES[17] = { info = { activityIDs = { 5 }, leaderName = "U1", numMembers = 5, age = 30 }, members = mem }
    local ten
    for _, g in ipairs(MS:GroupListings()) do if g.id == 17 then ten = g end end
    check("ten-player: size from the game", ten and ten.size == 10, ten and ten.size)
    check("ten-player: five isn't full", ten and not ten.full and #ten.open == 5, ten and #ten.open)
    check("five-player: still five", by[12].size == 5 and by[12].full)
    RES[17] = nil
end
MS:AddToBlacklist("Grimy", nil, "ninja", "ROGUE")
all = MS:GroupListings(); for _, g in ipairs(all) do by[g.id] = g end
check("blacklisted member", by[13].blacklisted[1] == "Grimy")
-- Your blacklist: their groups left out of the list (a setting, on by default).
MS:SetGroupFilter("fitsMe", false)
local function hasId(id) for _, g in ipairs(MS:GroupFinderList()) do if g.id == id then return true end end end
check("blacklisted group: not listed", not hasId(13))
MS:SetBlacklistHide(false)
check("blacklisted group: listed with the setting off", hasId(13))
MS:SetGroupFilter("fitsMe", true)

-- Filters and order: right for my level by default; best fit first.
local list = MS:GroupFinderList()
local ids = {}
for _, g in ipairs(list) do ids[#ids + 1] = g.id end
check("right for my level: Scholomance out", not table.concat(ids, ","):find("14"), table.concat(ids, ","))
MS:SetGroupFilter("fitsMe", false)
local everyone = MS:GroupFinderList()
check("filter off: all shown but the full one", #everyone == 4)
local anyFull = false
for _, g in ipairs(everyone) do if g.full then anyFull = true end end
check("full groups never shown", not anyFull and everyone[1].fit == "fits")
MS:SetGroupFilter("hideSolo", true)
check("hide players on their own", #MS:GroupFinderList() == 3)
MS:SetGroupFilter("hideSolo", false)
-- Classes: none of yours, none twice.
local unitClass0 = UnitClass
UnitClass = function(u) if u == "player" then return "Warrior", "WARRIOR" end return unitClass0(u) end
local function idsOfList() local o = {}; for _, g in ipairs(MS:GroupFinderList()) do o[#o + 1] = g.id end; table.sort(o); return table.concat(o, ",") end
MS:SetGroupFilter("noMyClass", true)
check("hide groups with my class (a warrior in 11 and 13)", idsOfList() == "14,15", idsOfList())
MS:SetGroupFilter("noMyClass", false); MS:SetGroupFilter("noDupes", true)
check("hide groups with a class twice (three mages in 12)", idsOfList() == "11,13,14,15", idsOfList())
MS:SetGroupFilter("noMyClass", true)
check("both", idsOfList() == "14,15", idsOfList())
MS:SetGroupFilter("noMyClass", false); MS:SetGroupFilter("noDupes", false)
UnitClass = unitClass0
MS:SetGroupFilter("fitsMe", true)

-- ── The window ─────────────────────────────────────────────────────────────
SlashCmdList.MYTHICSCOREBOARD("groups"); M.RunTimers(1)
local f = rawget(_G, "MythicScoreboardGroups")
check("/sb groups opens it", f and f._shown)
check("the find page first, its button lit", f.pages.find._shown and f.nav.find.on and not f.pages.listing._shown)
check("rows for what's listed", f.shown and #f.shown == #MS:GroupFinderList())
local card = f.cards[1]
check("a row: its dungeon", card.title._text ~= nil and card.title._text ~= "", card.title._text)
local function rowOf(id) for _, c in ipairs(f.cards) do if c._shown and c.group and c.group.id == id then return c end end end
local sfk = rowOf(11)
local slots = 0
for _, t in ipairs(sfk.slots) do if t._shown then slots = slots + 1 end end
check("Shadowfang Keep row: members' roles and open slots", slots == 5, slots)
check("Shadowfang Keep row: closed, no members listed", not sfk.members[1].name._shown and not sfk.comment._shown)
sfk:GetScript("OnClick")(sfk)
sfk = rowOf(11)
check("opened: members", sfk.opened and sfk.members[3].name._text == "Sefira", sfk.members[3].name._text)
check("opened: the comment", sfk.comment._shown and sfk.comment._text == "chill run")
check("opened: taller", sfk:GetHeight() > 52)
-- A ten-player group: each role's count and how full it is; all of it opened.
do
    local mem = {}
    for i = 1, 7 do mem[i] = { name = "T" .. i, classFilename = "MAGE", level = 25, assignedRole = i == 1 and "TANK" or i <= 3 and "HEALER" or "DAMAGER" } end
    ACT[6] = { fullName = "Shadowfang Keep", mapID = 33, maxNumPlayers = 10 }
    RES[18] = { info = { activityIDs = { 6 }, leaderName = "T1", numMembers = 7, age = 20 }, members = mem }
    M.Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED"); UI.RefreshGroupFinder()
    local big = rowOf(18)
    check("ten-player row: counts and 7/10", big and big.of._shown and big.of._text == "7/10"
        and big.counts[2]._text == "2" and big.counts[3]._text == "4", big and big.of._text)
    check("ten-player row: Sign up, not Full", big and big.signUp._shown and not big.fullText._shown)
    big:GetScript("OnClick")(big); big = rowOf(18)
    check("ten-player opened: all seven", big.members[7].name._shown and big.members[7].name._text == "T7")
    big:GetScript("OnClick")(big)
    check("five-player row: no counts", not rowOf(11).of._shown)
    RES[18] = nil; ACT[6] = nil
    M.Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED"); UI.RefreshGroupFinder()
    local again = rowOf(11)
    if not again.opened then again:GetScript("OnClick")(again) end
    sfk = rowOf(11)
end
-- Who for a member: where they are, and how far from the dungeon.
-- (the game turning one down as too soon: undone, and the wait it says)
local FLm = rawget(_G, "C_FriendList")
local sentWho, results = nil, {}
rawset(_G, "C_FriendList", { SendWho = function(q) sentWho = q end, SetWhoToUi = function() end,
    GetNumWhoResults = function() return #results end, GetWhoInfo = function(i) return results[i] end })
local tz0 = MS.TravelFromZone
MS.TravelFromZone = function(_, zone, dungeon) return zone == "Silverpine Forest" and dungeon == "Shadowfang Keep" and 300 or nil end
sfk.members[3].who:GetScript("OnClick")(sfk.members[3].who)
check("member Who: asks the game", sentWho == 'n-"Sefira"', sentWho)
M.Fire("CHAT_MSG_SYSTEM", "You must wait 1 seconds before using /who again.")
check("too soon: said, not 'not found', and Who waits", MS:WhoFor("Sefira") == nil and MS:WhoReadyIn() == 1
    and M.printed[#M.printed]:find("try Who again"), M.printed[#M.printed])
M.now = M.now + 2
sentWho = nil
sfk.members[3].who:GetScript("OnClick")(sfk.members[3].who)
check("member Who: asks again", sentWho == 'n-"Sefira"', sentWho)
results = { { fullName = "Sefira", level = 23, area = "Silverpine Forest", filename = "ROGUE" } }
M.Fire("WHO_LIST_UPDATE"); M.RunTimers(1)
sfk = rowOf(11)
rawset(_G, "GetSubZoneText", function() return "Somewhere New" end)
local gb0, gi0 = C_Map.GetBestMapForUnit, C_Map.GetMapInfo
C_Map.GetBestMapForUnit = function() return 1440 end
local mapLooks = 0
C_Map.GetMapInfo = function(id) mapLooks = mapLooks + 1; if id == 1440 then return { mapType = 3, name = "Ashenvale" } end return gi0 and gi0(id) end
MS._GroupZoneReset()
M.Fire("ZONE_CHANGED")
check("learning a place: no look through every map", mapLooks < 10, mapLooks)
check("a place you've been: learned in its zone", MS._GroupZoneMap("Somewhere New") == 1440)
C_Map.GetBestMapForUnit, C_Map.GetMapInfo = gb0, gi0
do
    local gi1 = C_Map.GetMapInfo
    MS._GroupZoneReset()
    C_Map.GetMapInfo = function(id) if id == 2482 then return { mapType = 3, name = "Mount Hyjal" } end return gi1 and gi1(id) end
    check("a place in Forever's own zones: placed by zone name", MS._GroupZoneMap("Summit of Eternity") == 2482)
    C_Map.GetMapInfo = function(id) if id == 2548 then return { mapType = 3, name = "Riverglades" } end return gi1 and gi1(id) end
    MS._GroupZoneReset()
    local m, x, y = MS._GroupZoneMap("Rog'mar")
    check("with a spot in the zone", m == 2548 and math.abs(x - 0.595) < 0.001 and math.abs(y - 0.451) < 0.001, tostring(m))
    C_Map.GetMapInfo = gi1; MS._GroupZoneReset()
end
check("member Who: a subzone placed in its zone", MS._GroupZoneMap("Haldarr Encampment") == 1447 and MS._GroupZoneMap("Lost Rigger Cove") == 1446)
check("member Who: where, and how far from the dungeon", sfk.members[3].where._text:find("Silverpine Forest")
    and sfk.members[3].where._text:find("5 min"), sfk.members[3].where._text)
MS.TravelFromZone = tz0
rawset(_G, "C_FriendList", FLm)
sfk.signUp:GetScript("OnClick")(sfk.signUp)
check("sign up: asks the leader for an invite", asked == "Corvan")
sfk.message:GetScript("OnClick")(sfk.message)
check("message: a whisper to the leader", told == "Corvan")
sfk.directions:GetScript("OnClick")(sfk.directions)
check("directions: the arrow to the dungeon", MS:NavigationTarget() and MS:NavigationTarget().name == "Shadowfang Keep")
MS:StopNavigation()
check("directions by an instance's name: its first wing", MS:GroupFinderDirections("Dire Maul")
    and MS:NavigationTarget().name:find("^Dire Maul"))
MS:StopNavigation()
local solo
for _, c in ipairs(f.cards) do if c._shown and c.group and c.group.id == 15 then solo = c end end
solo.signUp:GetScript("OnClick")(solo.signUp)
check("a player on their own: invited", invited == "Solo" and solo.signUp.label._text == "Invite")
local bfd
for _, c in ipairs(f.cards) do if c._shown and c.group and c.group.id == 13 then bfd = c end end
check("blacklist: on the row", bfd and bfd.sub._text:find("Grimy"), bfd and bfd.sub._text)
sfk:GetScript("OnClick")(sfk)
check("a click again: closed", not rowOf(11).opened)
-- The search box: dungeons or a leader's name.
local function typed(text)
    f.searchBox:SetText(text)
    f.searchBox:GetScript("OnTextChanged")(f.searchBox)
    M.now = M.now + 0.2; f:GetScript("OnUpdate")(f, 0.01)      -- (drawn once typing stops)
end
MS:SetGroupFilter("fitsMe", false)
do  -- several letters quickly: drawn once, after
    local real, draws = UI.RefreshGroupFinder, 0
    UI.RefreshGroupFinder = function(...) draws = draws + 1; return real(...) end
    for _, t in ipairs({ "s", "sh", "sha", "shad" }) do
        f.searchBox:SetText(t); f.searchBox:GetScript("OnTextChanged")(f.searchBox)
        M.now = M.now + 0.05; f:GetScript("OnUpdate")(f, 0.01)
    end
    check("typing: nothing drawn mid-word", draws == 0, draws)
    M.now = M.now + 0.2; f:GetScript("OnUpdate")(f, 0.01)
    check("typing stopped: drawn once", draws == 1, draws)
    UI.RefreshGroupFinder = real
end
do  -- a card showing a listing just as it was isn't painted again
    typed("")
    local c = f.rows[1]
    c.title:SetText("untouched")
    UI.RefreshGroupFinder()
    check("unchanged card: not painted again", c.title._text == "untouched", c.title._text)
    typed("a")
    check("search changed: painted", c.title._text ~= "untouched", c.title._text)
end
typed("shadow")
check("search: a dungeon by part of its name", #f.shown >= 1 and f.shown[1].dungeon == "Shadowfang Keep", #f.shown)
local onlySfk = true
for _, g in ipairs(f.shown) do if g.dungeon ~= "Shadowfang Keep" then onlySfk = false end end
check("search: only that dungeon", onlySfk)
typed("gideon")
check("search: a leader", #f.shown == 1 and f.shown[1].leader == "Gideon")
typed("nothing like it")
check("search: none", #f.shown == 0 and f.empty._shown and f.empty._text:find("filters"))
typed("")
MS:SetGroupFilter("fitsMe", true)
-- A search made anywhere (the game's own window too): noticed while open.
RES[17] = { info = { activityIDs = { 1 }, leaderName = "Newbie", numMembers = 1, age = 1 },
            members = { { name = "Newbie", classFilename = "MAGE", level = 24 } } }
f:GetScript("OnUpdate")(f, 1.1)
check("new results noticed", f.filtersLine._text:find("searched at"), f.filtersLine._text)
local seen17 = false
for _, g in ipairs(f.shown) do if g.id == 17 then seen17 = true end end
check("new results shown", seen17)
RES[17] = nil
f:GetScript("OnUpdate")(f, 1.1)
-- Refresh: straight from the addon, asked as the game's own window asks.
local searched
C_LFGList.GetAvailableCategories = function() return { 1, 2 } end
C_LFGList.GetLfgCategoryInfo = function(c) return { name = c == 1 and "Quests & Zones" or "Dungeons" } end
C_LFGList.GetAvailableActivities = function(cat) return cat == 2 and { 1, 2, 3, 4, 99 } or { 50 } end
ACT[50] = { fullName = "Questing" }; ACT[99] = { fullName = "Questing: The Barrens" }
MS._GroupResetSearch()
C_LFGList.Search = function(...)
    searched = { n = select("#", ...), ... }
    RES[18] = { info = { activityIDs = { 1 }, leaderName = "Fresh", numMembers = 1, age = 1 },
                members = { { name = "Fresh", classFilename = "MAGE", level = 24 } } }
end
local function idsOf(t) local o = {}; for _, v in ipairs(t or {}) do o[#o + 1] = tostring(v) end; return table.concat(o, ",") end
f.refresh:GetScript("OnClick")(f.refresh)
check("refresh: the dungeon category, asked the game's way", searched and searched[1] == 2 and searched[2] == 0
    and searched[3] == 0 and searched[4] == nil and searched[5] == false and searched[6] == nil and searched.n == 7)
check("refresh: fits my level: dungeons in reach (and ones the addon doesn't know)", searched and idsOf(searched[7]) == "1,3,99",
    searched and idsOf(searched[7]))
f:GetScript("OnUpdate")(f, 1.1)
check("refresh: results come in", f.filtersLine._text:find("searched at"), f.filtersLine._text)
local seen18 = false
for _, g in ipairs(f.shown) do if g.id == 18 then seen18 = true end end
check("refresh: new groups shown", seen18)
MS:SetGroupFilter("fitsMe", false)
f.refresh:GetScript("OnClick")(f.refresh)
check("refresh: filter off: every dungeon", searched and idsOf(searched[7]) == "1,2,3,4,99", searched and idsOf(searched[7]))
MS:SetGroupFilter("fitsMe", true)
-- A search that never comes back: said so.
RES[18] = nil; f:GetScript("OnUpdate")(f, 1.1)
C_LFGList.Search = function(...) searched = { ... } end
f.refresh:GetScript("OnClick")(f.refresh)
M.RunTimers(6)
check("no answer: said so", f.filtersLine._text:find("No results yet")
    and M.printed[#M.printed]:find("didn't go through"), M.printed[#M.printed])
-- The game won't take it: its own window's Refresh instead.
local clicked = 0
C_LFGList.Search = function() error("blocked") end
rawset(_G, "LFGBrowseFrame", { RefreshButton = { Click = function() clicked = clicked + 1 end } })
f.refresh:GetScript("OnClick")(f.refresh)
check("refused: the game's own Refresh", clicked == 1)
rawset(_G, "LFGBrowseFrame", nil)
-- In combat: not now.
searched = nil
C_LFGList.Search = function(...) searched = { ... } end
rawset(_G, "InCombatLockdown", function() return true end)
f.refresh:GetScript("OnClick")(f.refresh)
check("in combat: no search, said so", searched == nil and M.printed[#M.printed]:find("after the fight"), M.printed[#M.printed])
rawset(_G, "InCombatLockdown", function() return false end)
M.RunTimers(6)
C_LFGList.Search = nil
-- Filters dropdown.
check("filters: a chip each, always there", #f.chips == 9 and f.chips.fitsMe._shown and f.chips.fitsMe.on)
f.chips.fitsMe:GetScript("OnClick")(f.chips.fitsMe)
check("a filter from its chip", not MS:GetGroupFilter("fitsMe") and #f.shown == 4 and not f.chips.fitsMe.on, #f.shown)
check("no filters: no Clear", not f.clear._shown)
f.chips.noDupes:GetScript("OnClick")(f.chips.noDupes); f.chips.hideSolo:GetScript("OnClick")(f.chips.hideSolo)
check("chips lit", f.chips.noDupes.on and f.chips.hideSolo.on and f.clear._shown)
f.clear:GetScript("OnClick")(f.clear)
check("Clear: all off", not MS:GetGroupFilter("noDupes") and not MS:GetGroupFilter("hideSolo") and not f.clear._shown)
f.chips.fitsMe:GetScript("OnClick")(f.chips.fitsMe)
-- Many listings: a page at a time, and the window raised over the scoreboard.
for i = 100, 189 do
    RES[i] = { info = { activityIDs = { 1 }, leaderName = "P" .. i, numMembers = 1, age = i },
               members = { { name = "P" .. i, classFilename = "MAGE", level = 24 } } }
end
M.Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
check("new results: read now, drawn next frame", f.relayoutSoon == true and #f.listings > 40)
f:GetScript("OnUpdate")(f, 0.01)
check("new results: not drawn in the same frame", f.relayoutSoon == true)
f:GetScript("OnUpdate")(f, 0.01)
local shownCards = 0
for _, c in ipairs(f.cards) do if c._shown then shownCards = shownCards + 1 end end
check("a page of 40 rows", shownCards == 40 and #f.shown == 40, shownCards)
check("show more: says how many are left", f.more._shown and f.more.label._text:find("%d+ left"))
f.more:GetScript("OnClick")(f.more)
check("show more: the next 40", #f.shown == 80)
for i = 100, 189 do RES[i] = nil end
M.Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
-- Only a new search reads the list again: the game's per-listing updates don't.
local reads = 0
local info0 = C_LFGList.GetSearchResultInfo
C_LFGList.GetSearchResultInfo = function(id) reads = reads + 1; return info0(id) end
M.Fire("LFG_LIST_SEARCH_RESULT_UPDATED", 11); M.RunTimers(3)
check("a listing's update: no re-read", reads == 0, reads)
M.Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
check("a new search: read again", reads > 0)
check("a new search: when it was", f.filtersLine._text:find("searched at"), f.filtersLine._text)
C_LFGList.GetSearchResultInfo = info0
-- The game's role counts, where it gives them: open slots and the tank and healer filters.
C_LFGList.GetSearchResultMemberCounts = function(id)
    local t = { TANK = 0, HEALER = 0, DAMAGER = 0, NOROLE = 0 }
    for _, m in ipairs(RES[id] and RES[id].members or {}) do
        local r = m.assignedRole or "NOROLE"; t[r] = t[r] + 1
    end
    return t
end
M.Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
local counted = MS:GroupListings()
local c11
for _, g in ipairs(counted) do if g.id == 11 then c11 = g end end
check("counts: open slots", c11 and table.concat(c11.open, ",") == "HEALER,DAMAGER", c11 and table.concat(c11.open, ","))
check("counts: no member records read until shown", c11.members == nil)
MS:SetGroupFilter("fitsMe", false)
MS:SetGroupFilter("hasTank", true)
local withTank = {}
for _, g in ipairs(MS:GroupFinderList()) do withTank[#withTank + 1] = g.id end
table.sort(withTank)
check("has a tank", table.concat(withTank, ",") == "11", table.concat(withTank, ","))
MS:SetGroupFilter("hasHealer", true)
local both = MS:GroupFinderList()
check("has a tank and a healer (the only one, 12, is full: not shown)", #both == 0)
MS:SetGroupFilter("hasTank", false); MS:SetGroupFilter("hasHealer", false); MS:SetGroupFilter("fitsMe", true)
C_LFGList.GetSearchResultMemberCounts = nil
M.Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
-- Not a dungeon the addon knows: left out.
RES[16] = { info = { activityIDs = { 99 }, leaderName = "Q", numMembers = 1, age = 5 }, members = { { name = "Q" } } }
ACT[99] = { fullName = "Questing: The Barrens" }
MS:SetGroupFilter("fitsMe", false)
local any16 = false
for _, g in ipairs(MS:GroupFinderList()) do if g.id == 16 then any16 = true end end
check("quests and zones left out", not any16)
MS:SetGroupFilter("fitsMe", true)
RES[16] = nil
-- Nothing found.
local keep = RES; RES = {}
M.Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED"); f:GetScript("OnUpdate")(f, 0.01); f:GetScript("OnUpdate")(f, 0.01)
check("empty: says to refresh", f.empty._shown and f.empty._text:find("Refresh"))
RES = keep
M.Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
-- The Groups button on the scoreboard.
MS:ShowScoreboard()
check("a Groups button on the scoreboard", UI.frame.groupsButton and UI.frame.groupsButton._shown)
UI.OpenStats()
check("stats: no Groups button over their tabs", not UI.frame.groupsButton._shown)
UI.CloseStats()
-- How many the filters hide, on the filters line.
f.listings = nil; UI.RefreshGroupFinder()
local _, _, hid = MS:GroupFinderList(nil, "")
check("filters: how many they hide", hid == 2 and f.hiddenText._text:find("2 hidden"), f.hiddenText._text)
MS:SetGroupFilter("fitsMe", false); UI.RefreshGroupFinder()
check("no filters: nothing hidden said", f.hiddenText._text == "", f.hiddenText._text)
MS:SetGroupFilter("fitsMe", true); UI.RefreshGroupFinder()
-- A member's name arriving after the rest: filled in as soon as it's there.
RES[19] = { info = { activityIDs = { 1 }, leaderName = "Lead", numMembers = 2, age = 1 },
            members = { { name = "Lead", classFilename = "WARRIOR", level = 24, isLeader = true },
                        { classFilename = "MAGE", level = 24 } } }
f:Show(); f.listings = nil; MS:SetGroupFilter("fitsMe", false); UI.RefreshGroupFinder()
local late
for _, c in ipairs(f.cards) do if c._shown and c.group and c.group.id == 19 then late = c end end
late:GetScript("OnClick")(late); late = rowOf(19)
check("name not here yet: a question mark", late and late.members[2].name._text == "?", late and late.members[2].name._text)
RES[19].members[2].name = "Later"
f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULT_UPDATED", 19)
f:GetScript("OnUpdate")(f, 0.01)
check("name arrives: shown the next frame", late.members[2].name._text == "Later", late.members[2].name._text)
-- A burst of them (as a search's results fill in): the list laid out again
-- once, on the next frame, not once each.
do
    local refreshes, rf0 = 0, UI.RefreshGroupFinder
    UI.RefreshGroupFinder = function(...) refreshes = refreshes + 1; return rf0(...) end
    for _ = 1, 20 do f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULT_UPDATED", 19) end
    check("a burst of updates: no redraw each", refreshes == 0, refreshes)
    f:GetScript("OnUpdate")(f, 0.01)
    check("a burst of updates: at most one redraw, next frame", refreshes <= 1, refreshes)
    UI.RefreshGroupFinder = rf0
end
RES[19].members[2].name = nil
f.listings = nil; UI.RefreshGroupFinder()
late = rowOf(19)
RES[19].members[2].name = "Quiet"
f:GetScript("OnUpdate")(f, 0.25)
check("name arrives without a word from the game: shown within a moment", late.members[2].name._text == "Quiet", late.members[2].name._text)
f.opened = nil
RES[19] = nil; MS:SetGroupFilter("fitsMe", true); f.listings = nil; UI.RefreshGroupFinder()
-- Your listing: a page in the window, listed the way the game's List Self does.
local entry, created, removed = nil, nil, 0
local roles = { false, false, false, true }
rawset(_G, "GetLFGRoles", function() return roles[1], roles[2], roles[3], roles[4] end)
rawset(_G, "SetLFGRoles", function(l, t, h, d) roles = { l, t, h, d } end)
C_LFGList.HasActiveEntryInfo = function() return entry ~= nil end
C_LFGList.GetActiveEntryInfo = function() return entry end
-- (as on WoW Forever: the comment comes from the game's own box, not what's sent)
local gameListing = CreateFrame("Frame", "LFGListingFrame", UIParent)
gameListing.ActivityView = CreateFrame("Frame", nil, gameListing)
local holder = CreateFrame("Frame", nil, gameListing.ActivityView)
holder:SetSize(300, 80); holder:SetPoint("TOPLEFT", gameListing.ActivityView, "TOPLEFT", 10, -200)
local commentBox = CreateFrame("EditBox", nil, holder)
holder.EditBox = commentBox; gameListing.ActivityView.Comment = holder
local function typeComment(text) commentBox:SetText(text) end
local updated
C_LFGList.CreateListing = function(data)
    created = data
    entry = { activityIDs = data.activityIDs, generalPlaystyle = data.generalPlaystyle, comment = commentBox:GetText() or "",
              newPlayerFriendly = data.newPlayerFriendly, duration = 1800 }
end
C_LFGList.UpdateListing = function(data)
    updated = data
    entry.activityIDs, entry.generalPlaystyle, entry.comment = data.activityIDs, data.generalPlaystyle, commentBox:GetText() or ""
end
C_LFGList.RemoveListing = function() removed = removed + 1; entry = nil end
f:Show(); UI.RefreshGroupFinder()
check("sidebar: List a group, not listed", f.listButton.label._text == "List a group" and f.statusMain._text == "Not listed")
f.nav.listing:GetScript("OnClick")(f.nav.listing)
local pg = f.listPage
check("not listed: the listing page opens on the edit screen", pg._shown and pg.editor._shown and not pg.summary._shown
    and not f.pages.find._shown and f.nav.listing.on)
local function shownRows() local o = {}; for _, r in ipairs(pg.rows) do if r._shown then o[#o + 1] = r.label._text end end; return o end
local all = shownRows()
check("all levels by default: every dungeon, the game's names", #all == 5 and table.concat(all, ","):find("Questing: The Barrens"), table.concat(all, ","))
pg.levels.parts[1]:GetScript("OnClick")(pg.levels.parts[1])
local names = shownRows()
check("fits me: dungeons in reach (not Scholomance)", #names < #all and not table.concat(names, ","):find("Scholomance"), table.concat(names, ","))
check("fits me / all: remembered", MS:GetSetting("groupListAll") == false and pg.levels.value == 1)
pg.levels.parts[2]:GetScript("OnClick")(pg.levels.parts[2])
check("roles: the game's (damage only)", pg.roles[3].on and not pg.roles[1].on and not pg.roles[2].on)
pg.roles[1]:GetScript("OnClick")(pg.roles[1])
check("roles: ticking one sets the game's", roles[2] == pg.roles[1].enabled and pg.roles[1].on == pg.roles[1].enabled)
check("not listed: List, no Cancel", pg.post.label._text == "List" and not pg.cancel._shown)
pg.post:GetScript("OnClick")(pg.post)
check("nothing ticked: said so, not listed", created == nil and M.printed[#M.printed]:find("at least one dungeon"))
-- Another category to list for: its activities instead of the dungeons.
pg.catBtn:GetScript("OnClick")(pg.catBtn)
check("listing: the game's categories to pick from", pg.catMenu._shown and pg.catMenu.rows[1].t._text == "Quests & Zones")
pg.catMenu.rows[1]:GetScript("OnClick")(pg.catMenu.rows[1])
local qrows = shownRows()
check("listing: Quests & Zones, its activities", pg.st.cat == 1 and #qrows == 1 and qrows[1] == "Questing"
    and pg.catBtn.label._text == "Quests & Zones" and not pg.levels._shown, table.concat(qrows, ","))
pg.rows[1]:GetScript("OnClick")(pg.rows[1])
local listedQ0, listedQ
listedQ0 = C_LFGList.CreateListing
C_LFGList.CreateListing = function(d) listedQ = d end
pg.post:GetScript("OnClick")(pg.post)
check("listing: listed for a quest", listedQ and listedQ.activityIDs[1] == 50 and #listedQ.activityIDs == 1)
C_LFGList.CreateListing = listedQ0
ACT[50].categoryID = 1
check("an activity's category", MS:ActivityCategory(50) == 1 and MS:ActivityCategory(1) == nil)
pg.catBtn:GetScript("OnClick")(pg.catBtn)
pg.catMenu.rows[2]:GetScript("OnClick")(pg.catMenu.rows[2])
check("listing: back to dungeons, what was ticked let go", pg.st.cat == nil and next(pg.st.ids) == nil and pg.levels._shown)
local sfkRow
for _, r in ipairs(pg.rows) do if r._shown and r.label._text == "Shadowfang Keep" then sfkRow = r end end
sfkRow:GetScript("OnClick")(sfkRow)
check("ticking a dungeon", sfkRow.on and pg.count._text:find("1"))
pg.style.parts[3]:GetScript("OnClick")(pg.style.parts[3])
check("play style picked", pg.style.value == 3)
check("the game's comment box, borrowed into the page", holder:GetParent() == pg.editor and pg.comment._shown)
typeComment("chill")
pg.newFriendly:GetScript("OnClick")(pg.newFriendly)
local printedBefore = #M.printed
pg.post:GetScript("OnClick")(pg.post)
check("listed: nothing said in chat (the page shows it)", #M.printed == printedBefore, M.printed[#M.printed])
check("listed as the game lists", created and created.activityIDs[1] == 1 and #created.activityIDs == 1
    and created.generalPlaystyle == 3 and created.newPlayerFriendly == true and created.voiceMode == 0)
check("the comment: through the game's own box", entry.comment == "chill", entry.comment)
f:GetScript("OnEvent")(f, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
check("listed: the summary", pg.summary._shown and not pg.editor._shown)
check("the comment box given back", holder:GetParent() == gameListing.ActivityView and holder:GetWidth() == 300)
check("summary: what you're listed for", pg.tags._text:find("Shadowfang Keep"), pg.tags._text)
check("summary: you're listed, and for how long", pg.listed._text:find("listed") and pg.listedTime._text:find("0:00"), pg.listedTime._text)
check("summary: role, style", pg.me._text:find("Damage") and pg.me._text:find("Competitive"), pg.me._text)
check("summary: the comment on its own line, wrapped", pg.desc._shown and pg.desc._text:find("chill") and not pg.me._text:find("chill"), pg.desc._text)
UI.PaintHeaderLine()
check("sidebar: listed and how long", f.statusMain._text:find("Listed") and f.statusMain._text:find("0:00") and f.listButton.label._text == "Your listing", f.statusMain._text)
pg.edit:GetScript("OnClick")(pg.edit)
check("edit: the edit screen, Save changes and Cancel", pg.editor._shown and pg.post.label._text == "Save changes" and pg.cancel._shown)
check("edit: starts from your listing", pg.st.ids[1] and pg.st.playstyle == 3 and holder:GetParent() == pg.editor)
created = nil
typeComment("new words")
pg.post:GetScript("OnClick")(pg.post)
check("update: changed in place, still listed", removed == 0 and created == nil and updated and entry
    and entry.comment == "new words", entry and entry.comment)
check("update: back to the summary", pg.summary._shown)
-- The game drops the comment: said so.
C_LFGList.UpdateListing = function(data) updated = data; entry.comment = "" end
pg.edit:GetScript("OnClick")(pg.edit)
pg.post:GetScript("OnClick")(pg.post)
M.RunTimers(2)
check("comment not taken: said so", M.printed[#M.printed]:find("comment"), M.printed[#M.printed])
pg.edit:GetScript("OnClick")(pg.edit)
pg.cancel:GetScript("OnClick")(pg.cancel)
check("cancel: back to the summary, box given back", pg.summary._shown and holder:GetParent() == gameListing.ActivityView)
pg.remove:GetScript("OnClick")(pg.remove)
M.RunTimers(1)
check("removed: the edit screen to list again", entry == nil and pg.editor._shown and pg.post.label._text == "List")
f.nav.find:GetScript("OnClick")(f.nav.find)
check("back to the groups", not pg._shown and f.pages.find._shown and holder:GetParent() == gameListing.ActivityView)
-- Next time: starts from what you listed last.
f.nav.listing:GetScript("OnClick")(f.nav.listing)
check("next time: last listing's dungeons and style", pg.st.ids[1] and pg.st.playstyle == 3)
-- Who wants in: whispers while listed, people asking to join, invites to you.
MS.groupRequests = {}
M.Fire("CHAT_MSG_WHISPER", "inv pls", "Stranger-Realm")
check("whisper while not listed: not kept", #MS:GroupRequests() == 0)
entry = { activityIDs = { 1 }, comment = "", generalPlaystyle = 2 }
f:GetScript("OnEvent")(f, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
M.Fire("CHAT_MSG_WHISPER", "inv pls", "Asker-Surname")
local reqs = MS:GroupRequests()
check("whisper while listed: kept", #reqs == 1 and reqs[1].kind == "whisper" and reqs[1].text == "inv pls")
check("summary: the whisper", pg.want[1]._shown and pg.want[1].name._text == "Asker Surname" and pg.want[1].what._text:find("inv pls"))
check("sidebar: how many", f.nav.requests.count._text == "1", f.nav.requests.count._text)
f.nav.requests:GetScript("OnClick")(f.nav.requests)
local rq = f.pages.requests
check("requests page", rq._shown and rq.rows[1]._shown and rq.rows[1].name._text == "Asker Surname", rq.rows[1].name._text)
invited = nil
rq.rows[1].b1:GetScript("OnClick")(rq.rows[1].b1)
check("invite from a whisper", invited == "Asker-Surname" and #MS:GroupRequests() == 0 and not rq.rows[1]._shown)
M.Fire("PARTY_INVITE_REQUEST", "Leader-Realm")
local accepted
rawset(_G, "AcceptGroup", function() accepted = true end)
check("invited you: shown with Accept", rq.rows[1]._shown and rq.rows[1].b1.label._text == "Accept")
rq.rows[1].b1:GetScript("OnClick")(rq.rows[1].b1)
check("accept the invite", accepted and #MS:GroupRequests() == 0)
-- The group finder's invite (the game's role popup): your roles ticked in it, then its Accept.
local popupAccepted, clicks = nil, {}
local function RoleBtn(part)
    local check = { on = false }
    function check:GetChecked() return self.on end
    function check:IsEnabled() return part ~= "Tank" end
    function check:Click() self.on = not self.on; clicks[#clicks + 1] = part end
    rawset(_G, "LFGInvitePopupRoleButton" .. part, { checkButton = check })
    return check
end
local _, cH, cD = RoleBtn("Tank"), RoleBtn("Healer"), RoleBtn("DPS")
rawset(_G, "LFGInvitePopup", { IsShown = function() return true end })
rawset(_G, "LFGInvitePopupAcceptButton", { IsEnabled = function() return cD.on or cH.on end,
    Click = function() popupAccepted = { cH.on, cD.on } end })
roles = { false, false, false, true }
accepted = nil
M.Fire("PARTY_INVITE_REQUEST", "Morgax-Realm")
rq.rows[1].b1:GetScript("OnClick")(rq.rows[1].b1)
check("role popup: your role ticked, its Accept pressed", popupAccepted and popupAccepted[2] == true and popupAccepted[1] == false
    and not accepted and #MS:GroupRequests() == 0)
roles = { false, false, false, false }; cD.on = false; popupAccepted = nil
M.Fire("PARTY_INVITE_REQUEST", "Morgax-Realm")
rq.rows[1].b1:GetScript("OnClick")(rq.rows[1].b1)
check("role popup, no role: not accepted, said so", popupAccepted == nil and M.printed[#M.printed]:find("role"), M.printed[#M.printed])
local popupDeclined
rawset(_G, "LFGInvitePopupDeclineButton", { Click = function() popupDeclined = true end })
rq.rows[1].b2:GetScript("OnClick")(rq.rows[1].b2)
check("role popup: its Decline", popupDeclined and #MS:GroupRequests() == 0)
M.Fire("PARTY_INVITE_REQUEST", "Other-Realm"); M.Fire("PARTY_INVITE_CANCEL")
check("answered elsewhere: dropped", #MS:GroupRequests() == 0)
rawset(_G, "LFGInvitePopup", nil); roles = { false, false, false, true }
local answered
rawset(_G, "GetNextPendingInviteConfirmation", function() return "guid-1" end)
rawset(_G, "GetInviteConfirmationInfo", function() return 1, "Joiner-Realm", "guid-1" end)
rawset(_G, "RespondToInviteConfirmation", function(g, yes) answered = { g, yes } end)
M.Fire("GROUP_INVITE_CONFIRMATION")
check("asks to join: shown", rq.rows[1]._shown and rq.rows[1].what._text:find("asks to join"))
rq.rows[1].b1:GetScript("OnClick")(rq.rows[1].b1)
check("let them in", answered and answered[1] == "guid-1" and answered[2] == true)
M.Fire("CHAT_MSG_WHISPER", "hi", "A"); M.Fire("CHAT_MSG_WHISPER", "hi", "B")
rq.rows[1].x:GetScript("OnClick")(rq.rows[1].x)
check("dismiss one", #MS:GroupRequests() == 1 and MS:GroupRequests()[1].name == "A")
entry = nil; MS.groupRequests = {}
f.nav.find:GetScript("OnClick")(f.nav.find)
-- No leader name from the game yet: the member marked leader stands in.
RES[21] = { info = { activityIDs = { 1 }, numMembers = 2, age = 5 },
            members = { { name = "Breaking", classFilename = "PALADIN", level = 24, assignedRole = "TANK", isLeader = true },
                        { name = "Steve", classFilename = "ROGUE", level = 24, assignedRole = "DAMAGER" } } }
MS:SetGroupFilter("fitsMe", false)
f.nav.find:GetScript("OnClick")(f.nav.find); f.listings = nil; UI.RefreshGroupFinder()
local nl = rowOf(21)
nl:GetScript("OnClick")(nl); nl = rowOf(21)
check("no leader name: the leader member's on the row and Message shows", nl.lead._text:find("Breaking") and nl.message._shown, nl.lead._text)
asked = nil
nl.signUp:GetScript("OnClick")(nl.signUp)
check("no leader name: sign up asks the leader member", asked == "Breaking", asked)
-- A primary button keeps its bronze edge after a hover.
nl.signUp:GetScript("OnEnter")(nl.signUp); nl.signUp:GetScript("OnLeave")(nl.signUp)
local e = nl.signUp._lit[1]
check("hovered: the bronze edge kept", e._color and math.abs(e._color[1] - UI.P.bronze[1]) < 0.01, e._color and e._color[1])
RES[21] = nil; f.opened = nil; MS:SetGroupFilter("fitsMe", true); f.listings = nil; UI.RefreshGroupFinder()
-- Typing a dungeon: Enter searches the game for that dungeon alone.
f.nav.find:GetScript("OnClick")(f.nav.find)
local sent
C_LFGList.Search = function(...) sent = { ... } end
typed("shadowfang")
check("names a dungeon: Enter to search for it", f.filtersLine._text:find("Enter"), f.filtersLine._text)
f.searchBox:GetScript("OnEnterPressed")(f.searchBox)
check("Enter: the game asked for that dungeon alone", sent and #sent[7] == 1 and sent[7][1] == 1, sent and #sent[7])
f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
typed("scholo")
check("another dungeon typed: none in the last search, the band to search it",
    #f.shown == 0 and f.band._shown and f.band.t._text:find("None") and not f.empty._shown, f.band.t._text)
sent = nil
f.band.go:GetScript("OnClick")(f.band.go)
check("the band's button: searches that dungeon", sent and #sent[7] == 1 and sent[7][1] == 4, sent and sent[7] and sent[7][1])
f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULTS_RECEIVED"); UI.RefreshGroupFinder()
check("searched for it: no band", not f.band._shown)
typed("")
check("cleared: Refresh for every dungeon", f.filtersLine._text:find("every dungeon"), f.filtersLine._text)
typed("Corvan")
sent = nil
f.refresh:GetScript("OnClick")(f.refresh)
check("a leader's name: every dungeon searched", sent and #sent[7] > 1, sent and #sent[7])
f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
typed("")
-- An invite waiting: a bar at the top of Find a group, Accept answers it.
do
    local accepted = 0
    local ag = rawget(_G, "AcceptGroup")
    rawset(_G, "AcceptGroup", function() accepted = accepted + 1 end)
    MS:AddGroupRequest("invited", "Tencrows-Omenborn")
    UI.RefreshGroupFinder()
    check("invite: the bar on Find a group", f.inviteBand._shown and f.inviteBand.t:GetText():find("Tencrows Omenborn", 1, true) ~= nil,
        f.inviteBand.t:GetText())
    f.inviteBand.yes:GetScript("OnClick")(f.inviteBand.yes)
    check("Accept: the invite taken, the bar gone", accepted == 1 and not f.inviteBand._shown, accepted)
    rawset(_G, "AcceptGroup", ag)
    -- A new request while on Find a group: the Requests tab pulses until opened.
    f.requestsNew = false
    MS:AddGroupRequest("whisper", "Someone-Else", "inv?")
    check("a new request: the Requests tab pulses", f.requestsNew == true)
    UI.ShowGroupPage("requests")
    check("  opened: no longer", f.requestsNew == false)
    UI.ShowGroupPage("find")
end
-- Listing your group is the leader's: on your own, or leading, yes.
do
    local inG, lead = rawget(_G, "IsInGroup"), rawget(_G, "UnitIsGroupLeader")
    _G.IsInGroup = function() return false end
    check("lists: on your own", MS:LeadsOwnGroup() == true)
    _G.IsInGroup = function() return true end
    _G.UnitIsGroupLeader = function() return true end
    check("lists: leading", MS:LeadsOwnGroup() == true)
    _G.UnitIsGroupLeader = function() return false end
    check("lists: not leading, no", MS:LeadsOwnGroup() == false)
    _G.IsInGroup, _G.UnitIsGroupLeader = inG, lead
end

-- On their own, down for tank, healer and damage: every one counted.
do
    local roles = MS._MemberRoles({ name = "Cubas", assignedRole = "DAMAGER", lfgRoles = { tank = true, healer = true, dps = true } })
    check("a player's roles: all three", roles and #roles == 3 and roles[1] == "TANK" and roles[2] == "HEALER", roles and table.concat(roles, ","))
    local r2 = MS._MemberRoles({ isTank = false, isHealer = true, isDamage = true })
    check("  from flags too", r2 and #r2 == 2 and r2[1] == "HEALER")
    check("  none said: nil", MS._MemberRoles({ name = "x" }) == nil)
end
-- Stratholme's gates: the Main Gate the living side, the Service Gate the
-- undead one, each its own dungeon; found by the short names players use.
do
    local live = MS._GroupActivity(9101); local ud = MS._GroupActivity(9102)
    check("strat: Main Gate is the living side", live and live.dungeon == "Stratholme: Living" and live.name == "Stratholme: Living", live and live.name)
    check("strat: Service Gate the undead side", ud and ud.dungeon == "Stratholme: Undead", ud and ud.name)
    local g = { activities = { ud }, name = ud.name }
    check("search: strat ud, ud, baron's side by its short name", MS.GroupMatches(g, "strat ud") and MS.GroupMatches(g, "ud")
        and not MS.GroupMatches(g, "strat live"))
    check("search: strat finds both", MS.GroupMatches({ activities = { live }, name = live.name }, "strat") and MS.GroupMatches(g, "strat"))
end

-- A dungeon the game names in full ("Stratholme (Main Gate)") while the
-- addon calls it by the dungeon: still found by the full name.
do
    local g = { activities = { { name = "Stratholme", info = { fullName = "Stratholme (Main Gate)" } } }, name = "Stratholme" }
    check("search: the game's full name matches", MS.GroupMatches(g, "Stratholme (Main Gate)")
        and MS.GroupMatchedActivity(g, "Stratholme (Main Gate)") and not MS.GroupMatches(g, "Stratholme (Service Gate)"))
end
-- Too fast: a few searches in a row, then held with a wait on Refresh.
do
    MS.GroupSearchReadyIn = realReady; MS._GroupSearchReset()
    local sent = 0
    C_LFGList.Search = function() sent = sent + 1 end
    for _ = 1, 3 do
        f.refresh:GetScript("OnClick")(f.refresh)
        f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
    end
    f.refresh:GetScript("OnClick")(f.refresh)
    check("too fast: three go, the fourth held", sent == 3 and f.status and f.status:find("too fast"), f.status)
    UI.PaintWhoButtons()
    check("too fast: Refresh counts down", f.refresh.label._text:find("s$"), f.refresh.label._text)
    MS._GroupSearchReset()                   -- (as if the wait were over)
    UI.PaintWhoButtons()
    check("too fast: ready again after: Search now", f.refresh.label._text == "Search now" and f.readyNow, f.refresh.label._text)
    f.refresh:GetScript("OnClick")(f.refresh)
    check("too fast: searches again", sent == 4)
    UI.PaintWhoButtons()
    check("searched: back to Refresh", f.refresh.label._text == "Refresh" and not f.readyNow, f.refresh.label._text)
    f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
    MS.GroupSearchReadyIn = function() return 0 end
end
-- In a group of your own.
do
    local sent, invited, asked2 = nil, nil, nil
    local send0, cp0 = rawget(_G, "SendChatMessage"), C_PartyInfo
    rawset(_G, "SendChatMessage", function(msg, kind, _, to) sent = { msg = msg, kind = kind, to = to } end)
    C_PartyInfo = { RequestInviteFromUnit = function(n) asked2 = n end, InviteUnit = function(n) invited = n end }
    IsInGroup = function() return true end
    M.groupSize = 3
    local lead = false
    rawset(_G, "UnitIsGroupLeader", function() return lead end)
    local roles = { player = "DAMAGER", party1 = "TANK", party2 = "HEALER" }
    local roles0 = rawget(_G, "UnitGroupRolesAssigned")
    rawset(_G, "UnitGroupRolesAssigned", function(u) return roles[u] or "NONE" end)
    local classes = { player = "ROGUE", party1 = "WARRIOR", party2 = "PRIEST" }
    local cls00 = rawget(_G, "UnitClass")
    rawset(_G, "UnitClass", function(u) local c = classes[u]; if c then return c:sub(1, 1) .. c:sub(2):lower(), c end return cls00(u) end)
    local p = MS:MyParty()
    check("your group: three of you, a tank, a healer, a damage", p.n == 3 and p.roles.TANK == 1 and p.roles.HEALER == 1
        and p.roles.DAMAGER == 1 and not p.leader, p.n)
    -- Room: a slot for each of your roles, and enough of them.
    local room = MS._GroupRoomFor
    check("room: tank, healer and damage open", room({ open = { "TANK", "HEALER", "DAMAGER" } }, p))
    check("room: no tank slot, no room", not room({ open = { "HEALER", "DAMAGER", "DAMAGER" } }, p))
    check("room: two slots for three, no room", not room({ open = { "TANK", "HEALER" } }, p))
    -- Not the leader: Sign up and Invite say why, and do nothing.
    local g = { name = "Shadowfang Keep", open = { "TANK", "HEALER", "DAMAGER" } }
    local told0, tm0 = nil, rawget(_G, "ChatFrame_SendTell")
    rawset(_G, "ChatFrame_SendTell", function(n) told0 = n end)
    local cu0 = rawget(_G, "ChatFrameUtil"); rawset(_G, "ChatFrameUtil", nil)
    MS:GroupFinderSignUp("Corvan", false, g)
    check("in a group, not its leader: no sign up, a whisper to their leader opened", not asked2 and not sent
        and told0 == "Corvan" and M.printed[#M.printed]:find("your leader signs up", 1, true), M.printed[#M.printed])
    rawset(_G, "ChatFrame_SendTell", tm0); rawset(_G, "ChatFrameUtil", cu0)
    MS:GroupFinderSignUp("Loner", true)
    check("in a group, not its leader: no invite", not invited and M.printed[#M.printed]:find("leader can invite", 1, true))
    -- The leader: asks the other leader about room for you all, in a whisper.
    lead = true
    check("the leader: signs up (the sign-up box opens; nothing sent yet)", MS:GroupFinderSignUp("Corvan", false, g)
        and UI._SignUpBox() and UI._SignUpBox():IsShown() and not sent)
    do
        local d = UI._SignUpBox()
        local r1, r2, r3 = d.rows[1], d.rows[2], d.rows[3]
        local function shown(r) local t = {} for k = 1, 3 do if r.picks[k]:IsShown() then t[#t + 1] = r.picks[k].t:GetText() end end return table.concat(t, ",") end
        check("the box: a Warrior picks tank or damage", shown(r1) == "Tank,Damage", shown(r1))
        check("the box: a Priest picks healer or damage", shown(r2) == "Healer,Damage", shown(r2))
        check("the box: a Rogue, only damage, no picks", shown(r3) == "" and r3.fixed:IsShown() and r3.fixed:GetText() == "Damage", shown(r3))
        check("the box: the whisper shown", d.msg:GetText():find("1 tank, 1 healer, 1 damage", 1, true), d.msg:GetText())
        check("the box: fits their open spots", d.room:GetText() == "Fits their open spots", d.room:GetText())
        d.send:GetScript("OnClick")(d.send)
        check("the box: Send sends, then waits for their yes (We're joining)", sent and d:IsShown() and d.waiting
            and d.send.label:GetText() == "We're joining" and d.cancel.label:GetText() == "Close", d.send.label:GetText())
        d.cancel:GetScript("OnClick")(d.cancel)
        -- (the card's Sign up, while waiting on that leader: We're joining)
        check("waiting on Corvan", MS:PendingJoin("Corvan") ~= nil and MS:PendingJoin("Someone") == nil)
    end
    check("the leader: a whisper about room for three", sent and sent.kind == "WHISPER" and sent.to == "Corvan"
        and sent.msg:find("3 of us", 1, true) and sent.msg:find("1 tank", 1, true) and sent.msg:find("Shadowfang Keep", 1, true),
        sent and sent.msg)
    sent = nil
    check("the leader: no room, no whisper", not MS:GroupFinderSignUp("Corvan", false, { name = "X", open = { "DAMAGER" }, noRoom = true }) and not sent)
    check("the leader: invites", MS:GroupFinderSignUp("Loner", true) and invited == "Loner")
    -- Two of you, the game saying "damage" for both (WoW Forever: anyone who
    -- hasn't picked a role in its group finder), your friend a healing Priest:
    -- not "2 damage". Yours from what you picked; theirs unknown, said as a class.
    do
        M.groupSize = 2
        local cls0 = rawget(_G, "UnitClass")
        rawset(_G, "UnitClass", function(u) if u == "party1" then return "Priest", "PRIEST" end return cls0(u) end)
        local roles2 = { player = "DAMAGER", party1 = "DAMAGER" }
        rawset(_G, "UnitGroupRolesAssigned", function(u) return roles2[u] or "NONE" end)
        local mr0 = MS.MyRoles
        MS.MyRoles = function() return { DAMAGER = true } end
        local p2 = MS:MyParty()
        check("the game's 'damage' for a friend: not taken as known", p2.roles.DAMAGER == 1 and p2.roles.NONE == 1
            and p2.unknown[1] == "Priest", p2.roles.DAMAGER .. "/" .. p2.roles.NONE)
        sent = nil
        MS:SetSetting("groupRoles", nil)
        MS:GroupFinderSignUp("Chew", false, { name = "Upper Blackrock Spire", open = { "HEALER", "DAMAGER" } })
        local d = UI._SignUpBox()
        check("the box: your friend not known", d.rows[1].src:GetText():find("Not known: pick one", 1, true)
            and d.send:GetAlpha() < 1, d.rows[1].src:GetText())
        d.send:GetScript("OnClick")(d.send)
        check("Send with someone unknown: said, not sent", not sent and d:IsShown() and d.err:GetText():find("Pick a role", 1, true))
        d.send:GetScript("OnClick")(d.send)
        check("Send again: still not sent (every role first)", not sent and d:IsShown() and not d.waiting)
        -- Set as a healer: sent so, and remembered for next time.
        sent = nil
        MS:GroupFinderSignUp("Chew", false, { name = "Upper Blackrock Spire", open = { "HEALER", "DAMAGER" } })
        for k = 1, 3 do local b = d.rows[1].picks[k]; if b:IsShown() and b.t:GetText() == "Healer" then b:GetScript("OnClick")(b) end end
        check("a healer picked: the whisper says so", d.msg:GetText():find("1 healer, 1 damage", 1, true), d.msg:GetText())
        d.send:GetScript("OnClick")(d.send)
        check("sent: 1 healer, 1 damage", sent and sent.msg:find("(1 healer, 1 damage)", 1, true), sent and sent.msg)
        local p3 = MS:MyParty()
        check("next time: remembered as a healer", p3.roles.HEALER == 1 and p3.members[1].src == "remembered", p3.roles.HEALER)
        d:Hide()
        -- Their leader whispers back: the waiting box comes back.
        M.Fire("CHAT_MSG_WHISPER", "sure, come", "Chew", nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-1-CHEW")
        check("their reply: the We're joining box, and their player ID kept", d:IsShown() and d.waiting
            and MS:PendingJoin().guid == "Player-1-CHEW")
        -- We're joining: names whispered, the group told (chat and the hidden
        -- message), you leave; their invite then accepted, nobody else's.
        local all, addon, left, accepted, hid = {}, nil, false, false, nil
        rawset(_G, "SendChatMessage", function(msg, kind, _, to) all[#all + 1] = { msg = msg, kind = kind, to = to } end)
        local sam0 = C_ChatInfo.SendAddonMessage
        C_ChatInfo.SendAddonMessage = function(pre, msg, ch) addon = { pre = pre, msg = msg, ch = ch } end
        C_PartyInfo.LeaveParty = function() left = true end
        local acc0, hide0 = rawget(_G, "AcceptGroup"), rawget(_G, "StaticPopup_Hide")
        rawset(_G, "AcceptGroup", function() accepted = true end)
        rawset(_G, "StaticPopup_Hide", function(w) hid = w end)
        d.send:GetScript("OnClick")(d.send)
        check("joining: their leader whispered the names", all[1] and all[1].kind == "WHISPER" and all[1].to == "Chew"
            and all[1].msg:find("Please invite: ", 1, true), all[1] and all[1].msg)
        check("joining: your group told", all[2] and all[2].kind == "PARTY" and all[2].msg:find("Joining Chew's group", 1, true), all[2] and all[2].msg)
        check("joining: the hidden message", addon and addon.pre == "MSJoin" and addon.msg == "J|Chew|Player-1-CHEW" and addon.ch == "PARTY")
        check("joining: you leave, the box closes", left and not d:IsShown() and MS:PendingJoin() == nil)
        M.Fire("PARTY_INVITE_REQUEST", "Stranger")
        check("someone else's invite: not accepted", not accepted)
        -- (WoW Forever: the inviter's ID the 8th detail)
        M.Fire("PARTY_INVITE_REQUEST", "Chew", nil, nil, nil, nil, nil, false, "Player-1-OTHERCHEW")
        check("another Chew (a different player ID): not accepted", not accepted)
        M.Fire("PARTY_INVITE_REQUEST", "Chew", nil, nil, nil, nil, nil, false, "Player-1-CHEW")
        check("their invite: accepted, its popup put away", accepted and hid == "PARTY_INVITE")
        accepted = false
        M.Fire("PARTY_INVITE_REQUEST", "Chew")
        check("only once", not accepted)
        -- In a group whose leader presses We're joining: asked; Leave group
        -- leaves, and that leader's invite is accepted.
        left = false
        M.Fire("CHAT_MSG_ADDON", "MSJoin", "J|Bram|", "PARTY", "Yuna")
        local ask = UI._JoinAsk()
        check("asked to leave", ask and ask:IsShown() and ask.title:GetText():find("Bram", 1, true))
        ask.leave:GetScript("OnClick")(ask.leave)
        check("Leave group: left", left and not ask:IsShown())
        check("Bram's invite would be accepted (no ID known: by name)", MS:AcceptsInviteFrom("Bram-Ironhand", "Player-9-X"))
        check("the ID read from either place", MS._InviterGUID("A", nil, nil, nil, nil, nil, "Player-1-A") == "Player-1-A"
            and MS._InviterGUID("A", nil, nil, nil, nil, nil, false, "Player-1-B") == "Player-1-B")
        MS.joining.untilT = M.now - 1             -- (5 minutes on)
        M.Fire("PARTY_INVITE_REQUEST", "Bram")
        check("their invite after 5 minutes: not accepted", not accepted)
        rawset(_G, "AcceptGroup", acc0); rawset(_G, "StaticPopup_Hide", hide0)
        C_ChatInfo.SendAddonMessage = sam0
        rawset(_G, "SendChatMessage", function(msg, kind, _, to) sent = { msg = msg, kind = kind, to = to } end)
        -- /sb demo signup: the box with a made-up group; Send only prints.
        MS:SetSetting("groupRoles", nil)
        sent = nil
        SlashCmdList["MYTHICSCOREBOARD"]("demo signup")
        check("demo: the box, four of you", d:IsShown() and d.rows[4]:IsShown() and d.title:GetText():find("Upper Blackrock Spire", 1, true))
        d.send:GetScript("OnClick")(d.send)
        check("demo: not sent with Lumina's role unknown", not d.waiting and d.err:GetText():find("Lumina Brightwater", 1, true)
            or d.err:GetText():find("Lumina", 1, true), d.err:GetText())
        for k = 1, 3 do local b = d.rows[2].picks[k]; if b:IsShown() and b.t:GetText() == "Healer" then b:GetScript("OnClick")(b) end end
        d.send:GetScript("OnClick")(d.send)
        check("demo: Send prints, sends nothing, remembers nothing; then waits", not sent and d:IsShown() and d.waiting
            and M.printed[#M.printed]:find("A sample, not sent", 1, true) and MS:GetSetting("groupRoles") == nil, M.printed[#M.printed])
        d.send:GetScript("OnClick")(d.send)
        local ask = UI._JoinAsk()
        check("demo: We're joining prints, and shows the ask your group would see", not sent and not d:IsShown()
            and ask:IsShown() and M.printed[#M.printed]:find("Joining Chew's group", 1, true), M.printed[#M.printed])
        ask.leave:GetScript("OnClick")(ask.leave)
        check("demo: Leave group leaves nothing", M.printed[#M.printed]:find("didn't leave", 1, true))
        MS:GroupFinderSignUp("Chew", false, { name = "Upper Blackrock Spire", open = { "HEALER", "DAMAGER" } }, true)
        check("direct (no box): 1 damage and a Priest, not 2 damage", sent and sent.msg:find("2 of us (1 damage, Priest)", 1, true),
            sent and sent.msg)
        check("room: their healer slot can take your friend", MS._GroupRoomFor({ open = { "HEALER", "DAMAGER" } }, p2))
        MS.MyRoles = mr0
        rawset(_G, "UnitClass", cls0)
        rawset(_G, "UnitGroupRolesAssigned", function(u) return roles[u] or "NONE" end)
        M.groupSize = 3
    end
    -- The list: a group without room for you all is never shown, as a full one isn't.
    local tight = false
    for _, x in ipairs(MS:GroupFinderList(MS:GroupListings(), "")) do if x.noRoom or x.full then tight = true end end
    check("the list: no full group, nor one without room for you all", not tight)
    rawset(_G, "SendChatMessage", send0); C_PartyInfo = cp0
    rawset(_G, "UnitIsGroupLeader", nil); rawset(_G, "UnitGroupRolesAssigned", roles0); rawset(_G, "UnitClass", cls00)
    IsInGroup = function() return false end
    M.groupSize = nil
end

-- Hide: My armor. Groups with someone in the armor you wear left out
-- (hunters and shamans leather, warriors and paladins mail, before 40).
do
    check("armor: a mage, cloth", MS.ArmorOf("MAGE", 60) == "cloth")
    check("armor: a hunter, leather until 40, then mail", MS.ArmorOf("HUNTER", 30) == "leather" and MS.ArmorOf("HUNTER", 40) == "mail")
    check("armor: a warrior, mail until 40, then plate", MS.ArmorOf("WARRIOR", 39) == "mail" and MS.ArmorOf("WARRIOR", 60) == "plate")
    -- (you: the class of someone listed, in what they wear)
    local someone
    for _, g in ipairs(MS:GroupFinderList(MS:GroupListings(), "")) do
        MS:GroupDetails(g)
        for _, m in ipairs(g.members or {}) do if m.class and MS.ArmorOf(m.class, m.level) then someone = someone or m end end
    end
    local wear = someone and MS.ArmorOf(someone.class, someone.level)
    local uc0, ul0 = UnitClass, UnitLevel
    UnitClass = function() return "X", someone and someone.class end
    UnitLevel = function() return someone and someone.level or 60 end
    local function count()
        local n = 0
        for _, g in ipairs(MS:GroupFinderList(MS:GroupListings(), "")) do
            for _, m in ipairs(g.members or {}) do if MS.ArmorOf(m.class, m.level) == wear then n = n + 1 end end
        end
        return n
    end
    local before = count()
    MS:SetGroupFilter("noMyArmor", true)
    check("Hide My armor: no one in your armor left", wear and before > 0 and count() == 0, tostring(wear) .. " " .. before)
    MS:SetGroupFilter("noMyArmor", false)
    UnitClass, UnitLevel = uc0, ul0
end

-- The game's own window kept quiet while ours is open (it rebuilds its list
-- on every search even hidden), and hearing again once ours closes or it opens.
do
    local parent = rawget(_G, "LFGParentFrame") or CreateFrame("Frame", "LFGParentFrame", UIParent)
    parent:Hide()
    local browse = CreateFrame("Frame", "LFGBrowseFrameTest", parent)
    browse:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED"); browse:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
    local other = CreateFrame("Frame", "SomeOtherAddonFrame", UIParent)
    other:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    local queue = CreateFrame("Frame", "QueueStatusFrameTest", UIParent)
    queue:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
    local caught = 0
    queue:SetScript("OnEvent", function() caught = caught + 1 end)
    M.Fire("ADDON_LOADED", "Blizzard_QueueStatus")
    f:Hide(); f:Show()
    check("the queue status panel: quiet while ours is open", not queue:IsEventRegistered("LFG_LIST_SEARCH_RESULT_UPDATED"))
    check("the game's window: quiet while ours is open", not browse:IsEventRegistered("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        and not browse:IsEventRegistered("LFG_LIST_SEARCH_RESULT_UPDATED"))
    check("another addon's frame: left alone", other:IsEventRegistered("LFG_LIST_SEARCH_RESULTS_RECEIVED"))
    check("ours: still hears them", f:IsEventRegistered("LFG_LIST_SEARCH_RESULTS_RECEIVED"))
    f:Hide()
    check("ours closed: the game's hears them again", browse:IsEventRegistered("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        and browse:IsEventRegistered("LFG_LIST_SEARCH_RESULT_UPDATED"))
    check("ours closed: the queue panel hears them again, its handler not run by us (taint)", queue:IsEventRegistered("LFG_LIST_SEARCH_RESULT_UPDATED")
        and caught == 0, caught)
    -- The game's window opened, never through its window manager (taint).
    local managed = 0
    local sh, hh = rawget(_G, "ShowUIPanel"), rawget(_G, "HideUIPanel")
    rawset(_G, "ShowUIPanel", function() managed = managed + 1 end)
    rawset(_G, "HideUIPanel", function() managed = managed + 1 end)
    parent:Hide()
    MS:OpenGameGroupFinder()
    check("the game's window: shown, not through its window manager", parent:IsShown() and managed == 0, managed)
    rawset(_G, "ShowUIPanel", sh); rawset(_G, "HideUIPanel", hh)
    queue:UnregisterAllEvents()
    f:Show()
    parent:Show()
    check("the game's opened: hears them again", browse:IsEventRegistered("LFG_LIST_SEARCH_RESULTS_RECEIVED"))
    -- Opened again: no look through every frame (done once, until an addon loads).
    local enum0, walks = EnumerateFrames, 0
    EnumerateFrames = function(x) if x == nil then walks = walks + 1 end; return enum0(x) end
    parent:Hide(); f:Hide(); f:Show(); f:Hide(); f:Show()
    check("opened again: no look through every frame", walks == 0, walks)
    M.Fire("ADDON_LOADED", "Blizzard_Another")
    f:Hide(); f:Show()
    check("an addon loaded since: looked through once more", walks == 1, walks)
    EnumerateFrames = enum0
    parent:Show()
    local np0 = #M.printed
    MS:GroupsCommand("listeners")
    local said = table.concat({ unpack(M.printed, np0 + 1) }, "\n")
    local np1 = #M.printed
    MS:GroupsCommand("listeners all")
    local all = table.concat({ unpack(M.printed, np1 + 1) }, "\n")
    check("/sb groups listeners all: every event we cause", all:find("GET_ITEM_INFO_RECEIVED", 1, true)
        and all:find("SomeOtherAddonFrame", 1, true), all)
    check("/sb groups listeners: who hears search results", said:find("SomeOtherAddonFrame", 1, true) and said:find("game's window", 1, true), said)
    parent:Hide(); f:Hide(); f:Show()
    browse:UnregisterAllEvents(); other:UnregisterAllEvents()
end

-- /sb groups trace: says each step in chat.
C_LFGList.Search = function() end
MS:GroupsCommand("trace")
local np = #M.printed
f.refresh:GetScript("OnClick")(f.refresh)
f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
check("trace: the search and the answer said", #M.printed >= np + 3, #M.printed - np)
MS:GroupsCommand("trace")
C_LFGList.Search = nil; M.RunTimers(6)
-- Who wants in: who they are (class, a friend, your guild, your runs, your blacklist), /who, and a test.
MS.groupRequests = {}
rawset(_G, "GetPlayerInfoByGUID", function(g) if g == "guid-ally" then return "Rogue", "ROGUE", "Troll" end end)
local FL0 = rawget(_G, "C_FriendList")
local whoSent, whoResults = nil, {}
rawset(_G, "C_FriendList", { IsFriend = function(g) return g == "guid-ally" end, GetNumFriends = function() return 1 end,
    GetFriendInfoByIndex = function() return { name = "Pal" } end, SendWho = function(q) whoSent = q end, SetWhoToUi = function() end,
    GetNumWhoResults = function() return #whoResults end, GetWhoInfo = function(i) return whoResults[i] end })
rawset(_G, "GetNumGuildMembers", function() return 2 end)
rawset(_G, "GetGuildRosterInfo", function(i) return ({ "Jay-Realm", "Gilda-Realm" })[i] end)
entry = { activityIDs = { 1 }, comment = "", generalPlaystyle = 2 }
M.Fire("CHAT_MSG_WHISPER", "inv", "Ally-Realm", "", "", "", "", 0, 0, "", 0, 0, "guid-ally")
local q = MS:GroupRequests()[1]
check("whisper: class and race from the player ID", q and q.info.class == "ROGUE" and q.info.race == "Troll", q and q.info.class)
check("whisper: a friend", q.info.friend == true)
f.nav.requests:GetScript("OnClick")(f.nav.requests)
local row = f.pages.requests.rows[1]
check("row: friend tag and what's known", row.tags._text:find("Friend") and row.about._text:find("Rogue"), row.about._text)
local gameLFG = CreateFrame("Frame", "SomePeopleTab", UIParent); gameLFG:Hide()
gameLFG:RegisterEvent("WHO_LIST_UPDATE")
M.Fire("ADDON_LOADED", "Blizzard_SomeWindow")        -- (the game's windows come with an addon loading)
gameLFG:SetScript("OnEvent", function(self) self.heard = true; self:Show() end)
-- (a frame of the game's that answers with a hidden value: left alone, no error)
local hush = CreateFrame("Frame", "HiddenAnswerFrame", UIParent)
hush.IsEventRegistered = function() return { __secret = true } end
hush.UnregisterEvent = function(self) self.unreg = true end
-- (one /who every few seconds: a second straight after is held, and said)
whoSent = nil
row.who:GetScript("OnClick")(row.who)
check("Who: too soon after the last, held and said", whoSent == nil and M.printed[#M.printed]:find("ready again"), M.printed[#M.printed])
M.now = M.now + 6
row.who:GetScript("OnClick")(row.who)
check("Who: asks the game", whoSent == 'n-"Ally"' and row.about._text:find("/who"), whoSent)
whoResults = { { fullName = "Ally-Realm", fullGuildName = "Night Watch", level = 58, area = "Orgrimmar", filename = "ROGUE" } }
check("Who: the game's windows kept from hearing it", not gameLFG.heard)
check("Who: a hidden answer left alone", not hush.unreg)
M.Fire("WHO_LIST_UPDATE")
M.Fire("WHO_LIST_UPDATE")                 -- (a late second answer: still kept from it)
check("Who: a late answer doesn't open it either", not gameLFG.heard)
M.now = M.now + 9; M.RunTimers(10)
check("Who: the game's window didn't open, and hears /who again after", not gameLFG.heard and gameLFG:IsEventRegistered("WHO_LIST_UPDATE"))
row = f.pages.requests.rows[1]
check("Who: level, guild and zone", row.about._text:find("Level 58") and row.about._text:find("Night Watch") and row.about._text:find("Orgrimmar"), row.about._text)
M.Fire("CHAT_MSG_WHISPER", "lfg?", "Gilda-Realm")
check("guildmate tagged", f.pages.requests.rows[1].tags._text:find("Guild"), f.pages.requests.rows[1].tags._text)
-- /sb groups test: people you know, marked as tests; their buttons only say.
-- /sb groups test: people you know, marked as tests; their buttons only say.
MS.groupRequests = {}
MS:SetBlacklistHide(true)
MS:AddToBlacklist("Grumpy", nil, "ninja looter")
invited = nil
local made = MS:GroupRequestTests()
local said = table.concat(M.printed, "\n", math.max(1, #M.printed - 2))
check("test: requests from people you know", made >= 2 and said:find("Test requests added"), said)
check("test: the blacklist, said not shown", said:find("would be turned down") and said:find("Grimy") or said:find("Grumpy"), said)
local tr = MS:GroupRequests()
local kinds = {}
for _, r in ipairs(tr) do kinds[#kinds + 1] = r.kind .. ":" .. tostring(r.test) end
check("test: all marked as tests", not table.concat(kinds, ","):find("nil"), table.concat(kinds, ","))
UI.ShowGroupPage("requests")
local first = f.pages.requests.rows[1]
first.b1:GetScript("OnClick")(first.b1)
check("test: buttons only say what they'd do", invited == nil and M.printed[#M.printed]:find("Test"), M.printed[#M.printed])
-- Someone on your blacklist: their whisper not listed; their invite turned down, and said.
MS.groupRequests = {}
entry = { activityIDs = { 1 }, comment = "", generalPlaystyle = 2 }
M.Fire("CHAT_MSG_WHISPER", "inv", "Grumpy")
check("blacklisted whisper: not listed", #MS:GroupRequests() == 0)
local declined
rawset(_G, "DeclineGroup", function() declined = true end)
M.Fire("PARTY_INVITE_REQUEST", "Grumpy")
check("blacklisted invite: turned down, and said", declined
    and M.printed[#M.printed]:find("Turned down an invite from Grumpy"), M.printed[#M.printed])
local dl = MS:GroupRequests()[1]
check("turned down: a line on the Requests tab, not counted", dl and dl.kind == "declined" and dl.was == "invited"
    and dl.info.black and dl.info.black.note == "ninja looter" and MS:GroupRequestCount() == 0)
UI.ShowGroupPage("requests")
local drow = f.pages.requests.rows[1]
check("turned down: the row says so, with Undo", drow.tags._text:find("Turned down") and drow.what._text:find("blacklist")
    and drow.b1.label._text == "Undo" and not drow.b2._shown, drow.what._text)
asked = nil
drow.b1:GetScript("OnClick")(drow.b1)
check("Undo: asks them for an invite, line gone", asked == "Grumpy" and #MS:GroupRequests() == 0, asked)
declined = nil
MS:SetBlacklistDecline(false)
M.Fire("PARTY_INVITE_REQUEST", "Grumpy")
check("setting off: not turned down (and, left out, not listed)", not declined and #MS:GroupRequests() == 0)
-- Shown in red instead of left out: their whisper listed, tagged.
MS:SetBlacklistShow("mark")
M.Fire("CHAT_MSG_WHISPER", "inv", "Grumpy")
UI.ShowGroupPage("requests")
check("shown in red: their whisper listed, tagged Blacklist", #MS:GroupRequests() == 1 and f.pages.requests.rows[1].tags._text:find("Blacklist"))
MS.groupRequests = {}
MS:SetBlacklistShow("hide")
MS:SetBlacklistDecline(true)
entry = nil
MS:RemoveFromBlacklist("Grumpy")
MS.groupRequests = {}; entry = nil
rawset(_G, "C_FriendList", FL0)
f.nav.find:GetScript("OnClick")(f.nav.find)
-- Many requests: all of them, in a list that scrolls.
MS.groupRequests = {}
entry = { activityIDs = { 1 }, comment = "", generalPlaystyle = 2 }
for i = 1, 9 do M.Fire("CHAT_MSG_WHISPER", "inv " .. i, "Asker" .. i) end
f:GetScript("OnEvent")(f, "LFG_LIST_ACTIVE_ENTRY_UPDATE")
f.nav.listing:GetScript("OnClick")(f.nav.listing)
local shownWant = 0
for _, r in ipairs(f.listPage.want) do if r._shown then shownWant = shownWant + 1 end end
check("who wants in: every one, scrolling", shownWant == 9, shownWant)
UI.ShowGroupPage("requests")
local shownReq = 0
for _, r in ipairs(f.pages.requests.rows) do if r._shown then shownReq = shownReq + 1 end end
check("requests: every one, scrolling", shownReq == 9, shownReq)
-- The x on an invite turns it down (as Decline).
local declinedX
rawset(_G, "DeclineGroup", function() declinedX = true end)
M.Fire("PARTY_INVITE_REQUEST", "Inviter")
local ir = f.pages.requests.rows[1]
ir.x:GetScript("OnClick")(ir.x)
check("x on an invite: turned down", declinedX and MS:GroupRequests()[1].name ~= "Inviter")
-- The Blacklist button: on the blacklist, and their invite turned down (with Undo).
declinedX = nil
local sp = rawget(_G, "StaticPopup_Show"); rawset(_G, "StaticPopup_Show", nil)
M.Fire("PARTY_INVITE_REQUEST", "Pesky Person")
local br = f.pages.requests.rows[1]
check("blacklist button: on a request row", br.black and br.black._shown and br.req.name == "Pesky Person")
br.req.info.listedFor = "Upper Blackrock Spire, The Shaper's Terrace, Stratholme (Service Gate), Stratholme (Main Gate), Scholomance"
MS.OnGroupRequests()
local lr = f.pages.requests.rows[1]
check("listed for: its own line, the full list", lr.listed._shown and lr.listed._text:find("Scholomance", 1, true)
    and not lr.about._text:find("Listed for", 1, true) and lr.h > 66, lr.h)
br.black:GetScript("OnClick")(br.black)
local top = MS:GroupRequests()[1]
check("blacklist button: on the list, invite turned down", MS:BlacklistEntry("Pesky Person") and declinedX
    and top.kind == "declined" and top.name == "Pesky Person")
local br2 = f.pages.requests.rows[1]
check("blacklisted: the row edged in red", f.pages.requests.rows[1].line[1]._color and f.pages.requests.rows[1].line[1]._color[1] > 0.7,
    f.pages.requests.rows[1].line[1]._color and f.pages.requests.rows[1].line[1]._color[1])
check("blacklist button: takes them off again", br2.req == top and br2.black.Label and true)
br2.black:GetScript("OnClick")(br2.black)
check("blacklist button: off the list", not MS:BlacklistEntry("Pesky Person"))
MS:DropGroupRequest(top)
rawset(_G, "StaticPopup_Show", sp)
MS.groupRequests = {}; entry = nil
f.nav.find:GetScript("OnClick")(f.nav.find)
-- Delisted: the requests cleared.
do
    local C = C_LFGList
    local hasE, getE = C.HasActiveEntryInfo, C.GetActiveEntryInfo
    C.HasActiveEntryInfo = function() return true end
    C.GetActiveEntryInfo = function() return { activityIDs = { 3 }, generalPlaystyle = 2, comment = "" } end
    M.Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    MS:AddGroupRequest("whisper", "Wanna Join", "inv")
    check("listed: a whisper kept", #MS:GroupRequests() >= 1)
    C.HasActiveEntryInfo = function() return false end
    M.Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    check("delisted: requests cleared", #MS:GroupRequests() == 0)
    C.HasActiveEntryInfo, C.GetActiveEntryInfo = hasE, getE
end
-- The Dungeons button: every dungeon; picking one searches for it alone.
f.nav.find:GetScript("OnClick")(f.nav.find)
local sentP
C_LFGList.Search = function(...) sentP = { ... } end
f.pick:GetScript("OnClick")(f.pick)
local pk = f.picker
local allRow
for _, r in ipairs(pk.rows) do if r._shown and r.t._text == "All dungeons" then allRow = allRow or r end end
check("dungeon list: the game's categories, then All dungeons, then each", pk._shown and pk.rows[1].t._text == "Quests & Zones"
    and pk.rows[2].lv._text == "In use" and allRow == pk.rows[3] and #pk.rows >= 8, pk.rows[1].t._text)
local bfdRow
for _, r in ipairs(pk.rows) do if r._shown and r.t._text == "Blackfathom Deeps" then bfdRow = r end end
bfdRow:GetScript("OnClick")(bfdRow)
check("picked: in the search, searched for alone, list closed", f.searchBox:GetText() == "Blackfathom Deeps"
    and sentP and #sentP[7] == 1 and sentP[7][1] == 3 and not pk._shown, sentP and sentP[7] and sentP[7][1])
f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
f.pick:GetScript("OnClick")(f.pick)
sentP = nil
allRow:GetScript("OnClick")(allRow)
check("All dungeons: search cleared, every dungeon searched", f.searchBox:GetText() == "" and sentP and #sentP[7] > 1)
f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULTS_RECEIVED"); f:GetScript("OnUpdate")(f, 0.01); f:GetScript("OnUpdate")(f, 0.01)
-- Another category, Quests & Zones: searched for, its groups listed by
-- their own title, the button says which; back to Dungeons after.
do
    MS._GroupSearchReset()
    RES[40] = { info = { activityIDs = { 50 }, name = "Barrens quests: Kolkar", leaderName = "Questy", numMembers = 2, age = 60,
                         comment = "doing centaur quests" },
                members = { { name = "Questy", classFilename = "HUNTER", level = 20, assignedRole = "DAMAGER" },
                            { name = "Pal", classFilename = "MAGE", level = 21, assignedRole = "DAMAGER" } } }
    f.pick:GetScript("OnClick")(f.pick)
    sentP = nil
    pk.rows[1]:GetScript("OnClick")(pk.rows[1])
    check("a category: searched for in it", sentP and sentP[1] == 1 and #sentP[7] == 1 and sentP[7][1] == 50, sentP and sentP[1])
    check("a category: the button says which", f.pick.label._text == "Quests & Zones", f.pick.label._text)
    -- (its own list under it, as the dungeons have theirs: All, then each)
    f.pick:GetScript("OnClick")(f.pick)
    local names = {}
    for _, r in ipairs(pk.rows) do if r._shown then names[#names + 1] = r.t._text end end
    local joined = table.concat(names, "|")
    check("a category: All, then each of its own, under the categories", joined:find("|All|", 1, true) ~= nil
        and #names > 3, joined)
    f.pick:GetScript("OnClick")(f.pick)
    f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULTS_RECEIVED"); f:GetScript("OnUpdate")(f, 0.01); f:GetScript("OnUpdate")(f, 0.01)
    local quest
    for _, g in ipairs(f.shown or {}) do if g.id == 40 then quest = g end end
    check("a category: its groups listed, by their own title", quest and quest.name == "Barrens quests: Kolkar", quest and quest.name)
    typed("centaur"); UI.RefreshGroupFinder()
    local stillQuest
    for _, g in ipairs(f.shown or {}) do if g.id == 40 then stillQuest = true end end
    check("a category: found by what's in its comment", stillQuest)
    typed("")
    f.pick:GetScript("OnClick")(f.pick)
    local dungRow
    for _, r in ipairs(pk.rows) do if r._shown and r.t._text == "Dungeons" then dungRow = r end end
    MS._GroupSearchReset()
    dungRow:GetScript("OnClick")(dungRow)
    check("back to dungeons", MS:GroupCategory() == nil and f.pick.label._text == "Dungeons" and sentP[1] == 2)
    f:GetScript("OnEvent")(f, "LFG_LIST_SEARCH_RESULTS_RECEIVED"); f:GetScript("OnUpdate")(f, 0.01); f:GetScript("OnUpdate")(f, 0.01)
    RES[40] = nil
end
C_LFGList.Search = nil; M.RunTimers(6)
-- Ways in: the floating button, and the game's Looking For Group key.
check("floating button: off by default", UI._GroupFloat() == nil and not MS:GetGroupButton())
MS:SetGroupButton(true)
local fl = UI._GroupFloat()
check("floating button: shown when turned on", fl and fl._shown)
f:Hide()
fl:GetScript("OnClick")(fl)
check("floating button: opens the group finder", f._shown)
fl:GetScript("OnClick")(fl)
check("floating button: and closes it", not f._shown)
MS:SetGroupButton(false)
check("floating button: hidden when turned off", not fl._shown)
local overrides = {}
rawset(_G, "GetBindingKey", function(cmd) if cmd == "TOGGLELFGPARENT" then return "I" end end)
rawset(_G, "SetOverrideBindingClick", function(_, _, key, button) overrides[key] = button end)
rawset(_G, "ClearOverrideBindings", function() overrides = {} end)
MS:SetGroupKey(true)
check("the key: the game's Looking For Group key opens ours", overrides.I == "MythicScoreboardGroupsKey"
    and M.printed[#M.printed]:find("I now opens"), M.printed[#M.printed])
local kb = rawget(_G, "MythicScoreboardGroupsKey")
kb:GetScript("OnClick")(kb)
check("the key: opens the group finder", f._shown)
MS:SetGroupKey(false)
check("the key: given back when turned off", next(overrides) == nil)
-- The game's own window, a click away.
f.gameWindow:GetScript("OnClick")(f.gameWindow)
check("game's window: ours closes", not f._shown)
MS:ShowGroupFinder()
-- Travel times: never all at once; a few a frame, then the rows redrawn.
MS._GroupTravelReset()
local routes, now0 = 0, MS._GroupTravelNow
MS._GroupTravelNow = function() routes = routes + 1; return 240 end
local spot0 = MS.PlayerSpot
MS.PlayerSpot = function() return 1414, 0.5, 0.5 end
f.listings = nil; f.nav.find:GetScript("OnClick")(f.nav.find)
check("travel: none worked out while drawing", routes == 0 and MS._GroupTravelPending() > 0, routes)
local redrawn = false
local hook0 = MS.OnGroupTravel
MS.OnGroupTravel = function() redrawn = true; hook0() end
for _ = 1, 20 do for _, w in ipairs(M.allFrames) do
    if w._scripts and w._scripts.OnUpdate and w ~= f and w._parent == UIParent and w._shown ~= false then pcall(w._scripts.OnUpdate, w, 0.016) end
end end
check("travel: worked out over the next frames, then redrawn", MS._GroupTravelPending() == 0 and routes > 0 and redrawn, routes)
check("travel: shown", rowOf(11) and rowOf(11).sub._text:find("away"), rowOf(11) and rowOf(11).sub._text)
local before = routes
f.listings = nil; UI.RefreshGroupFinder()
check("travel: kept, not worked out again", routes == before and MS._GroupTravelPending() == 0)
MS._GroupTravelNow, MS.PlayerSpot, MS.OnGroupTravel = now0, spot0, hook0
-- The dump.
local dump = MS:GroupFinderDump()
check("dump: functions and a listing's shape", #dump.funcs >= 4 and dump.results == 5 and type(dump.info) == "table")
check("dump saved for /reload", MythicScoreboardAccountDB.groupDump == dump)

-- /sb groups test: the pieces tried; a hidden message and a whisper to
-- yourself come back (here, played back by hand), and the ask is shown.
do
    local out = {}
    local print0 = print
    print = function(x) out[#out + 1] = tostring(x) end
    local sam0 = C_ChatInfo.SendAddonMessage
    local back = {}
    C_ChatInfo.SendAddonMessage = function(pre, msg, ch, to) back[#back + 1] = { pre, msg, ch, to } end
    SlashCmdList["MYTHICSCOREBOARD"]("groups test")
    for _, m in ipairs(back) do M.Fire("CHAT_MSG_ADDON", m[1], m[2], "WHISPER", "Me-Self") end
    M.Fire("CHAT_MSG_WHISPER", "MythicScoreboard test whisper (ignore)", "Me-Self", nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-1-ME")
    M.RunTimers(2)
    local all = table.concat(out, "\n")
    check("test: the game's functions listed", all:find("AcceptGroup", 1, true) and all:find("LeaveParty", 1, true), all:sub(1, 200))
    check("test: the hidden message came back", all:find("Hidden message to .-yes") ~= nil, all)
    check("test: the whisper, with its player ID", all:find("Player-1-ME", 1, true) ~= nil)
    check("test: the sign-up whisper and Please invite, for a sample group", all:find("sign-up whisper (a sample group of four", 1, true)
        and all:find("Please invite (", 1, true), all)
    check("test: the ask shown, as a sample", UI._JoinAsk():IsShown() and UI._JoinAsk().demo)
    UI._JoinAsk():Hide()
    -- /sb groups test invite: the next invite's details shown.
    out = {}
    SlashCmdList["MYTHICSCOREBOARD"]("groups test invite")
    M.Fire("PARTY_INVITE_REQUEST", "Chew", nil, nil, nil, nil, nil, false, "Player-1-CHEW")
    all = table.concat(out, "\n")
    check("test invite: each detail, the player ID marked", all:find("8: Player-1-CHEW", 1, true) and all:find("a player ID", 1, true), all)
    -- /sb groups test accept: the next invite, from anyone, accepted.
    local accepted, acc0 = false, rawget(_G, "AcceptGroup")
    rawset(_G, "AcceptGroup", function() accepted = true end)
    SlashCmdList["MYTHICSCOREBOARD"]("groups test accept")
    M.Fire("PARTY_INVITE_REQUEST", "Anyone Atall", nil, nil, nil, nil, nil, false, "Player-1-ANY")
    check("test accept: the invite accepted", accepted)
    accepted = false
    M.Fire("PARTY_INVITE_REQUEST", "Someone Else", nil, nil, nil, nil, nil, false, "Player-1-ELSE")
    check("test accept: only the one", not accepted)
    rawset(_G, "AcceptGroup", acc0)
    print = print0
    C_ChatInfo.SendAddonMessage = sam0
end

-- Listed for Onyxia's Lair: does each who wants in carry the Drakefire Amulet?
do
    local R = MS.ReadAttunementReply
    local link = "|cffa335ee|Hitem:16309::::::::60:::::|h[Drakefire Amulet]|h|r"
    check("amulet reply: a link", R("here " .. link, 16309) == "yes")
    check("amulet reply: yes words", R("yep", 16309) == "yes" and R("Yes!", 16309) == "yes" and R("ya I got it", 16309) == "yes"
        and R("i have it on me", 16309) == "yes")
    check("amulet reply: no words", R("no", 16309) == "no" and R("nope sorry", 16309) == "no" and R("I don't have it", 16309) == "no"
        and R("not yet, doing the quest", 16309) == "no")
    check("amulet reply: neither", R("what's that?", 16309) == nil and R("lol", 16309) == nil)

    ACT[777] = { fullName = "Onyxia's Lair", mapID = 249 }
    local entry0 = entry
    entry = { activityIDs = { 777 }, generalPlaystyle = 2, comment = "" }
    check("listed for Onyxia: a raid that needs an item", MS:ListedRaidNeeding() == "onyxia", MS:ListedRaidNeeding())
    local sent = {}
    local sam0, scm0 = C_ChatInfo.SendAddonMessage, rawget(_G, "SendChatMessage")
    C_ChatInfo.SendAddonMessage = function(pre, msg, ch, to) sent[#sent + 1] = { pre = pre, msg = msg, ch = ch, to = to } end
    local whispered
    rawset(_G, "SendChatMessage", function(msg, ch, _, to) whispered = { msg = msg, to = to } end)
    MS.groupRequests = {}
    -- (one with the addon: asked by a hidden message, and answers by itself)
    local r1 = MS:AddGroupRequest("asks", "Withaddon", nil, "Player-1-1")
    check("asked by the addon, hidden", r1.attRaid == "onyxia" and sent[1] and sent[1].msg == "A?|onyxia" and sent[1].to == "Withaddon",
        sent[1] and sent[1].msg)
    M.Fire("CHAT_MSG_ADDON", MS.JOIN_PREFIX, "A|onyxia|1", "WHISPER", "Withaddon")
    check("their addon: carries it", r1.att == "yes" and r1.attBy == "addon")
    -- (one without: asked with a click, the reply read)
    local r2 = MS:AddGroupRequest("whisper", "Noaddon", "inv for ony?", "Player-1-2")
    MS:GroupRequestAskAttunement(r2)
    check("asked in a whisper", whispered and whispered.to == "Noaddon" and whispered.msg:find("Drakefire Amulet", 1, true), whispered and whispered.msg)
    M.Fire("CHAT_MSG_WHISPER", "yep got it", "Noaddon", "", "", "", "", 0, 0, "", 0, 0, "Player-1-2")
    local now2
    for _, q in ipairs(MS:GroupRequests()) do if q.name == "Noaddon" then now2 = q end end
    check("their reply read: yes, kept with the request", now2 and now2.att == "yes" and now2.attBy == "reply", now2 and now2.att)
    local r3 = MS:AddGroupRequest("asks", "Nope", nil, "Player-1-3")
    MS:GroupRequestAskAttunement(r3)
    M.Fire("CHAT_MSG_WHISPER", "nah not yet", "Nope", "", "", "", "", 0, 0, "", 0, 0, "Player-1-3")
    check("a no: marked", r3.att == "no")
    -- (the window: Invite lit for a yes; Ask shown for one not asked yet)
    local r4 = MS:AddGroupRequest("asks", "Fresh", nil, "Player-1-4")
    f.nav.requests:GetScript("OnClick")(f.nav.requests)
    local rows = {}
    for _, row in ipairs(f.pages.requests.list.rows or {}) do if row.req then rows[row.req.name] = row end end
    check("Invite edged for one who has it", rows.Withaddon and rows.Withaddon.b1.glowEdge[1]._shown and not (rows.Nope and rows.Nope.b1.glowEdge[1]._shown))
    check("Ask about it, for one not asked", rows.Fresh and rows.Fresh.ask._shown and not rows.Withaddon.ask._shown)
    check("the answers said by their names", rows.Withaddon.tags._text:find("Has the Drakefire Amulet", 1, true)
        and rows.Nope.tags._text:find("No Drakefire Amulet", 1, true), rows.Withaddon.tags._text)
    -- (asked by another leader: your addon answers whether you carry it)
    sent = {}
    rawset(_G, "GetItemCount", function(id) return id == 16309 and 1 or 0 end)
    M.Fire("CHAT_MSG_ADDON", MS.JOIN_PREFIX, "A?|onyxia", "WHISPER", "Someleader")
    check("asked: answered, carried", sent[1] and sent[1].msg == "A|onyxia|1" and sent[1].to == "Someleader", sent[1] and sent[1].msg)
    rawset(_G, "GetItemCount", function() return 0 end)
    -- (your own sign-up for Onyxia without it: said)
    local n0 = #M.printed
    MS:GroupFinderSignUp("Oleader", true, { name = "Onyxia's Lair", activities = {} }, true)
    local said = false
    for i = n0 + 1, #M.printed do if M.printed[i]:find("Drakefire Amulet", 1, true) then said = true end end
    check("signing up for Onyxia without it: told", said)
    rawset(_G, "GetItemCount", nil)
    -- (not listed: a test request about Onyxia reads a whisper to yourself)
    MS.groupRequests = {}; entry = nil
    local tr = MS:AddGroupRequest("asks", "Myself-Surname"); tr.test = true; tr.attRaid = "onyxia"
    MS:GroupRequestAskAttunement(tr)
    M.Fire("CHAT_MSG_WHISPER", "yes I have it", "Myself-Surname")
    check("not listed: a test request reads your whisper", tr.att == "yes" and #MS.groupRequests == 1, tr.att)
    local tr2 = MS:AddGroupRequest("asks", "Spaced"); tr2.test = true; tr2.attRaid = "onyxia"
    MS:GroupRequestAskAttunement(tr2)
    M.Fire("CHAT_MSG_WHISPER", "yep", "Spaced Surname")
    check("a sender with a space before the surname: matched", tr2.att == "yes", tr2.att)
    check("their reply kept, as written", tr2.attReply == "yep", tr2.attReply)
    local tr3 = MS:AddGroupRequest("asks", "Puzzled"); tr3.test = true; tr3.attRaid = "onyxia"
    MS:GroupRequestAskAttunement(tr3)
    M.Fire("CHAT_MSG_WHISPER", "what amulet?", "Puzzled-Surname")
    check("a reply read as neither: still kept to show", tr3.attReply == "what amulet?" and tr3.att == nil)
    local tr4 = MS:AddGroupRequest("asks", "Notasked"); tr4.test = true; tr4.attRaid = "onyxia"
    M.Fire("CHAT_MSG_WHISPER", "hello", "Notasked")
    check("not asked yet: their whisper isn't taken as a reply", tr4.attReply == nil)
    MS.UI.ShowGroupPage("requests")
    local shown
    for _, row in ipairs(f.pages.requests.list.rows or {}) do
        if row.req == tr3 then shown = row.what._text end
    end
    check("the reply shown in the row", shown and shown:find("what amulet?", 1, true) and shown:find("replied", 1, true), shown)
    -- (a long whisper: the line wraps, the row grows by what it took)
    local wr = MS:AddGroupRequest("whisper", "Longwinded", string.rep("words words ", 30))
    MS.UI.ShowGroupPage("requests")
    local wrow
    for _, row in ipairs(f.pages.requests.list.rows or {}) do if row.req == wr then wrow = row end end
    local h1 = wrow and wrow.h
    local fs = wrow and wrow.what
    if fs then fs.GetStringHeight = function() return 44 end end
    MS.UI.ShowGroupPage("requests")
    check("a long whisper: the row grows to show it all", wrow and wrow.h and h1 and wrow.h > h1 and (wrow.what._w or 0) > 0, wrow and wrow.h)
    if fs then fs.GetStringHeight = nil end
    C_ChatInfo.SendAddonMessage = sam0; rawset(_G, "SendChatMessage", scm0)
    MS.groupRequests = {}; entry = entry0
end

-- Kept over a /reload: the listed time and who wants in.
do
    local entry0 = entry
    entry = { activityIDs = { 1 }, comment = "", generalPlaystyle = 2 }
    rawset(_G, "MythicScoreboardDB", rawget(_G, "MythicScoreboardDB") or {})
    MS._GroupResetListedAt(); MS.groupRequests = {}
    MS:ListedFor()
    local r = MS:AddGroupRequest("asks", "Keeper-Surname"); r.attRaid = "onyxia"; r.attReply = "yep"
    local t0 = time()
    local realTime = time
    rawset(_G, "time", function() return t0 + 300 end)
    local before = MS:ListedFor()
    MS._GroupSave()
    MS._GroupResetListedAt(); MS.groupRequests = {}
    MS._GroupLoad()
    check("a /reload: listed time carried on", MS:ListedFor() == before and before >= 300, MS:ListedFor())
    local back = MS.groupRequests[1]
    check("a /reload: requests back, with the reply", back and back.name == "Keeper-Surname" and back.attReply == "yep", back and back.name)
    check("a /reload: the save used up", MythicScoreboardDB.groupFinder == nil)
    MS._GroupSave()
    rawset(_G, "time", function() return t0 + 300 + 3600 end)
    MS._GroupResetListedAt(); MS.groupRequests = {}
    MS._GroupLoad()
    check("logged back in an hour on: nothing old brought back", #MS.groupRequests == 0 and MS:ListedFor() < 60, MS:ListedFor())
    rawset(_G, "time", realTime)
    MS._GroupResetListedAt(); MS.groupRequests = {}; entry = entry0
end

-- /who: two who share a first name, told apart by the surname.
do
    local them = MS._GroupWhoIsThem
    check("/who: the same whole name", them("Jay-Breezy", "Jay-Breezy") and them("Jay Breezy", "Jay-Breezy"))
    check("/who: another with your first name isn't you", not them("Jay-Ironhide", "Jay-Breezy"))
    check("/who: your own realm left off still matches (retail)", them("Ally", "Ally-Realm") and them("Ally-Realm", "Ally"))
end

-- Your listing, someone else leading: your group's members in place of who
-- wants in.
do
    local entry0 = entry
    entry = { activityIDs = { 1 }, comment = "", generalPlaystyle = 2 }
    local R = {
        { "Tank-Ironside", 0, 1, 60, "Warrior", "WARRIOR", "Orgrimmar", true, false, nil, nil, "TANK" },
        { "Boss-Leader", 2, 1, 60, "Mage", "MAGE", "Onyxia's Lair", true, false, nil, nil, "DAMAGER" },
        { "Heal-Er", 0, 1, 58, "Priest", "PRIEST", nil, false, false, nil, nil, "HEALER" },
        { "Dps-Dead", 0, 1, 60, "Rogue", "ROGUE", "Onyxia's Lair", true, true, nil, nil, "DAMAGER" },
    }
    local gi0, gn0, ig0, gl0 = rawget(_G, "GetRaidRosterInfo"), rawget(_G, "GetNumGroupMembers"), rawget(_G, "IsInGroup"), rawget(_G, "UnitIsGroupLeader")
    rawset(_G, "GetRaidRosterInfo", function(i) local t = R[i]; if t then return unpack(t, 1, 12) end end)
    rawset(_G, "GetNumGroupMembers", function() return #R end)
    rawset(_G, "IsInGroup", function() return true end)
    rawset(_G, "UnitIsGroupLeader", function() return false end)
    local ms = MS:MyGroupMembers()
    check("your group: the leader first, then tank, healer, damage",
        #ms == 4 and ms[1].name == "Boss-Leader" and ms[1].leader and ms[2].role == "TANK" and ms[3].role == "HEALER", ms[1] and ms[1].name)
    check("your group: offline and dead read", not ms[3].online and ms[4].dead and ms[2].zone == "Orgrimmar")
    MS.UI.ShowGroupPage("listing")
    local lp = f.pages.listing
    if lp.FillSummary then lp.FillSummary() end
    local shown = lp.groupList and lp.groupList._shown ~= false and lp.groupList.rows[1] and lp.groupList.rows[1].name._text
    check("not the leader: the members shown, not who wants in", shown == "Boss Leader" and lp.wantHead._shown == false, shown)
    rawset(_G, "GetRaidRosterInfo", gi0); rawset(_G, "GetNumGroupMembers", gn0)
    rawset(_G, "IsInGroup", ig0); rawset(_G, "UnitIsGroupLeader", gl0)
    entry = entry0
end

-- Where a group's going: a dungeon, or a raid (its own words: a raid isn't
-- a dungeon), by its entrances' names.
do
    local UI = MS.UI
    check("a raid by its name: Onyxia's Lair", UI.IsRaidName("Onyxia's Lair") == true and UI.IsRaidName("Stratholme") == false)
    local dest, isRaid = UI.ListingDestination({ name = "Onyxia's Lair (40)" })
    check("a listing for Onyxia: going to the raid", dest == "Onyxia's Lair" and isRaid == true, tostring(dest))
    dest, isRaid = UI.ListingDestination({ dungeon = "Shadowfang Keep" })
    check("a listing for a dungeon: the dungeon", dest == "Shadowfang Keep" and isRaid == false)
    check("at the raid / at the dungeon", UI.Arrival(0, true):find("at the raid", 1, true) and UI.Arrival(0, false):find("at the dungeon", 1, true))
    check("from the raid / from the dungeon", UI.Arrival(600, true):find("from the raid", 1, true) and UI.Arrival(600, false):find("from the dungeon", 1, true))
    check("not known: nothing", UI.Arrival(nil, true) == nil)
    local doors = MS._GroupRaidDoorsNamed("Barrow Deeps")
    local inside = false
    for _, d in ipairs(doors) do if d.inside then inside = true end end
    check("Barrow Deeps: its ways in out in the world, not the one inside another dungeon", #doors >= 1 and not inside, #doors)
end

io.stdout:write("forever: " .. passes .. " passed, " .. fails .. " failed\n")
os.exit(fails == 0 and 0 or 1)
