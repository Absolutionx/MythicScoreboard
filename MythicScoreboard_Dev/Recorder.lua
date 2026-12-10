-- The recorder: what the game tells addons as it happens, each line with
-- the time and the instance you were in. Boss fights (their encounter IDs,
-- the bosses' NPC IDs and health a second in), what bosses yell and emote,
-- loot, the group finder and invites, system messages (resets, the instance
-- limit), errors at the door, and any protected action the UI was blocked
-- from (taint). On by default; /msdev rec off stops it. The newest 4000
-- lines are kept.

local Dev = _G.MythicScoreboardDev
local G, Show = Dev.G, Dev.Show
local _fmt, _concat = string.format, table.concat

local EVENTS = {
    -- fights
    "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "INSTANCE_ENCOUNTER_ENGAGE_UNIT",
    -- what bosses say
    "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE", "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_WHISPER",
    "CHAT_MSG_RAID_BOSS_EMOTE", "CHAT_MSG_RAID_BOSS_WHISPER", "RAID_BOSS_EMOTE", "RAID_BOSS_WHISPER",
    -- where you are
    "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "UPDATE_INSTANCE_INFO",
    -- loot
    "LOOT_OPENED", "CHAT_MSG_LOOT", "CHAT_MSG_MONEY",
    -- the group finder, invites, the group
    "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED", "LFG_LIST_ACTIVE_ENTRY_UPDATE",
    "LFG_LIST_APPLICANT_LIST_UPDATED", "LFG_LIST_APPLICATION_STATUS_UPDATED", "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS",
    "LFG_LIST_ENTRY_EXPIRED_TIMEOUT", "PARTY_INVITE_REQUEST", "PARTY_LEADER_CHANGED", "GROUP_JOINED", "GROUP_LEFT",
    -- the game's own words: resets, the instance limit, being turned away
    "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE",
    -- taint
    "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "MACRO_ACTION_BLOCKED",
}
Dev.RECORDED_EVENTS = EVENTS

-- Where you are, for every line: the instance's name and ID (GetInstanceInfo's
-- 1st and 8th), or the zone.
local where = "?"
local function Where()
    local GI = G("GetInstanceInfo")
    if GI then
        local ok, name, kind, diff, _, _, _, _, id = pcall(GI)
        if ok and name ~= nil then
            if kind and kind ~= "none" and not Dev.IsSecret(kind) then
                return _fmt("%s #%s %s d%s", Show(name), Show(id), Show(kind), Show(diff))
            end
            local Z = G("GetRealZoneText")
            local okZ, z = false, nil
            if Z then okZ, z = pcall(Z) end
            return okZ and Show(z) or Show(name)
        end
    end
    return "?"
end

