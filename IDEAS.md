# Ideas to come back to

Not committed. Small fixes found while testing the 2.17.8 memory fix:

- Gold looted: before any gold drops, the in-run frame shows a bare "0c". Show a dash until the first coin.

## Performance review (Nov 29), to come back to

DONE on branch perf (to release Nov 30, user happy in game): the group finder
stutter (40 relayouts per search -> one, read and draw on separate frames),
items 1-6 except the lazy settings popup, and the small cleanups except the
floating button poll and the meter's changed-flag. Also done: settings popup
built on first open. Archive v8 (group members and kills as strings, loot
item string dropped where the link has it: ~1/3 smaller) was built, checked
identical on the user's real data, then REVERTED at the user's request
(commit d603e09, reverted by 23743c2): revisit when they're comfortable. Left as is: history
saved in both files (deliberate since 2.17.4: the character keeps its runs if
the account file is lost). Still open: drawing only visible group finder rows.

Next release (Nov 30): these fixes. Most noticeable in game (user): a split-second
stutter when searching or refreshing the group finder. Look at that first:
- GroupListings reads every result at once (up to ~200: GetSearchResultInfo,
  member counts, activity lookups, AtLimit per listing (InstanceLimit.lua:112
  recomputed each time), Distance, records) in the one frame the results arrive.
  Spread over frames, or cache per-search context (AtLimit once per dungeon).
- First search of a session: ZoneMap's 3,200-ID C_Map scan (item 5 below) can land here.
- Travel times queued after: 3 ms/frame budget (cut to ~1 ms), and each
  PlanRoute rebuilds the graph (item 2 below).
- Measure in game: /sb groups trace with debugprofilestop() timings around
  GroupListings, the list redraw and the travel worker.

Worth fixing (one batch, no visible change, retail included):
1. Stats Loot tab fills all MAX_LOOT=500 rows (~6,500 widgets) on first visit, re-fills all on every visit (UI_StatsLoot.lua:224 FillLoot). Draw only the visible ~20 rows, refill on scroll.
2. Route planner rebuilds its graph every PlanRoute (~83 KB garbage each; Travel.lua Places :469, FlightMasters :252, Leg :532, OnContinent :88 string keys). Twice per route every 2 s while navigating (~150 MB/h), up to 30 per group-finder refresh. Cache fixed nodes per faction/continent (reset on new flight path), cache FM-to-FM legs. Also ZoneAt cache (Travel.lua:288) grows per player position all session.
3. SplitAbbrev (UI_Theme.lua:261) builds the units table (4 tables) per call: ~21 MB/h with scoreboard open in a run. Make it a file constant.
4. First scoreboard open also builds BuildStatsView (UI.lua:582, 360 widgets) and BuildSettingsPopup (UI.lua:608, 341): build on first use.
5. Group finder zone learner (GroupFinder.lua ~1270) calls ZoneMap, whose first call scans C_Map IDs 1..3200, on the first zone change each session even if the finder is never opened. Learner should only check placesFlat/learned; build zoneMaps lazily or over frames.
6. RefreshStats (UI_Stats.lua:~643) calls MS:LootHistory() (sorts all archived loot) just for the "Loot N" tab label. Count directly; build the list when the tab opens; clear _memo in CloseStats.

Longer term (touch saved data, own change):
7. Archive entries are 0.9-2.4 KB on disk, 3-6 KB in memory (Archive.lua:20 says ~300 bytes). At MAX_RUNS 2000: ~3.5 MB disk, ~9 MB memory per character, all characters loaded every login. Compact format (packed group/boss strings, loot as item string + quality) ~3x smaller, or trim old entries.
8. History saved twice (MythicScoreboardDB.runs and AccountDB.chars[key].history, History.lua:78); every alt's history loaded on every character. Keep a trimmed account copy.

Small cleanups:
- Trends tab recomputes TrendRuns/TrendSeries every visit (UI_StatsTrends.lua:607): cache by dungeon/range/metric/StatsRevision.
- UI_RaidDemo.lua:271-290 builds sample raids at load (~165 KB): build on first use.
- raidDump (UI_Raid.lua:1524) and groupDump (GroupFinder.lua:878) never expire: same 24 h rule as travelDump (Persist.lua:98).
- Meter: PetOwnerForSource (Meter.lua:143) retries unmatched pets every poll (tooltip reads): remember failures ~15 s. SnapshotFromDamageMeter always reports changed (Meter.lua:335): only Changed("run") when shown values change; GUID->player map instead of scans.
- UpdateLive (UI_TimelineMarks.lua:474) re-anchors 10x/s though it shows whole seconds.
- UI_StatsLoot.lua:55 permanent GET_ITEM_INFO_RECEIVED listener defeats WatchItemInfo.
- RunStats.lua:271 CheckUnit builds Debug args when debug is off.
- Group finder: travel worker budget 3 ms/frame -> ~1 ms (GroupFinder.lua:148); floating button polls MyListing/GroupRequests every second (UI_GroupFinder.lua ~1599); instance limit recomputed per listing (GroupFinder.lua:101).
- Events.lua:160 GROUP_ROSTER_UPDATE schedules two timers per event; share one.
- Not worth it: splitting locales into a load-on-demand addon.
