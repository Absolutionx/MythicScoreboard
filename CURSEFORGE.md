# Mythic Scoreboard

**A scoreboard for every dungeon run, for World of Warcraft: Midnight and WoW Forever.**

Mythic Scoreboard follows your group through each dungeon: damage, healing, deaths, interrupts, dispels and loot, every boss kill on a timeline, and a permanent record of every run across all your characters. On WoW Forever it also tracks what each run did for you: experience, kills, quests, gold and reputation, and adds a group finder and a raid scoreboard (a work in progress, ready for Forever's raids).

---

## The in-run frame

A small frame that shows how the run is going while you play. It's on by default; drag it anywhere.

**Mythic+**
- The timer and time left, matching the game's own, with a bar marking the +3, +2 and +1 times
- Every boss in the dungeon from the start, with its kill time, your best time at that key level, and how far ahead or behind you are
- Enemy forces with the count, and how much your last pull gave
- Deaths and the time they cost (hover for who died)
- Your pace against your best run of that key

**WoW Forever**
- The dungeon and its level range, the clock and the bosses
- Experience from the dungeon and from quests (hover for the split and each quest's reward)
- Mobs killed, deaths and gold looted

**Three styles:** detailed, compact and a single line. Right-click to switch, left-click to open the scoreboard, Shift-click to post the time left to your party.

Try it anywhere with **Preview the in-run frame** in settings (or `/sb compact demo`): it plays out a sample run in fast-forward, so you can drag it into place and resize it from its corner.

---

## The scoreboard

- **Every player's numbers:** damage and DPS, healing and HPS, deaths, interrupts and dispels, with class colours and each player's spec and role
- **Boss timeline:** every boss fight on one line, with kill times. Click a boss to see damage, healing, deaths, interrupts and loot for just that fight
- **Death recaps:** each death keeps the hits that caused it
- **Loot:** who got what, from which boss
- **Mythic+ results:** the official time, the key's upgrade (bronze +1, silver +2, gold +3), the +3/+2/+1 marks on the timeline, and your new rating and what it gained
- **Run history:** the runs of every character on your account in one list, newest first

---

## The Stats page

Every run is kept in a permanent archive, even after it drops out of history. Open it with `/sb stats` or the button in the header.

- **Per dungeon:** runs, clear rate, best and typical times, and each boss's fastest and typical fight length
- **Run comparison:** pick any two runs of a dungeon to see them side by side on one timeline, with every boss kill and where one pulled ahead
- **Keys tab (Mythic+):** your rating key by key on a chart with a line per character, keys run and timed per dungeon, average upgrade, highest key timed, and how many keys of each level you timed
- **Loot tab:** every piece of gear that dropped for you, with the boss and the run it came from
- **All your characters together,** or one at a time

---

## The group finder (WoW Forever)

Looking For Group in its own window, with what the addon knows about every player. Open it with the **Groups** button under the scoreboard's close button or `/sb groups`; in settings you can add a floating button, or have the game's Looking For Group key open it instead.

**Find a group**
- Search by dungeon or leader, or pick a dungeon from the **Dungeons** list. A single dungeon is searched for on its own, so you see all of its groups
- One line per group: its dungeons, leader, play style, how long it's been up, how far you'd travel and the roles it has
- **What the addon knows,** on the same line: your record in that dungeon (first time, or your clears and best time), who in it you've played with, whether you're at your instance limit, and anyone from your blacklist
- Click a group to see each member's level, where they are and how far that is from the dungeon, with Directions and Message buttons
- **Filters:** your level, needs your role, has a tank or a healer; hide full groups, groups at your instance limit, players on their own, your class, or a class twice

**List your group**
- Pick the dungeons, your role, play style, a comment and whether new players are welcome; change it later without relisting
- How long you've been listed, at the top of every tab

**Who wants in**
- Everyone who asks to join, invites you or whispers you while you're listed, in one list
- What's known about each of them: class, race and level, role, what they listed for, Friend and Guild tags, runs you've done together, your blacklist note, and where they are and how far from the dungeon
- **Invite, Accept, Decline, Message and Blacklist,** one click each. Accepting an invite fills in the game's role popup with your role
- **Your blacklist works here too:** their invites can be turned down for you (with Undo), and their requests shown in red or left out

---

## Raids (WoW Forever, work in progress)

A raid scoreboard, ready for WoW Forever's raids. Until they open, it shows sample raids so you can see what's coming, and says so with a **Work in progress** tag. Comments and suggestions are welcome: click the tag for the CurseForge and GitHub links.

- Open it with the **Raids** button under the scoreboard's close button, or `/sb raid 10`, `/sb raid 20` or `/sb raid 40`. Inside a raid, `/sb` opens it
- **Overview** of the whole raid by role (tanks, healers, damage): loot, deaths, damage taken, damage, healing, interrupts and dispels
- **Stat tabs** that rank everyone like the game's damage meter: class and role icons, the amount, per second and a bar in the class colour
- **Boss timeline:** every pull as a kill or a wipe, boss portraits with kill times, and deaths marked by class. Click a boss for that fight alone; hover the trash between bosses for how long it took and who died
- **Hover anything for more:** a player's damage and healing by spell, dispels by type and deaths; an item and who looted it
- **Run history** to look back at any raid

---

## Made for WoW Forever

- Every Forever dungeon with its level range and bosses, on any client language
- **Run stats:** experience and levels gained (from the dungeon and from quests, the moment a quest's objectives are done), mobs killed, quests completed, gold looted and reputation
- **Every kill counted,** including grey mobs and kills at max level
- **Dungeon wings tracked separately:** Scarlet Monastery, Dire Maul, Stratholme and Blackrock Spire. Scarlet Monastery wings are recognised as you walk in, from the door you used, the room you're in or the first wing-only trash you kill
- Running back after a wipe pauses the run; time logged out doesn't count
- **Dungeon entrances on the world map,** with each dungeon's levels
- **Directions to any dungeon:** click its marker for an arrow above your character, step-by-step directions using the flight paths you know, boats and zeppelins between continents, and your hearthstone, Astral Recall or mage teleports when they save time, with the distance and the time left, plus the route drawn on the world map
- **Take flights automatically** (optional): talking to the flight master goes straight to the flight on your route
- **A blacklist with notes:** right-click a player (in your group, the Looking For Group window or the scoreboard) to add them. You're warned when one is in your group, and their listings get a red border in Looking For Group

---

## And also

- **Fully translated:** English, German, French, Spanish, Portuguese, Italian, Russian, Korean and Chinese (Simplified and Traditional), using the game's own fonts
- **Light on your game:** nothing runs outside dungeons, and the windows are built only when you first open them
- **Resize and lock the scoreboard:** drag its corner to make it bigger or smaller, or lock it in place
- **Minimap button:** left-click for the scoreboard, right-click for the Stats page
- **Your choice of when a run counts as cleared,** which difficulties to track and how many runs to keep, shared by all your characters

---

## Commands

| Command | What it does |
|---|---|
| `/sb` | Open the scoreboard |
| `/sb stats` | Open the Stats page |
| `/sb compact` | The in-run frame: `demo`, `detailed`, `compact`, `minimal` or `off` |
| `/sb demo` | A sample finished key (add 0 to 3 for its upgrade) |
| `/sb abandon` | Abandon the current run |
| `/sb removeloot` | Take a wrongly recorded item off your runs (Shift-click the item into the line) |
| `/sb lang <code>` | Show the addon in another language (`/sb lang off` to switch back) |
| `/sb autoreset` | Reset the game's damage meter when you enter a dungeon |
| `/sb clear` | Clear run history (your stats are kept) |
| `/sb blacklist` | WoW Forever: your blacklist |
| `/sb groups` | WoW Forever: the group finder |
| `/sb raid 10`, `20` or `40` | WoW Forever: the raid view (work in progress) |
| `/sb routedebug` | WoW Forever: why the directions chose their route |
| `/sb help` | All commands |
