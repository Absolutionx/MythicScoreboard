-- Checks run during real boss fights, by themselves: on each pull, whether
-- the add-on knows the encounter, whether the boss's name, NPC ID and health
-- can be read, and whether its yells can; at the end, whether the add-on
-- recorded the pull. Each fight's results are kept (the newest 30) and shown
-- on the Tests tab, and each line goes to the recorder too.

local Dev = _G.MythicScoreboardDev
local G, Show, MS = Dev.G, Dev.Show, Dev.MS
local _fmt = string.format

local fight                     -- the fight going on: { id, name, at, results = {} }

local function Note(status, name, detail)
    if not fight then return end
    fight.results[#fight.results + 1] = { status = status, name = name, detail = detail or "" }
    Dev.Log(_fmt("  check: %s  %s%s", status:upper(), name, detail and detail ~= "" and ("  -  " .. detail) or ""))
end

-- What the add-on knows an encounter as: its dungeon data, its raid data,
-- or one it learned.
local function Known(id)
    local D = MS and MS.ForeverData
    local e = D and D.ENCOUNTERS and D.ENCOUNTERS[id]
    if e then return _fmt("%s: %s", tostring(e[1] or e.dungeon), tostring(e[2] or e.boss)) end
    for _, raid in pairs(D and D.RAIDS or {}) do
        for _, b in ipairs(raid.bosses or {}) do
            if b.encounter == id then return _fmt("%s: %s", tostring(raid.name), b.name) end
        end
    end
    local acc = G("MythicScoreboardAccountDB")
    local learned = acc and acc.raidEncounters and acc.raidEncounters[id]
    if learned then return "learned: " .. tostring(learned) end
    return nil
end

local function KnownNpc(npc)
    local D = MS and MS.ForeverData
    for _, raid in pairs(D and D.RAIDS or {}) do
        for _, b in ipairs(raid.bosses or {}) do if b.npc == npc then return b.name end end
    end
    for name, b in pairs(D and D.BOSSES or {}) do if type(b) == "table" and b.npc == npc then return name end end
    return nil
end

local function Start(id, name)
    if Dev.IsSecret(id) then id = nil end
    fight = { id = id, name = (not Dev.IsSecret(name)) and name or nil, at = time(), date = date("%Y-%m-%d %H:%M:%S"),
              results = {}, yells = 0 }
    if not MS or MS.FLAVOR ~= "forever" then
        Note("skip", "encounter known to the add-on", "WoW Forever's data")
    elseif id then
        local k = Known(id)
        if k then Note("pass", "encounter known to the add-on", _fmt("#%d %s", id, k))
        else Note("warn", "encounter known to the add-on", _fmt("#%d %s is new: add it", id, Show(name))) end
    else
        Note("fail", "encounter known to the add-on", "the encounter ID can't be read")
    end
    -- (the bosses are on their frames a moment after the pull)
    C_Timer.After(2, function()
        if not fight then return end
        local UE, UN, UG, UH, UHM = G("UnitExists"), G("UnitName"), G("UnitGUID"), G("UnitHealth"), G("UnitHealthMax")
        local okE, exists = pcall(UE, "boss1")
        if not (okE and exists) or Dev.IsSecret(exists) then
            Note("warn", "a boss on the boss frames", "boss1 isn't there (some fights have none)")
            return
        end
        local _, bname = pcall(UN, "boss1")
        local _, guid = pcall(UG, "boss1")
        local _, hp = pcall(UH, "boss1")
        local _, max = pcall(UHM, "boss1")
        Note(Dev.IsSecret(bname) and "warn" or "pass", "the boss's name reads", Show(bname))
        local npc = Dev.NpcID(guid)
        if not npc then Note("warn", "the boss's NPC ID reads", Dev.IsSecret(guid) and "GUID secret" or Show(guid))
        else
            local k = KnownNpc(npc)
            Note(k and "pass" or "warn", "the boss's NPC ID reads", _fmt("%d%s", npc, k and (" (" .. k .. ")") or ", not in the add-on's data"))
        end
        if Dev.IsSecret(hp) or Dev.IsSecret(max) then Note("warn", "the boss's health reads", "secret: the bar can't show it")
        elseif type(hp) == "number" and type(max) == "number" and max > 0 then
            Note("pass", "the boss's health reads", _fmt("%d / %d (%.0f%%)", hp, max, hp / max * 100))
        else Note("fail", "the boss's health reads", _fmt("%s / %s", Show(hp), Show(max))) end
    end)
end

local function Yell(text, who)
    if not fight then return end
    fight.yells = fight.yells + 1
    if fight.yells > 1 then return end
    if Dev.IsSecret(text) or type(text) ~= "string" then
        Note("warn", "boss yells read", "hidden: phases go by counting yells")
    else
        Note("pass", "boss yells read", _fmt("%s: %s", Show(who), text:sub(1, 60)))
    end
end

local function Finish(id, _, _, _, success)
    if not fight then return end
    local f = fight
    Note(success == 1 and "pass" or "warn", "the fight ended", success == 1 and "a kill" or "a wipe (or reset)")
    -- (the add-on records the pull a moment later)
    C_Timer.After(1.5, function()
        local raid = MS and MS.CurrentRaid and MS:CurrentRaid()
        if raid and type(raid.pulls) == "table" then
            local last = raid.pulls[#raid.pulls]
            if last and (last.encounter == id or last.encounter == nil) then
                f.results[#f.results + 1] = { status = "pass", name = "the raid run has the pull",
                    detail = _fmt("%s, %s", tostring(last.name), last.kill and "a kill" or "a wipe") }
            else
                f.results[#f.results + 1] = { status = "fail", name = "the raid run has the pull",
                    detail = "its last pull is " .. Show(last and last.encounter) }
            end
        elseif MS and MS.currentRun then
            f.results[#f.results + 1] = { status = "pass", name = "a dungeon run is going", detail = tostring(MS.currentRun.dungeon or MS.currentRun.name) }
        else
            f.results[#f.results + 1] = { status = "warn", name = "the add-on recorded it", detail = "no run going (outside a dungeon or raid?)" }
        end
        if Dev.Loaded() then
            local db = Dev.DB()
            db.fights = db.fights or {}
            db.fights[#db.fights + 1] = f
            while #db.fights > 30 do table.remove(db.fights, 1) end
            if Dev.OnChanged then Dev.OnChanged("checks") end
        end
    end)
    fight = nil
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "CHAT_MSG_MONSTER_YELL" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, ...)
    local ok, err
    if event == "ENCOUNTER_START" then ok, err = pcall(Start, ...)
    elseif event == "ENCOUNTER_END" then ok, err = pcall(Finish, ...)
    else ok, err = pcall(Yell, ...) end
    if not ok then Dev.Log("fight checks failed: " .. tostring(err)) end
end)

-- The fights so far, as text (newest first).
function Dev.FightsText()
    local list = Dev.Loaded() and Dev.DB().fights or {}
    if #list == 0 then return "No boss fights checked yet: they're checked by themselves on each pull." end
    local MARK = { pass = "PASS", fail = "FAIL", warn = "NOTE", skip = "skip" }
    local out = {}
    for i = #list, 1, -1 do
        local f = list[i]
        out[#out + 1] = _fmt("\n-- %s  #%s %s", f.date or "", Show(f.id), Show(f.name))
        for _, r in ipairs(f.results) do
            out[#out + 1] = _fmt("%s  %s%s", MARK[r.status] or r.status, r.name, r.detail ~= "" and ("  -  " .. r.detail) or "")
        end
    end
    return table.concat(out, "\n")
end
