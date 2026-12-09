-- usage: lua5.1 dev_tests.lua DIR TOC   (the dev addon, MythicScoreboard_Dev, loaded on top)
table.unpack = table.unpack or unpack
local M = dofile("wowmock.lua")
M.LoadTOC(arg[1], arg[2])
local MS = rawget(_G, "MythicScoreboard")
local fails, passes = 0, 0
local function check(name, cond, detail)
    if cond then passes = passes + 1 else fails = fails + 1; io.stdout:write("FAIL ", name, "  ", tostring(detail or ""), "\n") end
end
M.Fire("ADDON_LOADED", "MythicScoreboard"); M.RunTimers(4)
local devToc = arg[2]:find("Forever") and "MythicScoreboard_Dev_Forever.toc" or "MythicScoreboard_Dev.toc"
M.LoadTOC("../MythicScoreboard_Dev", devToc)
M.Fire("ADDON_LOADED", "MythicScoreboard_Dev")
local Dev = rawget(_G, "MythicScoreboardDev")
check("dev: loaded", Dev and Dev.Loaded())
check("dev: saved data", type(MythicScoreboardDevDB) == "table" and MythicScoreboardDevDB.recording == true)
local slash = SlashCmdList.MSDEV
check("dev: /msdev", type(slash) == "function")

check("NPC ID from a GUID", Dev.NpcID("Creature-0-3767-0-1-10184-00004D5B0C") == 10184 and Dev.NpcID("Player-1-0ABC") == nil)

-- every dump runs and saves
for _, d in ipairs(Dev.DUMPS) do
    local e = Dev.RunDump(d.key)
    check("dump " .. d.key .. ": saved with lines", e and #e.lines >= 2, e and #e.lines)
    for _, l in ipairs(e and e.lines or {}) do
        if l:find("failed:", 1, true) then check("dump " .. d.key .. ": no part failed", false, l) break end
    end
end
local all = Dev.RunDump("all")
check("dump all", all and #all.lines > 20)
check("dumps kept to 40", (function() for _ = 1, 45 do Dev.RunDump("api") end return #MythicScoreboardDevDB.dumps == 40 end)())

-- the recorder
M.Fire("ENCOUNTER_START", 1084, "Onyxia", 9, 40)
M.RunTimers(2)
local log = MythicScoreboardDevDB.log
local found = false
for _, l in ipairs(log) do if l.line:find("ENCOUNTER_START", 1, true) and l.line:find("1084", 1, true) then found = true end end
check("recorder: encounter start with its ID", found)
M.Fire("CHAT_MSG_MONSTER_YELL", "Learn your place mortal!", "Onyxia")
check("recorder: a yell", log[#log].line:find("Learn your place", 1, true) ~= nil, log[#log].line)
slash("rec off")
local n = #log
M.Fire("CHAT_MSG_MONSTER_YELL", "quiet", "Onyxia")
check("recorder: off records nothing", #MythicScoreboardDevDB.log == n)
slash("rec on")

-- the group finder dump and checks, with a game list to read
C_LFGList = {
    GetAvailableCategories = function() return { 2 } end,
    GetLfgCategoryInfo = function(c) return { name = "Dungeons", categoryID = c } end,
    GetAvailableActivities = function() return { 1, 9101 } end,
    GetActivityInfoTable = function(id) return { fullName = id == 1 and "Deadmines" or "Stratholme (Main Gate)", mapID = 36 } end,
    GetPlaystyleString = function() return nil end,
    GetSearchResults = function() return 2, { 11, 12 } end,
    GetSearchResultInfo = function(id) return { activityIDs = { 1 }, leaderName = "Corvan", numMembers = id == 11 and 1 or 2,
        comment = "chill", age = 30, generalPlaystyle = 2 } end,
    GetSearchResultMemberCounts = function() return { TANK = 1, HEALER = 0, DAMAGER = 1, NOROLE = 0 } end,
    GetSearchResultPlayerInfo = function(_, i) return { name = "P" .. i, classFilename = "MAGE", level = 60,
        assignedRole = "DAMAGER", lfgRoles = { tank = true, healer = false, dps = true } } end,
    HasActiveEntryInfo = function() return false end,
}
local lfg = Dev.RunDump("lfg")
local text = table.concat(lfg.lines, "\n")
check("lfg dump: results, players and activities", text:find("result 12", 1, true) and text:find("lfgRoles", 1, true)
    and text:find("Stratholme (Main Gate)", 1, true), #lfg.lines)
if MS.FLAVOR == "forever" then
    local byName = {}
    for _, r in ipairs(Dev.RunChecks().results) do byName[r.name] = r end
    check("check: role fields named", byName["a player's role fields"].detail:find("lfgRoles", 1, true), byName["a player's role fields"].detail)
    check("check: activities named", byName["activities have full names"].status == "pass", byName["activities have full names"].detail)
end
C_LFGList = nil

-- the checks
local run = Dev.RunChecks()
check("checks: ran them all", run and #run.results == #Dev.CHECKS, run and #run.results)
for _, r in ipairs(run.results) do
    if r.detail:find("the check itself failed", 1, true) then check("check " .. r.name .. " ran", false, r.detail) end
end

-- find (achievements a slice a frame, then the rest)
Dev.Find("Onyxia")
M.RunTimers(60)
local last = MythicScoreboardDevDB.dumps[#MythicScoreboardDevDB.dumps]
check("find: saved", last and last.kind == "find", last and last.kind)

-- the window, every tab
slash("")
local f = rawget(_G, "MythicScoreboardDevFrame")
check("window: shown", f and f:IsShown())
for _, b in ipairs(f.tabs) do
    b:GetScript("OnClick")(b)
    check("window: tab " .. b.name, f.page == b.name)
end
f.tabs[3]:GetScript("OnClick")(f.tabs[3])
f.side.q:SetText("Onyxia")
f.side.q:GetScript("OnEnterPressed")(f.side.q)
check("search: finds across dumps", f.shown and f.shown:find("found for", 1, true) and not f.shown:find("^0 found"), f.shown and f.shown:sub(1, 60))
f.tabs[1]:GetScript("OnClick")(f.tabs[1])
for _ = 1, 3 do f.tabs[1]:GetScript("OnClick")(f.tabs[1]) end
slash("")
check("window: hides", not f:IsShown())

io.stdout:write(string.format("%s: %d passed, %d failed\n", arg[2], passes, fails))
os.exit(fails == 0 and 0 or 1)
