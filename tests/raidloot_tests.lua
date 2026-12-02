-- usage: lua5.1 raidloot_tests.lua DIR TOC   (your loot in raids, on the Stats loot list)
table.unpack = table.unpack or unpack
local M = dofile("wowmock.lua")
-- (gear: a weapon that can be equipped; read when Loot.lua loads)
GetItemInfoInstant = function(link)
    local id = tonumber(tostring(link):match("item:(%d+)"))
    if not id then return nil end
    if id >= 90000 then return id, nil, nil, "", nil, 15 end           -- not gear
    return id, nil, nil, "INVTYPE_2HWEAPON", nil, 2
end
M.LoadTOC(arg[1], arg[2])
local MS = rawget(_G, "MythicScoreboard")
local UI = MS.UI
local fails, passes = 0, 0
local function check(name, cond, detail)
    if cond then passes = passes + 1 else fails = fails + 1; io.stdout:write("FAIL ", name, "  ", tostring(detail or ""), "\n") end
end
local clock = 1800000000
time = function() return clock end
local function wait(s) M.now = M.now + s; clock = clock + s end

M.instance = { "Orgrimmar", "none", 0 }
M.Fire("ADDON_LOADED", "MythicScoreboard"); M.RunTimers(2)
local me = MS:UnitPlayerName("player")
local function Link(id, name, q) return ("|cnIQ%d:|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(q or 4, id, name) end
local function Drop(id, name, who, q) M.Fire("ENCOUNTER_LOOT_RECEIVED", 1, id, Link(id, name, q), 1, who or me, "WARRIOR") end
local function Raids() return MS._ArchiveStore().raids or {} end

-- Outside a raid: nothing kept here.
Drop(17076, "Bonereaver's Edge")
check("outside a raid: not kept", #Raids() == 0, #Raids())

-- In Molten Core: a boss, then your drops.
M.instance = { "Molten Core", "raid", 9 }
M.Fire("ENCOUNTER_END", 663, "Lucifron", 9, 40, 1)
wait(20)
Drop(17076, "Bonereaver's Edge")
Drop(17076, "Bonereaver's Edge")                       -- (the same drop again, from chat)
Drop(18832, "Brutality Blade", "Someoneelse")           -- someone else's
Drop(90001, "Lava Core")                                -- not gear
Drop(18820, "Talisman of Ephemeral Power", me, 1)       -- (a grey: kept out, as in dungeons)
check("your gear kept, once", #Raids() == 1 and #Raids()[1].loot == 1, #Raids() == 1 and #Raids()[1].loot)
local v = Raids()[1]
check("the raid and the boss", v.dungeon == "Molten Core" and v.loot[1].b == "Lucifron" and v.raid, v.loot[1].b)
wait(300)
Drop(16800, "Arcanist Boots")
check("later: from trash", #v.loot == 2 and v.loot[2].b == nil, v.loot[2] and v.loot[2].b)

-- From chat: your own line kept, someone else's not read.
for _, g in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE",
                     "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_BONUS_ROLL_SELF" }) do _G[g] = "You never get this: %s." end
_G.LOOT_ITEM_SELF = "You receive loot: %s."
wait(20)
M.Fire("CHAT_MSG_LOOT", "Someoneelse receives loot: " .. Link(18205, "Eskhandar's Collar") .. ".")
check("chat: another's line, not kept", #v.loot == 2, #v.loot)
M.Fire("CHAT_MSG_LOOT", "You receive loot: " .. Link(18205, "Eskhandar's Collar") .. ".")
check("chat: your line, kept", #v.loot == 3 and v.loot[3].l and v.loot[3].l:find("Eskhandar", 1, true), #v.loot)
table.remove(v.loot, 3)

-- The loot list: raids with dungeons, newest first, and the filter.
local list = MS:LootHistory()
check("on the loot list", #list == 2 and list[1].raid and list[1].run == v, #list)
check("counted on the tab", MS:LootCount() == 2, MS:LootCount())
check("yours to remove", MS:IsOwnRun(v))
local K = UI.StatsKit
local lv = K.BuildLoot(UI.frame)
lv.sf._h = 400
K.FillLoot(lv, list)
check("shown", lv.n == 2)
local function kind(label)
    for _, b in ipairs(lv.kinds) do if b.t._text == label then b:Fire("OnClick") end end
end
kind("Dungeons")
check("Dungeons: no raid loot", lv.n == 0 and lv.empty._shown, lv.n)
kind("Raids")
check("Raids: the raid loot", lv.n == 2)
lv.search:SetText("boots"); lv.search:Fire("OnTextChanged")
check("Raids and a search", lv.n == 1 and lv.list[1].item == v.loot[2], lv.n)
lv.search:SetText(""); lv.search:Fire("OnTextChanged")
kind("All")
check("All again", lv.n == 2)

-- A new visit after a while; the same raid within hours is the same visit.
wait(7 * 3600)
Drop(19019, "Thunderfury")
check("a later night: its own visit", #Raids() == 2 and Raids()[2].loot[1].b == nil, #Raids())

-- Removing one, and Clear loot.
check("removed", MS:RemoveArchivedLoot(v, v.loot[1]) and #v.loot == 1)
check("Clear loot: raid loot too", MS:ClearLootHistory() >= 2 and #Raids() == 0 and MS:LootCount() == 0, MS:LootCount())
check("no errors", not (function() for _, p in ipairs(M.printed) do if p:find("rror") then return p end end end)())

io.stdout:write(("%s: %d passed, %d failed\n"):format(MS.FLAVOR or "retail", passes, fails))
os.exit(fails == 0 and 0 or 1)
