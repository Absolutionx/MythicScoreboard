# Changelog

## 2.26.4

### WoW Forever
- **More boss portraits:** the Council of Thorns, drawn as Elder Sendariel, and Mopes, King Op, Crimson Hammersmith and Black Guard Swordsmith, shown before anyone has met them.

### Everyone
- **Text stays readable in a smaller window.** Below 100%, the scoreboard's and the in-run frame's small text shrinks less than the window. Below 90%, it's also drawn crisper, heavier and brighter. At 100% and above, nothing changes.
- **The in-run frame's numbers keep to their columns.** Mobs killed, Deaths and Gold looted (and Bosses, Enemy Forces and Deaths in a keystone) no longer run into each other; a label too long for its column steps down a size.

## 2.26.3

### WoW Forever
- **Raid boss portraits** are the bosses' own: Onyxia, Hyjal Summit and the Barrow Deeps. Chillhowl, Elder Tangleclaw, Khalith and Well of Sorrow showed a gold face, and Bandalar showed Onyxia. (Sonya Darkhallow and the Council of Thorns still have none: no model is known for them.)
- **Raids:**
  - **The clock waits for your raid's first pull.** A raider out in the world fighting something no longer starts it.
  - **After a /reload, the raid window and the in-run frame show the same time.** While the raid waited for its first pull, the in-run frame counted up on its own.
  - **Loot** keeps the window the size of the Overview; more items than fit scroll.
  - **Onyxia's phase 3 shows as she lands.** The game hides her health in the fight, so her landing is read from the fight itself, with the first fear as a backup.
  - **Barrow Deeps lists all eight bosses.** The last three are behind the door the Brooch of the Wardens opens: until you fight one of them, the raid counts as cleared, and its clock stops, once the five before the door are down.
- **Group finder:**
  - **Your group:** how far each member is from where you're listed for, beside their zone ("~12 min from the dungeon", or "at the dungeon"). Not listed, it's the dungeon most of the group is in.
  - **Raids too:** "at the raid" and "~12 min from the raid", from the raid's nearest entrance, on Your group, Requests and Who. Groups listed for a raid show their travel time.
- **Map search turns the map again**, through the game's own map: no more "MythicScoreboard tried to call the protected function SetPassThroughButtons" when opening the map in combat later on.
- **Settings** have the scoreboard's grain and bronze edges.

## 2.26.2

### WoW Forever
- **Raids:**
  - **Each boss pull has its numbers.** A pull's damage, healing, damage taken, interrupts and dispels fill in once you're out of combat. They were read as the fight ended, while the game still hides the meter, and every pull showed dashes.
  - **The Barrow Deeps has five bosses**, not eight. The raid shows as cleared after the fifth, and its clock stops at the last kill instead of counting until you leave. Raids already recorded are put right.
  - **Onyxia no longer jumps to phase 2** seconds into the pull. Only her own yells and emotes count, and none in the pull's first 40 seconds.
  - **The in-run frame:** the last kill wraps onto a second line, and the other lines stop at the frame's edge instead of running past it.
- **Group finder:**
  - **Your listing:** the description has its own lines, wrapped, instead of being cut off.
  - **Your group:** how many of each role, with the role icons, beside the heading.
  - **Taken off the list** (the group full, or the leader's doing): if you're in the group and don't lead it, the page still shows what it was listed for, its members and its roles.
  - No more error when your listing changes in combat ("attempt to compare field 'newPlayerFriendly'"), and no wrong "The game didn't take the comment" when you list in combat.
- **Map search:** picking a dungeon pulses its entrance once the map has drawn it, not only when it was drawn already.
- **No more errors from the game's tooltips** (the loot history's: "attempt to compare local 'w' (a secret number value)").

## 2.26.1

### WoW Forever
- **Fixed:** in 2.26.0, the game's nameplates and health bars could fill the error window in a raid ("a secret number value, while execution tainted by MythicScoreboard"). The raid's in-run frame no longer touches anything of the game's while it's drawn.

## 2.26.0

### WoW Forever
- **Raid numbers match the game's meter** (its Overall view): DPS and HPS are the meter's own, as on the dungeon scoreboard, not spread over the whole night's walking and waiting.
- **One fight or the whole raid:** a new button by **Run history** lists every pull (its boss, kill or wipe, how long). Pick one to see that fight alone, or **Whole raid** to go back. The button says which is showing.
- **Who was there:**
  - A pull lists only the players in the raid for it.
  - The whole raid no longer lists someone who left with nothing to their name.
  - No more "Unknown" players: someone whose name the game hadn't loaded yet is added once it has.
- **The raid clock waits for the first pull**, trash or boss, as in dungeons (the same setting). Deaths only count in the raid and after the pull, not someone dying out in the world.
- **Onyxia:**
  - The in-run frame's health bar stays on her, never an add you target; with no boss frames she's found through anyone's target.
  - Her phases: phase 2 as she takes off (or with a Deep Breath), phase 3 as her health drops below 40%, no longer guessed from her yells.
- **The raid window:**
  - Escape closes it.
  - Names with a space before the surname, as on the dungeon scoreboard.
  - Death markers stay inside the window.
- **The in-run frame** is lighter in a long fight: drawn again in place rather than made anew each time.
- **Your listing, someone else leading:** your group's members, with their role, class, level, where they are, and Leader, Friend, Guild and runs together, in place of an empty "Who wants in".
- **/who finds the right player** when several share a first name.

## 2.25.0

### WoW Forever
- **The new raids, read in game:** Hyjal Summit and The Barrow Deeps are recognised when you zone in, and all thirteen of Hyjal's bosses are known, so every pull is recorded.
- **Raid entrances on the map:**
  - Hyjal Summit's entrance on Mount Hyjal.
  - The Barrow Deeps' three entrances:
    - On Mount Hyjal.
    - In Winterspring, marked at the cave's mouth and noted as in a cave.
    - Inside Blackmaw Hold, shown with that dungeon's marker.
- **Map search finds each entrance.** A raid with several doors lists each one with its zone on a line under the name, nearest first. Add the zone to pick one: "barrow winter" finds the Winterspring cave.
- **Onyxia and the Drakefire Amulet.** Listed for Onyxia, the Requests page shows whether each player who wants in carries the amulet:
  - Players with the addon answer by themselves.
  - For anyone else, **Ask about the Drakefire Amulet** whispers them for you. Their reply shows in the row as they wrote it, and a yes (or the amulet linked) is read for you.
  - A player who has it is edged in bronze, and Invite brightens.
  - Signing up for Onyxia without the amulet yourself, you're told you can't enter without it.
