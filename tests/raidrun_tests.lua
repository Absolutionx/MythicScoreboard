-- usage: lua5.1 raidrun_tests.lua DIR TOC   (WoW Forever: real raids recorded and shown)
table.unpack = table.unpack or unpack
local M = dofile("wowmock.lua")
M.startOnPull = true                       -- (the setting's default, as players get it)
GetItemInfoInstant = function(link)
    local id = tonumber(tostring(link):match("item:(%d+)"))
    if not id then return nil end
    return id, nil, nil, "INVTYPE_2HWEAPON", nil, 2
end
M.LoadTOC(arg[1], arg[2])
local MS = rawget(_G, "MythicScoreboard")
local UI = MS.UI
local fails, passes = 0, 0
local function check(name, cond, detail)
    if cond then passes = passes + 1 else fails = fails + 1; io.stdout:write("FAIL ", name, "  ", tostring(detail or ""), "\n") end
end
if MS.FLAVOR ~= "forever" then
    io.stdout:write("raidrun_tests: 0 passed, 0 failed (retail: no raid tracking)\n")
    os.exit(0)
end
local clock = 1800000000
time = function() return clock end
local function wait(s) clock = clock + s; M.Advance(s) end

M.instance = { "Orgrimmar", "none", 0 }
M.Fire("ADDON_LOADED", "MythicScoreboard"); M.RunTimers(2)

-- The damage meter: each player's damage (and heals) as the game has it.
local GUID = { Jay = "Player-1-AAA", Akasha = "Player-1-BBB", Girthy = "Player-1-CCC", Skip = "Player-1-DDD", Hizazi = "Player-1-EEE" }
-- (ct: the meter's time in combat, which its per second figures are over;
-- the session's duration is its time since it started, all the walking too)
local meterCt = 100
local function Meter(dmg, heal, ct)
    meterCt = ct or meterCt
    local function S(t)
        local list = {}
        for n, v in pairs(t) do
            list[#list + 1] = { name = n, sourceGUID = GUID[n], totalAmount = v, amountPerSecond = v / meterCt }
        end
        return { duration = 100, combatSources = list }
    end
    M.meter[0], M.meter[2] = S(dmg), S(heal or {})
end
-- Before the raid, the meter already has some (open world): not the raid's.
Meter({ Jay = 1000, Akasha = 2000 })

-- Walking in, by the entrance in Mount Hyjal.
MS.ForeverDoorJustUsed = function() return { map = 2500, x = 0.70, y = 0.62 } end
M.instance = { "Barrow Deeps", "raid", 14 }
M.Fire("PLAYER_ENTERING_WORLD"); wait(2)
local run = MS:CurrentRaid()
check("in Barrow Deeps: a run", run and run.name == "Barrow Deeps" and run.raid == "barrow" and run.size == 10, run and run.name)
check("its eight bosses, the last three behind the door", run and run.bosses == 8 and run.bossNames[5] == "Amethrax"
    and run.bossNames[8] == "Sonya Darkhallow")
-- Cleared: all eight down, or the five before the door with none behind it
-- fought.
do
    local function R(kills, fought)
        local r = { raid = "barrow", bossNames = run.bossNames, pulls = {} }
        for _, n in ipairs(kills) do r.pulls[#r.pulls + 1] = { name = n, kill = true } end
        for _, n in ipairs(fought or {}) do r.pulls[#r.pulls + 1] = { name = n } end
        return r
    end
    local five = { "Chillhowl", "Elder Tangleclaw", "Khalith the Dreadspinner", "Well of Sorrow", "Amethrax" }
    check("cleared: the five before the door", MS._RaidCleared(R(five)) == true)
    check("not cleared: four of them", MS._RaidCleared(R({ "Chillhowl", "Elder Tangleclaw", "Well of Sorrow", "Amethrax" })) == false)
    check("not cleared: the five, and one behind the door fought", MS._RaidCleared(R(five, { "Del'lynar Songwood" })) == false)
end
check("everyone in it", run and #run.players == 5, run and #run.players)
local function P(n) for _, p in ipairs(run.players) do if p.name:match("^" .. n) then return p end end end
check("roles: the tank and healer the game knows; a mage is damage", P("Girthy").role == "TANK"
    and P("Skip").role == "HEALER" and P("Akasha").role == "DAMAGER")
check("you", P("Jay").me == true)
check("the entrance learned", #MS:RaidDoors() == 1 and MS:RaidDoors()[1].raid == "barrow" and MS:RaidDoors()[1].map == 2500)

-- The meter: only what's after the raid began counts.
wait(6)
check("the meter's earlier numbers left out", P("Jay").damage == 0 and P("Akasha").damage == 0, P("Jay").damage)
local v0 = UI.RaidView(run)
Meter({ Jay = 6000, Akasha = 4000 }, { Skip = 9000 })
wait(6)
check("new numbers: the view drawn again with them (no /reload)", UI.RaidView(run) ~= v0)
-- Rates over the time in combat (the meter's), not the whole night.
Meter({ Jay = 6000, Akasha = 4000 }, { Skip = 9000 }, 130)
wait(60)
check("time in combat: the meter's 30 s, not the minute walked", run.inCombat == 30, run.inCombat)
local vc = UI.RaidView(run)
check("the view carries it", vc.combat == 30)
check("per second: the meter's own where it's all the raid's (as dungeons)", P("Skip").healingPS and math.abs(P("Skip").healingPS - 9000 / 130) < 0.01, P("Skip").healingPS)
check("per second: worked out where the meter had some from before", P("Jay").damagePS == nil)
check("then the raid's own", P("Jay").damage == 5000 and P("Akasha").damage == 2000 and P("Skip").healing == 9000, P("Jay").damage)

-- Before the first pull: the clock held, and a death not counted.
check("before the first pull: the clock waits at 0", run.waiting and run.time == 0, run.time)
check("  its time 0, and the in-run frame's clock not counting up on its own", MS.RaidElapsed(run) == 0
    and UI.RaidView(run).frame.at == nil)
M.dead.party2 = true; wait(1)
check("a death before the first pull: not counted", (P("Skip").deaths or 0) == 0)
M.dead.party2 = nil; wait(1)
-- A wipe on Chillhowl (a death in it, the boss at 40%), then the kill.
M.Fire("ENCOUNTER_START", 3491, "Chillhowl", 14, 10)
check("the pull: the clock starts", not run.waiting)
wait(3)
check("and runs", run.time >= 3, run.time)
-- (someone in the group out in the world: their death isn't the raid's)
local idw = MS.InDungeonWithMe
MS.InDungeonWithMe = function(_, u) return u ~= "party3" end
M.dead.party3 = true; wait(1)
check("a death outside the raid: not counted", (P("Hizazi").deaths or 0) == 0)
M.dead.party3 = nil; MS.InDungeonWithMe = idw; wait(1)
M.dead.party1 = true; wait(1)
check("a death counted", P("Akasha").deaths == 1 and #P("Akasha").deathLog == 1)
run._pct = 40
Meter({ Jay = 9000, Akasha = 5000 }, { Skip = 12000 })
M.Fire("ENCOUNTER_END", 3491, "Chillhowl", 14, 10, 0)
check("the wipe", run.wipes == 1 and #run.pulls == 1 and not run.pulls[1].kill and run.pulls[1].at == 40)
check("that fight's own numbers", run.pulls[1].stats[P("Jay").name][1] == 3000, run.pulls[1].stats[P("Jay").name] and run.pulls[1].stats[P("Jay").name][1])
M.dead.party1 = nil
wait(30)
M.Fire("ENCOUNTER_START", 3491, "Chillhowl", 14, 10)
wait(40)
M.Fire("ENCOUNTER_END", 3491, "Chillhowl", 14, 10, 1)
check("the kill", run.killed == 1 and run.pulls[2].kill and run.pulls[2].pull == 2)
-- Loot, someone else's: the boss just killed. (The game's loot event; chat
-- lines are read the same way, but the test's own "you receive" line is
-- everyone's line here.)
M.Fire("ENCOUNTER_LOOT_RECEIVED", 3491, 290001, "|cnIQ4:|Hitem:290001::::::::60:::::|h[Chillhowl's Fang]|h|r", 1, "Akasha", "MAGE")
check("everyone's loot, with its boss", #run.loot == 1 and run.loot[1].boss == "Chillhowl" and run.loot[1].who:match("^Akasha"),
    run.loot[1] and run.loot[1].who)
-- Not gear, but kept from blue up (Onyxia's head, a bag); a white trade good isn't.
M.Fire("ENCOUNTER_LOOT_RECEIVED", 3491, 290002, "|cnIQ4:|Hitem:290002::::::::60:::::|h[Head of Chillhowl]|h|r", 1, "Akasha", "MAGE")
M.Fire("ENCOUNTER_LOOT_RECEIVED", 3491, 290003, "|cnIQ1:|Hitem:290003::::::::60:::::|h[Frosty Pelt]|h|r", 1, "Akasha", "MAGE")
check("the head kept, the pelt not", #run.loot == 2 and run.loot[2].link:match("Head of Chillhowl") ~= nil, #run.loot .. " " .. tostring(run.loot[2] and run.loot[2].link))
table.remove(run.loot, 2)
-- An encounter the list has no ID for: learned by its name.
M.Fire("ENCOUNTER_START", 3999, "Elder Tangleclaw", 14, 10)
M.Fire("ENCOUNTER_END", 3999, "Elder Tangleclaw", 14, 10, 1)
check("an unknown encounter ID learned", MythicScoreboardAccountDB.raidEncounters[3999] == "Elder Tangleclaw" and run.killed == 2)

-- The views: the raid window and the in-run frame.
local v = UI.RaidView(run)
check("the view: kills and wipes", v.killed == 2 and v.wipes == 1 and #v.pulls == 3 and v.pulls[2].t ~= nil)
check("the view: players copied (its numbers aren't saved)", v.players[1] ~= run.players[1])
check("the view: the item", v.loot[1].name == "Chillhowl's Fang")
check("the in-run frame: between pulls, the last kill", v.frame.mode == "rest" and v.frame.lastKill ~= nil)
check("the in-run frame: kills listed first, with times", v.frame.list[1].t ~= nil and v.frame.list[3].t == nil)
MS:OpenBoard()
local win = UI.RaidWindowShown()
check("/sb in the raid: this raid's window", win and win.run.run == run, win and win.run.name)
check("not a sample: no work-in-progress tag", win and not win.wipNote:IsShown())
-- A fight on: the in-run frame says so.
M.Fire("ENCOUNTER_START", 3489, "Khalith the Dreadspinner", 14, 10)
v = UI.RaidView(run)
check("the in-run frame: a fight", v.frame.mode == "fight" and v.frame.fightPull == 1
    and run.bossNames[v.frame.fightBoss] == "Khalith the Dreadspinner")
UI._RaidLiveRefresh()
local fr = UI.RaidFrames["raid:" .. run.id]
check("the in-run frame built, showing the fight", fr and fr:IsShown() and fr.healthBar ~= nil)
M.Fire("ENCOUNTER_END", 3489, "Khalith the Dreadspinner", 14, 10, 0)
win:Hide()
UI._RaidLiveRefresh()
fr = UI.RaidFrames["raid:" .. run.id]
check("window closed in the raid: the in-run frame stays, on its own", fr and fr:IsShown())

-- Leaving, and coming back the same night: the same run.
local vLive = UI.RaidView(run)                -- (made while it's going)
wait(200)
M.instance = { "Winterspring", "none", 0 }
M.Fire("PLAYER_ENTERING_WORLD"); wait(5)
check("left: not recorded any more, kept", MS:CurrentRaid() == nil and not run.live and MS:RaidRuns()[1] == run)
local vLeft = UI.RaidView(run)
check("left: the window's time is the run's, not from when its view was made", vLeft ~= vLive and vLeft.time == run.time,
    tostring(vLeft.time) .. " vs " .. tostring(run.time))
UI._RaidLiveRefresh()
check("left: the in-run frame put away", not (UI.RaidFrames["raid:" .. run.id] and UI.RaidFrames["raid:" .. run.id]:IsShown()))
M.instance = { "Barrow Deeps", "raid", 14 }
M.Fire("PLAYER_ENTERING_WORLD"); wait(5)
check("back the same night: the same run", MS:CurrentRaid() == run and #MS:RaidRuns() == 1)
-- A /reload in a fight: the pull isn't left open for ever.
M.Fire("ENCOUNTER_START", 3484, "Amethrax", 14, 10)
local open = run.pulls[#run.pulls]
M.instance = { "Winterspring", "none", 0 }
MS:CheckRaid()                               -- (out: the fight ends with it)
check("left in a fight: that pull closed", open.e ~= nil and not open.kill)
open.e = nil                                 -- (as a /reload in it would leave it)
M.instance = { "Barrow Deeps", "raid", 14 }
local wipes0 = run.wipes
MS:CheckRaid()
check("back, the fight over: closed as a wipe", open.e ~= nil and run.wipes == wipes0 + 1)
-- The history: real raids now, not the samples.
local hist = UI.RaidHistory()
check("history: your raids", #hist == 1 and hist[1].run == run)

-- Another raid: a new run.
M.instance = { "Hyjal Summit", "raid", 15 }
M.Fire("PLAYER_ENTERING_WORLD"); wait(5)
check("Hyjal Summit: its own run", MS:CurrentRaid() ~= run and MS:CurrentRaid().raid == "hyjal" and #MS:RaidRuns() == 2)

-- Onyxia's Lair: the Drakefire Amulet.
local have = 0
GetItemCount = function(id) return id == 16309 and have or 0 end
check("Onyxia: not attuned", MS:RaidAttuned("onyxia") == false and MS:RaidAttuned("barrow") == nil)
check("the group finder: an Onyxia group says what you need", MS:RaidKeyFor("Onyxia's Lair") == "onyxia")
have = 1
check("Onyxia: attuned", MS:RaidAttuned("onyxia") == true)
-- Before you go: the map's marker and the Raids button say so.
local got = {}
local add0, dbl0 = GameTooltip.AddLine, GameTooltip.AddDoubleLine
GameTooltip.AddLine = function(_, t) got[#got + 1] = tostring(t) end
GameTooltip.AddDoubleLine = function(_, a, b) got[#got + 1] = tostring(a) .. "=" .. tostring(b) end
MS:AddRaidAttunementLine("onyxia")
local lines = table.concat(got, "|")
check("a tooltip line: you carry the amulet", lines:find("You carry Drakefire Amulet", 1, true), lines)
got = {}
UI.RaidsSummary()
lines = table.concat(got, "|")
check("the raids this week, and Onyxia's amulet", lines:find("Barrow Deeps", 1, true) and lines:find("Not saved", 1, true)
    and lines:find("Drakefire", 1, true), lines)
GameTooltip.AddLine, GameTooltip.AddDoubleLine = add0, dbl0

-- Lockouts: the raids you're saved to.
GetNumSavedInstances = function() return 1 end
GetSavedInstanceInfo = function() return "Barrow Deeps", 1, 3 * 86400, 14, true, false, 0, true, 10, "Normal", 8, 2 end
GetSavedInstanceEncounterInfo = function(_, j) return "Boss " .. j, nil, j <= 2 end
M.Fire("UPDATE_INSTANCE_INFO")
local lock = MS:RaidLockout("barrow")
check("saved to Barrow Deeps: 2 of 8, resets in 3 days", lock and lock.killed == 2 and lock.total == 8 and lock.reset > 2 * 86400)
check("not saved to Hyjal", MS:RaidLockout("hyjal") == nil)

-- The map: Onyxia's Lair, and the learned entrance, marked as raids.
local pins = MS:EntrancePins(1445)
local ony
for _, pin in ipairs(pins) do if pin.raid then ony = pin end end
check("Onyxia's Lair on Dustwallow Marsh's map, a raid", ony and ony.dungeons[1].name == "Onyxia's Lair")
local learned
for _, pin in ipairs(MS:EntrancePins(2500)) do if pin.raid then learned = pin end end
check("the learned entrance on its map", learned and learned.dungeons[1].name == "Barrow Deeps")

-- The map's search finds raids too: Onyxia's Lair by name or "ony", and an
-- entrance learned.
local h = MS:MapSearch("onyxia")[1]
check("search: Onyxia's Lair", h and h.name == "Onyxia's Lair" and h.raid and h.size == 40 and h.map == 1445, h and h.name)
check("search: ony", MS:MapSearch("ony")[1] and MS:MapSearch("ony")[1].name == "Onyxia's Lair")
local bd = MS:MapSearch("barrow")[1]
check("search: Barrow Deeps", bd and bd.name == "Barrow Deeps", bd and bd.name)
-- Three entrances (and one learned): a row each, its zone named, nearest first.
local gmi0 = C_Map.GetMapInfo
C_Map.GetMapInfo = function(id) return ({ [2482] = { name = "Mount Hyjal" }, [1452] = { name = "Winterspring" },
    [1447] = { name = "Azshara" }, [2500] = { name = "Testland" } })[id] end
local maps, inside = {}, nil
for _, hit in ipairs(MS:MapSearch("barrow")) do
    if hit.name == "Barrow Deeps" then maps[hit.map] = hit; if hit.inside then inside = hit end end
end
check("search: every Barrow Deeps entrance a row", maps[2482] and maps[1452] and maps[1447] and maps[2500])
check("search: each says where", maps[2482].where ~= nil and maps[1452].where ~= nil)
check("search: the one in a dungeon says so", inside and inside.inside == "Blackmaw Hold" and inside.where:find("Blackmaw Hold", 1, true), inside and inside.where)
local bw = MS:MapSearch("barrow winter")[1]
check("search: barrow winter, the Winterspring one", bw and bw.map == 1452, bw and bw.map)
local hs = MS:MapSearch("hyjal summit")[1]
check("search: one entrance, no zone after it", hs and hs.name == "Hyjal Summit" and hs.where == nil, hs and hs.where)
C_Map.GetMapInfo = gmi0
-- Blackmaw Hold's marker carries the raid, its entrance inside.
local bh
for _, pin in ipairs(MS:EntrancePins(1447)) do
    for _, d in ipairs(pin.dungeons) do if d.inside then bh = pin end end
end
local lines = bh and MS:EntrancePinLines(bh) or {}
check("Blackmaw Hold's marker: the raid inside", bh and bh.dungeons[1].name == "Blackmaw Hold" and lines[2] and lines[2][1] == "Barrow Deeps"
    and lines[2][2]:find("entrance inside", 1, true), lines[2] and lines[2][2])
local own = 0
for _, pin in ipairs(MS:EntrancePins(1447)) do if pin.raid then own = own + 1 end end
check("Blackmaw Hold: no raid marker of its own", own == 0, own)

-- Settings: raids not recorded; the raid in-run frame off.
M.instance = { "Barrow Deeps", "raid", 14 }
MS:CheckRaid()
check("recording: on by default", MS:CurrentRaid() ~= nil)
MS:SetRaidTracking(false)
check("Record raids off: stops at once", MS:CurrentRaid() == nil)
M.Fire("PLAYER_ENTERING_WORLD"); wait(5)
check("Record raids off: nothing recorded going in", MS:CurrentRaid() == nil)
MS:SetRaidTracking(true)
check("on again: recording", MS:CurrentRaid() ~= nil)
UI._RaidLiveRefresh()
local key = "raid:" .. MS:CurrentRaid().id
check("the raid in-run frame shows", UI.RaidFrames[key] and UI.RaidFrames[key]:IsShown())
MS:SetCompactScale(1.3); UI._RaidLiveRefresh()
check("at the in-run frame's size", math.abs(UI.RaidFrames[key]:GetScale() - 1.3) < 0.01, UI.RaidFrames[key]:GetScale())
MS:SetRaidFrame(false); UI._RaidLiveRefresh()
check("Raid in-run frame off: hidden", not UI.RaidFrames[key]:IsShown())
MS:SetRaidFrame(true)

-- Raids to keep: fewer, the oldest go (the one you're in stays).
local n0 = #MS:RaidRuns()
check("two raids kept so far", n0 == 2, n0)
MS:SetRaidHistoryLimit(1)
check("Raids to keep 1: the oldest gone, yours kept", #MS:RaidRuns() == 1 and MS:RaidRuns()[1] == MS:CurrentRaid())
MS:SetRaidHistoryLimit(20)

-- Onyxia: her phases, by her health; her pulls listed (a raid of one boss).
local hp = 100
M.roster.boss1 = { name = "Onyxia", guid = "Creature-0-1-249-1-10184-AAAA", npc = true, hostile = true }
local uh0, uhm0 = rawget(_G, "UnitHealth"), rawget(_G, "UnitHealthMax")
rawset(_G, "UnitHealth", function(u) if u == "boss1" then return hp end return uh0 and uh0(u) or 100 end)
rawset(_G, "UnitHealthMax", function(u) if u == "boss1" then return 100 end return uhm0 and uhm0(u) or 100 end)
M.instance = { "Onyxia's Lair", "raid", 14, 249 }
M.Fire("PLAYER_ENTERING_WORLD"); wait(5)
local ony = MS:CurrentRaid()
check("Onyxia's Lair: a run", ony and ony.raid == "onyxia")
M.Fire("ENCOUNTER_START", 1084, "Onyxia", 14, 40)
wait(20)
M.Fire("CHAT_MSG_MONSTER_YELL", "This meaningless exertion bores me. I'll incinerate you all from above!", "Onyxia")
check("phase 2 by her yell (her health still 100%)", ony.pulls[1].phase == 2 and ony.pulls[1].phaseAt[2] == 20, ony.pulls[1].phaseAt and ony.pulls[1].phaseAt[2])
hp = 60; wait(2)
check("phase 2 at 65%", ony.pulls[1].phase == 2 and ony.pulls[1].phaseAt[2] ~= nil)
local ov = UI.RaidView(ony)
check("the in-run frame: phases, phase 2, the next at 40%", ov.frame.mode == "phases" and ov.frame.phase == 2
    and ov.frame.nextPhaseAt == 40 and ov.frame.phases[1] ~= nil, ov.frame.mode)
check("her pulls listed, not bosses", ov.frame.tries and ov.frame.tries[1].fighting and not ov.frame.list)
UI._RaidLiveRefresh()
check("the frame drawn in phases", UI.RaidFrames["raid:" .. ony.id] and UI.RaidFrames["raid:" .. ony.id]:IsShown())
hp = 1; wait(1)
check("phase 3 (one shot down to 1)", ony.pulls[1].phase == 3)
M.Fire("ENCOUNTER_END", 1084, "Onyxia", 14, 40, 1)
ov = UI.RaidView(ony)
check("the kill in her pulls", ov.frame.tries[1].kill == true)
-- A /reload in her lair after the kill: the same run, not a new one.
M.instance = { "Winterspring", "none", 0 }; MS:CheckRaid()
M.instance = { "Onyxia's Lair", "raid", 14, 249 }
local n0 = #MS:RaidRuns()
M.Fire("PLAYER_ENTERING_WORLD"); wait(5)
check("cleared, a /reload inside: the same run", MS:CurrentRaid() == ony and #MS:RaidRuns() == n0)
-- Her health and her yells' words hidden (Forever): yells counted for the
-- pull and phase 2 only, and none taken for phase 2 in the pull's first 40
-- seconds (more said in phase 1 flipped it early); in the air she yells
-- again and again, so more yells don't make phase 3.
local S = { __secret = true }
rawset(_G, "UnitHealth", function(u) if u == "boss1" then return S end return 100 end)
M.Fire("ENCOUNTER_START", 1084, "Onyxia", 14, 40)
local yp = ony.pulls[#ony.pulls]
M.Fire("CHAT_MSG_MONSTER_YELL", S, S); wait(1)
check("hidden yell 1 (the pull): phase 1", yp.phase == 1)
wait(10); M.Fire("CHAT_MSG_MONSTER_YELL", S, S)
check("hidden yell 2, 11 seconds in: still phase 1", yp.phase == 1)
wait(5); M.Fire("CHAT_MSG_MONSTER_YELL", "Feed, my children!", "Onyxian Warder")
check("someone else's yell: not hers, still phase 1", yp.phase == 1)
wait(30); M.Fire("CHAT_MSG_MONSTER_YELL", S, S)
check("a hidden yell past 40 seconds: phase 2", yp.phase == 2 and yp.phaseAt[2] ~= nil)
wait(10); M.Fire("CHAT_MSG_MONSTER_YELL", S, S); M.Fire("CHAT_MSG_MONSTER_YELL", S, S)
check("more hidden yells in the air: still phase 2", yp.phase == 2)
check("what she said, noted on the pull", #(yp.signs or {}) == 6 and yp.signs[3].from == "Onyxian Warder", #(yp.signs or {}))
M.Fire("ENCOUNTER_END", 1084, "Onyxia", 14, 40, 0)
-- Deep Breath (an emote, only in the air): phase 2 even with no yell counted.
M.Fire("ENCOUNTER_START", 1084, "Onyxia", 14, 40)
local ep = ony.pulls[#ony.pulls]
wait(5); M.Fire("CHAT_MSG_MONSTER_EMOTE", S, S)
check("an emote 5 seconds in: still phase 1", ep.phase == 1)
wait(40); M.Fire("CHAT_MSG_MONSTER_EMOTE", S, S)
check("her emote past 40 seconds: phase 2", ep.phase == 2)
M.Fire("ENCOUNTER_END", 1084, "Onyxia", 14, 40, 0)
-- Her landing, by how long her cast takes (what it is hidden): in the air,
-- a boss cast of 1 to 1.85 seconds is phase 3 from its end. One cast on
-- several units at once (her as targeted, as boss1) is one cast.
M.roster.boss1.level = -1
M.roster.target = M.roster.boss1
M.Fire("ENCOUNTER_START", 1084, "Onyxia", 14, 40)
local cp = ony.pulls[#ony.pulls]
wait(5)
M.Fire("UNIT_SPELLCAST_START", "boss1", S, S, 101); M.Advance(1.4)
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "boss1", S, S, 101)
check("a 1.4 s cast on the ground: still phase 1", cp.phase == 1)
wait(40); M.Fire("CHAT_MSG_MONSTER_EMOTE", S, S)
check("in the air (her emote): phase 2", cp.phase == 2)
M.Fire("UNIT_SPELLCAST_START", "boss1", S, S, 102); M.Advance(3)
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "boss1", S, S, 102)
check("a 3 s cast in the air (a breath): still phase 2", cp.phase == 2)
M.Fire("UNIT_SPELLCAST_START", "boss1", S, S, 103); M.Advance(0.2)
M.Fire("UNIT_SPELLCAST_START", "target", S, S, 104); M.Advance(1.2)
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "target", S, S, 104)
check("the same cast on two units, 1.4 s: phase 3, she's landed", cp.phase == 3 and cp.phaseAt[3] ~= nil)
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "boss1", S, S, 103)
check("  counted once", cp.phase == 3)
M.Fire("ENCOUNTER_END", 1084, "Onyxia", 14, 40, 0)
M.roster.target = nil
-- Feared (her Bellowing Roar comes only once she's landed): phase 3, by the
-- game's "while fleeing" error as you try to act; not in the first moments.
rawset(_G, "SPELL_FAILED_FLEEING", "Can't do that while fleeing")
M.Fire("ENCOUNTER_START", 1084, "Onyxia", 14, 40)
local fp = ony.pulls[#ony.pulls]
wait(5); M.Fire("UI_ERROR_MESSAGE", 57, "Can't do that while fleeing")
check("feared 5 seconds in: still phase 1", fp.phase == 1)
wait(60); M.Fire("UI_ERROR_MESSAGE", 61, "Spell is not ready yet.")
check("another error: still phase 1", fp.phase == 1)
M.Fire("UI_ERROR_MESSAGE", 57, "Can't do that while fleeing")
check("feared past 40 seconds: phase 3", fp.phase == 3)
M.Fire("ENCOUNTER_END", 1084, "Onyxia", 14, 40, 0)
M.roster.boss1.level = nil
-- In a raid, someone out in the world with no map (as inside Forever's
-- instances): the roster's zone says they aren't in here with you.
do
    local cm, gri = C_Map, rawget(_G, "GetRaidRosterInfo")
    C_Map = { GetBestMapForUnit = function() return nil end }
    rawset(_G, "GetRaidRosterInfo", function(n)
        return "R" .. n, 0, 1, 60, "Mage", "MAGE", n == 3 and "Winterspring" or "Onyxia's Lair"
    end)
    check("a raider in Winterspring: not in here with you", MS:InDungeonWithMe("raid3") == false)
    check("a raider in the lair: with you", MS:InDungeonWithMe("raid4") == true)
    C_Map = cm; rawset(_G, "GetRaidRosterInfo", gri)
end
rawset(_G, "UnitHealth", function(u) if u == "boss1" then return hp end return uh0 and uh0(u) or 100 end)
-- A player with more than three items: the rest on hovering "+N".
for i = 1, 4 do table.insert(ony.loot, { link = "|cnIQ4:|Hitem:29000" .. i .. "::::::::60:::::|h[Scale " .. i .. "]|h|r", who = ony.players[1].name, t = 1 }) end
UI.OpenRaidWindow(UI.RaidView(ony), true)
local hitRow
local ww = UI.RaidWindowShown()
local function FindHit(fr)
    if fr.lootMoreHit then hitRow = fr; return end
    for _, c in ipairs({ fr:GetChildren() }) do if not hitRow then FindHit(c) end end
end
FindHit(ww)
local lines = {}
local add = GameTooltip.AddDoubleLine
GameTooltip.AddDoubleLine = function(_, l) lines[#lines + 1] = l end
if hitRow then hitRow.lootMoreHit:GetScript("OnEnter")(hitRow.lootMoreHit) end
GameTooltip.AddDoubleLine = add
check("hovering +1: the item not shown", hitRow ~= nil and #lines == 1 and lines[1]:find("Scale 4", 1, true) ~= nil, #lines)
for _ = 1, 4 do table.remove(ony.loot) end

-- The in-run frame dragged: where it's put is kept (a /reload too).
local of = UI.RaidFrames["raid:" .. ony.id]
of:GetScript("OnDragStop")(of)
local pos = MS:GetSetting("raidFramePos")
check("the in-run frame's place saved", type(pos) == "table" and pos[1] ~= nil)
MS:SetSetting("raidFramePos", nil)

-- Deleting from the history: the X, twice.
UI.OpenRaidWindow(UI.RaidView(ony), true)
local w = UI.RaidWindowShown()
local function Click(b) b:GetScript("OnClick")(b) end
Click(w.historyButton)
local d = w.history
local runsBefore = #MS:RaidRuns()
local xrow
for _, row in ipairs(d.rows) do if row.raid.run == ony then xrow = row end end
local del
for _, c in ipairs({ xrow:GetChildren() }) do del = c end
check("the X on a recorded raid", del ~= nil and d.clearRow ~= nil)
Click(del)
check("one click: not yet", #MS:RaidRuns() == runsBefore)
Click(del)
check("two: gone from history", #MS:RaidRuns() == runsBefore - 1 and MS:CurrentRaid() == nil)
M.Fire("PLAYER_ENTERING_WORLD"); wait(5)
check("deleted while in it: not recorded again until you leave", MS:CurrentRaid() == nil and #MS:RaidRuns() == runsBefore - 1)
M.instance = { "Winterspring", "none", 0 }; MS:CheckRaid()
M.instance = { "Onyxia's Lair", "raid", 14, 249 }; MS:CheckRaid()
check("back in after leaving: recorded again", MS:CurrentRaid() ~= nil)
w = UI.RaidWindowShown()
Click(w.historyButton)
Click(w.history.clearRow); Click(w.history.clearRow)
check("clear all history (the raid going on kept)", #MS:RaidRuns() == 1 and MS:RaidRuns()[1] == MS:CurrentRaid())
M.instance = { "Winterspring", "none", 0 }; MS:CheckRaid()
rawset(_G, "UnitHealth", uh0); rawset(_G, "UnitHealthMax", uhm0)
M.roster.boss1 = nil

-- Someone joining before the game has their name ("Unknown"): not written
-- down as "Unknown", and added by name once it's loaded.
do
    M.instance = { "Onyxia's Lair", "raid", 14, 249 }
    M.Fire("PLAYER_ENTERING_WORLD"); wait(2)
    local cur = MS:CurrentRaid()
    if cur then
        local was = M.roster.party3
        M.roster.party3 = { name = "Unknown", guid = "Player-1-FFF", class = "PRIEST", level = 60 }
        M.Fire("GROUP_ROSTER_UPDATE"); wait(1)
        local unknown, newbie = false, nil
        for _, p in ipairs(cur.players) do if p.name == "Unknown" then unknown = true end end
        check("a name not loaded yet: no \"Unknown\" in the raid", not unknown)
        M.roster.party3.name = "Newbie"
        M.Fire("UNIT_NAME_UPDATE", "party3"); wait(1)
        for _, p in ipairs(cur.players) do if p.name:match("^Newbie") then newbie = p end end
        check("their name loaded: added by it", newbie ~= nil and newbie.class == "PRIEST")
        -- (one kept from before as "Unknown", nothing to them: let go)
        table.insert(cur.players, { name = "Unknown", class = "UNKNOWN", damage = 0, healing = 0, taken = 0, deaths = 0, deathLog = {} })
        M.Fire("GROUP_ROSTER_UPDATE"); wait(1)
        unknown = false
        for _, p in ipairs(cur.players) do if p.name == "Unknown" then unknown = true end end
        check("an \"Unknown\" kept from before, with nothing to them: gone", not unknown)
        M.roster.party3 = was
        -- Someone who left: kept with their numbers, but not one who left
        -- with nothing; and a pull's list only those in the raid for it.
        local gone = M.roster.party3
        M.roster.party3 = nil
        M.Fire("GROUP_ROSTER_UPDATE"); wait(1)
        local skip
        for _, p in ipairs(cur.players) do if p.name:match("^Skip") then skip = p end end
        skip.damage, skip.healing, skip.taken, skip.deaths = 0, 0, 0, 0
        local function InView(n)
            local v = UI.RaidView(cur)
            for _, p in ipairs(v.players) do if p.name:match("^" .. n) then return true end end
            return false
        end
        M.Fire("GROUP_ROSTER_UPDATE"); wait(1)
        check("left with nothing to them: not in the list", skip.inGroup == false and not InView("Skip"))
        M.Fire("ENCOUNTER_START", 1084, "Onyxia", 14, 40); wait(5)
        M.Fire("ENCOUNTER_END", 1084, "Onyxia", 14, 40, 0); wait(2)
        local lp = cur.pulls[#cur.pulls]
        check("a pull: who was in the raid for it noted", lp.roster and lp.roster[cur.players[1].name] and not lp.roster[skip.name])
        M.roster.party3 = gone
        M.Fire("GROUP_ROSTER_UPDATE"); wait(1)
    else
        check("in Onyxia's Lair for the Unknown check", false)
    end
end

-- The in-run frame's boss health: the boss, never an add you target. With
-- no boss frames, found as someone in the raid targets her (a skull).
do
    local BU = UI._RaidBossUnit
    M.roster.target = { name = "Onyxian Whelp", hostile = true, level = 60, npc = true }
    check("an add targeted: not taken for the boss", BU() == nil, BU())
    M.roster.party2target = { name = "Onyxia", hostile = true, level = -1, npc = true }
    check("the boss, someone else's target: hers", BU() == "party2target", BU())
    M.roster.target = { name = "Onyxia", hostile = true, level = -1, npc = true }
    check("the boss, your target: hers", BU() == "target", BU())
    local uh, uhm = rawget(_G, "UnitHealth"), rawget(_G, "UnitHealthMax")
    rawset(_G, "UnitHealth", function(u) if u == "target" then return 39 end return uh and uh(u) or 100 end)
    rawset(_G, "UnitHealthMax", function(u) if u == "target" then return 100 end return uhm and uhm(u) or 100 end)
    check("no boss frames: her health read from her as targeted (phases by it)", MS._RaidBossHealth() == 39, MS._RaidBossHealth())
    rawset(_G, "UnitHealth", uh); rawset(_G, "UnitHealthMax", uhm)
    M.roster.target, M.roster.party2target = nil, nil
end

io.stdout:write("raidrun_tests: " .. passes .. " passed, " .. fails .. " failed\n")
os.exit(fails == 0 and 0 or 1)
