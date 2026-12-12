-- The API reference: what Mythic Scoreboard has learned about the game's
-- API on retail (Midnight, 12.x) and WoW Forever, searchable in the window.
-- The long form, with tables, is the "WoW API field guide" doc.

local Dev = _G.MythicScoreboardDev

Dev.REFERENCE = {
{ "Secret values", [[
The game keeps some values from add-ons: a "secret" can't be compared, added, joined to a string, used as a table key, or passed to most functions. issecretvalue(v) says whether a value is one. Retail 12.x has them, and so does WoW Forever (1.60.1): there, even your own health read as secret out of a fight.
Secret in an encounter: a boss's health (UnitHealth / UnitHealthMax on boss units), and the words of a boss's yell (CHAT_MSG_MONSTER_YELL text). Check others with the Game API dump, which tests a few in place.
How the add-on reads them: MS.IsSecret(v), MS.Readable(v) (nil for a secret or anything not a plain string or number) and MS.ReadableNumber(v). A secret is never stored or compared: it's read as "not known".
Where a yell's words are hidden, Onyxia's phases are counted by yells instead (phaseByYellCount: the pull, then phase 2, then phase 3). Damage and healing come from the game's damage meter (C_DamageMeter).]] },

{ "Taint and blocked actions", [[
Game code run by an add-on is "tainted", and anything it touches carries that. In combat the game then refuses its own protected actions and blames the add-on (ADDON_ACTION_BLOCKED: the recorder logs these).
Seen here: turning the world map from add-on code (WorldMapFrame:SetMapID) made the map's own pins set up under the add-on's name; in combat or in an instance the game then blocked SetPassThroughButtons and PerformEmote.
Safe patterns:
- The map is turned only out in the world and out of combat. Otherwise the game's own waypoint is set on the spot (C_Map.SetUserWaypoint with UiMapPoint.CreateFromCoordinates, then C_SuperTrack.SetSuperTrackedUserWaypoint(true)) and chat says which zone to open.
- Markers are drawn on the add-on's own frames over the map's canvas; nothing goes into the map's data providers or pin pools.
- SetPassThroughButtons only out of combat (MS.SafePassThrough).
- The game's group finder window is shown directly (parent:Show()), not through ShowUIPanel, and its frames' own event handlers are never called from add-on code.
- After taint, /console commands can fail until a /reload.]] },

{ "Group finder (C_LFGList, WoW Forever)", [[
Reading the list is open to add-ons. C_LFGList.Search needs a hardware event (a click); a search returns at most about 200 groups, so the add-on asks only for the dungeons that matter (those in reach, or those named in the search box).
GetSearchResults() -> total, { resultID ... }.
GetSearchResultInfo(id) -> table: activityIDs (or activityID), leaderName (can be nil for a moment), numMembers, comment, name, age (seconds), generalPlaystyle (1 Learning, 2 Relaxed, 3 Competitive, 4 Carry Offered), newPlayerFriendly, hasSelf, isDelisted.
GetSearchResultPlayerInfo(id, i), or GetSearchResultMemberInfo(id, i) on older clients: name, classFilename, level, assignedRole, areaName, specName, isLeader, isLeaver; a player on their own can carry several role flags (tank, healer and damage at once).
GetSearchResultMemberCounts(id) -> { TANK, HEALER, DAMAGER, NOROLE ... }: cheap, no member records.
GetActivityInfoTable(id) -> fullName, mapID ... Stratholme's Main Gate and Service Gate are two activities on one map (329): the name says which side.
GetPlaystyleString can give nothing on Forever: the add-on then uses the four names the List a group page offers.
Listing: CreateListing / UpdateListing / RemoveListing work only for your group's leader.
Invites: PARTY_INVITE_REQUEST, then AcceptGroup() / DeclineGroup(). The game's own window (LFGParentFrame) rebuilds its list on every search even hidden: the add-on quiets its events while its own window is open.]] },

{ "Instances, encounters and raids", [[
GetInstanceInfo() -> 1 name, 2 type ("party", "raid", "none"...), 3 difficultyID, 4 difficultyName, 5 maxPlayers, 6 dynamicDifficulty, 7 isDynamic, 8 instanceID, 9 groupSize, 10 LFGDungeonID.
ENCOUNTER_START(encounterID, name, difficultyID, groupSize); ENCOUNTER_END(encounterID, name, difficultyID, groupSize, success). The encounter ID is the same number Warcraft Logs shows for a boss.
Bosses are on boss1..boss5 during a fight. An NPC's ID is the 6th field of its GUID ("Creature-0-server-instance-zone-NPCID-spawn").
EJ_GetEncounterInfoByIndex(i, journalInstanceID) -> name, description, journalEncounterID, rootSectionID, link, journalInstanceID, dungeonEncounterID (the encounter ID), instanceID.
Lockouts: GetNumSavedInstances(), GetSavedInstanceInfo(i) (11th: how many encounters), GetSavedInstanceEncounterInfo(i, j) -> bossName, fileDataID, isKilled.
An encounter the add-on doesn't know is learned account-wide (MythicScoreboardAccountDB.raidEncounters) the first time it's fought.]] },

{ "Maps and waypoints", [[
C_Map.GetBestMapForUnit("player") -> uiMapID; C_Map.GetMapInfo(id) -> name, mapType, parentMapID; C_Map.GetPlayerMapPosition(id, "player"):GetXY().
Positions are fractions of the map, 0 to 1. Entrances are kept as { map, x, y }.
A waypoint: C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y)), then C_SuperTrack.SetSuperTrackedUserWaypoint(true) to put the arrow on it. Safe in combat and in instances, unlike turning the map.]] },

{ "Items, units and chat", [[
C_Item.GetItemInfo can return nothing until the item is cached; GET_ITEM_INFO_RECEIVED says when it is. GetItemInfo is the older global.
Class colours: RAID_CLASS_COLORS[classFile]. Class icons: Interface\GLUES\CHARACTERCREATE\UI-CHARACTERCREATE-CLASSES with CLASS_ICON_TCOORDS[classFile] (fractions of a 256 x 256 texture).
An icon inside text: |Tpath:height:width:xOffset:yOffset:texWidth:texHeight:left:right:top:bottom|t (pixels of the texture).
Names come as "Name-Realm" for other realms.
Chat: SendChatMessage (or C_ChatInfo.SendChatMessage on newer clients). A boss's words: CHAT_MSG_MONSTER_YELL / _EMOTE / _SAY and CHAT_MSG_RAID_BOSS_EMOTE.]] },

{ "WoW Forever and retail differ", [[
Secret values: both (Forever 1.60.1 too, even your own health at times).
Damage meter: read from the game's C_DamageMeter (the Game API dump says whether a client has it).
Group finder: Forever (C_LFGList, the add-on's own window); retail not used.
Mythic+ (C_ChallengeMode, C_MythicPlus): retail.
Combat log: no CombatLogGetCurrentEventInfo on Forever 1.60.1; the add-on doesn't use the combat log on either client.
Raids: Forever (Onyxia, Barrow Deeps, Hyjal Summit), tested on retail's Onyxia too.
Map search and directions: Forever.
TOC interface numbers: retail 120105, Forever 16001.]] },

{ "The instance limit (WoW Forever)", [[
Since the hotfixes of 20 November 2026: each dungeon can be reset and entered 5 times an hour (it was 10).
The add-on counts each dungeon on its own. If the game turns you away before 5 runs of one, it counts all of them together from then on, and keeps what it learned.
A new instance: a different dungeon, the same one after "<Dungeon> has been reset.", or the same one more than half an hour after you left it. Going back after a corpse run, a /reload or a logout inside is the same one.
Turned away: TRANSFER_ABORT_TOO_MANY_INSTANCES.]] },

{ "Known IDs", [[
Onyxia's Lair: instance 249; Onyxia NPC 10184, encounter 1084; attunement Drakefire Amulet (item 16309).
Barrow Deeps (10): five bosses, every encounter known: Chillhowl 3491, Elder Tangleclaw 3486, Khalith the Dreadspinner 3489, Well of Sorrow 3483, Amethrax 3484. (Its achievement also names Del'lynar Songwood 3487, Ravus and Darlissa 3485 and Sonya Darkhallow 3490, who aren't in the raid.)
Hyjal Summit (20): every encounter known: Bandalar 3337, Old Gloomlurker 3338, Time-Lost Battalion 3339, Sylvestris Dusksong 3340, Anara Chillwind 3341, Elder Minderel 3342, Tracker Stillwind 3343, Ancient of Decay 3344, Gharalis the Abyssal 3345, Kathris the Haunted 3346, Council of Thorns 3347, Nythus the Dreambound 3348, The Wild King 3349.
Warcraft Logs lists Onyxia as 251084 (its own number for her on Forever); the game reported 1084 on retail. The fight checks will show which Forever sends.
Hyjal Summit: instance 2981 (difficulty 242, "20 Player"), entrance on Mount Hyjal (map 2482) at 0.852, 0.331. Barrow Deeps ("The Barrow Deeps" in game): instance 3052 (difficulty 243, "10 Player"), an entrance on Mount Hyjal (map 2482) at 0.705, 0.620; its Winterspring and Blackmaw Hold entrances still to read. Onyxia's Lair: difficulty 9, "40 Player".
Warcraft Logs Forever's own zone numbers (the site's, not the game's): Dungeons 3000, Onyxia 3001, Hyjal Summit 3002, Barrow Deeps 3003.]] },
}
