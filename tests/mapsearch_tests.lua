-- usage: lua5.1 mapsearch_tests.lua DIR TOC   (the world map's search box; in combat the map waits)
table.unpack = table.unpack or unpack
local M = dofile("wowmock.lua")
M.LoadTOC(arg[1], arg[2])
local MS = rawget(_G, "MythicScoreboard")
local fails, passes = 0, 0
local function check(name, cond, detail)
    if cond then passes = passes + 1 else fails = fails + 1; io.stdout:write("FAIL ", name, "  ", tostring(detail or ""), "\n") end
end
if MS.FLAVOR ~= "forever" then
    io.stdout:write("retail: 0 passed, 0 failed (WoW Forever only)\n"); os.exit(0)
end

-- The mock's edit boxes lack a few calls the search box makes.
local RealCreate = CreateFrame
CreateFrame = function(kind, ...)
    local f = RealCreate(kind, ...)
    if kind == "EditBox" then
        local focus = false
        for _, m in ipairs({ "SetAutoFocus", "SetMaxLetters", "SetTextInsets", "SetTextColor", "HighlightText" }) do
            if not f[m] then f[m] = function() end end
        end
        f.HasFocus = function() return focus end
        f.SetFocus = function() focus = true end
        f.ClearFocus = function() focus = false end
        if not f.SetText then
            local t = ""
            f.SetText = function(_, v) t = v end
            f.GetText = function() return t end
        end
    end
    return f
end

-- A world map that notes what it was turned to.
local map = CreateFrame("Frame", "WorldMapFrame", UIParent)
map.ScrollContainer = CreateFrame("Frame", nil, map)
local turnedTo = {}
function map:SetMapID(id) turnedTo[#turnedTo + 1] = id end
function map:GetMapID() return 1414 end
WorldMapFrame = map
map:Show()
M.Fire("ADDON_LOADED", "MythicScoreboard"); M.RunTimers(2)
M.Fire("ADDON_LOADED", "Blizzard_WorldMap"); M.RunTimers(1)
local box = rawget(_G, "MythicScoreboardMapSearch")
check("search box built", box ~= nil)

local inCombat = false
InCombatLockdown = function() return inCombat end
local function search(text)
    box:SetText(text); box:Fire("OnTextChanged"); M.RunTimers(1)
end

-- The map is never turned from here (the game's own markers would set
-- themselves up under the addon's name and be refused later in combat): the
-- game's waypoint on the entrance, tracked, and chat says which zone.
local marked = {}
C_Map = C_Map or {}
C_Map.SetUserWaypoint = function(pt) marked[#marked + 1] = pt end
C_Map.CanSetUserWaypointOnMap = function() return true end
C_Map.GetMapInfo = C_Map.GetMapInfo or function(id) return { name = "Zone " .. id } end
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { uiMapID = m, x = x, y = y } end }
local tracked = false
C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) tracked = v end }
M.instance = { "Durotar", "none", 0, 0 }
local said0 = #M.printed
search("Ragefire")
box:Fire("OnEnterPressed"); M.RunTimers(1)
check("out of combat, in the world: not turned; the entrance marked, tracked", #turnedTo == 0 and #marked == 1
    and marked[1].uiMapID ~= nil and tracked, #turnedTo .. "/" .. #marked)
check("  chat says where", #M.printed > said0 and M.printed[#M.printed]:find("Ragefire", 1, true) ~= nil, M.printed[#M.printed])
inCombat = true
search("Wailing")
box:Fire("OnEnterPressed"); M.RunTimers(1)
check("in combat: not turned, marked", #turnedTo == 0 and #marked == 2, #turnedTo .. "/" .. #marked)
inCombat = false
M.Fire("PLAYER_REGEN_ENABLED"); M.RunTimers(1)
check("after the fight: not turned later either", #turnedTo == 0)
local ii = IsInInstance
IsInInstance = function() return true end
search("Ragefire")
box:Fire("OnEnterPressed"); M.RunTimers(1)
check("inside an instance: not turned, marked", #turnedTo == 0 and #marked == 3, #turnedTo .. "/" .. #marked)
IsInInstance = ii

local function errorsPrinted()
    for _, p in ipairs(M.printed) do if p:find("rror") then return p end end
end
check("no errors at all", not errorsPrinted(), errorsPrinted())
io.stdout:write(("%s: %d passed, %d failed\n"):format(MS.FLAVOR or "retail", passes, fails))
os.exit(fails == 0 and 0 or 1)
