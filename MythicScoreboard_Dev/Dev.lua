-- Mythic Scoreboard Dev: the developer's tools, never shipped to players.
-- One window (/msdev) with dumps of what the game says, an event recorder,
-- a search across everything collected, an API reference and live checks.
-- All of it is saved in MythicScoreboardDevDB (SavedVariables), written to
-- WTF\Account\<account>\SavedVariables\MythicScoreboard_Dev.lua on /reload
-- or logout, where it can be read from the PC.
--
-- Everything here reads the game through rawget and pcall: a function one
-- client lacks, or a value the game keeps secret (retail, in instances),
-- is written down as such rather than breaking the tool.

local Dev = {}
_G.MythicScoreboardDev = Dev
Dev.MS = rawget(_G, "MythicScoreboard")

local _fmt, _sort, _concat = string.format, table.sort, table.concat

local function G(name) return rawget(_G, name) end
Dev.G = G

-- ── Saved data ─────────────────────────────────────────────────────────────
-- { dumps = { { at, date, kind, label, client, lines } } (newest last, 40 kept),
--   log = { { t, line } } (the recorder, 4000 kept), recording,
--   checks = { at, client, results = { { group, name, status, detail } } } }
Dev.MAX_DUMPS, Dev.MAX_LOG = 40, 4000
local loaded = false
function Dev.DB()
    local db = G("MythicScoreboardDevDB")
    if type(db) ~= "table" then db = {}; _G.MythicScoreboardDevDB = db end
    if type(db.dumps) ~= "table" then db.dumps = {} end
    if type(db.log) ~= "table" then db.log = {} end
    if db.recording == nil then db.recording = true end
    return db
end
function Dev.Loaded() return loaded end

-- ── The client ─────────────────────────────────────────────────────────────
function Dev.Client()
    local GB = G("GetBuildInfo")
    local ok, ver, build, date, toc = false, nil, nil, nil, nil
    if GB then ok, ver, build, date, toc = pcall(GB) end
    local flavor = Dev.MS and Dev.MS.FLAVOR or "?"
    if not ok then return flavor end
    return _fmt("%s %s (%s, %s, toc %s)", flavor, tostring(ver), tostring(build), tostring(date), tostring(toc))
end

-- ── Showing a value ────────────────────────────────────────────────────────
-- A secret value (retail keeps some from addons, e.g. a boss's health in an
-- encounter) can't be compared, printed or used as a key: it's said as
-- <secret>, and nothing else is done with it.
function Dev.IsSecret(v)
    local f = G("issecretvalue")
    if not f then return false end
    local ok, s = pcall(f, v)
    return ok and s and true or false
end

function Dev.Show(v)
    if Dev.IsSecret(v) then return "<secret>" end
    local t = type(v)
    if t == "string" then return '"' .. v:gsub("\n", "\\n"):gsub("|", "||") .. '"' end
    if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
    return "<" .. t .. ">"
end

-- Every value, nils too: { n = how many, ... }.
function Dev.Pack(...) return { n = select("#", ...), ... } end

-- All a function's returns, as "1: x, 2: y". Errors said as such.
function Dev.Returns(fn, ...)
    if type(fn) ~= "function" then return "(no such function)" end
    local r = Dev.Pack(pcall(fn, ...))
    if not r[1] then return "(error: " .. tostring(r[2]) .. ")" end
    local n = r.n - 1
    if n <= 0 then return "(nothing)" end
    local parts = {}
    for i = 1, n do parts[i] = i .. ": " .. Dev.Show(r[i + 1]) end
    return _concat(parts, ", ")
end

