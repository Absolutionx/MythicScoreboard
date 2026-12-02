-- Your loot in raids, for the Stats page's Loot tab. Raids aren't tracked as
-- runs yet, so only the gear that drops for you is kept: the raid, the boss
-- it came from (a kill in the two minutes before), and when (Archive.lua,
-- MS:AddRaidLoot). Anyone else's loot isn't kept here.

local MS = _G["MythicScoreboard"]
local Secret = MS.IsSecret

local BOSS_WINDOW = 120      -- seconds after a kill that loot is that boss's
local DEDUPE      = 15       -- the same drop from the game and from chat

-- The raid you're in: its name and size, or nil outside one.
local function RaidHere()
    if not GetInstanceInfo then return nil end
    local ok, name, kind, _, _, maxPlayers = pcall(GetInstanceInfo)
    if not ok or kind ~= "raid" or type(name) ~= "string" or Secret(name) then return nil end
    return name, tonumber(maxPlayers)
end
MS._RaidHere = RaidHere                      -- for tests

local lastKill, lastKillAt
local function Killed(name)
    if type(name) ~= "string" or Secret(name) or name == "" or not RaidHere() then return end
    lastKill, lastKillAt = name, GetTime()
end
MS:On("ENCOUNTER_END", function(_, _, name, _, _, success)
    if success == 1 then Killed(name) end
end)
MS:On("BOSS_KILL", function(_, _, name) Killed(name) end)

local function Short(name) return type(name) == "string" and (name:match("^([^%-]+)") or name) or nil end

local recent = {}
local function Got(who, link)
    if type(who) ~= "string" or type(link) ~= "string" or Secret(who) or Secret(link) then return end
    local raid, size = RaidHere()
    if not raid then return end
    local me = MS:UnitPlayerName("player")
    if not me or Short(who) ~= Short(me) then return end       -- yours only
    local istr = MS._LootItemStringOf(link)
    if not istr or not MS._LootIsGear(link) then return end
    local q = MS._LootQuality(link)
    if q and q < 2 then return end
    local id = istr:match("^item:(%d+)") or istr
    local now = GetTime()
    if recent[id] and now - recent[id] < DEDUPE then return end
    recent[id] = now
    local boss = lastKillAt and now - lastKillAt <= BOSS_WINDOW and lastKill or nil
    if MS:AddRaidLoot(raid, size, link, q, boss) then MS:Changed("loot") end
end
MS._RaidLootGot = Got                        -- for tests

MS:On("CHAT_MSG_LOOT", function(_, text)
    if not RaidHere() then return end
    -- (yours only: everyone's lines come in a raid, read no further)
    local item = MS:_ParseOwnLoot(text)
    if item then Got(MS:UnitPlayerName("player"), item) end
end)
MS:On("ENCOUNTER_LOOT_RECEIVED", function(_, _, _, link, _, who)
    if RaidHere() then Got(who, link) end
end)
