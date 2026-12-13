-- WoW Forever's raids: each one's size, its bosses (from the game client's
-- own data: the raids' "Conqueror of" achievements name each boss with its
-- NPC ID, and for some the encounter ID that ENCOUNTER_START and
-- ENCOUNTER_END report), and where its entrance is.
--
-- Every boss has its encounter ID: Barrow Deeps' eight and six of Hyjal
-- Summit's from the client's data, Hyjal's other seven from Warcraft Logs'
-- Forever rankings on release day (which agree with all fourteen we had).
-- An encounter not listed is still learned the first time it's fought
-- (Core/RaidRun.lua).
-- Barrow Deeps' last three (locked = true) are behind a door the Brooch of
-- the Wardens opens: until a run fights one of them, it's cleared, and its
-- clock stops, when the five before the door are down.
-- Order: the achievement's for Barrow Deeps (Sonya Darkhallow last); for
-- Hyjal Summit, the wiki's (Nythus the Dreambound last; the raid lets
-- groups choose their route).
--
-- Entrances: Onyxia's Lair is where it always was, in Dustwallow Marsh's
-- Wyrmbog; Hyjal Summit's at the Summit of Eternity on Mount Hyjal (read in
-- game on release day: instance 2981, difficulty 242, "20 Player"). Barrow
-- Deeps (instance 3052, difficulty 243, "10 Player") has three: on Mount
-- Hyjal, in Winterspring, and one inside the Blackmaw Hold dungeon (drawn
-- with that dungeon's marker). Any other is learned the first time you walk
-- in (the spot you stood on before the loading screen).
-- Loaded only by MythicScoreboard_Forever.toc.

local MS = _G["MythicScoreboard"]
local D = MS.ForeverData or {}
MS.ForeverData = D

D.RAIDS = {
    barrow = {
        name = "Barrow Deeps", aka = { "The Barrow Deeps" }, size = 10, final = "Sonya Darkhallow", instanceID = 3052,
        bosses = {
            { name = "Chillhowl",                npc = 259867, encounter = 3491 },
            { name = "Elder Tangleclaw",         npc = 259904, encounter = 3486 },
            { name = "Khalith the Dreadspinner", npc = 259902, encounter = 3489 },
            { name = "Well of Sorrow",           npc = 259866, encounter = 3483 },
            { name = "Amethrax",                 npc = 259907, encounter = 3484 },
            { name = "Del'lynar Songwood",       npc = 259911, encounter = 3487, locked = true },
            { name = "Ravus and Darlissa",       npc = 259905, encounter = 3485, locked = true },
            { name = "Sonya Darkhallow",         npc = 259912, encounter = 3490, locked = true },
        },
    },
    hyjal = {
        name = "Hyjal Summit", size = 20, final = "Nythus the Dreambound", instanceID = 2981,
        bosses = {
            { name = "Bandalar",              npc = 249790, encounter = 3337 },
            { name = "Time-Lost Battalion",   npc = 250081, encounter = 3339 },
            { name = "Old Gloomlurker",       npc = 250070, encounter = 3338 },
            { name = "Kathris the Haunted",   npc = 250077, encounter = 3346 },
            { name = "Elder Minderel",        npc = 253861, encounter = 3342 },
            { name = "Council of Thorns",     npc = 250082, encounter = 3347 },
            { name = "The Wild King",         npc = 250079, encounter = 3349 },
            { name = "Ancient of Decay",      npc = 250076, encounter = 3344 },
            { name = "Sylvestris Dusksong",   npc = 257638, encounter = 3340 },
            { name = "Gharalis the Abyssal",  npc = 250075, encounter = 3345 },
            { name = "Anara Chillwind",       npc = 249787, encounter = 3341 },
            { name = "Tracker Stillwind",     npc = 250074, encounter = 3343 },
            { name = "Nythus the Dreambound", npc = 250078, encounter = 3348 },
        },
    },
    onyxia = {
        name = "Onyxia's Lair", size = 40, final = "Onyxia", instanceID = 249,
        -- Her phases, by her health: 2 at 65% (she takes to the air), 3 at 40%.
        phases = { 65, 40 },
        -- Her yells as each phase begins (English): the surest sign, her
        -- health the backup (other languages, or a yell missed). Phase 3
        -- begins when she lands, which can be a little after 40%.
        phaseYells = { [2] = "from above", [3] = "another lesson" },
        -- Where the game hides a yell's words from addons, her yells are
        -- counted: the pull itself, then phase 2 as she takes to the air.
        -- Not phase 3: in the air she yells again and again (seen on WoW
        -- Forever, a pull that wiped in phase 2 with a dozen yells), so a
        -- count can't tell when she lands; that's left to her words or her
        -- health where they can be read.
        phaseByYellCount = { 1, 2 },
        -- Her emotes (Deep Breath) come only in the air: phase 2 at least.
        phaseByEmote = 2,
        -- Her fear (Bellowing Roar) comes only once she's landed: you feared
        -- in her pull is phase 3. In a boss fight the game hides her health
        -- and her words, so this is how phase 3 is known there (when you
        -- aren't feared, it isn't).
        phaseByFear = 3,
        -- Her casts, by how long each takes (what it is is hidden in a boss
        -- fight, its start and end aren't): in the air, a cast of 1 to 1.85
        -- seconds is her landing, phase 3 from its end.
        phaseByCast = { { during = 2, min = 1.0, max = 1.85, to = 3 } },
        bosses = {
            { name = "Onyxia", npc = 10184, encounter = 1084 },
        },
        -- Carried by every raider (not equipped) to enter.
        attunement = { item = 16309, name = "Drakefire Amulet" },
    },
}
D.RAID_ORDER = { "barrow", "hyjal", "onyxia" }

-- Raid entrances known before anyone's been in (green markers on the map).
D.RAID_ENTRANCES = {
    { "Onyxia's Lair", raid = "onyxia", map = 1445, x = 0.526, y = 0.768 },
    -- (Mount Hyjal's Summit of Eternity, read in game on release day)
    { "Hyjal Summit",  raid = "hyjal",  map = 2482, x = 0.852, y = 0.331 },
    { "Barrow Deeps",  raid = "barrow", map = 2482, x = 0.705, y = 0.620 },
    -- (Winterspring's is down a cave at the Ruins of Kel'Theril: its mouth)
    { "Barrow Deeps",  raid = "barrow", map = 1452, x = 0.498, y = 0.470, cave = true },
    -- (the third: inside the Blackmaw Hold dungeon, so shown with its marker)
    { "Barrow Deeps",  raid = "barrow", map = 1447, x = 0.387, y = 0.334, inside = "Blackmaw Hold" },
}

-- (every raid boss's model: in the boss list, Data/ForeverBossNpcs.lua)