-- The NPC ID in a creature's GUID ("Creature-0-1-2-3-NPCID-spawn").
function Dev.NpcID(guid)
    if guid == nil or Dev.IsSecret(guid) or type(guid) ~= "string" then return nil end
    local kind, id = guid:match("^(%a+)%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" or kind == "Pet" then return tonumber(id) end
    return nil
end

-- ── A dump being written ───────────────────────────────────────────────────
local MAX_LINES = 20000
local Out = {}
Out.__index = Out

function Dev.NewOut(kind, label)
    return setmetatable({ kind = kind, label = label or kind, lines = {} }, Out)
end

function Out:Add(s)
    local n = #self.lines
    if n < (self.max or MAX_LINES) then self.lines[n + 1] = tostring(s)
    elseif not self.cut then self.cut = true; self.lines[n + 1] = "... (cut at " .. MAX_LINES .. " lines)" end
end

function Out:H(title)
    if #self.lines > 0 then self:Add("") end
    self:Add("== " .. title .. " ==")
end

function Out:KV(k, v) self:Add(tostring(k) .. " = " .. Dev.Show(v)) end

-- A function's name and all it returns.
function Out:Call(label, fn, ...) self:Add(label .. "  ->  " .. Dev.Returns(fn, ...)) end

-- A table, every field, its tables indented (to `depth` levels).
local function Keys(t)
    local ks = {}
    for k in pairs(t) do ks[#ks + 1] = k end
    _sort(ks, function(a, b)
        local ta, tb = type(a), type(b)
        if ta == "number" and tb == "number" then return a < b end
        if ta ~= tb then return ta < tb end
        return tostring(a) < tostring(b)
    end)
    return ks
end

function Out:T(name, t, depth, indent, seen)
    depth, indent, seen = depth or 4, indent or "", seen or {}
    if Dev.IsSecret(t) then self:Add(indent .. name .. " = <secret>") return end
    if type(t) ~= "table" then self:Add(indent .. name .. " = " .. Dev.Show(t)) return end
    if seen[t] then self:Add(indent .. name .. " = (seen above)") return end
    seen[t] = true
    local ok, ks = pcall(Keys, t)
    if not ok then self:Add(indent .. name .. " = (can't be read: " .. tostring(ks) .. ")") return end
    if #ks == 0 then self:Add(indent .. name .. " = {}") return end
    self:Add(indent .. name .. " = {")
    for _, k in ipairs(ks) do
        local v = t[k]
        local key = type(k) == "string" and k or "[" .. tostring(k) .. "]"
        if type(v) == "table" and not Dev.IsSecret(v) then
            if depth > 1 then self:T(key, v, depth - 1, indent .. "  ", seen)
            else self:Add(indent .. "  " .. key .. " = {...}") end
        else
            self:Add(indent .. "  " .. key .. " = " .. Dev.Show(v))
        end
    end
    self:Add(indent .. "}")
end

-- Kept: the newest 40 dumps. Returns the saved entry.
function Dev.Save(out)
    local db = Dev.DB()
    local e = { at = time(), date = date("%Y-%m-%d %H:%M:%S"), kind = out.kind, label = out.label,
                client = Dev.Client(), lines = out.lines }
    db.dumps[#db.dumps + 1] = e
    while #db.dumps > Dev.MAX_DUMPS do table.remove(db.dumps, 1) end
    if Dev.OnChanged then Dev.OnChanged("dumps") end
    return e
end

function Dev.Say(text)
    local frame = G("DEFAULT_CHAT_FRAME")
    if frame and frame.AddMessage then frame:AddMessage("|cffd9a65cMS Dev|r " .. tostring(text)) end
end

-- ── Loading ────────────────────────────────────────────────────────────────
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, _, name)
    if name ~= "MythicScoreboard_Dev" then return end
    self:UnregisterEvent("ADDON_LOADED")
    loaded = true
    Dev.loginAt = time()
    Dev.DB()
    if Dev.OnLoaded then Dev.OnLoaded() end
end)

-- /msdev                 the window
-- /msdev dump <kind>     a dump (instance, journal, lfg, api, catalog, addon, all)
-- /msdev dump whole      the whole API: every function, event, table and enum
-- /msdev find <words>    look through the game's data for a name (achievements,
--                        the encounter journal, maps, zones)
-- /msdev test            run the live checks
-- /msdev rec on|off      the recorder
_G.SLASH_MSDEV1 = "/msdev"
G("SlashCmdList").MSDEV = function(msg)
    msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = msg:match("^(%S+)%s*(.*)$")
    cmd = cmd and cmd:lower()
    if cmd == "dump" then
        local r = rest:lower()
        if r == "whole" then Dev.WholeApi() return end
        local e = Dev.RunDump(r ~= "" and r or "all")
        if e then Dev.Say(_fmt("%s: %d lines saved. /reload to write them to disk.", e.label, #e.lines)) end
    elseif cmd == "find" and rest ~= "" then
        Dev.Find(rest)
    elseif cmd == "test" then
        local r = Dev.RunChecks()
        Dev.Say(_fmt("Checks: %d passed, %d failed, %d to note.", r.pass, r.fail, r.warn))
    elseif cmd == "rec" then
        local db = Dev.DB()
        if rest == "on" then db.recording = true elseif rest == "off" then db.recording = false
        else db.recording = not db.recording end
        Dev.Say("Recorder " .. (db.recording and "on." or "off."))
    elseif Dev.Toggle then
        Dev.Toggle()
    end
end