function Dev.Log(line)
    if not Dev.Loaded() then return end
    local db = Dev.DB()
    if not db.recording then return end
    local e = { t = time(), line = _fmt("%s  [%s]  %s", date("%H:%M:%S"), where, line) }
    local log = db.log
    log[#log + 1] = e
    -- (trimmed in one go a few hundred over, not a line at a time: taking the
    -- first of 4000 off moves all the rest, and in a fight that's every
    -- line)
    if #log > Dev.MAX_LOG + 400 then
        local keep, from = {}, #log - Dev.MAX_LOG + 1
        for i = from, #log do keep[#keep + 1] = log[i] end
        db.log = keep
    end
    if Dev.OnChanged then Dev.OnChanged("log") end
end

local function Args(...)
    local n = select("#", ...)
    local parts = {}
    for i = 1, n do parts[i] = Show((select(i, ...))) end
    return _concat(parts, ", ")
end

-- The bosses on the boss frames (and your target): NPC ID, name, health.
function Dev.BossLines(units)
    local out = {}
    local UE, UN, UG, UH, UHM = G("UnitExists"), G("UnitName"), G("UnitGUID"), G("UnitHealth"), G("UnitHealthMax")
    for _, u in ipairs(units or { "boss1", "boss2", "boss3", "boss4", "boss5", "target" }) do
        local okE, exists = pcall(UE, u)
        if okE and exists and not Dev.IsSecret(exists) then
            local _, name = pcall(UN, u)
            local _, guid = pcall(UG, u)
            local _, hp = pcall(UH, u)
            local _, max = pcall(UHM, u)
            out[#out + 1] = _fmt("%s: %s npc=%s guid=%s health=%s/%s", u, Show(name), Show(Dev.NpcID(guid)),
                Show(guid), Show(hp), Show(max))
        end
    end
    return out
end

local Handlers = {}

function Handlers.ENCOUNTER_START(...)
    Dev.Log("ENCOUNTER_START  id, name, difficulty, size = " .. Args(...))
    -- (the bosses are on their frames a moment after the pull)
    C_Timer.After(1, function()
        for _, l in ipairs(Dev.BossLines()) do Dev.Log("  " .. l) end
    end)
end

function Handlers.LOOT_OPENED()
    local N, L, I = G("GetNumLootItems"), G("GetLootSlotLink"), G("GetLootSlotInfo")
    local okN, n = pcall(N)
    Dev.Log("LOOT_OPENED  slots = " .. Show(okN and n or nil))
    for i = 1, (okN and type(n) == "number" and n or 0) do
        local _, link = pcall(L, i)
        local info = I and Dev.Returns(I, i) or ""
        Dev.Log(_fmt("  slot %d: %s  %s", i, Show(link), info))
    end
end

function Handlers.LFG_LIST_SEARCH_RESULTS_RECEIVED()
    local C = G("C_LFGList")
    local n = "?"
    if C and C.GetSearchResults then
        local ok, total, list = pcall(C.GetSearchResults)
        if ok then n = Show(total) .. " (" .. (type(list) == "table" and #list or 0) .. " in the list)" end
    end
    Dev.Log("LFG_LIST_SEARCH_RESULTS_RECEIVED  results = " .. n)
end

local function Refresh() where = Where() end
Handlers.PLAYER_ENTERING_WORLD = function(...)
    Refresh()
    Dev.Log("PLAYER_ENTERING_WORLD  login, reload = " .. Args(...))
end
Handlers.ZONE_CHANGED_NEW_AREA = function() Refresh(); Dev.Log("ZONE_CHANGED_NEW_AREA") end

local rec = CreateFrame("Frame")
Dev.registered, Dev.notRegistered = {}, {}
for _, ev in ipairs(EVENTS) do
    -- (an event a client doesn't have is refused: noted, not an error)
    if pcall(rec.RegisterEvent, rec, ev) then Dev.registered[#Dev.registered + 1] = ev
    else Dev.notRegistered[#Dev.notRegistered + 1] = ev end
end
-- The game's error line ("Spell is not ready yet", "Out of range") comes
-- many times a second in a fight: the same one again within 10 seconds is
-- counted, not written, and the count goes with the next one written.
local lastErr, lastErrAt, errRepeats = nil, 0, 0
function Handlers.UI_ERROR_MESSAGE(...)
    local text = Args(...)
    local now = GetTime()
    if text == lastErr and now - lastErrAt < 10 then errRepeats = errRepeats + 1; return end
    local more = errRepeats > 0 and _fmt("  (the one before, %d more times)", errRepeats) or ""
    lastErr, lastErrAt, errRepeats = text, now, 0
    Dev.Log("UI_ERROR_MESSAGE  " .. text .. more)
end

rec:SetScript("OnEvent", function(_, event, ...)
    local h = Handlers[event]
    if h then
        local ok, err = pcall(h, ...)
        if not ok then Dev.Log(event .. "  (the recorder's handler failed: " .. tostring(err) .. ")") end
    else
        Dev.Log(event .. "  " .. Args(...))
    end
end)