- **Requests show the whole name** (surname too), in slightly bigger text. A long whisper wraps onto more lines instead of being cut off.
- **A `/reload` keeps your place:** your listed time carries on, and the Requests page keeps who wants in, with their answers.
- **Group finder:**
  - Leaders' names in their class colour, a size up, with a bigger class icon. Players on their own are named too.
  - Play styles are colour-coded, and shown even when the game doesn't name one.
  - **Stratholme's two doors:** Main Gate is Stratholme: Living, Service Gate is Stratholme: Undead, each with its own bosses and record. Search knows the short names players use (strat ud, live, brd, ubrs...).
  - Full groups, and groups without room for yours, are no longer shown. **At my limit** stays.
  - In a group you don't lead, **List a group** says only the leader can list. Your leader's listing shows as your group's.
  - **Raids** in the categories lists each raid to pick from, as dungeons do.
  - The search box says it searches raids too.
  - A raid group's counts (17/20 and roles) sit clear of the Sign up button.
- **Raid window:**
  - The time is right straight after you leave a raid.
  - Your row's bronze highlight lines up with the icons and your name.

## 2.24.0

### WoW Forever
- **Answer an invite from the group finder.** When someone invites you, a bar at the top of **Find a group** shows who it is, with **Accept** and **Decline**. No need to hunt for the game's popup.
- **The Requests tab glows** softly when something new arrives (an invite, someone asking to join, a whisper), until you open it.
- **A group's description at your mouse.** Hover any listing to read its description in a tooltip.
- **Players on their own who picked several roles** now show every role they picked (tank, healer and damage), and count for **Has tank** and **Has healer**. Before, they showed as damage only.
- **The scoreboard and the group finder:** whichever you opened or clicked last is in front. `/sb` with the group finder open now brings the scoreboard up on top.
- **Map search no longer causes "action blocked" errors** in combat or in dungeons. Out in the world and out of combat it turns the map to the place, as before. In combat or inside an instance it marks the entrance with the game's waypoint instead, and says so in chat.

## 2.23.0

### WoW Forever
- **Raids are recorded.** Go into a raid and it's kept like a dungeon run, in its own raid window (the **Raids** button):
  - Every pull: kills, wipes and how far the boss got, deaths, and the meter for each fight and the whole night.
  - Everyone's loot, with the boss it came from: gear from green up, and anything else from blue up (Onyxia's head, bags, sacks of gems). Icons and item levels show as soon as the game has them, and hovering **+N** lists the rest of what someone got.
  - Numbers and the time keep up while you raid, no `/reload` needed.
  - A `/reload` or a disconnect keeps the same raid, even after the last boss is down. A pull it interrupted carries on if the fight is still going.
  - **Run history** lists your raids. Delete one with its X (two clicks), or **Clear all history**.
  - With no raids yet, the window is empty, as the dungeon scoreboard is, with **Show a sample raid** to see how it looks.
- **The raid in-run frame** follows the night beside you:
  - Between pulls: bosses down, wipes, who's alive, your lockout.
  - In a fight: the boss's health bar as it drops, the fight's timer and deaths this pull.
  - **Onyxia's phases:** the phase she's in, when the next one comes, and how long each took, with her pulls listed (kill, or the phase and health she wiped at).
  - Drag it where you like: it stays there when the raid window opens or closes, and after a `/reload`.
- **Your weekly lockouts:** "Saved, resets in 3 days" on the raid window, and the week's raids when you hover the Raids button.
- **Onyxia's Lair:**
  - Its entrance on the map, in green. Other raids' entrances are learned as you walk in.
  - Found by the map's search ("ony" works too).
  - Whether you carry the **Drakefire Amulet** you need to enter, shown where you plan: its map marker, the Raids button and the group finder.
- **A Raids page in Settings:** Record raids, and the Raid in-run frame on or off.
- **Run history settings:** **Raids to keep** (1 to 30, 20 by default) next to **Dungeon runs to keep**.
- **`/sb raid live`** tests the raid frame's live parts on any boss: whether the game lets the addon read its health and its yells.

## 2.22.0

### WoW Forever
- **Signing up with your group, done properly.** As your group's leader, Sign up now opens a box before anything is sent:
  - Everyone in your group, with only the roles their class can play. Rogues, Mages, Warlocks and Hunters are damage, no question asked.
  - Roles filled in from what's known: the one you picked, a tank or healer the game knows, or one set before. Roles you set are remembered for next time.
  - The whisper shown before it goes, and whether you fit their open spots.
  - Send waits until everyone has a role, so a healer friend is no longer sent as "damage".
- **Joining their group.** The game won't invite anyone already in a group, so once their leader says yes, press **We're joining**:
  - Their leader is whispered your names to invite, and your group is told in party chat.
  - Group members running this addon are asked to leave with one click.
  - You leave, and their leader's invite is accepted for you (and for those who left) for the next 5 minutes. Only theirs, matched by who they are, not just their name.
