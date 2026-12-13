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

-- A world map. The addon must never turn it itself (SetMapID from addon
-- code leaves the map tainted for the session); the game turns it, asked
-- through C_Map.OpenWorldMap.
local map = CreateFrame("Frame", "WorldMapFrame", UIParent)
map.ScrollContainer = CreateFrame("Frame", nil, map)
local turnedTo, opened = {}, {}
function map:SetMapID(id) turnedTo[#turnedTo + 1] = id end
function map:GetMapID() return rawget(map, "mapID") or 1414 end
WorldMapFrame = map
map:Show()
C_Map = C_Map or {}
C_Map.OpenWorldMap = function(id) opened[#opened + 1] = id; rawset(map, "mapID", id) end
local secure = true
issecurevariable = function() return secure end
M.Fire("ADDON_LOADED", "MythicScoreboard"); M.RunTimers(2)
M.Fire("ADDON_LOADED", "Blizzard_WorldMap"); M.RunTimers(1)
local box = rawget(_G, "MythicScoreboardMapSearch")
check("search box built", box ~= nil)

local inCombat = false
InCombatLockdown = function() return inCombat end
local function search(text)
    box:SetText(text); box:Fire("OnTextChanged"); M.RunTimers(1)
end

-- Out of combat: the game turns the map, asked to.
M.instance = { "Durotar", "none", 0, 0 }
search("Ragefire")
box:Fire("OnEnterPressed"); M.RunTimers(1)
check("out of combat: the game asked to open the map there", #opened == 1, #opened)
check("  never turned by the addon itself", #turnedTo == 0, #turnedTo)

-- In combat it isn't asked: the game's waypoint on the entrance instead.
local marked = {}
C_Map.SetUserWaypoint = function(pt) marked[#marked + 1] = pt end
C_Map.CanSetUserWaypointOnMap = function() return true end
C_Map.GetMapInfo = C_Map.GetMapInfo or function(id) return { name = "Zone " .. id } end
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { uiMapID = m, x = x, y = y } end }
local tracked = false
C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) tracked = v end }
local said0 = #M.printed
inCombat = true
search("Wailing")
box:Fire("OnEnterPressed"); M.RunTimers(1)
check("in combat: not opened; the entrance marked with the game's waypoint, tracked", #opened == 1 and #marked == 1
    and marked[1].uiMapID ~= nil and tracked, #opened .. "/" .. #marked)
check("  chat says where", #M.printed > said0 and M.printed[#M.printed]:find("Wailing", 1, true) ~= nil, M.printed[#M.printed])
inCombat = false
M.Fire("PLAYER_REGEN_ENABLED"); M.RunTimers(1)
check("after the fight: not opened later either", #opened == 1)
-- Inside an instance: the game's own map change taints nothing, so it's asked.
local ii = IsInInstance
IsInInstance = function() return true end
search("Wailing")
box:Fire("OnEnterPressed"); M.RunTimers(1)
check("inside an instance: opened by the game", #opened == 2 and #turnedTo == 0, #opened .. "/" .. #turnedTo)
IsInInstance = ii

local function errorsPrinted()
    for _, p in ipairs(M.printed) do if p:find("rror") then return p end end
end
check("no errors at all", not errorsPrinted(), errorsPrinted())

-- If the map ever comes out tainted, it's said once and the map isn't
-- asked again until a /reload: the waypoint instead.
secure = false
search("Ragefire")
box:Fire("OnEnterPressed"); M.RunTimers(1)
check("tainted: said so", errorsPrinted() ~= nil)
local n, m = #opened, #marked
search("Wailing")
box:Fire("OnEnterPressed"); M.RunTimers(1)
check("  then the waypoint, not the map", #opened == n and #marked == m + 1, #opened .. "/" .. #marked)
check("  and still never turned by the addon", #turnedTo == 0)
io.stdout:write(("%s: %d passed, %d failed\n"):format(MS.FLAVOR or "retail", passes, fails))
os.exit(fails == 0 and 0 or 1)
