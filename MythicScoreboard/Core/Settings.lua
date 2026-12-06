-- Every setting: its default, how it's read and how it's changed.
--
-- Settings live in MythicScoreboardAccountDB.settings (the account's, shared
-- by every character; MythicScoreboardDB.settings is the same table). Nothing else
-- reads or writes that table: other files use MS:GetSetting / MS:SetSetting,
-- or the named getters below, which the settings popup calls.
--
-- MS:OnSettingChanged(key, fn) runs fn(value) after a change, so whatever a
-- setting controls (the minimap button, nameplate labels, history length)
-- updates itself instead of the popup knowing about it.

local MS = _G["MythicScoreboard"]
local _floor, _max, _min = math.floor, math.max, math.min

local DEFAULTS = {
    autoResetMeter          = true,
    autoOpenOnComplete      = true,
    historyLimit            = 10,
    clearRule               = "final",
    showMobForces           = true,
    showMobForcesNameplates = true,
    minimapButton           = true,
    startOnPull             = true,        -- dungeon runs: the clock starts at the first pull, not at the door
    autoTakeFlights         = false,       -- WoW Forever: take the flight the directions say to
    windowLocked            = false,       -- the scoreboard can't be dragged or resized
    windowScale             = 1,           -- the scoreboard's size (0.6 to 1.4)
    compactScale            = 1,           -- the in-run frame's size (0.6 to 1.6)
    compactLocked           = false,       -- the in-run frame can't be dragged or resized
    mapEntrances            = true,        -- WoW Forever: dungeon entrances on the world map
    mapRoute                = true,        -- WoW Forever: the route drawn on the world map
    routeJumps              = true,        -- WoW Forever: directions may use your hearthstone and teleports
    navArrow                = true,        -- WoW Forever: the arrow above your character (the steps show either way)
    groupButton             = false,       -- WoW Forever: a floating button that opens the group finder
    groupKey                = false,       -- WoW Forever: the game's Looking For Group key opens the addon's group finder
    blacklistChat           = true,        -- WoW Forever: blacklist warnings in chat
    blacklistScreen         = true,        -- WoW Forever: ... on screen
    blacklistSound          = true,        -- WoW Forever: ... with a sound
    blacklistBorder         = true,        -- WoW Forever: a red border round their listings in Looking For Group
    blacklistShow           = "hide",      -- WoW Forever: in the addon's group finder, their groups and requests: hide | mark (shown in red)
    blacklistDecline        = true,        -- WoW Forever: their invites (and asks to join) turned down, and said so
    blacklistWarn           = true,        -- WoW Forever: a warning when someone on your blacklist is in your group
    -- Combat logging (UI_CombatLog.lua): off | remind | auto. Off until turned on.
    combatLog               = "off",
    combatLogWhere          = "raids",     -- raids | dungeons | all (raids and dungeons)
    combatLogACL            = true,        -- turn on Advanced Combat Logging when logging starts
    raidTracking            = true,
    raidHistoryLimit        = 20,          -- WoW Forever: raids kept per character (RaidRun.lua)        -- WoW Forever: raids recorded (RaidRun.lua)
    raidFrame               = true,        -- WoW Forever: the raid in-run frame, in a raid
    compactStyle            = "detailed",  -- the in-run frame: compact | detailed | minimal | off (not saved until picked)
    -- compactPos: no default (the frame starts near the top right)
    -- raidFramePos: no default (the raid in-run frame starts beside the raid window)
    -- windowPos:  no default (the scoreboard window starts in the middle)
    -- navPos:     no default (the arrow starts just above your character)
    -- limitPanelPos: no default (WoW Forever's instance limit countdown starts near the top)
    -- minimapAngle: no default (the button's resting place is its own)
    -- trackedDifficulties: { [group key] = bool }, defaults from MS.DIFF_GROUPS
}
MS.SETTING_DEFAULTS = DEFAULTS

local HISTORY_MIN, HISTORY_MAX = 1, 30

-- Read from DEFAULTS until the player picks one, so a later default reaches
-- everyone who never chose.
local UNSAVED = { compactStyle = true }

local function Store()
    local db = rawget(_G, "MythicScoreboardDB")
    return db and db.settings
end

-- Fills in anything missing. Called once at load (Bootstrap.lua).
--
-- One set of settings for the whole account (MythicScoreboardAccountDB), so
-- an alt starts with what you've already chosen. They used to be kept per
-- character: the first character to log in after that brings its own along,
-- and from then on every character uses the account's. (db.settings is the
-- same table, so what reads it there still does; the copy saved with the
-- character is only ever replaced by the account's.)
function MS:InitSettings(db)
    local acc = MS.AccountDB(true)
    if type(acc.settings) ~= "table" then
        acc.settings = type(db.settings) == "table" and db.settings or {}
    end
    db.settings = acc.settings
    local s = db.settings
    -- The arrow's place was kept beside the settings: with them now.
    if s.navPos == nil and type(db.navPos) == "table" then s.navPos = db.navPos end
    db.navPos = nil
    for k, v in pairs(DEFAULTS) do
        if s[k] == nil and not UNSAVED[k] then s[k] = v end
    end
    -- Test builds saved the in-run frame's first default as if picked.
    if s.compactStyle == "compact" and not s.compactPicked then s.compactStyle = nil end
    if type(s.trackedDifficulties) ~= "table" then s.trackedDifficulties = {} end
    for _, grp in ipairs(MS.DIFF_GROUPS) do
        if s.trackedDifficulties[grp.key] == nil then
            s.trackedDifficulties[grp.key] = grp.default and true or false
        end
    end
    return s
end

-- ── Generic ────────────────────────────────────────────────────────────────
local _listeners = {}

function MS:GetSetting(key)
    local s = Store()
    local v = s and s[key]
    if v == nil then v = DEFAULTS[key] end
    return v
end

function MS:SetSetting(key, value)
    local s = Store()
    if not s then return end
    s[key] = value
    for _, fn in ipairs(_listeners[key] or {}) do fn(value) end
end

function MS:OnSettingChanged(key, fn)
    _listeners[key] = _listeners[key] or {}
    table.insert(_listeners[key], fn)
end

local function Bool(key)
    return function() return MS:GetSetting(key) ~= false end,
           function(_, v) MS:SetSetting(key, v and true or false) end
end

-- ── Named settings ─────────────────────────────────────────────────────────
MS.GetAutoResetMeter,       MS.SetAutoResetMeter       = Bool("autoResetMeter")
MS.GetAutoOpenOnComplete,   MS.SetAutoOpenOnComplete   = Bool("autoOpenOnComplete")
MS.GetMobForcesTooltip,     MS.SetMobForcesTooltip     = Bool("showMobForces")
MS.GetMobForcesNameplate,   MS.SetMobForcesNameplate   = Bool("showMobForcesNameplates")
MS.GetMinimapButton,        MS.SetMinimapButton        = Bool("minimapButton")
MS.GetAutoTakeFlights,      MS.SetAutoTakeFlights      = Bool("autoTakeFlights")
MS.GetStartOnPull,          MS.SetStartOnPull          = Bool("startOnPull")
MS.GetBlacklistWarn,        MS.SetBlacklistWarn        = Bool("blacklistWarn")
MS.GetMapEntrances,         MS.SetMapEntrances         = Bool("mapEntrances")
MS.GetMapRoute,             MS.SetMapRoute             = Bool("mapRoute")
MS.GetRouteJumps,           MS.SetRouteJumps           = Bool("routeJumps")
MS.GetNavArrow,             MS.SetNavArrow             = Bool("navArrow")
MS.GetGroupButton,          MS.SetGroupButton          = Bool("groupButton")
MS.GetGroupKey,             MS.SetGroupKey             = Bool("groupKey")
MS.GetBlacklistChat,        MS.SetBlacklistChat        = Bool("blacklistChat")
MS.GetBlacklistScreen,      MS.SetBlacklistScreen      = Bool("blacklistScreen")
MS.GetBlacklistSound,       MS.SetBlacklistSound       = Bool("blacklistSound")
MS.GetBlacklistBorder,      MS.SetBlacklistBorder      = Bool("blacklistBorder")
local BLACK_SHOW = { hide = true, mark = true }
function MS:GetBlacklistShow()
    local v = self:GetSetting("blacklistShow")
    return BLACK_SHOW[v] and v or "hide"
end
function MS:SetBlacklistShow(v) self:SetSetting("blacklistShow", BLACK_SHOW[v] and v or "hide") end
function MS:GetBlacklistHide() return self:GetBlacklistShow() == "hide" end
function MS:SetBlacklistHide(on) self:SetBlacklistShow(on and "hide" or "mark") end
MS.GetBlacklistDecline,     MS.SetBlacklistDecline     = Bool("blacklistDecline")
MS.GetRaidTracking,         MS.SetRaidTracking         = Bool("raidTracking")
MS.GetRaidFrame,            MS.SetRaidFrame            = Bool("raidFrame")
function MS:GetCompactLocked() return self:GetSetting("compactLocked") == true end
function MS:SetCompactLocked(v) self:SetSetting("compactLocked", v and true or false) end
MS.GetCombatLogACL,         MS.SetCombatLogACL         = Bool("combatLogACL")

-- Combat logging: off, remind or auto; in raids, dungeons, or both.
local COMBAT_LOG = { off = true, remind = true, auto = true }
function MS:GetCombatLog()
    local v = self:GetSetting("combatLog")
    return COMBAT_LOG[v] and v or DEFAULTS.combatLog
end
function MS:SetCombatLog(v) if COMBAT_LOG[v] then self:SetSetting("combatLog", v) end end
local LOG_WHERE = { raids = true, dungeons = true, all = true }
function MS:GetCombatLogWhere()
    local v = self:GetSetting("combatLogWhere")
    return LOG_WHERE[v] and v or "raids"
end
function MS:SetCombatLogWhere(v) self:SetSetting("combatLogWhere", LOG_WHERE[v] and v or "raids") end

-- (Off unless turned on.)
function MS:GetWindowLocked() return self:GetSetting("windowLocked") == true end
function MS:SetWindowLocked(v) self:SetSetting("windowLocked", v and true or false) end

-- The scoreboard's size: 60% to 140%, kept to whole percents.
MS.WINDOW_SCALE_MIN, MS.WINDOW_SCALE_MAX = 0.6, 1.4
function MS:GetWindowScale()
    local s = tonumber(self:GetSetting("windowScale")) or 1
    return _max(MS.WINDOW_SCALE_MIN, _min(MS.WINDOW_SCALE_MAX, s))
end
function MS:SetWindowScale(s)
    s = _floor((tonumber(s) or 1) * 100 + 0.5) / 100
    self:SetSetting("windowScale", _max(MS.WINDOW_SCALE_MIN, _min(MS.WINDOW_SCALE_MAX, s)))
end

-- The in-run frame's size: 60% to 160%.
MS.COMPACT_SCALE_MIN, MS.COMPACT_SCALE_MAX = 0.6, 1.6
function MS:GetCompactScale()
    local s = tonumber(self:GetSetting("compactScale")) or 1
    return _max(MS.COMPACT_SCALE_MIN, _min(MS.COMPACT_SCALE_MAX, s))
end
function MS:SetCompactScale(s)
    s = _floor((tonumber(s) or 1) * 100 + 0.5) / 100
    self:SetSetting("compactScale", _max(MS.COMPACT_SCALE_MIN, _min(MS.COMPACT_SCALE_MAX, s)))
end

-- The in-run frame's style (UI_Compact.lua); "off" hides it.
MS.COMPACT_STYLES = { "compact", "detailed", "minimal" }
function MS:GetCompactStyle()
    local v = self:GetSetting("compactStyle")
    if v == "off" then return "off" end
    for _, s in ipairs(MS.COMPACT_STYLES) do if s == v then return v end end
    return DEFAULTS.compactStyle
end
function MS:SetCompactStyle(v)
    local s = Store()
    if s then s.compactPicked = true end
    self:SetSetting("compactStyle", v)
end
-- On or off, for the settings popup; turning it back on brings back the style it had.
function MS:GetCompactFrame() return self:GetCompactStyle() ~= "off" end
function MS:SetCompactFrame(on)
    local s = Store()
    if on then
        self:SetCompactStyle((s and s.compactLastStyle) or DEFAULTS.compactStyle)
    else
        local cur = self:GetCompactStyle()
        if s and cur ~= "off" then s.compactLastStyle = cur end
        self:SetCompactStyle("off")
    end
end

function MS:GetHistoryLimit()
    return _max(HISTORY_MIN, _min(HISTORY_MAX, tonumber(self:GetSetting("historyLimit")) or DEFAULTS.historyLimit))
end

function MS:SetHistoryLimit(value)
    value = _max(HISTORY_MIN, _min(HISTORY_MAX, _floor(tonumber(value) or DEFAULTS.historyLimit)))
    self:SetSetting("historyLimit", value)
end

-- Raids kept (WoW Forever), 1 to 30 as runs are.
function MS:GetRaidHistoryLimit()
    return _max(HISTORY_MIN, _min(HISTORY_MAX, tonumber(self:GetSetting("raidHistoryLimit")) or DEFAULTS.raidHistoryLimit))
end
function MS:SetRaidHistoryLimit(value)
    value = _max(HISTORY_MIN, _min(HISTORY_MAX, _floor(tonumber(value) or DEFAULTS.raidHistoryLimit)))
    self:SetSetting("raidHistoryLimit", value)
end

-- When a run counts as cleared, on clients that offer a choice
-- (MS.CLEAR_RULES). Nil where there's no choice: the boss count decides.
function MS:GetClearRule()
    if not MS.CLEAR_RULES then return nil end
    local r = self:GetSetting("clearRule")
    for _, rule in ipairs(MS.CLEAR_RULES) do
        if rule.key == r then return r end
    end
    return MS.CLEAR_RULES[1].key
end

function MS:SetClearRule(rule) self:SetSetting("clearRule", rule) end

-- Whether runs in a difficulty group are recorded.
function MS:IsDifficultyGroupOn(key)
    local s = Store()
    local td = s and s.trackedDifficulties
    if not td then return true end
    return td[key] == true
end

function MS:SetDifficultyGroupOn(key, on)
    local s = Store()
    if not (s and s.trackedDifficulties) then return end
    s.trackedDifficulties[key] = on and true or false
    for _, fn in ipairs(_listeners.trackedDifficulties or {}) do fn(s.trackedDifficulties) end
end

-- The minimap button's angle, in degrees (nil: its default place).
function MS:GetMinimapAngle() return self:GetSetting("minimapAngle") end
function MS:SetMinimapAngle(deg) self:SetSetting("minimapAngle", deg) end