- **The world map no longer gets blocked in combat** (an "action blocked" error and quest markers that stopped working). Dungeon entrances and the route are now drawn without touching the map's own markers.
- **More bosses:** the rares Mopes (Blackmaw Hold) and King Op (Shaper's Terrace), and the summoned Crimson Hammersmith and Black Guard Swordsmith (Stratholme). A fight against several creatures, like the Ravasaur Hunters, now gets a portrait the first time you fight it.
- **The arrow uses far less of your computer's time** while you travel.
- **No stutter in big battlegrounds** when people join or leave: the blacklist check waits for the group to settle.

### Everyone
- **The timeline handles long, crowded runs** (Blackrock Depths with all its bosses):
  - Up to four rows of portraits, the window growing to fit.
  - Long stretches of trash drawn shorter, so each boss sits over its own fight, its name on one line (the kill time is in its tooltip).
  - Hovering a portrait lights its line and its fight on the bar.
  - The time axis marks every 5 minutes, and times on the bar stay clear of the death marks.
- **`/sb cpu`** shows how much time each addon is taking: just after a group change, or over a number of seconds (`/sb cpu 30`).

## 2.21.0

### WoW Forever
- **Smoother group finder.** The short stutter when a search's results arrive is gone: the game's own Looking For Group windows no longer rebuild behind ours while it's open. Opening the window, typing a search and clicking Who are quicker too.
- **Signing up from a group.** Already in a group? Sign up tells the leader how many of you there are and your roles, and only your group's leader can ask to join. Groups without room for all of you are marked **No room**, and Hide full groups hides them.
- **Hide My armor**, a new filter: leaves out groups with someone in your armor type (cloth, leather, mail or plate).
- **More than dungeons.** Quests, zones and the game's other group finder categories can be searched and listed for, picked at the top of the Dungeons list and in Your listing.
- **Listing no longer prints to chat:** the window already shows what happened.
- **Your loot in raids** is now kept: the raid, the boss and the date (see the Loot list below).
- **Wings found sooner** in Blackrock Spire, Dire Maul and Stratholme, from the rooms you pass through and more of their trash.
- **Blacklisting someone in your group** marks their row on the scoreboard straight away.

### Everyone
- **The Loot list:**
  - Shows 50 items at a time, with **Show more** for the next.
  - A **search box**: item, dungeon or raid, boss, or character.
  - **All / Dungeons / Raids** buttons, and the column is now Dungeon / Raid.
- **Boss kills show at once** in the in-run frame, not up to a second later.
- **Fight times under the timeline** no longer sit on top of the death markers.
- **Faster all round:** the in-run frame, the boss health bar, kill tracking and the Stats page all do much less work, and long lists (people you've played with, a dungeon's runs) draw only what's on screen.

## 2.20.1

### WoW Forever
- **Ten-player groups in the group finder.** Upper Blackrock Spire is a ten-player dungeon, and its groups were shown as full at five. The group finder now takes each dungeon's size from the game: a ten-player group's line shows how many tanks, healers and damage it has and how full it is (7/10), and opening it lists everyone in it.
- **`/sb demo 10`** shows a sample ten-player Upper Blackrock Spire run, to see how the scoreboard looks with ten (scroll the player list, or make the window taller from its corner).

### Everyone
- **Combat logging no longer fights a log site's own app.** With logging set to start automatically, the addon now turns it on once as you go in. If something else turns it off while you're there, it's left off instead of being turned on again at the next zone change.
- **A note on the Combat logging settings page:** if you already log with a log site's own app or addon, leave this off.

## 2.20.0

### WoW Forever
- **A group finder of its own.** A window for Looking For Group in the addon's look, with three tabs: Find a group, Your listing and Requests. Open it with the **Groups** button beside Raids under the scoreboard's close button, or `/sb groups`. In settings (Group finder page) you can also turn on a floating button, or have the game's Looking For Group key open it instead. Both are off until you turn them on. **Game's window** in the header opens the game's own Looking For Group window for anything else.
- **Find a group:**
  - Search by dungeon or leader, or pick a dungeon from the **Dungeons** list beside the search. A dungeon on its own is searched for by itself, so you get all of its groups, not just the ones in a general search.
  - One line per group: its dungeons, leader, play style, how long it's been up, about how far you'd travel, and its roles at a glance. Click a group to open it and see each member with their level, where they are (Who) and how far that is from the dungeon, the comment, and Directions and Message buttons.
  - **Filters as chips:** show groups for your level or that need your role; groups that have a tank or a healer; hide full groups, groups at your instance limit, players on their own, your class, or a class twice. It says how many groups the filters hide, with Clear.
  - **What the addon knows about each group,** on its line: your record in that dungeon (first time, not cleared yet, or your clears and best time), who in it you've played with, whether you're at your instance limit (and when a slot frees up), and anyone from your blacklist.
  - Groups with someone from your blacklist are left out, or shown in red (your choice).
  - **What the last search found:** how many groups and when, at the top right. Type a dungeon the last search didn't cover and a band says so, with **Search for it**.
  - Sign up asks the leader for an invite; Invite asks a player on their own.
  - Searching too fast: the game quietly skips searches that come too close together, so after a few in a row Refresh counts down, then pulses green with **Search now**.
- **Your listing:** pick dungeons (those for your level, or all), your role, play style, a comment and whether new players are welcome. List, or change a listing in place with **Save changes**. While you're listed, the window's header shows how long for, and the listing shows the time left.
- **Requests:** the tab shows how many are waiting, so new ones are noticed from any tab. Everyone who asks to join, invites you or whispers you while you're listed, in one scrolling list. Each line shows what's known about them: class, race and level, their role and what they listed for, Friend and Guild tags, runs you've done together, your blacklist note, and where they are (Who) and how far that is from your dungeon.
  - Invite, Accept or Decline, Message, and **Blacklist** (with a note, or Unblacklist to take them off).
  - **Accept fills in the game's role popup** with your role.
  - Requests clear once you're no longer listed.
- **Your blacklist and requests:** invites and asks to join from players on your blacklist are turned down for you (a setting), with a line saying so and **Undo**. Their requests are shown with a red border, or left out (your choice, on the Blacklist settings page).
- **Who without the game's window.** Who looks a player up with /who and shows the answer in the group finder, without the game's own window popping open. The game allows one every 5 seconds; the Who buttons count down.
- **Distances to the dungeon** work out towns and areas, including WoW Forever's own zones (Mount Hyjal, Riverglades), and learn new places as you travel.
- `/sb groups test` adds sample requests (a friend, a guildmate, someone from your runs, someone from your blacklist) to see how they look; their buttons only say what they'd do.

## 2.19.0

### Everyone
- **Settings in pages.** The settings window lists its pages down the left (Window, In-run frame, Run history, Combat logging; on WoW Forever also Directions and Blacklist) and shows one at a time, so each stays short.
- **More choices for the in-run frame:** pick its style (Detailed, Compact or Minimal) in settings as well as by right-clicking it, set its size with Reset size, and lock it so it can't be moved or resized. A style picked in settings now shows in the preview too.
- **Combat logging, for log sites** (off until you turn it on): a reminder when you go in with logging off, or logging that starts on the way in and stops on the way out. For raids, dungeons or both, and it can turn on Advanced Combat Logging, which log sites need.

### WoW Forever
- **Raid view: the stat tabs read like the game's damage meter.** One ranked list in two columns, each line with its class and role icons, the player, the amount and per second (damage with DPS, healing with HPS), and a thin bar in the class colour. Column headings say what's what: Player, Deaths and the stat.
- **Raid view: hover the trash on the boss timeline** for how long it took and who died on it.
- **Raid view: settings and the blacklist** from their buttons beside the close button.
- **Raid view: Lock the window** holds the raid window too, and the run history list closes when you click elsewhere or pick another tab.
- **The Raids button steps aside** while your stats are open, instead of sitting on their tabs.
- **The in-run frame's preview shows the boss's health** during each sample fight.
- **Directions:** choose whether they may use your hearthstone and teleports, show the arrow above your character or only the steps, and show the dungeon entrances and the route on the world map.
- **Blacklist warnings:** choose chat, on screen and a sound separately, and whether their groups get a red border in Looking For Group.

## 2.18.0

### WoW Forever
- **Raids: a first look (work in progress).** A raid scoreboard ahead of the new raids. Until they open it shows sample raids, not yours, and says so with an amber "Work in progress" tag in its header. Click the tag for the CurseForge and GitHub links, ready to copy, to leave comments and suggestions.
  - Open it with the **Raids** button under the scoreboard's close button, or `/sb raid 10`, `/sb raid 20` or `/sb raid 40`. Inside a raid, `/sb` opens the raid view; the **Dungeons** button goes back.
  - **Overview** of the whole raid by role (tanks, healers, damage) with loot, deaths, damage taken, damage, healing, interrupts and dispels; tabs that rank everyone by one stat, shown as raid frames in groups of five.
  - **A boss timeline:** each pull as a kill or a wipe, boss portraits at each kill with the kill time, and deaths marked with the player's class. Click a boss to see that fight on its own; **Whole raid** goes back.
  - **Run history** dropdown to pick another raid.
  - Hover anything for more: a player's damage and healing by spell, dispels by type and deaths; an item's tooltip and who looted it; a pull's time and deaths.
  - `/sb raid dump` saves what the game knows about the new raids (bosses and their IDs), so the addon can learn them when the raids open.
- **The boss's health in the in-run frame.** While you fight a dungeon boss, its health shows in place of "fighting", with a thin bar under its name.

### Everyone
- **Tooltips in the addon's windows match its look:** dark stone, bronze edges and the addon's fonts. Tooltips elsewhere in the game are unchanged.
- **Delete a finished run right away.** The × now shows on the "Now" row in the history as soon as the run is complete, without leaving the dungeon first.
- **Much less memory when opening a saved run.** A long run (Zul'Farrak, Sunken Temple) could take 10 to 20 MB to lay out its timeline; it now takes about a third of that.

## 2.17.8

### Everyone
- **Much less memory.** The in-run frame made a lot of throwaway data each time it redrew, and it redrew for every little change in a run: each kill, each bit of XP or gold. Memory use could climb to 50 MB or more during a dungeon. It now makes about a seventh as much per redraw, and a burst of changes is one redraw, so the addon stays at a few MB.

## 2.17.7

### Everyone
- **The in-run frame's clock ticks every second again.** Since 2.17.6 it could stand still for a second and then jump two, depending on when the run started.
- **Long runs fit the timeline.** On a run of two or three hours the minute marks under the timeline no longer pile on top of each other: they spread out to every 10, 15 or 20 minutes as needed. Boss portraits on a crowded run stay inside the window.

## 2.17.6

### WoW Forever
- **Long boss lists fit the in-run frame.** In dungeons with many bosses, like Blackrock Depths, the bosses you've killed fold into one "N killed" line and the rest into "+N more", with your latest two kills and the final boss always shown. Hover a folded line to see which bosses it holds.
- **The instance limit line isn't cut off** under "Dungeons this hour": it shows when the next run frees up and how long that is from now, sized to fit the frame.
- **The boss you're fighting** shows "fighting" in the time column, in the same font as the rest of the list.
- **Preview any dungeon:** `/sb compact demo blackrock depths` plays a sample run of that dungeon, with its own bosses.
- **Dungeon entrance markers are drawn on top** of other markers on the world map.
- **The instance limit countdown is smaller,** and the dungeon's name and the time it opens are no longer cut off: a long line wraps onto a second one.

### Everyone
- **The in-run frame uses less CPU:** it redraws once a second instead of four times. Kills and deaths still show the moment they happen.
- If one window fails to refresh, the others still update, and the error is shown once in chat.

## 2.17.5

### WoW Forever
- **Boss kills the game doesn't announce are counted.** Some Forever bosses send no boss events at all (Bossman Toof in Krol'dok Stronghold), or only the end of the fight, so their kills were missed. A run whose final boss was missed never showed as cleared, and leaving made it Abandoned. A boss now also counts as killed from the experience line, from a death the game reports, or from its corpse on your target, mouseover or a nameplate (bosses gray to you give no experience). Only that dungeon's bosses count, once each; dead trash never shows as a boss.
- **Rares and summoned bosses show up when killed**, the same ways, in the in-run frame's boss list.
- **Kills are matched by the game's encounter ID first,** so they count whatever the game calls the boss, including on German, French and other clients.
- **Fights that end two bosses count both:** Gyth with Rend, Morphaz with Hazzas.
- **Blackrock Depths can be fully cleared.** The Ring of Law is one boss, whichever challenger shows up (all six were required), and Princess Moira is optional.
- **Optional now:** Lord Hel'nurath (Dire Maul: West), Postmaster Malown (Stratholme) and the Fel Steed (Shadowfang Keep).
- **Added:** Sabella No-Eyes, a rare in Blackmaw Hold, with her portrait.
- **More of the names the game uses:** Boss Kof, Overseer Mugg, Kirtonos, Darkreaver, Ras Frostwhisperer, Zin'aka and Fras Siabi, and the translated names of Morphaz, Dreamscythe and Braxton.
- **The in-run frame ticks off a boss killed under another of its names** (The Butcher for The Baron); the row stayed gray.

## 2.17.4

### Everyone
- **Remove items from the loot list.** On the Stats page's Loot tab, each of your items has an x at the end of its row. Click it and the row turns red and asks you to click again; a second click within 3 seconds removes the item. Your runs and stats are kept.
- **Clear loot** at the right of the Loot tab's header removes all of your items at once, after a yes in the game's own dialog. With several characters shown, only the character you're on loses its items.
- **Reset stats asks in a dialog** instead of the two-click red text, and says what will be removed and what's kept.
- Old test data that nothing reads any more is cleared from your saved files at logout.

### WoW Forever
- **Magmatus kills count.** The game sometimes reports him as "Infurnus"; both names now work.
- **No more "action blocked" from the map search in combat.** Picking a dungeon in the world map's search box during a fight made the game block one of its own map functions and blame the addon. In combat the map now turns once the fight is over, if it's still open; your directions are set right away.
- **The arrow can be dragged in combat.** The hearthstone and teleport button was attached to the arrow, which stopped the arrow from moving during a fight. It's now placed on the screen over the arrow and kept lined up with it.
- **The instance limit survives a clock change.** If your computer's clock is set back, runs "from the future" no longer count against the limit, and a dungeon is never shown as locked for more than an hour.

## 2.17.3

### WoW Forever
- **The instance limit is counted per dungeon.** WoW Forever now lets you reset and enter each dungeon 5 times an hour (it was 10 dungeons in all). The in-run frame, the minimap button's tooltip and `/sb limit` show how many runs of each dungeon you've had this hour and when the next one frees. The warning comes when you're down to your last run of a dungeon, and a chat line tells you when it's open again. What the addon learned under the old limit is cleared.
- **More summoned and rare bosses:** Isalien (Dire Maul: East), Jarien and Sothos (Stratholme), Mor Grayhoof and the Burning Felguard (Lower Blackrock Spire) are on the timeline when you kill them, with their portraits. They never count against a full clear.

## 2.17.2

### WoW Forever
- **You show up once in the Stats character list.** WoW Forever sometimes doesn't give the realm's name, and the addon could then save your runs under a second copy of you. Your runs now stay with you whatever the game says, and any extra copy is merged back in on login, each run kept once.
- The instance limit tracker keeps counting under your realm when the game doesn't name it.

### Everyone
- The character menu on the Stats page closes along with the window.

## 2.17.1

### WoW Forever
- The directions' Hearthstone, Astral Recall and teleport icon can now be clicked, and shows its tooltip (the arrow was in the way). It has a clean bronze edge, and it uses the item once per click, whichever way your "cast on key down" setting is.

## 2.17.0

### WoW Forever
- **Click to hearth or teleport:** when the directions' next step is your Hearthstone, Astral Recall or a mage's teleport, its icon takes the arrow's place. Click it to use it, and hover it to see where it goes. In combat it waits until the fight's over to change, like any action button.
- **Avoidable column:** WoW Forever doesn't count avoidable damage, so the scoreboard leaves that column out and gives its room to Loot, which now shows up to five items per player. If avoidable damage ever shows up in a run, the column comes back at once, mid-run, and stays from then on.
- **`/sb demo`** shows a sample run of one of WoW Forever's own dungeons near your level, with its bosses, a group of its classes, and the XP, kills and gold a run gives. It no longer shows a retail Mythic+ key.

### Everyone
- Each pet's damage is credited to its owner again in every case. It could be missed when the game lacked one of its pet titles.
- If the scoreboard closes while you're resizing it, it no longer follows your mouse the next time it opens.
- The close button's tooltip is in your language. It was always in English.
- A saved run's remove (x) icon shows in every language. It was missing outside English.
- Negative numbers are shortened correctly (-812.0K).
- Stats: the run time chart no longer keeps dates from another filter, and "Best" sits over the right bar (and isn't shown when that run is older than the bars on screen).
- Timeline: a run that ended on a boss kill ends just past that boss.
- Mythic+: the enemy forces count on a mob's tooltip no longer loses its last digit when the game gives a plain number.

## 2.16.0

### Everyone
- **New Trends tab** on the Stats page:
  - **Activity calendar:** a square a day for the last six months, darker on busier days; this week against last, and your streak. Click a day for that day's runs, time, XP and gold; click a run there to open it.
  - **A chart run by run** with its trend: DPS, HPS, XP an hour, gold an hour, run time, damage taken or deaths. Pick one dungeon or all of them, and the last 7 days, 30 days or all time. Your best run is in bronze; click a point to open that run.
  - **XP and gold an hour by dungeon** (WoW Forever; your DPS by dungeon elsewhere), near your level first. Click a column's name to sort by it, and a dungeon to open it.
- **One page per dungeon**, from the Dungeons tab or Trends:
  - Its numbers at the top: XP and gold an hour and a run, best and typical time, how often cleared, deaths a run (your DPS elsewhere).
  - A chart of your run times, XP an hour, DPS, HPS, damage taken or deaths. With only one run, it shows how the dungeon compares with your others until there's a second.
  - Every run, now with the gold it gave you, and the bosses with their best and typical fights.
  - By level (by difficulty elsewhere): runs, typical time, XP and gold an hour at each level you've run it.
  - Where its XP and gold came from: the dungeon or quests, mobs killed, quests, levels gained and reputation.
  - **Click a run** (its bar, its point or its row) to see just that run: its own numbers, when each boss died and how long each fight took, your damage, healing, damage taken and interrupts. Click again, or the x by its date, to go back to all of them.

### WoW Forever
- **Instance limit tracker:** counts the dungeons you've entered in the last hour (re-entering the same one within 30 minutes isn't a new one) and learns your realm's limit from the game's own message. A warning when one is left and when you've used the last, and a chime with a chat line when one frees up. A small countdown window shows while you're locked out; drag it anywhere, click it to close. Times follow the game clock (12- or 24-hour). The in-run frame and the minimap button's tooltip show how many you've used. Turn the warnings off in settings; **Preview the instance limit** there (or `/sb limit test`) shows it all without entering a dungeon. `/sb limit` says where you stand.

## 2.15.0

### WoW Forever
- **Search the world map:** a box on the world map finds any dungeon or zone by its name, part of it, or its usual short name ("RFC", "BRD", "SM"). Pick one (Enter or a click) and the map opens there, with the dungeon's entrance marker pulsing. The arrow at the end of a row, or Shift-Enter, gives directions straight away. Up and Down (or Tab) move through the list; Escape clears it.
- **Directions to anywhere:** Alt-click any spot on the world map for directions there. Alt-click the route to clear it.
- **Hover the route** on the map to see which step a line or stop is, and what comes after it.
- Directions now tell you to talk to the flight master before a flight, instead of skipping to the flight itself.
- **Boss portraits are back** for every WoW Forever dungeon, built in, so they show on the timeline before you've ever met the boss. A model seen in play still takes over. Magmatus (Hall of Thanes) and the Lordaeron Captain (Ruins of Lordaeron) show a crest until they're known.
- **More bosses on the timeline:** optional bosses (Mana Wraith, Kroog, Obsidian Sentinel, Theka the Martyr, Nekrum Gutchewer, Sergeant Bly, Hydromancer Velratha, the six Sunken Temple troll minibosses, Pusillin, Malor the Zealous, Ezra Grimm) and summoned ones (Death Knight Darkreaver, Kormok, Theldren, Baron Aquanis). None of them count toward clearing a dungeon.
- Deathless Marrow (The Drowned City) is recognised when the game calls the fight "Deathless Guardians", and Arcanic Enigma (City of Dalaran) when it's called "Mana Elemental", so both get their portrait and count as killed.
- `/sb bosses check` asks the game to name each boss's creature, to catch a wrong ID.

### Everyone
- German and French: the minimap button's "open" and "close" tooltips use the same word for the scoreboard.

## 2.14.1

### WoW Forever
- The invite warning wraps long names and notes instead of cutting them off.
- **Flight masters straight from the game:** directions now know every flight master on your continent for your side, even ones you haven't visited, so routes are better on a new character. The built-in list and the inns were redone to match where you actually land.
- **Dungeon data redone from public sources.** Entrance markers sit where the guides put them, and the boss lists of WoW Forever's own dungeons were rebuilt:
  - Ruins of Lordaeron is cleared by Rath'mael; Viktor the Vile is an optional gauntlet.
  - Shaper's Terrace is cleared by the four crystal bosses and Nanaya; the roaming dinosaurs, Izha'Rel and Tor'Rel, and Vitrix are optional.
  - Primeval Elemental (The Drowned City) and Highland Horror (Excavation Site) are listed as optional bosses.
- **Boss portraits** for WoW Forever's dungeons are paused for now; bosses show a crest in the meantime. `/sb bosses` lists which ones have a portrait.
- Scarlet Monastery wings are learned per door the first time you kill a boss behind it.

## 2.14.0

### Everyone
- **Resize the scoreboard:** drag its bottom-right corner, from 60% to 140%. Everything grows and shrinks together, and the size is kept. **Reset size** in settings (or right-clicking the corner) puts it back.
- **Lock the window** in settings stops the scoreboard being moved or resized.
- **Settings rearranged** into two columns of groups: Window, During a run, Run history, and (on WoW Forever) when a run counts as cleared, Directions and Blacklist. Window size has its own − / + too, 5% a click.
- **Preview the in-run frame** from settings: it shows with a sample run in the detailed view, in front of everything, so you can place it outside a run. Drag it to move it, drag its corner to resize it (60% to 160%), right-click for another view. **Reset size** and **Done** sit under it (right-clicking its corner resets the size too).
- **The in-run frame's bottom row** sizes each column to fit, so "Gold looted" is no longer cut off and the spacing is even.

### WoW Forever
- **Directions in the air:** click a dungeon marker while you're on a flight and the steps start from where you'll land ("Land at Crossroads", then what comes next), with the arrow and the line on the map. Works for any flight you take, not just the ones the directions picked.
- **Blacklist: a warning when someone on it invites you,** with your note shown under the invite box before you accept.
- The warning about a blacklisted player in your group no longer repeats after a `/reload` or relog while they're still with you.
- The blacklist is now opened from the skull button in the header; its warning toggle is under Blacklist in settings.
- The hint at the bottom of the blacklist window now fits.

## 2.13.0

### WoW Forever: a blacklist
- **Keep a list of players you'd rather not group with, each with a note.** Right-click someone on their portrait, in chat, in the Looking For Group window or on the scoreboard and choose **Add to blacklist**. The same menu changes the note or removes them.
- **A warning when one is in your group:** a line in chat with your note, a message on screen and a sound, once each time they join. Turn it off with **Warn about blacklisted players** in settings.
- **Looking For Group:** a listing gets a red border when anyone in it is on your blacklist, and their name shows in red in the group's tooltip. Right-click a listing to blacklist the leader or anyone else in the group.
- On the scoreboard their row gets a red border, and your note shows when you hover them anywhere.
- **The list:** the skull button in the header, `/sb blacklist`, or Blacklist in settings. Click someone to change the note; the cross removes them. Shared by all your characters.

### WoW Forever: directions
- **Your hearthstone, Astral Recall and mage teleports** are used when they're ready and save real time. Where each one lands is learned the first time you use it, for all your characters; the main inns are built in.
- **Flight masters:** the new ones in the Riverglades, Mount Hyjal and on Dun Morogh's coast, and Horde and Alliance spots where each side has its own. Opening a flight map now teaches all your characters on that side where they stand.

### WoW Forever: gold
- **Gold counts only coin you loot,** not vendor sales, trades, mail or quest rewards.

### Everyone
- **Settings are shared by all your characters,** so an alt starts with yours instead of the defaults.
- **The scoreboard opens where you left it.**
- **Sharper text** throughout, and plainer check boxes in settings.

## 2.12.1

### Fixes
- **WoW Forever: gold and XP after a /reload or login inside a dungeon.** A run could count your whole purse and XP bar as gained. Nothing is read now until the loading screen is over.
- **Runs nothing happened in aren't saved.** Stepping into a dungeon and out again (no pull, no boss, nobody dead, nothing killed or looted) no longer leaves an empty run in your history, under any clear rule.
- **Saving a run can't lose it.** An error in one part of saving (the meter, the Stats summary) no longer stops the rest; if the save itself fails, the run is kept and saved at your next /reload or login.
- **Item levels and specializations:**
  - A player who can't be inspected is tried a few times, further and further apart, instead of every couple of seconds for the whole run.
  - Nothing is inspected while your own Inspect window is open, and it's no longer cleared.
  - An inspect meant for someone else is never taken as another player's numbers.
  - Your own item level is read directly.

### WoW Forever
- **Alcaz Prison, Blackmaw Hold and Shaper's Terrace have their bosses,** so runs there show boss progress and can be cleared.
- More boss portraits for Krol'dok Stronghold, the Drowned City and the three above, and the rares newly found in them.

### Lighter
- The directions arrow does far less work each frame (it turns every frame; where you are and the text ten times a second).
- Outside a dungeon the addon no longer reacts to group, pet and combat changes it has no use for.

## 2.12.0

### The clock starts at the first pull
- **A dungeon run's timer waits for the first pull:** it sits at 0:00 until you or your group get into combat (or a boss fight starts), so waiting for the group or summons doesn't count, and there's no need to abandon and restart a run for an accurate time.
  - Group members count when they're near you or in the dungeon with you, not when they're fighting their way there outside.
  - Leaving before anyone pulls drops the waiting run; you get a fresh one when you come back in.
  - Keystones keep the game's own timer.
  - On by default: **Start the clock on the first pull** in settings.

## 2.11.3

### WoW Forever: directions
- **Flight masters you haven't learned yet count:** the way can start at one near you, since talking to it learns it, instead of a long run to one you know.
- **A smoother arrow,** with clean edges at any angle, and **bigger text** under it.

### Fixes
- Opening the world map in combat no longer shows an "action blocked" error.

## 2.11.2

### Fixes
- **Deleting a run from history asks first:** the X turns red and the run shows "Delete?"; click again within 3 seconds to delete it.
- "Start new run" no longer shows over the Stats page's tabs.

## 2.11.1

### WoW Forever: directions
- **Boats and zeppelins go where Forever's do:**
  - The zeppelin towers outside Orgrimmar and Undercity, and at Grom'gol, point to where you board at the top, so the arrow no longer turns you round on the stairs.
  - Every dock is at the right spot.
  - The Alliance boats follow Forever's routes: Stormwind to Auberdine, and the one-way loop from Auberdine to Menethil Harbor to Southshore and back.
- **New ways across:**
  - The Deeprun Tram between Stormwind and Ironforge.
  - The boat between Powderfuse Port (Riverglades) and Steamwheedle Port (Tanaris).
  - The airships to Valanaar on Zephras Isle, from Mulgore (Horde) and Dalaran (Alliance).
- **Directions on Zephras Isle,** and to Krol'dok Stronghold by boat.
- The route on the world map is a thin, light line, easier to see the map through.

## 2.11.0

### WoW Forever: the way to any dungeon
- **Dungeon entrances on the world map:** every Forever dungeon's entrance is marked on its zone's map and on the continent's. Hover a marker for the dungeon and its levels; wings that share a door share a marker.
- **Click a marker for directions:** an arrow above your character points the way, with the step you're on ("Run to the flight master: Camp Taurajo", "Fly to Camp Taurajo", "Run to Razorfen Kraul"), the distance and the time left at your current speed.
  - The route uses the flight paths you know and the boats and zeppelins between continents, and is worked out again as you go, so a detour or a skipped step just leads to the next.
  - It prefers the flight master in the dungeon's own zone, the way players go, instead of a closer one over the hills.
  - The arrow keeps pointing on flights, boats and zeppelins, and after a `/reload` in the air.
  - Shift-click the arrow to stop, or click the marker again. Right-click goes through to the game, so turning your character over it is fine. Drag it wherever you like.
- **The route on the world map:** a thin line from you through each stop to the dungeon, with a dot at each stop. It follows you while the map is open.
- **Take flights automatically** (in settings, off by default): when the next step is a flight, talking to the flight master skips straight to the flight map and takes that flight. Hold Shift to pick your own.
- `/sb routedebug` shows why a route was chosen and the best alternatives.

### Fixes
- The single-line in-run frame sits centred in its bar.

## 2.10.1

### WoW Forever
- **Scarlet Monastery wings are recognised much sooner,** usually on the way in or within the first pull, instead of only at the first boss:
  - **The door you came in by:** the addon notes where you stood outside before the loading screen. The Library and Graveyard doors are known; the Armory and Cathedral doors are learned the first time you run them.
  - **The room you're in:** the area name under the minimap.
  - **The trash you kill:** mobs found in only one wing (a Scarlet Wizard means Cathedral) settle the wing on the first kill. This works for Dire Maul and Blackrock Spire too.
  - A boss still has the last word if anything disagrees.
- Leaving one wing and walking into another starts a new run instead of carrying on the old one.
- **XP tooltip in the in-run frame:** hover the Experience line for the dungeon's XP and the quests' XP, each with its share, and what each quest gave.
- `/sb wingdebug` shows what the wing check sees, for when a wing isn't recognised.

## 2.10.0

### New: the in-run frame
A small frame that shows how the run is going while you play. It's on by default; turn it off under "In-run frame" in settings or with `/sb compact off`.
- **Mythic+:** the timer and time left, a bar marking the +3, +2 and +1 times, every boss with its kill time, your best time and how far ahead or behind you are, enemy forces with the count and how much the last pull gave, deaths and the time they cost, and your pace against your best run of that key. Hover the deaths for who died. Shift-click the frame to post the time left to your party.
- **WoW Forever:** the dungeon and its level range, the clock, the bosses, experience (dungeon and quests), mobs killed, deaths and gold looted.
- **Three styles:** detailed, compact and a single line. Right-click the frame to switch. Left-click opens the scoreboard; drag it wherever you like.
- **Try it anywhere:** `/sb compact demo` plays out a sample run in fast-forward, with a different dungeon each time.

### Mythic+
- The live timer now matches the game's own, deaths included. Keys you've already saved are converted to the same clock, so old and new runs compare fairly.
- Run comparison: every bar shows its time, including each boss kill, and the labels stay clear of the lines between bars. No bar runs outside the window any more.
- Key upgrades use bronze for +1, silver for +2 and gold for +3, everywhere.

### WoW Forever
- **Mobs killed counts every kill,** including grey mobs and kills at max level, not only ones that gave XP. Kills are seen on enemy nameplates, your target and your group's targets, and a kill that also gave XP is counted once. Keep enemy nameplates on for the best count.

### Fixes
- The lines between bars on the run comparison chart are smoother.
- If something goes wrong in the in-run frame or a delayed check, you get one line in chat instead of an error popup.

## 2.9.2

### WoW Forever
- **Quest XP counts with the run:** when you finish a quest's objectives inside a dungeon, its reward XP and gold are added to the run straight away, without waiting for you to hand it in. The XP shows as a two-colour bar in the header, on the "This run" tooltip and under "XP a run" on the Stats page: purple from the dungeon, yellow from quests. The tooltip gives each quest's reward. A quest handed in inside the dungeon isn't counted twice.

### Mythic+
- The Keys tab's dungeon table now has its column names. Hover one for what it counts.

### Fixes
- Column names show again on every Stats page table.
- Lines on the rating chart and the run comparison chart are smooth at any angle, instead of turning into dots on a slope.

## 2.9.1

### New for Mythic+
- **Keys tab on the Stats page:**
  - **Your rating, key by key:** a chart with a line per character. Each key is a diamond coloured by how it went: gold for +3, bronze for +2, white for +1, red over time. Hover one for the dungeon, the level and the rating it took you to.
  - **Per dungeon:** keys run, how many were timed, the average upgrade, your highest key timed and your highest key run. Click a dungeon for all its runs.
  - **By level:** how many keys of each level you timed, so you can see where it starts getting hard.
- Keys already on the Stats page pick up their upgrade and rating from your run history where it still has them.

### Fixes
- Loot is no longer listed twice for a groupmate who also runs Mythic Scoreboard.
- Gear you get after leaving the dungeon, such as from the Great Vault, no longer lands on your last run.
- Loot already saved twice is cleaned up automatically the first time you log in.
- **New:** `/sb removeloot`, then Shift-click an item into the line, takes that item off your runs from the last day and off the Stats page, for anything that ended up on a run but wasn't from it.
- A boss the addon had marked as reset (nobody was fighting) now turns into a kill if the game reports the kill afterwards.
- Deaths after a dungeon is cleared stay off the run even if you log out and back in, or restart your computer, before leaving.

## 2.9.0

### New for Mythic+
- **Key upgrades at a glance:** three diamonds show how many levels the key went up: one filled for each of +1, +2 and +3, all hollow for a key that went over time. They appear in the scoreboard's header and next to each key in the run history.
- **+3, +2 and +1 on the timeline:** the time axis is marked where the key would go up three levels (60% of the timer), two (80%) and one (the timer). A mark turns bronze if the key beat it, and hovering one shows how far inside or over it you finished.
- **Your rating change:** after a key, the header shows your new rating and what it gained ("Rating 2,845 +18"), and the gain also appears under your rating in your row.
- **Specializations:** each player's tooltip now shows their spec and role, for example "Holy Paladin · Healer".

### Run history
- **All your characters in one list:** the history list now shows the runs of every character on your account, newest first, with each character's name in their class colour. Switch between "All characters" and "This character" at the top. Another character's runs show up once that character has logged in with this version.
- You can view another character's run, with that character's row highlighted, but only that character can delete it.
- The history list is now wide enough for long dungeon names, so they are no longer cut short.

### Other changes
- **Start new run:** if you abandon a run while still inside the dungeon, a "Start new run" button appears in its place. It starts a fresh run from that moment, without having to leave and come back in. That's handy when groupmates died on their way in, or took a long time to arrive.
- The completion marker on the timeline now sits right against the last boss's bar and ends the timeline, drawn to your screen's exact pixels at any UI scale. Time spent in the dungeon after the final boss (looting, waiting to leave) is no longer drawn after it.
- **New:** `/sb demo` shows a sample finished key, so you can see how keys look without running one. Add 0 to 3 for the upgrade it got (`/sb demo 3`). The sample is never saved.

### Fixes
- Other windows no longer show through the scoreboard. The history list, Settings and the Stats page's menus now stay above the window but below tooltips, so a tooltip is never covered by them.
- Long column names and run times on the Stats page (Best, Typical, and "Deaths/run" in some languages) are no longer cut short.
- WoW Forever: quests only count as completed in a run when you made progress on them during it. Picking up and handing in quests already done no longer adds to the count.
- A boss fight that the game never reported as ended now closes when the group leaves combat or pulls another boss.

## 2.8.0

### Now in your language
- Mythic Scoreboard is fully translated into German, French, Spanish, Portuguese, Italian, Russian, Korean and Chinese (Simplified and Traditional). Every window, tooltip and chat message follows your game's language.
- Russian, Korean and Chinese text uses the game's own fonts, so nothing shows up as empty boxes.
- On English and European clients, player names in Cyrillic, Korean or Chinese now display correctly.
- Gold amounts and large numbers use your language's formatting.
- New: `/sb lang <code>` (for example `/sb lang deDE`), then `/reload`, shows the addon in another language without changing your game's. `/sb lang off` switches back.

### WoW Forever
- The scoreboard now recognises dungeons on non-English clients, with level ranges and boss progress.
- Krol'dok Stronghold now tracks its bosses, and The Drowned City is supported.
- Lorgus Jett in Blackfathom Deeps is now optional, since he doesn't always spawn. Killing Aku'mai clears the dungeon.

### Fixes
- Fixed a boss staying "In combat" forever when the game never reported the fight ending. The fight now closes once combat is over, as a kill if the boss died or as a reset if not.
- Deaths after a dungeon is cleared (while looting or exploring) no longer count against the run.
- The run timeline's completion marker is now evenly spaced and lines up exactly with the last boss.
- Fixed the run number sometimes not showing in the history dropdown.

## 2.7.0

### WoW Forever
- **Run stats:** the header and the Stats page now show what a run did for you: experience and levels gained, kills, quests completed, gold looted and reputation.
- Dungeon wings are named and tracked separately: Scarlet Monastery, Dire Maul, Stratholme and Blackrock Spire.
- Running back after a wipe pauses the run under the "leaving" clear rule, and time spent logged out no longer counts towards a run's time.

### Mythic+
- Key results come straight from the game: the official time and whether it was in time, the timer for the dungeon, and the time lost to deaths. Ratings are coloured the way the game colours them.

### Fixes
- Retail Normal and Heroic dungeons are now marked as cleared.
- Each death keeps its own recap of the hits that caused it.
- Runs are no longer lost when logging in on another computer, starting a key while a run is paused, or clearing history while a run is paused or finishing.
- Players with the same name from different realms are kept apart.
- Deaths are still counted after the game's damage meter restarts.
- Loot from end-of-dungeon chests now appears on the Stats page.
- The history dropdown scrolls when it has more runs than fit.
- The Stats page updates straight away after any change.
- The timeline draws faster, especially for runs with many bosses.

## 2.6.0

### New
- **Damage and Healing columns:** the scoreboard now shows each player's total damage done and total healing done, next to DPS and HPS.
- **Run comparison:** on the Stats page, pick any two runs of a dungeon to see them side by side: both runs on one timeline, where one pulled ahead of the other, and a boss-by-boss table of kill times, fight lengths, trash time and your DPS.
- **Stats across all your characters:** see every character's runs together, or pick one character.
- **Loot history:** a new Loot tab on the Stats page lists every piece of gear that dropped for you, with the boss and the run it came from.
- **Minimap button:** left-click opens the scoreboard, right-click opens the Stats page, drag to move it. Can be turned off in Settings.
- **Abandon a run by hand:** an Abandon button (click twice to confirm) or `/sb abandon`.

### Changed
- Boss medallions on the timeline no longer overlap. Names and "Killed at" times stay readable, and crowded bosses move aside on a bent line.
- Numbers line up in their columns, including plain numbers next to "K" values.
- The bars under DPS and HPS now also show for players doing real off-healing, not just healers.
- The final boss clear setting now says plainly that it waits for the other required bosses, or for you to leave the dungeon.

### Fixed
- The green completion line overlapped the last boss's bar on the timeline.

### Performance
- Big performance pass: the scoreboard no longer leaves unused UI objects behind as it redraws, reads the damage meter far less often, and runs nothing outside dungeons.
- The window is built the first time you open it, not at login.
- Fixed nameplate labels piling up in the open world.
- Saved files are smaller (about a third smaller on our test characters). Existing data is converted once at first login, with nothing lost.

## 2.5.0

### New
- **Stats page**: every run is now kept in a permanent archive, even after it drops out of history. Open it with the new button in the header or `/sb stats`. It shows each dungeon's runs, clear rate, best and typical times, recent runs and who you've played with.
- **Per-boss breakdown**: click a boss on the run timeline to see damage, healing, deaths, interrupts and loot for just that fight. Click it again, or "Whole run", to go back.
- **Boss times on the Stats page**: each dungeon lists its bosses with your fastest and typical fight lengths and your best DPS against them.
- **Managing stats**: remove a single run from the Stats page, or reset all stats without touching your run history.
- The settings, close and history buttons now glow on hover, like the stats button.
- Short boss fights now show their length under the timeline bar.

### Changed
- Leaving the dungeon before a run is finished (releasing after a death, a repair trip) now pauses the run. Come back within 30 minutes and it carries on.
- A cleared run's time now stops at the kill that cleared it, so time spent looting or chatting afterwards no longer counts.
- Dungeons whose final boss can be killed early (like Ruins of Lordaeron) are marked cleared only once every required boss is down, or when you leave after killing the final boss.
- WoW Forever: players are shown with their full names ("Jay Breezy" instead of "Jay").
- The "Cleared" colour now fits the theme better.

### Fixed
- Runs were marked abandoned, and a new run started, after dying and releasing or zoning out and back in.
- Runs already split in two by that bug are joined back into one, in both run history and stats.
- Stats for other group members sometimes didn't fill in.
- A UI reload during a run lost its cleared status.
- Picking a saved run from history during a live run kept showing the live run.
- Tooltips on the scoreboard and Stats page disappeared after a second.
- Menu panels could overlap each other.
- Clicking a boss on an abandoned run's timeline did nothing.
