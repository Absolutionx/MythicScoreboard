-- The window (/msdev): five tabs down the left, what each shows on the
-- right in one box you can select and copy from (Ctrl+A, then Ctrl+C).
--   Dumps      a button for each dump, a box to find a name in the game's
--              data, and the dumps saved so far (click one to see it)
--   Recorder   what the recorder has heard, newest last; on/off and clear
--   Search     a word, across every saved dump and the recorder
--   Reference  the API reference, one section at a time or searched
--   Tests      the live checks, run with a click

local Dev = _G.MythicScoreboardDev
local MS, G = Dev.MS, Dev.G
local UI = MS and MS.UI
local P = UI and UI.P or { ivory = { 0.93, 0.89, 0.8 }, ash = { 0.62, 0.58, 0.52 }, bronze = { 0.72, 0.55, 0.32 },
    bronzeHi = { 0.95, 0.75, 0.42 }, line = { 0.29, 0.235, 0.17 }, verdHi = { 0.45, 0.85, 0.45 }, bloodHi = { 0.95, 0.35, 0.3 } }
local _fmt, _concat, _max = string.format, table.concat, math.max

local W, H, LEFT_W, HDR = 940, 620, 220, 74
local frame

local function Solid(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

local function Line(parent, c)
    local o = {}
    for i = 1, 4 do o[i] = Solid(parent, "BORDER", c[1], c[2], c[3], 1) end
    o[1]:SetPoint("TOPLEFT"); o[1]:SetPoint("TOPRIGHT"); o[1]:SetHeight(1)
    o[2]:SetPoint("BOTTOMLEFT"); o[2]:SetPoint("BOTTOMRIGHT"); o[2]:SetHeight(1)
    o[3]:SetPoint("TOPLEFT"); o[3]:SetPoint("BOTTOMLEFT"); o[3]:SetWidth(1)
    o[4]:SetPoint("TOPRIGHT"); o[4]:SetPoint("BOTTOMRIGHT"); o[4]:SetWidth(1)
    return o
end

local function Text(parent, size, col, justify)
    if UI and UI.Text then
        local fs = UI.Text(parent, "medium", size, col, justify)
        return fs
    end
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetTextColor(col[1], col[2], col[3])
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

local function Button(parent, label, w, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or LEFT_W - 24, h or 24)
    b.bg = Solid(b, "BACKGROUND", 0.13, 0.11, 0.09, 1); b.bg:SetAllPoints()
    b.line = Line(b, P.line)
    b.t = Text(b, 12, P.ivory, "LEFT"); b.t:SetPoint("LEFT", 9, 0); b.t:SetPoint("RIGHT", -6, 0)
    b.t:SetText(label or "")
    -- (hovered or picked: a bronze border, as in the main add-on; the box itself stays as it is)
    local function Edge(c) for _, t in ipairs(b.line) do t:SetColorTexture(c[1], c[2], c[3], 1) end end
    b:SetScript("OnEnter", function() Edge(P.bronze) end)
    b:SetScript("OnLeave", function(self) Edge(self.lit and P.bronze or P.line) end)
    function b.Lit(on)
        b.lit = on
        Edge(on and P.bronze or P.line)
        b.t:SetTextColor((on and P.bronzeHi or P.ivory)[1], (on and P.bronzeHi or P.ivory)[2], (on and P.bronzeHi or P.ivory)[3])
    end
    return b
end

local function Input(parent, w, hint)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(w, 24); e:SetAutoFocus(false); e:SetTextInsets(8, 8, 0, 0)
    local font = G("ChatFontNormal")
    if font and e.SetFontObject then e:SetFontObject(font) end
    e.bg = Solid(e, "BACKGROUND", 0.07, 0.06, 0.05, 1); e.bg:SetAllPoints()
    e.line = Line(e, P.line)
    e.hint = Text(e, 11, P.ash, "LEFT"); e.hint:SetPoint("LEFT", 9, 0); e.hint:SetText(hint or "")
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEditFocusGained", function(self) self.hint:Hide() end)
    e:SetScript("OnEditFocusLost", function(self) self.hint:SetShown((self:GetText() or "") == "") end)
    return e
end

-- ── The box on the right ───────────────────────────────────────────────────
local MAX_SHOW = 400000                 -- (characters: past that, the start is shown and the rest said)
local function Show(text, title)
    if not frame then return end
    text = text or ""
    if #text > MAX_SHOW then
        text = text:sub(1, MAX_SHOW) .. "\n\n... (" .. (#text - MAX_SHOW) .. " more characters: all of it is in the saved file)"
    end
    frame.title:SetText(title or "")
    frame.shown = text
    frame.box:SetText(text)
    frame.box:SetCursorPosition(0)
    if frame.scroll.SetVerticalScroll then frame.scroll:SetVerticalScroll(0) end
end
Dev.ShowText = Show

local function DumpText(e)
    return _fmt("%s  (%s)\n%s\n\n%s", e.label or e.kind, e.date or "", e.client or "", _concat(e.lines or {}, "\n"))
end

-- ── The tabs' left-hand sides ──────────────────────────────────────────────
local TABS = { "Dumps", "Recorder", "Search", "Reference", "Tests" }
local Pages = {}

local function Clear(side)
    for _, c in ipairs(side.kids or {}) do c:Hide() end
    side.kids = {}
    -- (headings back into their pool)
    side.heads = side.heads or {}
    for _, fs in ipairs(side.headsUsed or {}) do side.heads[#side.heads + 1] = fs end
    side.headsUsed = {}
    side.y = -12
end
local function Place(side, w, h, gap)
    side.kids[#side.kids + 1] = w
    -- (past the bottom of the window: left off, so the list never spills out)
    if side.y - (h or 24) < -(H - HDR - 10) then w:Hide() return end
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT", side, "TOPLEFT", 12, side.y)
    w:Show()
    side.y = side.y - (h or 24) - (gap or 6)
end
local function Heading(side, text)
    local fs = side.heads and table.remove(side.heads) or Text(side, 11, P.bronzeHi, "LEFT")
    fs:SetText(text)
    side.kids[#side.kids + 1] = fs
    side.headsUsed[#side.headsUsed + 1] = fs
    if side.y - 18 < -(H - HDR - 10) then fs:Hide() return end
    fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", side, "TOPLEFT", 14, side.y - 4); fs:Show()
    side.y = side.y - 22
end

-- A pool of buttons per page, so going back and forth makes no new ones.
local function PoolButton(side, key, label, onClick)
    side.pool = side.pool or {}
    local b = side.pool[key]
    if not b then b = Button(side, label); side.pool[key] = b end
    b.t:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

function Pages.Dumps(side)
    Heading(side, "Dump")
    for _, d in ipairs(Dev.DUMPS) do
        Place(side, PoolButton(side, "d" .. d.key, d.label, function()
            local e = Dev.RunDump(d.key)
            if e then Show(DumpText(e), e.label); Pages.Refresh() end
        end))
    end
    Place(side, PoolButton(side, "dall", "Everything", function()
        local e = Dev.RunDump("all")
        if e then Show(DumpText(e), e.label); Pages.Refresh() end
    end), 24, 6)
    Place(side, PoolButton(side, "dwhole", "Whole API (every function)", function()
        Show("Writing out the whole API, a part a frame...", "Whole API")
        Dev.WholeApi()
    end), 24, 4)
    local whole = Dev.Loaded() and Dev.DB().whole or {}
    for _, flavor in ipairs({ "forever", "retail" }) do
        local e = whole[flavor]
        if e then
            Place(side, PoolButton(side, "w" .. flavor, _fmt("  see %s's (%s)", flavor, (e.date or ""):sub(6, 10)), function()
                Show(DumpText(e), "Whole API: " .. flavor)
            end), 24, 4)
        end
    end
    side.y = side.y - 8
    Heading(side, "Find a name in the game's data")
    side.find = side.find or Input(side, LEFT_W - 24, "Hyjal, Barrow, a boss...")
    side.find:SetScript("OnEnterPressed", function(self)
        local t = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        self:ClearFocus()
        if t ~= "" then Show("Looking for \"" .. t .. "\"... (achievements take a few seconds)", "Find"); Dev.Find(t) end
    end)
    Place(side, side.find, 24, 12)
    Heading(side, "Saved dumps (newest first)")
    local dumps = Dev.Loaded() and Dev.DB().dumps or {}
    for i = #dumps, _max(1, #dumps - 11), -1 do
        local e = dumps[i]
        Place(side, PoolButton(side, "s" .. (#dumps - i), _fmt("%s  %s", (e.date or ""):sub(12, 16), e.label or e.kind), function()
            Show(DumpText(e), e.label)
        end), 24, 4)
    end
    if #dumps == 0 then Heading(side, "(none yet)") end
end

-- (live: the newest 200 lines; asked for, the newest 1500)
local function LogText(lines)
    local log = Dev.Loaded() and Dev.DB().log or {}
    local out = {}
    for i = _max(1, #log - (lines or 1500) + 1), #log do out[#out + 1] = log[i].line end
    return _fmt("%d lines recorded (the newest %d below). Recorder %s.\n\n%s", #log, #out,
        Dev.DB().recording and "on" or "off", _concat(out, "\n"))
end

function Pages.Recorder(side)
    Heading(side, "Recorder")
    local db = Dev.DB()
    Place(side, PoolButton(side, "rshow", "Show what it heard", function() Show(LogText(), "Recorder") end))
    Place(side, PoolButton(side, "rtoggle", db.recording and "Turn it off" or "Turn it on", function()
        db.recording = not db.recording; Pages.Refresh(); Show(LogText(), "Recorder")
    end))
    Place(side, PoolButton(side, "rclear", "Clear it", function()
        db.log = {}; Show(LogText(), "Recorder")
    end))
    Heading(side, "Listening for " .. #(Dev.registered or {}) .. " events")
    Show(LogText(), "Recorder")
end

local function SearchAll(words)
    local want = words:lower()
    local db = Dev.DB()
    local hits, n = {}, 0
    for i = #db.dumps, 1, -1 do
        local e = db.dumps[i]
        for li, l in ipairs(e.lines or {}) do
            if l:lower():find(want, 1, true) then
                n = n + 1
                if n <= 1000 then hits[#hits + 1] = _fmt("[%s %s, line %d]  %s", e.label or e.kind, e.date or "", li, l) end
            end
        end
    end
    for flavor, e in pairs(db.whole or {}) do
        for li, l in ipairs(e.lines or {}) do
            if l:lower():find(want, 1, true) then
                n = n + 1
                if n <= 1000 then hits[#hits + 1] = _fmt("[whole API, %s, line %d]  %s", flavor, li, l) end
            end
        end
    end
    for _, l in ipairs(db.log) do
        if l.line:lower():find(want, 1, true) then
            n = n + 1
            if n <= 1000 then hits[#hits + 1] = "[recorder]  " .. l.line end
        end
    end
    for _, r in ipairs(Dev.REFERENCE or {}) do
        for line in (r[2] .. "\n"):gmatch("(.-)\n") do
            if line:lower():find(want, 1, true) then n = n + 1; hits[#hits + 1] = "[reference: " .. r[1] .. "]  " .. line end
        end
    end
    return _fmt("%d found for \"%s\"%s\n\n%s", n, words, n > 1000 and " (the first 1000 shown)" or "", _concat(hits, "\n"))
end

function Pages.Search(side)
    Heading(side, "Search everything collected")
    side.q = side.q or Input(side, LEFT_W - 24, "a word, an ID...")
    side.q:SetScript("OnEnterPressed", function(self)
        local t = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if t ~= "" then Show(SearchAll(t), "Search: " .. t) end
    end)
    Place(side, side.q, 24, 12)
    Heading(side, "Dumps, the recorder and the reference")
end

local function RefText(filter)
    local out = {}
    for _, r in ipairs(Dev.REFERENCE or {}) do
        if not filter or (r[1] .. " " .. r[2]):lower():find(filter:lower(), 1, true) then
            out[#out + 1] = "== " .. r[1] .. " ==\n" .. r[2]
        end
    end
    return #out > 0 and _concat(out, "\n\n") or "(nothing with that in it)"
end

function Pages.Reference(side)
    Heading(side, "Sections")
    Place(side, PoolButton(side, "rall", "All of it", function() Show(RefText(), "Reference") end), 24, 4)
    for i, r in ipairs(Dev.REFERENCE or {}) do
        Place(side, PoolButton(side, "ref" .. i, r[1], function() Show("== " .. r[1] .. " ==\n" .. r[2], r[1]) end), 24, 4)
    end
    side.y = side.y - 8
    side.rq = side.rq or Input(side, LEFT_W - 24, "filter the reference...")
    side.rq:SetScript("OnEnterPressed", function(self) Show(RefText(self:GetText()), "Reference") end)
    Place(side, side.rq)
end

local MARK = { pass = "|cff73d973PASS|r", fail = "|cfff25a4dFAIL|r", warn = "|cfff2c14dNOTE|r", skip = "|cff8a8580skip|r" }
local function ChecksText(run)
    if not run then return "No checks run yet." end
    local out = { _fmt("%s  %s\n%d passed, %d failed, %d to note, %d skipped\n", run.date or "", run.client or "",
        run.pass or 0, run.fail or 0, run.warn or 0, run.skip or 0) }
    local group
    for _, r in ipairs(run.results or {}) do
        if r.group ~= group then group = r.group; out[#out + 1] = "\n-- " .. group end
        out[#out + 1] = _fmt("%s  %s%s", MARK[r.status] or r.status, r.name, r.detail ~= "" and ("  -  " .. r.detail) or "")
    end
    return _concat(out, "\n")
end

local function TestsText(run)
    return ChecksText(run) .. "\n\n== Boss fights (checked by themselves on each pull) ==" .. (Dev.FightsText and Dev.FightsText() or "")
end

function Pages.Tests(side)
    Heading(side, "Live checks")
    Place(side, PoolButton(side, "trun", "Run them", function() Show(TestsText(Dev.RunChecks()), "Checks") end))
    Place(side, PoolButton(side, "tfights", "Boss fight checks", function()
        Show(Dev.FightsText and Dev.FightsText() or "", "Boss fights")
    end))
    Heading(side, #Dev.CHECKS .. " checks, plus each boss pull")
    Heading(side, "Search the group finder first:")
    Heading(side, "its checks need results")
    Show(TestsText(Dev.Loaded() and Dev.DB().checks or nil), "Checks")
end

function Pages.Refresh()
    if not (frame and frame:IsShown()) then return end
    Clear(frame.side)
    for _, b in ipairs(frame.tabs) do b.Lit(b.name == frame.page) end
    Pages[frame.page](frame.side)
end

-- ── The window ─────────────────────────────────────────────────────────────
local function Build()
    local f = CreateFrame("Frame", "MythicScoreboardDevFrame", UIParent)
    f:SetSize(W, H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    Solid(f, "BACKGROUND", 0.09, 0.08, 0.065, 0.97):SetAllPoints()
    Line(f, P.bronze)
    local tag = Text(f, 18, P.ivory, "LEFT"); tag:SetPoint("TOPLEFT", 16, -14); tag:SetText("Mythic Scoreboard Dev")
    f.client = Text(f, 11, P.ash, "LEFT"); f.client:SetPoint("TOPLEFT", 16, -38)
    f.client:SetWidth(W - 48 - #TABS * 104 - 24); f.client:SetWordWrap(false)
    local close = Button(f, "X", 28, 24); close:SetPoint("TOPRIGHT", -10, -10)
    close.t:SetJustifyH("CENTER"); close.t:ClearAllPoints(); close.t:SetPoint("CENTER")
    close:SetScript("OnClick", function() f:Hide() end)
    local esc = G("UISpecialFrames")
    if type(esc) == "table" then table.insert(esc, "MythicScoreboardDevFrame") end

    f.tabs = {}
    for i, name in ipairs(TABS) do
        local b = Button(f, name, 100, 24)
        b.name = name
        b.t:SetJustifyH("CENTER"); b.t:ClearAllPoints(); b.t:SetPoint("CENTER")
        -- (right-aligned, ending by the close button: the client line has the left)
        b:SetPoint("TOPLEFT", W - 48 - #TABS * 104 + (i - 1) * 104, -40)
        b:SetScript("OnClick", function() f.page = name; Pages.Refresh() end)
        f.tabs[i] = b
    end

    f.side = CreateFrame("Frame", nil, f)
    f.side:SetPoint("TOPLEFT", 0, -HDR); f.side:SetPoint("BOTTOMLEFT", 0, 0); f.side:SetWidth(LEFT_W)
    Solid(f.side, "BACKGROUND", 0.11, 0.095, 0.08, 1):SetAllPoints()

    f.title = Text(f, 13, P.bronzeHi, "LEFT"); f.title:SetPoint("TOPLEFT", LEFT_W + 14, -HDR - 8)
    local hint = Text(f, 11, P.ash, "RIGHT"); hint:SetPoint("TOPRIGHT", -16, -HDR - 9)
    hint:SetText("click in the box, Ctrl+A, Ctrl+C to copy")

    local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", LEFT_W + 12, -HDR - 30)
    sf:SetPoint("BOTTOMRIGHT", -32, 12)
    Solid(sf, "BACKGROUND", 0.06, 0.05, 0.045, 1):SetAllPoints()
    local box = CreateFrame("EditBox", nil, sf)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetMaxLetters(0)
    box:SetWidth(W - LEFT_W - 50)
    box:SetTextInsets(6, 6, 6, 6)
    local font = G("ChatFontNormal")
    if font and box.SetFontObject then box:SetFontObject(font) end
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    -- (read-only: anything typed is put back)
    box:SetScript("OnTextChanged", function(self, user) if user then self:SetText(f.shown or "") end end)
    sf:SetScrollChild(box)
    f.scroll, f.box = sf, box

    f.page = "Dumps"
    f:Hide()
    f:SetScript("OnShow", function() f.client:SetText(Dev.Client()); Pages.Refresh() end)
    return f
end

function Dev.Toggle()
    frame = frame or Build()
    if frame:IsShown() then frame:Hide() else frame:Show() end
end

-- Kept up to date while open: a dump saved, the recorder's newest lines
-- (on its tab: at most twice a second).
local pending = false
function Dev.OnChanged(what)
    if not (frame and frame:IsShown()) then return end
    if what == "dumps" and frame.page == "Dumps" then Pages.Refresh()
    elseif what == "checks" and frame.page == "Tests" then Show(TestsText(Dev.DB().checks), "Checks")
    elseif what == "log" and frame.page == "Recorder" and not pending then
        -- (at most every 3 seconds, the newest 200 lines: a few thousand
        -- lines laid out again twice a second stalled the game in a fight)
        pending = true
        C_Timer.After(3, function() pending = false; if frame:IsShown() and frame.page == "Recorder" then Show(LogText(200), "Recorder") end end)
    end
end

function Dev.OnWholeDone(e)
    if frame and frame:IsShown() then Show(DumpText(e), "Whole API"); if frame.page == "Dumps" then Pages.Refresh() end end
end

function Dev.OnFindDone(e)
    if frame and frame:IsShown() then Show(DumpText(e), e.label) end
end

function Dev.OnLoaded()
    Dev.Log("(MS Dev loaded: " .. Dev.Client() .. ")")
end
