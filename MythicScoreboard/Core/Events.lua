-- Game events, routed to where they're handled.
--
-- Run start/pause/resume/end and the location check: Lifecycle.lua.
-- Cleared runs and saving them: Completion.lua. Bosses and deaths:
-- Encounters.lua. Loading saved data: Bootstrap.lua.

local MS = _G["MythicScoreboard"]
local IsSecret = _G["MythicScoreboard"].IsSecret

local MYTHIC_PLUS = MS.MYTHIC_PLUS

local function IsKey(run) return run and (run.keystoneLevel or 0) > 0 end

local function SyncRoster()
    if not MS.inDungeon or not MS.currentRun then return end
    if GetNumGroupMembers() == 0 then return end
    local present = {}
    for _, unit in ipairs(MS:GroupUnits()) do
        local p = MS:EnsurePlayer(unit)
        if p then present[p] = true end
    end
    for _, p in pairs(MS.currentRun.players) do
        if not present[p] then p.left = true end
    end
end

-- An unfinished key ends (reset, or the group gone): saved as it stands.
local function EndUnfinishedKey()
    if MS.inDungeon then MS:FinishRun(false, false) else MS:CommitRun({ completed = false }) end
end

-- ── Handlers ───────────────────────────────────────────────────────────────
local H = {}

function H.PLAYER_LEAVING_WORLD() MS:FlushSave(); MS:MirrorHistory() end
-- Logging out or /reload: as above, and leftovers cleared (Persist.lua).
function H.PLAYER_LOGOUT() H.PLAYER_LEAVING_WORLD(); MS:TidySavedData() end

function H.PLAYER_ENTERING_WORLD()
    -- Reload inside a run: the run was restored at ADDON_LOADED.
    if MS.inDungeon then MS:WarmPetCache(1.0, 3.0, 6.0) end
    MS:ScheduleLocationChecks()
end

function H.ZONE_CHANGED_NEW_AREA() MS:ScheduleLocationChecks() end
H.PLAYER_DIFFICULTY_CHANGED = H.ZONE_CHANGED_NEW_AREA

function H.CHALLENGE_MODE_START()
    local mapID = C_ChallengeMode.GetActiveChallengeMapID and C_ChallengeMode.GetActiveChallengeMapID()
    if not mapID then return end
    local run = MS.currentRun
    local name, level = MS:CurrentDungeonName(), MS:CurrentKeystoneLevel()

    -- Same dungeon and level, unfinished: carry on rather than restart.
    if IsKey(run) and not run.completed and run.dungeonName == name and run.keystoneLevel == level then
        MS:SetRunState("active")
        MS:WarmPetCache(1.0, 3.0)
        return
    end
    if IsKey(run) and not run.completed then
        EndUnfinishedKey()                  -- a different key: save the old one first
    elseif MS.inDungeon then
        MS:DiscardCurrentRun()              -- the placeholder from before the key went in
    end

    MS:AutoResetMeter(); MS:BeginRun()
    MS:ForgetPets()
    MS:WarmPetCache(1.0, 3.0)
end

function H.CHALLENGE_MODE_COMPLETED(_, _, totalTimeMs, onTime)
    MS:OnKeyCompleted(totalTimeMs, onTime)
end

function H.CHALLENGE_MODE_RESET()
    if MS.inDungeon then
        MS:FinishRun(false, false)
    elseif MS.currentRun and not MS.currentRun.completed then
        MS:CommitRun({ completed = false })
    end
end

function H.PLAYER_REGEN_ENABLED()
    if MS.inDungeon then
        MS:OnCombatEnded()
        MS:NotePullEnd()
    end
end
function H.PLAYER_REGEN_DISABLED()
    local run = MS.currentRun
    if run then run._combatEndedAt = nil end
    if MS.inDungeon then MS:StartClock(); MS:NotePullStart() end
end

-- Someone in the dungeon with you pulled (you may be behind, out of range):
-- the clock of a run waiting for its pull starts. Not someone fighting their
-- way to the dungeon outside. UNIT_FLAGS comes for every unit the game shows,
-- all the time: listened for only while a run is waiting for its pull.
local function OnUnitFlags(_, unit)
    local run = MS.currentRun
    if not (run and run._waitingForPull and MS.inDungeon) then return end
    if type(unit) ~= "string" or not (unit:find("^party%d") or unit:find("^raid%d")) then return end
    if MS.InCombatUnit(unit) and MS:InDungeonWithMe(unit) then MS:StartClock() end
end
local watchingPull = false
MS:WatchRunState(function()
    local run = MS.currentRun
    local want = run ~= nil and run._waitingForPull == true and MS.inDungeon == true
    if want == watchingPull then return end
    watchingPull = want
    if want then MS:On("UNIT_FLAGS", OnUnitFlags) else MS:Off("UNIT_FLAGS", OnUnitFlags) end
end)
MS._WatchingPull = function() return watchingPull end     -- for tests

