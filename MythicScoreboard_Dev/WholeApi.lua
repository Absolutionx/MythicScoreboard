-- The whole API, as the game itself documents it: every system's functions
-- (with their arguments and returns, and their types), events (with what
-- they carry), tables and enums, from the game's own documentation
-- (Blizzard_APIDocumentationGenerated, the data behind retail's /api).
-- Then what the game can list about itself beyond that: every global
-- function (the game's, and add-ons'), every widget type's methods, every
-- enum's values, the constants, and every console variable and command.
--
-- It's big (tens of thousands of lines), so it isn't one of the 40 saved
-- dumps: each client keeps its latest one (MythicScoreboardDevDB.whole
-- [flavor]), so retail's and Forever's can be compared. Written a part a
-- frame, so the game doesn't stall; /reload afterwards to save it to disk.

local Dev = _G.MythicScoreboardDev
local G, Show = Dev.G, Dev.Show
local _fmt, _sort, _concat = string.format, table.sort, table.concat

local MAX = 400000

-- ── The game's own documentation ───────────────────────────────────────────
local function LoadDocs()
    local load = Dev.Has("C_AddOns.LoadAddOn") or G("LoadAddOn")
    if load then
        for _, name in ipairs({ "Blizzard_APIDocumentation", "Blizzard_APIDocumentationGenerated" }) do
            pcall(load, name)
        end
    end
    local docs = G("APIDocumentation")
    return type(docs) == "table" and type(docs.systems) == "table" and docs or nil
end

-- "name: type" for an argument, return or field, with what else it says.
local function Field(f)
    if type(f) ~= "table" then return tostring(f) end
    local t = tostring(f.Type or "?")
    if f.InnerType then t = t .. "<" .. tostring(f.InnerType) .. ">" end
    if f.Mixin then t = t .. " (" .. tostring(f.Mixin) .. ")" end
    local extra = {}
    if f.Nilable then extra[#extra + 1] = "nilable" end
    if f.Default ~= nil then extra[#extra + 1] = "default " .. tostring(f.Default) end
    if f.EnumValue ~= nil then extra[#extra + 1] = "= " .. tostring(f.EnumValue) end
    if f.ConditionalSecret or f.SecretReturns or f.Secret then extra[#extra + 1] = "secret" end
    return _fmt("%s: %s%s", tostring(f.Name or "?"), t, #extra > 0 and (" [" .. _concat(extra, ", ") .. "]") or "")
end

local function Fields(list)
    local out = {}
    for _, f in ipairs(type(list) == "table" and list or {}) do out[#out + 1] = Field(f) end
    return _concat(out, ", ")
end

-- Notes the documentation puts on a function (restricted in combat,
-- needs a click, secret returns...), whatever it calls them.
local FLAGS = { "IsProtectedFunction", "HasRestrictions", "SecretArguments", "SecretReturns", "ConditionalSecret",
    "RequiresHardwareEvent", "MayReturnNothing", "IsDeprecated", "SecretWhenInCombat", "SecretInChatMessagingLockdown" }
local function Flags(fn)
    local out = {}
    for _, k in ipairs(FLAGS) do
        local v = fn[k]
        if v ~= nil and v ~= false then out[#out + 1] = v == true and k or (k .. "=" .. tostring(v)) end
    end
    return #out > 0 and ("  {" .. _concat(out, ", ") .. "}") or ""
end

local function DocSystem(out, sys)
    local ns = sys.Namespace
    out:H(_fmt("%s%s", tostring(sys.Name or "?"), ns and (" (" .. tostring(ns) .. ")") or ""))
    for _, fn in ipairs(sys.Functions or {}) do
        local name = (ns and (ns .. ".") or "") .. tostring(fn.Name)
        out:Add(_fmt("function %s(%s)%s%s", name, Fields(fn.Arguments),
            fn.Returns and #fn.Returns > 0 and (" -> " .. Fields(fn.Returns)) or "", Flags(fn)))
    end
    for _, ev in ipairs(sys.Events or {}) do
        out:Add(_fmt("event %s%s%s", tostring(ev.LiteralName or ev.Name),
            ev.Payload and #ev.Payload > 0 and (": " .. Fields(ev.Payload)) or "", Flags(ev)))
    end
    for _, t in ipairs(sys.Tables or {}) do
        local kind = tostring(t.Type or "Table")
        local body = t.Fields and Fields(t.Fields) or t.Values and Fields(t.Values) or ""
        out:Add(_fmt("%s %s { %s }", kind:lower(), tostring(t.Name), body))
    end
    for _, c in ipairs(sys.Callbacks or {}) do
        out:Add(_fmt("callback %s(%s)", tostring(c.Name), Fields(c.Arguments)))
    end
end

-- ── What the game can list about itself ────────────────────────────────────
local WIDGETS = { "Frame", "Button", "CheckButton", "EditBox", "ScrollFrame", "Slider", "StatusBar", "Cooldown",
    "GameTooltip", "MessageFrame", "Model", "PlayerModel", "SimpleHTML", "ColorSelect", "Minimap" }

local function Globals(out)
    out:H("Global functions")
    local sec = G("issecurevariable")
    local game, addon = {}, {}
    for k, v in pairs(_G) do
        if type(k) == "string" and type(v) == "function" then
            local okS, secure = false, true
            if sec then okS, secure = pcall(sec, k) end
            if okS and not secure then addon[#addon + 1] = k else game[#game + 1] = k end
        end
    end
    _sort(game); _sort(addon)
    out:Add(_fmt("the game's (%d):", #game))
    for i = 1, #game, 12 do out:Add("  " .. _concat(game, ", ", i, math.min(i + 11, #game))) end
    out:Add(_fmt("add-ons' (%d):", #addon))
    for i = 1, #addon, 12 do out:Add("  " .. _concat(addon, ", ", i, math.min(i + 11, #addon))) end
end

local function Widgets(out)
    out:H("Widget methods")
    local parent = CreateFrame("Frame")
    local function Methods(label, obj)
        local mt = obj and getmetatable(obj)
        local idx = mt and mt.__index
        if type(idx) ~= "table" then out:Add(label .. ": (can't be read)") return end
        local names = {}
        for k, v in pairs(idx) do if type(v) == "function" then names[#names + 1] = k end end
        _sort(names)
        out:Add(_fmt("%s (%d): %s", label, #names, _concat(names, ", ")))
    end
    for _, kind in ipairs(WIDGETS) do
        local ok, obj = pcall(CreateFrame, kind, nil, parent)
        if ok and obj then Methods(kind, obj); if obj.Hide then obj:Hide() end else out:Add(kind .. ": not on this client") end
    end
    Methods("Texture", parent:CreateTexture())
    Methods("FontString", parent:CreateFontString())
    local okA, ag = pcall(parent.CreateAnimationGroup, parent)
    if okA and ag then Methods("AnimationGroup", ag) end
    parent:Hide()
end

local function Enums(out)
    out:H("Enums (every value)")
    local E = G("Enum")
    if type(E) ~= "table" then out:Add("(none)") return end
    local names = {}
    for k in pairs(E) do names[#names + 1] = tostring(k) end
    _sort(names)
    for _, n in ipairs(names) do
        local t = E[n]
        if type(t) == "table" then
            local pairsList = {}
            for k, v in pairs(t) do pairsList[#pairsList + 1] = { tostring(k), v } end
            _sort(pairsList, function(a, b)
                if type(a[2]) == "number" and type(b[2]) == "number" and a[2] ~= b[2] then return a[2] < b[2] end
                return a[1] < b[1]
            end)
            local parts = {}
            for _, p in ipairs(pairsList) do parts[#parts + 1] = p[1] .. "=" .. Show(p[2]) end
            out:Add(_fmt("Enum.%s: %s", n, _concat(parts, ", ")))
        end
    end
    local C = G("Constants")
    if type(C) == "table" then out:H("Constants"); out:T("Constants", C, 3) end
end

local function Console(out)
    out:H("Console variables and commands")
    local get = Dev.Has("C_Console.GetAllCommands") or G("ConsoleGetAllCommands")
    if not get then out:Add("(not listed on this client)") return end
    local ok, list = pcall(get)
    if not ok or type(list) ~= "table" then out:Add("(can't be read: " .. tostring(list) .. ")") return end
    local rows = {}
    for _, c in ipairs(list) do
        if type(c) == "table" then
            rows[#rows + 1] = _fmt("%s  [%s]  %s", tostring(c.command), tostring(c.commandType or c.category or "?"),
                tostring(c.help or ""):gsub("\n", " "))
        end
    end
    _sort(rows)
    out:Add(#rows .. " entries")
    for _, r in ipairs(rows) do out:Add(r) end
end

-- ── Running it, a part a frame ─────────────────────────────────────────────
function Dev.WholeApi(done)
    local out = Dev.NewOut("whole", "Whole API")
    out.max = MAX
    out:Add(Dev.Client())
    local steps = {}
    local docs = LoadDocs()
    if docs then
        local systems = {}
        for _, s in ipairs(docs.systems) do systems[#systems + 1] = s end
        _sort(systems, function(a, b) return tostring(a.Namespace or a.Name) < tostring(b.Namespace or b.Name) end)
        steps[#steps + 1] = function() out:H(_fmt("The game's documentation: %d systems", #systems)) end
        for i = 1, #systems, 20 do
            steps[#steps + 1] = function()
                for j = i, math.min(i + 19, #systems) do
                    local ok, err = pcall(DocSystem, out, systems[j])
                    if not ok then out:Add("(a system failed: " .. tostring(err) .. ")") end
                end
            end
        end
    else
        steps[#steps + 1] = function() out:H("The game's documentation"); out:Add("(not on this client: listed from the game instead)") end
    end
    for _, f in ipairs({ Globals, Widgets, Enums, Console }) do
        steps[#steps + 1] = function()
            local ok, err = pcall(f, out)
            if not ok then out:Add("(failed: " .. tostring(err) .. ")") end
        end
    end
    Dev.Say("Writing out the whole API...")
    local i = 0
    local function Next()
        i = i + 1
        if steps[i] then steps[i](); C_Timer.After(0, Next) return end
        local e = { at = time(), date = date("%Y-%m-%d %H:%M:%S"), kind = "whole", label = "Whole API",
                    client = Dev.Client(), lines = out.lines }
        if Dev.Loaded() then
            local db = Dev.DB()
            db.whole = db.whole or {}
            db.whole[(Dev.MS and Dev.MS.FLAVOR) or "?"] = e
        end
        Dev.Say(_fmt("Whole API: %d lines%s. /reload to write it to disk.", #out.lines, out.cut and " (cut short)" or ""))
        if done then done(e) end
        if Dev.OnWholeDone then Dev.OnWholeDone(e) end
    end
    Next()
end