-- encounterID is the dungeonEncounterID (as in EJ_GetEncounterInfoByIndex's
-- seventh value), not the journal's own encounter ID.
-- (WoW Forever: the boss is known by the encounter's ID first, whatever the
-- game calls it; Forever.lua: ForeverEncounterName.)
local function EncounterName(encounterID, bossName)
    if MS.ForeverEncounterName then return MS:ForeverEncounterName(encounterID, bossName) end
    return bossName, nil
end

function H.ENCOUNTER_START(encounterID, bossName)
    if not MS.inDungeon then return end
    bossName = EncounterName(encounterID, bossName)
    MS:StartClock(); MS:BossPull(bossName or "Boss", encounterID)
end

function H.ENCOUNTER_END(encounterID, bossName, _, _, success)
    if not MS.inDungeon then return end
    local also
    bossName, also = EncounterName(encounterID, bossName)
    if success == 0 then
        MS:BossWipe(bossName or "Boss", encounterID)
    elseif success == 1 then
        local killedBoss = MS:BossKill(bossName or "Boss", encounterID)
        MS:SnapshotBossProgress(killedBoss)
        -- The fight ended other bosses too (Gyth with Rend).
        for _, other in ipairs(also or {}) do MS:BossKillSeen(other, nil, "event") end
        if MS:CurrentDifficulty() ~= MYTHIC_PLUS then MS:CheckClearedAfterKill(killedBoss) end
    end
end

function H.SCENARIO_CRITERIA_UPDATE()
    MS:UpdateEnemyForcesProgress()
    MS:OnScenarioCriteriaUpdate()
end

function H.PLAYER_DEAD() if MS.inDungeon then MS.PollDeaths() end end

-- (a burst of roster changes: one look two seconds on, not one for each)
local rosterLater = false
local function RosterSettled()
    rosterLater = false
    MS:RebuildPetGUIDCache()
    MS:Changed("run")
end

function H.GROUP_ROSTER_UPDATE()
    MS:InvalidateGroupUnits()
    local run = MS.currentRun
    if not run then return end               -- no run: nobody to keep track of
    if run._suspended and GetNumGroupMembers() == 0 then
        MS:ClosePausedRun()
        return
    end
    SyncRoster(); MS:PopulateAll()
    MS:PopulateRolesAndScores()
    MS:RebuildPetGUIDCache()
    if IsKey(MS.currentRun) and not MS.currentRun.completed and GetNumGroupMembers() == 0 then
        EndUnfinishedKey()
        return
    end
    if not rosterLater then
        rosterLater = true
        C_Timer.After(2.0, RosterSettled)
    end
end

local petLater = false
function H.UNIT_PET(ownerUnit)
    -- (Pets only matter to a run; one starting looks at them all, WarmPetCache.)
    if not MS.currentRun then return end
    -- Read the pet GUID immediately: this is the window before any lockdown.
    if ownerUnit then
        local petUnit = ownerUnit .. "pet"
        if UnitExists(petUnit) then
            local ok, petGUID = pcall(UnitGUID, petUnit)
            if ok and petGUID and not IsSecret(petGUID)
                    and type(petGUID) == "string"
                    and (petGUID:find("^Pet%-") or petGUID:find("^Creature%-")) then
                local ownerName = MS:UnitPlayerName(ownerUnit)
                if ownerName then MS:NotePetOwner(petGUID, MS.ShortName(ownerName)) end
            end
        end
    end
    MS:RebuildPetGUIDCache()
    -- (looked at again a moment later, and once more: one pair of looks for a
    -- burst of pets, not a pair each)
    if not petLater then
        petLater = true
        C_Timer.After(0.5, function() MS:RebuildPetGUIDCache() end)
        C_Timer.After(1.5, function() petLater = false; MS:RebuildPetGUIDCache() end)
    end
end


-- ── Registration ───────────────────────────────────────────────────────────
-- COMBAT_LOG_EVENT_UNFILTERED and DAMAGE_METER_COMBAT_SESSION_UPDATED are
-- blocked in Midnight instances; damage is polled via C_DamageMeter instead.
-- (MS:On, in Util.lua, reports a handler's error once and carries on.)
for event, fn in pairs(H) do
    if event:find("^CHALLENGE_MODE_") then
        MS:On(event, function(_, ...) if C_ChallengeMode then fn(...) end end)
    else
        MS:On(event, function(_, ...) fn(...) end)
    end
end

-- ── Polls ──────────────────────────────────────────────────────────────────
-- C_DamageMeter every 2s (DAMAGE_METER_COMBAT_SESSION_UPDATED is blocked in
-- M+) and death state every 0.75s (UNIT_DIED via the combat log is blocked).
-- Both only run while you're in a run.
local ACTIVE = { active = true }
local function SayOnce(what, err) MS:ReportError(what, err) end
MS:StateTicker(2, ACTIVE, function()
    if not MS.inDungeon then return end
    local ok, err = pcall(function()
        if MS:SnapshotFromDamageMeter() then MS:Changed("run") end
    end)
    if not ok then SayOnce("Meter poll", err) end
end)
MS:StateTicker(0.75, ACTIVE, function()
    if not MS.inDungeon then return end
    local ok, err = pcall(MS.PollDeaths)
    if not ok then SayOnce("Death poll", err) end
end)
