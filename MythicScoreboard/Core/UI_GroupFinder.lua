-- WoW Forever: the addon's own group finder. The groups from the game's
-- Looking For Group list (GroupFinder.lua) as cards, two to a row, best fit
-- first: the dungeon and its levels against yours, how far away it is, who's
-- in it and the open slots, the comment, and badges for your instance limit,
-- people you've played with, your record there and your blacklist.
-- /sb groups, or the Groups button beside Raids on the scoreboard.

local MS = _G["MythicScoreboard"]
local L, UI, LK = MS.L, MS.UI, MS.LK
local P, Text, Solid, Outline, Box, Btn, Art = UI.P, UI.Text, UI.Solid, UI.Outline, UI.Box, UI.Btn, UI.Art
local _fmt, _floor, _max, _min, _ceil = string.format, math.floor, math.max, math.min, math.ceil
local CLASS_TEX = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

local W, H, PAD, HDR_H = 780, 600, 18, 76
local GAP = 12
local CARD_W = _floor((W - 2 * PAD - GAP) / 2)
local ROW, MAX_SHOWN, PAGE = 17, 5, 30
local AMBER, RED = { 1, 0.66, 0.2 }, { 0.92, 0.25, 0.22 }
local FIT_COL = { fits = { 0.50, 0.75, 0.42 }, stretch = { 0.90, 0.72, 0.30 }, high = P.ash, low = P.ash }
local FIT_TEXT = { fits = LK("Right for your level"), stretch = LK("A stretch"), high = LK("Above your level"), low = LK("Below your level") }
local LEVEL_SPAN = { 10, 62 }              -- the level bar's scale

local frame

local function Clock(s)
    s = _floor((s or 0) + 0.5)
    if s >= 3600 then return _fmt("%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) end
    return _fmt("%d:%02d", s / 60, s % 60)
end
local function Ago(sec)
    if not sec or sec < 60 then return L["just now"] end
    if sec < 3600 then return _fmt(L["%d min ago"], _floor(sec / 60)) end
    return _fmt(L["%d h ago"], _floor(sec / 3600))
end

-- A role's icon (tank, healer, damage).
local function RoleIcon(parent, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture(UI.ROLE_ICON_TEX); t:SetSize(size, size)
    return t
end
local function SetRole(t, role)
    local c = UI.ROLE_ICON_COORDS[role or "DAMAGER"] or UI.ROLE_ICON_COORDS.DAMAGER
    t:SetTexCoord(c[1], c[2], c[3], c[4])
end

-- A small outlined label: the badges.
local WHITE = { 1, 1, 1 }
local function Badge(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.line = Outline(b, P.line, 1)
    b.text = Text(b, "medium", 11, P.ash); b.text:SetPoint("LEFT", 6, 0)
    b:SetHeight(18)
    function b:Set(text, col)
        self.text:SetText(text)
        self.text:SetTextColor(col[1], col[2], col[3])
        self.line:SetColor(col, 0.8)
        self:SetWidth(_ceil((self.text:GetStringWidth() or 40) + 12))
        self:Show()
    end
    b:Hide()
    return b
end

local function Button(parent, label, primary)
    local b = Box(Btn(parent), true)
    local t = Text(b, "medium", 12, primary and P.ivory or P.ash, "CENTER"); t:SetPoint("CENTER", 0, 0)
    t:SetText(label)
    b:SetSize(_max(78, _ceil((t:GetStringWidth() or 0) + 22)), 24)
    if primary then b._outline = Outline(b, P.bronze, 1, "OVERLAY", 2) end
    b:HookScript("OnEnter", function() t:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3]) end)
    b:HookScript("OnLeave", function()
        local c = primary and P.ivory or P.ash
        t:SetTextColor(c[1], c[2], c[3])
    end)
    b.label = t
    return b
end

-- ── A card ─────────────────────────────────────────────────────────────────
local function MakeCard(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetWidth(CARD_W)
    c.bg = Solid(c, "BACKGROUND", 0, 0, 0, 0, 0.28); c.bg:SetAllPoints()
    c.line = Outline(c, P.line, 1)
    c.title = Text(c, "semibold", 15, P.ivory); c.title:SetPoint("TOPLEFT", 10, -9)
    c.title:SetWidth(CARD_W - 90); c.title:SetWordWrap(false)
    c.age = Text(c, "medium", 11, P.ash, "RIGHT"); c.age:SetPoint("TOPRIGHT", -10, -11)
    c.sub = Text(c, "medium", 11, P.ash); c.sub:SetPoint("TOPLEFT", 10, -29)
    c.sub:SetWidth(CARD_W - 20); c.sub:SetWordWrap(false)
    -- The level bar: the dungeon's range, and a mark where you are.
    c.track = Solid(c, "ARTWORK", 0, 0.16, 0.14, 0.12, 1)
    c.track:SetPoint("TOPLEFT", 10, -45); c.track:SetSize(CARD_W - 20, 4)
    c.range = Solid(c, "ARTWORK", 1, 1, 1, 1, 1); c.range:SetHeight(4)
    c.me = Solid(c, "ARTWORK", 2, 1, 1, 1, 1); c.me:SetSize(2, 10)
    -- Who's in it, then the open slots.
    c.rows = {}
    for i = 1, MAX_SHOWN do
        local r = {}
        r.role = RoleIcon(c, 14)
        r.icon = c:CreateTexture(nil, "ARTWORK"); r.icon:SetTexture(CLASS_TEX); r.icon:SetSize(14, 14)
        r.name = Text(c, "medium", 13, P.ivory); r.name:SetWidth(CARD_W - 110); r.name:SetWordWrap(false)
        r.level = Text(c, "medium", 12, P.ash, "RIGHT")
        c.rows[i] = r
    end
    c.comment = Text(c, "medium", 12, P.ash); c.comment:SetWidth(CARD_W - 20); c.comment:SetWordWrap(false)
    c.badges = {}
    for i = 1, 4 do c.badges[i] = Badge(c) end
    c.signUp = Button(c, L["Sign up"], true)
    c.directions = Button(c, L["Directions"])
    c.message = Button(c, L["Message"])
    -- (One handler each, reading the card's listing: nothing new per redraw.)
    c.signUp:SetScript("OnClick", function()
        local g = c.group
        if g then MS:GroupFinderSignUp(g.leader, g.solo) end
    end)
    c.directions:SetScript("OnClick", function() if c.group then MS:GroupFinderDirections(c.group.dungeon) end end)
    c.message:SetScript("OnClick", function() if c.group then MS:GroupFinderMessage(c.group.leader) end end)
    -- Hover: everything about it.
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self)
        self.line:SetColor(self.blacklisted and RED or P.bronzeHi, 1)
        if self.Tip then self:Tip() end
    end)
    c:SetScript("OnLeave", function(self)
        self.line:SetColor(self.blacklisted and RED or P.line, 1)
        GameTooltip:Hide()
    end)
    return c
end

local function Sub(g)
    local parts = {}
    if g.lo and g.hi then parts[#parts + 1] = _fmt("%d-%d", g.lo, g.hi) end
    parts[#parts + 1] = L[FIT_TEXT[g.fit] or FIT_TEXT.fits]
    if g.travel then parts[#parts + 1] = _fmt(L["~%s away"], MS.MinutesFrom(g.travel)) end
    if #(g.activities or {}) > 1 then parts[#parts + 1] = _fmt(L["+%d more"], #g.activities - 1) end
    return table.concat(parts, "  ·  ")
end

local function Tip(self)
    local g = self.group
    if not g then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(g.name, 1, 1, 1)
    for i = 2, #(g.activities or {}) do GameTooltip:AddLine(g.activities[i].name, 0.8, 0.8, 0.8) end
    for _, m in ipairs(g.members) do
        local r, gg, b = UI.ClassColor(m.class or "UNKNOWN")
        GameTooltip:AddDoubleLine(m.name or "?", m.level and _fmt(L["Level %d"], m.level) or "", r, gg, b, 0.8, 0.8, 0.8)
    end
    for _, p in ipairs(g.played) do
        GameTooltip:AddLine(_fmt(L["%s: %d runs together, %d cleared."], p.name, p.runs or 0, p.cleared or 0),
            P.bronzeHi[1], P.bronzeHi[2], P.bronzeHi[3], true)
    end
    if not rawequal(g.comment, nil) then pcall(GameTooltip.AddLine, GameTooltip, g.comment, 0.85, 0.82, 0.75, true) end
    GameTooltip:Show()
end

-- Fills a card from a listing; returns its height.
local function Paint(c, g)
    MS:GroupDetails(g)                                   -- (members: for cards on screen only)
    c.group, c.Tip = g, Tip
    c.blacklisted = #g.blacklisted > 0
    c.line:SetColor(c.blacklisted and RED or P.line, 1)
    c:SetAlpha(g.atLimit and 0.55 or 1)
    c.title:SetText(g.solo and _fmt(L["%s: looking for a group"], g.name) or g.name)
    c.age:SetText(Ago((g.age or 0) + GetTime() - (g.seenAt or GetTime())))
    c.sub:SetText(Sub(g))
    -- The level bar.
    local lo, hi = LEVEL_SPAN[1], LEVEL_SPAN[2]
    local function X(v) return (CARD_W - 20) * (_max(lo, _min(hi, v)) - lo) / (hi - lo) end
    local fc = FIT_COL[g.fit] or P.ash
    if g.lo and g.hi then
        c.range:ClearAllPoints(); c.range:SetPoint("TOPLEFT", c.track, "TOPLEFT", X(g.lo), 0)
        c.range:SetWidth(_max(2, X(g.hi) - X(g.lo))); c.range:SetColorTexture(fc[1], fc[2], fc[3], 1)
        c.range:Show()
    else
        c.range:Hide()
    end
    c.me:ClearAllPoints(); c.me:SetPoint("CENTER", c.track, "LEFT", X(UnitLevel("player") or lo), 0)
    -- Members, then open slots (a full group shows just its members).
    local y = -58
    local shown = 0
    local function Row(r, role, class, name, level, open)
        r.role:ClearAllPoints(); r.role:SetPoint("TOPLEFT", 10, y)
        SetRole(r.role, role); r.role:SetAlpha(open and 0.35 or 1); r.role:SetShown(role ~= nil or open)
        r.icon:ClearAllPoints(); r.icon:SetPoint("LEFT", r.role, "RIGHT", 4, 0)
        if class then
            local cc = UI.CLASS_ICON_COORDS[class] or UI.CLASS_ICON_COORDS.UNKNOWN
            r.icon:SetTexCoord(cc[1], cc[2], cc[3], cc[4]); r.icon:Show()
        else r.icon:Hide() end
        r.name:ClearAllPoints(); r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name:SetText(name)
        if open then r.name:SetTextColor(P.ash[1], P.ash[2], P.ash[3])
        else
            local cr, cg, cb = UI.ClassColor(class or "UNKNOWN")
            r.name:SetTextColor(cr, cg, cb)
        end
        r.level:ClearAllPoints(); r.level:SetPoint("RIGHT", c, "TOPRIGHT", -10, y - 7)
        r.level:SetText(level and tostring(level) or "")
        r.name:Show(); r.level:Show()
        y = y - ROW
    end
    for _, m in ipairs(g.members) do
        if shown < MAX_SHOWN then
            shown = shown + 1
            Row(c.rows[shown], m.role, m.class, m.name or "?", m.level)
            if not m.role then c.rows[shown].role:Hide() end
        end
    end
    for _, role in ipairs(g.open) do
        if shown < MAX_SHOWN then
            shown = shown + 1
            Row(c.rows[shown], role, nil, L["Open"], nil, true)
        end
    end
    for i = shown + 1, MAX_SHOWN do
        local r = c.rows[i]
        r.role:Hide(); r.icon:Hide(); r.name:Hide(); r.level:Hide()
    end
    -- The comment (the game may keep its text to itself: then just shown).
    y = y - 4
    c.comment:ClearAllPoints(); c.comment:SetPoint("TOPLEFT", 10, y)
    local has = not rawequal(g.comment, nil)
        and (MS.IsSecret(g.comment) or (type(g.comment) == "string" and g.comment ~= ""))
    local okC = has and pcall(c.comment.SetText, c.comment, g.comment)
    c.comment:SetShown(okC and true or false)
    if okC then y = y - 18 end
    -- Badges: your blacklist, your limit there, people you know, your record.
    local list = {}
    if #g.blacklisted > 0 then list[#list + 1] = { _fmt(L["On your blacklist: %s"], g.blacklisted[1]), RED } end
    if g.atLimit then
        list[#list + 1] = { g.nextFree and _fmt(L["At your limit: frees at %s"], MS.ClockTime(g.nextFree)) or L["At your limit"], AMBER }
    end
    if #g.played > 0 then
        local p = g.played[1]
        list[#list + 1] = { #g.played > 1 and _fmt(L["Played with %d of them"], #g.played)
            or _fmt(L["Played with %s"], p.name:match("^(%S+)") or p.name), P.bronzeHi }
    end
    if g.dungeon and g.record then
        local r = g.record
        -- (in white, to stand out from the card)
        local text = (r.clears or 0) > 0 and _fmt(L["%d clears, best %s"], r.clears, Clock(r.best))
            or (r.runs or 0) > 0 and L["Not cleared yet"] or L["First time"]
        list[#list + 1] = { text, WHITE }
    end
    local bx = 10
    y = y - 2
    for i, b in ipairs(c.badges) do
        local item = list[i]
        if item then
            b:Set(item[1], item[2])
            if bx + b:GetWidth() > CARD_W - 10 and i > 1 then b:Hide()
            else
                b:ClearAllPoints(); b:SetPoint("TOPLEFT", bx, y)
                bx = bx + b:GetWidth() + 4
            end
        else
            b:Hide()
        end
    end
    if #list > 0 then y = y - 24 end
    -- The buttons.
    y = y - 4
    c.signUp:ClearAllPoints(); c.signUp:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, y)
    c.signUp.label:SetText(g.solo and L["Invite"] or L["Sign up"])
    c.signUp:SetShown(not g.full)
    c.directions:ClearAllPoints()
    if g.full then c.directions:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, y)
    else c.directions:SetPoint("RIGHT", c.signUp, "LEFT", -6, 0) end
    c.directions:SetShown(g.dungeon ~= nil)
    c.message:ClearAllPoints(); c.message:SetPoint("RIGHT", c.directions, "LEFT", -6, 0)
    c.message:SetShown(g.leader ~= nil)
    y = y - 24 - 10
    c:SetHeight(-y)
    return -y
end

-- ── Filters ────────────────────────────────────────────────────────────────
local FILTER_LABELS = {
    fitsMe = LK("Right for my level"), needsMe = LK("Needs a role I can play"),
    hasTank = LK("Has a tank"), hasHealer = LK("Has a healer"), hideFull = LK("Hide full groups"),
    hideLimit = LK("Hide dungeons I'm at my limit for"), hideSolo = LK("Hide players on their own"),
}

local function BuildFilters(f, anchor)
    local d = CreateFrame("Frame", nil, f)
    d:SetFrameStrata("FULLSCREEN_DIALOG")
    d:SetSize(280, 12 + #MS.GROUP_FILTERS * 26)
    d:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
    UI.BuildChrome(d, 20)
    d:EnableMouse(true)
    d.rows = {}
    for i, key in ipairs(MS.GROUP_FILTERS) do
        local row = Btn(d)
        row:SetSize(268, 26); row:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 26)
        local box = CreateFrame("Frame", nil, row); box:SetSize(14, 14); box:SetPoint("LEFT", 8, 0)
        Solid(box, "BACKGROUND", 0, 0.035, 0.03, 0.026, 1):SetAllPoints()
        Outline(box, { 0.33, 0.30, 0.27 }, 1)
        local mark = Art(box, "Check", "OVERLAY"); mark:SetSize(12, 12); mark:SetPoint("CENTER")
        local lbl = Text(row, "regular", 13, P.ivory); lbl:SetPoint("LEFT", box, "RIGHT", 8, 0)
        lbl:SetText(L[FILTER_LABELS[key]])
        function row.Paint()
            local on = MS:GetGroupFilter(key)
            mark:SetShown(on)
            local c = on and P.ivory or P.ash
            lbl:SetTextColor(c[1], c[2], c[3])
        end
        row:SetScript("OnClick", function()
            MS:SetGroupFilter(key, not MS:GetGroupFilter(key))
            -- (Fits my level also decides which dungeons are searched.)
            if key == "fitsMe" and f.searchedAt then f.status = L["Refresh to search with this"] end
            row.Paint(); UI.RefreshGroupFinder()
        end)
        row.key = key
        d.rows[i] = row
    end
    d:SetScript("OnShow", function() for _, r in ipairs(d.rows) do r.Paint() end end)
    -- A click anywhere else closes it.
    d:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not anchor:IsMouseOver() then self:Hide() end
    end)
    d:HookScript("OnShow", function(self) pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
    d:SetScript("OnHide", function(self) pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
    d:Hide()
    return d
end

-- The filters on, and how many groups they hide (in the warmer colour).
local function FiltersLine(hidden)
    local on = {}
    for _, key in ipairs(MS.GROUP_FILTERS) do
        if MS:GetGroupFilter(key) then on[#on + 1] = L[FILTER_LABELS[key]] end
    end
    if #on == 0 then return L["No filters"] end
    local line = table.concat(on, "  ·  ")
    if (hidden or 0) > 0 then
        local c = P.bronzeHi
        line = _fmt("|cff%02x%02x%02x%s|r  ·  %s", c[1] * 255, c[2] * 255, c[3] * 255,
            _fmt(L["%d hidden"], hidden), line)
    end
    return line
end

-- ── Your listing ───────────────────────────────────────────────────────────
-- A page in the window (in place of the cards): the dungeons to list for,
-- your roles, the play style, a comment, new players welcome; List (or
-- Update) and Remove. Listed the way the game's own List Self button does.
local ROLE_LABELS = { TANK = LK("Tank"), HEALER = LK("Healer"), DAMAGER = LK("Damage") }

-- A ticked-or-not row: a box, a label, and what a click does.
local function CheckRow(parent, w, radio)
    local row = Btn(parent)
    row:SetSize(w, 22)
    local box = CreateFrame("Frame", nil, row); box:SetSize(14, 14); box:SetPoint("LEFT", 2, 0)
    Solid(box, "BACKGROUND", 0, 0.035, 0.03, 0.026, 1):SetAllPoints()
    Outline(box, radio and P.bronze or { 0.33, 0.30, 0.27 }, 1)
    local mark = Art(box, "Check", "OVERLAY"); mark:SetSize(12, 12); mark:SetPoint("CENTER")
    row.label = Text(row, "regular", 13, P.ivory); row.label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    row.label:SetWordWrap(false)
    row.right = Text(row, "medium", 12, P.ash, "RIGHT"); row.right:SetPoint("RIGHT", -4, 0)
    row.label:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    function row.Set(on, enabled)
        row.on = on and true or false
        mark:SetShown(row.on)
        local c = enabled == false and P.ash2 or (row.on and P.ivory or P.ash)
        row.label:SetTextColor(c[1], c[2], c[3])
        row:SetAlpha(enabled == false and 0.5 or 1)
        row.enabled = enabled ~= false
    end
    return row
end

local function Heading(parent, text)
    local t = Text(parent, "semibold", 14, P.ivory); t:SetText(text)
    return t
end

local function BuildListPage(f)
    local pg = CreateFrame("Frame", nil, f)
    pg:SetPoint("TOPLEFT", 0, -HDR_H - 8); pg:SetPoint("BOTTOMRIGHT", 0, 10)
    pg:EnableMouse(true)                     -- (no clicking through to the world)
    pg.st = { ids = {} }
    local LEFT_W = 360
    local RX = PAD + LEFT_W + 30
    local RW = W - RX - PAD

    -- The dungeons.
    local dh = Heading(pg, L["Dungeons"]); dh:SetPoint("TOPLEFT", PAD, -6)
    pg.allLevels = CheckRow(pg, 150)
    pg.allLevels:SetPoint("TOPLEFT", PAD + LEFT_W - 150, -2)
    pg.allLevels.label:SetText(L["All levels"])
    pg.allLevels:SetScript("OnClick", function(self)
        self.Set(not self.on); MS:SetSetting("groupListAll", self.on); pg.Fill()
    end)
    pg.count = Text(pg, "medium", 12, P.ash); pg.count:SetPoint("LEFT", dh, "RIGHT", 10, -1)
    pg.list = UI.MakeScrollFrame(pg)
    pg.list:SetPoint("TOPLEFT", PAD - 4, -30); pg.list:SetPoint("BOTTOMLEFT", PAD - 4, 6)
    pg.list:SetWidth(LEFT_W + 8)
    local lc = pg.list.scrollContent
    lc:SetWidth(LEFT_W)
    pg.rows = {}

    -- Your roles.
    local rh = Heading(pg, L["Your roles"]); rh:SetPoint("TOPLEFT", RX, -6)
    pg.roles = {}
    for i, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
        local r = CheckRow(pg, _floor(RW / 3) - 4)
        r:SetPoint("TOPLEFT", RX + (i - 1) * _floor(RW / 3), -30)
        r.icon = RoleIcon(r, 16); SetRole(r.icon, role)
        r.icon:SetPoint("LEFT", r.label, "LEFT", 0, 0)
        r.label:SetText("      " .. L[ROLE_LABELS[role]])
        r.role = role
        r:SetScript("OnClick", function(self)
            if not self.enabled then return end
            MS:SetMyRole(role, not self.on)
            pg.Fill()
        end)
        pg.roles[i] = r
    end

    -- The play style.
    local ph = Heading(pg, L["Play style"]); ph:SetPoint("TOPLEFT", RX, -66)
    pg.styles = {}
    for i, label in ipairs(MS.GROUP_PLAYSTYLES) do
        local r = CheckRow(pg, _floor(RW / 2) - 4, true)
        r:SetPoint("TOPLEFT", RX + ((i - 1) % 2) * _floor(RW / 2), -90 - _floor((i - 1) / 2) * 24)
        r.label:SetText(L[label])
        r:SetScript("OnClick", function() pg.st.playstyle = i; pg.Fill() end)
        pg.styles[i] = r
    end

    -- The comment.
    local ch = Heading(pg, L["Comment"]); ch:SetPoint("TOPLEFT", RX, -150)
    local eb = CreateFrame("EditBox", nil, pg)
    eb:SetSize(RW, 26); eb:SetPoint("TOPLEFT", RX, -174)
    local COMMENT_H = 52
    eb:SetAutoFocus(false); eb:SetTextInsets(8, 8, 0, 0); eb:SetMaxLetters(200)
    UI.SetFont(eb, "medium", 12)
    eb:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3])
    Box(eb)
    eb:SetScript("OnTextChanged", function(self) pg.st.comment = self:GetText() end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    pg.comment = eb
    -- The game's own comment box, borrowed while the page is open: the game
    -- only takes a comment typed there. Given back as it was on closing.
    -- (its art hidden and our box behind it, so it looks like the page's
    -- own; kept in place if the game moves it while it's here)
    local ART = { NineSlice = 1, Border = 1, Background = 1, Bg = 1, ScrollBar = 1, CharCount = 1 }
    local function Place(holder)
        pg.placing = true
        holder:ClearAllPoints()
        holder:SetPoint("TOPLEFT", pg, "TOPLEFT", RX + 4, -174 - 4)
        holder:SetPoint("BOTTOMRIGHT", pg, "TOPLEFT", RX + RW - 4, -174 - COMMENT_H + 4)
        pg.placing = false
    end
    function pg.Borrow()
        local holder, box = MS:GameCommentBox()
        eb:SetHeight(COMMENT_H)
        if not holder then eb:Show(); eb:EnableMouse(true); return end
        if pg.borrowed ~= holder then
            local saved = { parent = holder:GetParent(), points = {}, w = holder:GetWidth(), h = holder:GetHeight(),
                            level = holder:GetFrameLevel(), alphas = {} }
            for i = 1, (holder.GetNumPoints and holder:GetNumPoints() or 0) do saved.points[i] = { holder:GetPoint(i) } end
            local okF, font, size, flags = pcall(box.GetFont, box)
            if okF then saved.font = { font, size, flags } end
            local okC, r, g, b2, a2 = pcall(box.GetTextColor, box)
            if okC then saved.color = { r, g, b2, a2 } end
            pg.saved, pg.borrowed, pg.gameBox = saved, holder, box
            if hooksecurefunc then
                hooksecurefunc(holder, "SetPoint", function(self)
                    if pg.borrowed == self and self:GetParent() == pg and not pg.placing then Place(self) end
                end)
            end
        end
        local saved = pg.saved
        holder:SetParent(pg)
        Place(holder)
        holder:SetFrameLevel(eb:GetFrameLevel() + 3)
        -- The game's art away (put back when it's given back).
        for _, r in ipairs({ holder:GetRegions() }) do
            if r.SetAlpha and r.GetObjectType and r:GetObjectType() == "Texture" then
                saved.alphas[r] = saved.alphas[r] or (r.GetAlpha and r:GetAlpha() or 1); r:SetAlpha(0)
            end
        end
        for k in pairs(ART) do
            local part = holder[k]
            if type(part) == "table" and part.SetAlpha and part ~= box then
                saved.alphas[part] = saved.alphas[part] or (part.GetAlpha and part:GetAlpha() or 1); part:SetAlpha(0)
            end
        end
        UI.SetFont(box, "medium", 12)
        box:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3])
        holder:Show()
        -- Our box stays as the frame round it (not typed in).
        eb:SetText(""); eb:EnableMouse(false); eb:Show()
    end
    function pg.GiveBack()
        local holder, saved = pg.borrowed, pg.saved
        if not (holder and saved) or holder:GetParent() ~= pg then return end
        holder:SetParent(saved.parent)
        pg.placing = true
        holder:ClearAllPoints()
        for _, pt in ipairs(saved.points) do holder:SetPoint(unpack(pt)) end
        pg.placing = false
        holder:SetSize(saved.w, saved.h)
        if saved.level then holder:SetFrameLevel(saved.level) end
        for part, a in pairs(saved.alphas) do part:SetAlpha(a) end
        saved.alphas = {}
        local box = pg.gameBox
        if saved.font and box then pcall(box.SetFont, box, saved.font[1], saved.font[2], saved.font[3]) end
        if saved.color and box then box:SetTextColor(saved.color[1], saved.color[2], saved.color[3], saved.color[4]) end
    end
    pg:SetScript("OnHide", function() pg.GiveBack() end)

    pg.newFriendly = CheckRow(pg, RW)
    pg.newFriendly:SetPoint("TOPLEFT", RX, -174 - COMMENT_H - 10)
    pg.newFriendly.label:SetText(L["New players welcome"])
    pg.newFriendly:SetScript("OnClick", function(self) pg.st.newFriendly = not self.on; pg.Fill() end)

    -- Where you stand, and the buttons.
    pg.listed = Text(pg, "semibold", 13, P.verdHi); pg.listed:SetPoint("TOPLEFT", RX, -174 - COMMENT_H - 44)
    pg.listed:Hide()
    pg.status = Text(pg, "medium", 12, P.ash); pg.status:SetPoint("TOPLEFT", pg.listed, "BOTTOMLEFT", 0, -4)
    pg.status:SetWidth(RW); pg.status:SetWordWrap(true)
    -- Who wants in: whispers, people asking to join, invites to you.
    pg.reqHead = Heading(pg, L["Who wants in"]); pg.reqHead:SetPoint("TOPLEFT", RX, -174 - COMMENT_H - 112)
    pg.reqEmpty = Text(pg, "medium", 12, P.ash); pg.reqEmpty:SetPoint("TOPLEFT", pg.reqHead, "BOTTOMLEFT", 0, -8)
    pg.reqEmpty:SetWidth(RW); pg.reqEmpty:SetWordWrap(true)
    pg.reqEmpty:SetText(L["Whispers and requests to join show here while you're listed, and invites to you."])
    pg.reqRows = {}
    local REQ_H = 34
    for i = 1, 4 do
        local r = CreateFrame("Frame", nil, pg)
        r:SetSize(RW, REQ_H - 4); r:SetPoint("TOPLEFT", pg.reqHead, "BOTTOMLEFT", 0, -6 - (i - 1) * REQ_H)
        Solid(r, "BACKGROUND", 0, 0.035, 0.03, 0.026, 0.8):SetAllPoints()
        r.name = Text(r, "semibold", 13, P.ivory); r.name:SetPoint("TOPLEFT", 6, -3)
        r.what = Text(r, "regular", 11, P.ash); r.what:SetPoint("BOTTOMLEFT", 6, 3)
        r.what:SetWordWrap(false)
        r.b1 = Button(r, L["Invite"], true); r.b1:SetSize(60, 20); r.b1:SetPoint("RIGHT", -4, 0)
        r.b2 = Button(r, L["Message"]); r.b2:SetSize(66, 20); r.b2:SetPoint("RIGHT", r.b1, "LEFT", -4, 0)
        r.x = Box(Btn(r), true); r.x:SetSize(18, 18); r.x:SetPoint("TOPRIGHT", r.b2, "TOPLEFT", -4, 1)
        local xt = Text(r.x, "semibold", 11, P.ash, "CENTER"); xt:SetPoint("CENTER", 0, 1); xt:SetText("x")
        r.what:SetPoint("RIGHT", r.x, "LEFT", -6, 0)
        r:Hide()
        pg.reqRows[i] = r
    end
    pg.reqMore = Text(pg, "medium", 11, P.ash); pg.reqMore:SetPoint("TOPLEFT", pg.reqRows[4], "BOTTOMLEFT", 0, -2)
    function pg.FillRequests()
        local list = MS:GroupRequests()
        pg.reqEmpty:SetShown(#list == 0)
        for i, row in ipairs(pg.reqRows) do
            local q = list[i]
            if q then
                row.name:SetText(q.name:match("^([^%-]+)") or q.name)
                local what = q.kind == "whisper" and _fmt(L["whispered: %s"], q.text or "")
                    or q.kind == "asks" and L["asks to join"] or L["invited you"]
                row.what:SetText(what .. "  ·  " .. Ago(time() - (q.at or time())))
                if q.kind == "invited" then
                    row.b1.label:SetText(L["Accept"]); row.b2.label:SetText(L["Decline"])
                    row.b1:SetScript("OnClick", function() MS:GroupRequestAnswer(q, true) end)
                    row.b2:SetScript("OnClick", function() MS:GroupRequestAnswer(q, false) end)
                elseif q.kind == "asks" then
                    row.b1.label:SetText(L["Invite"]); row.b2.label:SetText(L["Decline"])
                    row.b1:SetScript("OnClick", function() MS:GroupRequestAnswer(q, true) end)
                    row.b2:SetScript("OnClick", function() MS:GroupRequestAnswer(q, false) end)
                else
                    row.b1.label:SetText(L["Invite"]); row.b2.label:SetText(L["Message"])
                    row.b1:SetScript("OnClick", function() MS:GroupRequestInvite(q) end)
                    row.b2:SetScript("OnClick", function() MS:GroupFinderMessage(q.name) end)
                end
                row.x:SetScript("OnClick", function() MS:DropGroupRequest(q) end)
                row.req = q
                row:Show()
            else
                row.req = nil
                row:Hide()
            end
        end
        pg.reqMore:SetText(#list > #pg.reqRows and _fmt(L["and %d more"], #list - #pg.reqRows) or "")
    end

    pg.post = Button(pg, L["List"], true)
    pg.post:SetPoint("BOTTOMRIGHT", -PAD, 6)
    pg.remove = Button(pg, L["Remove listing"])
    pg.remove:SetPoint("RIGHT", pg.post, "LEFT", -6, 0)
    pg.back = Button(pg, L["Back"])
    pg.back:SetPoint("BOTTOMLEFT", RX, 6)
    pg.back:SetScript("OnClick", function() UI.ShowListPage(false) end)

    pg.post:SetScript("OnClick", function()
        if InCombatLockdown and InCombatLockdown() then MS.Say(L["List after the fight."]) return end
        local ids = {}
        for _, d in ipairs(pg.dungeons or {}) do if pg.st.ids[d.id] then ids[#ids + 1] = d.id end end
        local roles = MS:MyRoles()
        if #ids == 0 then MS.Say(L["Tick at least one dungeon."]) return end
        if not (roles.TANK or roles.HEALER or roles.DAMAGER) then MS.Say(L["Pick at least one role."]) return end
        if pg.gameBox and pg.borrowed and pg.borrowed:GetParent() == pg then pg.st.comment = pg.gameBox:GetText() or "" end
        local ok, how = MS:PostListing({ ids = ids, playstyle = pg.st.playstyle, comment = pg.st.comment,
                                         newFriendly = pg.st.newFriendly })
        if not ok then MS.Say(L["The game didn't take the listing. Try again, or list in its own window."]) return end
        MS.Say(how == "updated" and L["Your listing is updated."] or L["You're listed."])
        -- (the comment: the game might not take one from an addon; checked)
        local sent = pg.st.comment or ""
        C_Timer.After(1.5, function()
            local mine = MS:MyListing()
            if mine and sent ~= "" and mine.comment == "" then
                MS.Say(L["The game didn't take the comment: add it in its own window if you want one."])
            end
            if pg:IsShown() then pg.Fill() end
        end)
    end)
    pg.remove:SetScript("OnClick", function()
        if MS:RemoveMyListing() then MS.Say(L["Your listing is taken down."]) end
        C_Timer.After(0.5, function() if pg:IsShown() then pg.Fill() end end)
    end)

    -- Everything from the state, the game's listing and roles.
    function pg.Fill()
        local all = pg.allLevels.on
        pg.dungeons = MS:ListableDungeons()
        local y, n, ticked = 0, 0, 0
        for _, d in ipairs(pg.dungeons) do
            local show = all or d.fit == "fits" or d.fit == "stretch" or pg.st.ids[d.id]
            if show then
                n = n + 1
                local r = pg.rows[n]
                if not r then
                    r = CheckRow(lc, LEFT_W)
                    r:SetScript("OnClick", function(self)
                        pg.st.ids[self.id] = not pg.st.ids[self.id] or nil
                        pg.Fill()
                    end)
                    pg.rows[n] = r
                end
                r.id = d.id
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", 4, -y)
                r.label:SetText(d.name)
                r.right:SetText(d.lo and (d.lo == d.hi and tostring(d.lo) or _fmt("%d-%d", d.lo, d.hi)) or "")
                local fc = FIT_COL[d.fit] or P.ash
                r.right:SetTextColor(fc[1], fc[2], fc[3])
                r.Set(pg.st.ids[d.id])
                r:Show()
                y = y + 24
            end
            if pg.st.ids[d.id] then ticked = ticked + 1 end
        end
        for i = n + 1, #pg.rows do pg.rows[i]:Hide() end
        lc:SetHeight(math.max(1, y))
        pg.list.UpdateRange()
        pg.count:SetText(ticked > 0 and _fmt(L["%d ticked"], ticked) or "")
        local can, have = MS:RolesICanPlay(), MS:MyRoles()
        for _, r in ipairs(pg.roles) do r.Set(have[r.role], can[r.role] and true or false) end
        for i, r in ipairs(pg.styles) do r.Set(pg.st.playstyle == i) end
        pg.newFriendly.Set(pg.st.newFriendly)
        pg.FillRequests()
        local mine = MS:MyListing()
        pg.post.label:SetText(mine and L["Update"] or L["List"])
        pg.post:SetWidth(_max(78, _ceil((pg.post.label:GetStringWidth() or 0) + 22)))
        pg.remove:SetShown(mine ~= nil)
        pg.FillStatus(mine)
        if not mine then
            pg.status:SetText(L["Not listed. Others see your listing in their group finder and can ask you for an invite."])
        end
    end

    -- You're listed (and for how long, ticking), and for what.
    function pg.FillStatus(mine)
        mine = mine or MS:MyListing()
        pg.listed:SetShown(mine ~= nil)
        if not mine then return end
        pg.listed:SetText(_fmt(L["You're listed  ·  %s"], Clock(MS:ListedFor() or 0)))
        local byID = {}
        for _, d in ipairs(pg.dungeons or MS:ListableDungeons()) do byID[d.id] = d.name end
        local names = {}
        for _, id in ipairs(mine.ids) do names[#names + 1] = byID[id] or tostring(id) end
        pg.status:SetText(_fmt(L["Listed for %s."], table.concat(names, ", "))
            .. (mine.duration and mine.duration > 0 and ("  " .. _fmt(L["%d min left."], _ceil(mine.duration / 60))) or ""))
    end

    -- Opening it: your listing as it stands, or what you listed last time.
    function pg.Load()
        local from = MS:MyListing() or MS:LastListing()
        pg.st = { ids = {}, playstyle = (from.playstyle and from.playstyle > 0) and from.playstyle or 2,
                  comment = from.comment or "", newFriendly = from.newFriendly and true or false }
        for _, id in ipairs(from.ids or {}) do pg.st.ids[id] = true end
        pg.comment:SetText(pg.st.comment)
        pg.Borrow()
        pg.allLevels.Set(MS:GetSetting("groupListAll") ~= false)
        pg.Fill()
    end
    pg:Hide()
    return pg
end

-- The listing page in place of the cards, or back.
function UI.ShowListPage(on)
    local f = frame
    if not f then return end
    f.listPage = f.listPage or BuildListPage(f)
    if on then f.listPage.Load() end
    f.listPage:SetShown(on)
    f.scroll:SetShown(not on)
    f.empty:SetShown(false)
    f.searchBox:SetShown(not on); f.filtersLine:SetShown(not on)
    f.filtersButton:SetShown(not on); f.refresh:SetShown(not on)
    if f.filters then f.filters:Hide() end
    if not on then UI.RefreshGroupFinder() end
end

-- The header button: "List a group", or "Your listing" while you're listed.
local function PaintListButton()
    local f = frame
    if not (f and f.listButton) then return end
    local n = #MS:GroupRequests()
    local label = MS:MyListing() and L["Your listing"] or L["List a group"]
    f.listButton.label:SetText(n > 0 and _fmt("%s  |cffe8b777%d|r", label, n) or label)
    f.listButton:SetWidth(_max(78, _ceil((f.listButton.label:GetStringWidth() or 0) + 22)))
end
UI._PaintListButton = PaintListButton
-- New requests: the header's count, and the page if it's open.
MS.OnGroupRequests = function()
    PaintListButton()
    local f = frame
    if f and f.listPage and f.listPage:IsShown() then f.listPage.FillRequests() end
end

-- ── The window ─────────────────────────────────────────────────────────────
local function Build()
    local f = CreateFrame("Frame", "MythicScoreboardGroups", UIParent)
    f:SetSize(W, H)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    -- Above the scoreboard (a layer up: its buttons and hover spots sit high
    -- in their own layer, and would otherwise reach through this window).
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not MS:GetWindowLocked() then self:StartMoving() end end)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    UI.BuildChrome(f, 90)

    local title = Text(f, "title", 24, P.ivory); title:SetPoint("TOPLEFT", PAD, -16); title:SetText(L["Groups"])
    title:SetShadowOffset(0, -2); title:SetShadowColor(0, 0, 0, 1)
    f.you = Text(f, "medium", 13, P.ash); f.you:SetPoint("LEFT", title, "RIGHT", 14, -2)
    f.you:SetWidth(330); f.you:SetWordWrap(false)
    -- The search box: dungeons or a leader's name, as you type.
    local sbx = CreateFrame("EditBox", nil, f)
    sbx:SetSize(260, 22); sbx:SetPoint("TOPLEFT", PAD, -44)
    sbx:SetAutoFocus(false); sbx:SetTextInsets(24, 8, 0, 0)
    UI.SetFont(sbx, "medium", 12)
    sbx:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3])
    Box(sbx)
    local glass = sbx:CreateTexture(nil, "OVERLAY")
    glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); glass:SetSize(14, 14); glass:SetPoint("LEFT", 6, -1)
    glass:SetVertexColor(P.ash[1], P.ash[2], P.ash[3])
    local hint = Text(sbx, "medium", 12, P.ash2 or P.ash); hint:SetPoint("LEFT", 24, 0)
    hint:SetText(L["Search dungeons or leaders"])
    sbx:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
        f.limit = PAGE
        UI.RefreshGroupFinder()
    end)
    sbx:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    sbx:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    f.searchBox = sbx
    f.filtersLine = Text(f, "medium", 11, P.ash); f.filtersLine:SetPoint("LEFT", sbx, "RIGHT", 12, 0)
    f.filtersLine:SetWidth(W - 2 * PAD - 260 - 12); f.filtersLine:SetWordWrap(false)

    local close = Box(Btn(f), true)
    close:SetSize(24, 24); close:SetPoint("TOPRIGHT", -12, -14)
    local x = Text(close, "semibold", 14, P.ash, "CENTER"); x:SetPoint("CENTER", 0, 1); x:SetText("x")
    close:SetScript("OnClick", function() f:Hide() end)

    f.refresh = Button(f, L["Refresh"], true)
    f.refresh:SetPoint("RIGHT", close, "LEFT", -10, 0)
    f.refresh:SetScript("OnClick", function()
        if InCombatLockdown and InCombatLockdown() then
            MS.Say(L["Search after the fight."])
            return
        end
        f.searching = true
        f.status = L["Searching..."]
        UI.RefreshGroupFinder()
        local how = MS:GroupFinderSearch()
        f.searchHow = how
        if not how then
            f.searching, f.status = false, L["No results yet"]
            MS.Say(L["The search didn't go through. Try Refresh again."])
            UI.RefreshGroupFinder()
            return
        end
        -- No answer in a few seconds: say so (the next click tries again).
        C_Timer.After(5, function()
            if f.searching then
                f.searching, f.status = false, L["No results yet"]
                MS.Say(L["The search didn't go through. Try Refresh again."])
                UI.RefreshGroupFinder()
            end
        end)
    end)
    f.filtersButton = Button(f, L["Filters"])
    f.filtersButton:SetPoint("RIGHT", f.refresh, "LEFT", -6, 0)
    f.filtersButton:SetScript("OnClick", function(self)
        f.filters = f.filters or BuildFilters(f, self)
        f.filters:SetShown(not f.filters:IsShown())
    end)
    f.listButton = Button(f, L["List a group"])
    f.listButton:SetPoint("RIGHT", f.filtersButton, "LEFT", -6, 0)
    f.listButton:SetScript("OnClick", function()
        UI.ShowListPage(not (f.listPage and f.listPage:IsShown()))
    end)

    local rule = Solid(f, "BORDER", 0, P.line[1], P.line[2], P.line[3], 1)
    rule:SetPoint("TOPLEFT", 2, -HDR_H); rule:SetPoint("TOPRIGHT", -2, -HDR_H); rule:SetHeight(1)

    f.scroll = UI.MakeScrollFrame(f)
    f.scroll:SetPoint("TOPLEFT", 0, -HDR_H - 8); f.scroll:SetPoint("BOTTOMRIGHT", 0, 10)
    f.content = f.scroll.scrollContent
    -- (Tall cards: a wheel notch moves about half a card.)
    f.scroll:SetScript("OnMouseWheel", function(_, delta)
        local sb = f.scroll.scrollBar
        local mn, mx = sb:GetMinMaxValues()
        sb:SetValue(_max(mn, _min(mx, sb:GetValue() - delta * 120)))
    end)
    f.content:SetWidth(W - 2)
    f.cards = {}
    f.empty = Text(f, "medium", 14, P.ash, "CENTER"); f.empty:SetPoint("CENTER", f.scroll, "CENTER", 0, 20)
    f.empty:SetWidth(W - 120)
    -- A page at a time: the game's list can hold hundreds.
    f.limit = PAGE
    f.more = Button(f.content, L["Show more"])
    f.more:SetScript("OnClick", function() f.limit = f.limit + PAGE; UI.RefreshGroupFinder() end)

    -- New results (the game's search, or a listing changing) redraw it.
    -- A new search's results: read once (the game's per-listing updates,
    -- which come all the time, aren't followed: Refresh for fresh ones).
    f:SetScript("OnEvent", function(self, event, id)
        if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
            PaintListButton()
            if self.listPage and self.listPage:IsShown() then self.listPage.Fill() end
            return
        end
        if event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
            -- (a listing's details arriving, such as a member's name: its
            -- card, if it's on screen and still missing something, redone)
            if self:IsShown() then UI.FillPartialCards(id) end
            return
        end
        self.searching = false
        if event == "LFG_LIST_SEARCH_FAILED" then
            self.status = L["No results yet"]
            MS.Say(L["The search didn't go through. Try Refresh again."])
        else
            self.listings, self.searchedAt, self.status = nil, time(), nil
        end
        if self:IsShown() then UI.RefreshGroupFinder() end
    end)
    for _, ev in ipairs({ "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULT_UPDATED",
                            "LFG_LIST_ACTIVE_ENTRY_UPDATE" }) do
        pcall(f.RegisterEvent, f, ev)
    end
    -- While it's open: new results (from any search, here or in the game's
    -- own window) noticed within a second.
    local tick, fill = 0, 0
    f:SetScript("OnUpdate", function(self, elapsed)
        tick, fill = tick + (elapsed or 0), fill + (elapsed or 0)
        -- Names still on their way: looked for a few times a second.
        if fill >= 0.2 then fill = 0; UI.FillPartialCards() end
        if tick < 1 then return end
        tick = 0
        -- (the time you've been listed, ticking)
        UI.PaintHeaderLine()
        if self.listPage and self.listPage:IsShown() then self.listPage.FillStatus() end
        local mark = MS:GroupResultsMark()
        if mark ~= self.mark then
            local first = self.mark == nil
            self.mark = mark
            if not first then
                self.listings, self.searchedAt, self.searching, self.status = nil, time(), false, nil
                UI.RefreshGroupFinder()
            end
        end
    end)
    f:SetScript("OnShow", function(self)
        self.limit, self.listings, self.mark = PAGE, nil, MS:GroupResultsMark()
        self:Raise(); UI.RefreshGroupFinder()
    end)
    tinsert(UISpecialFrames, f:GetName())
    f:Hide()
    return f
end

-- Cards on screen still missing a member's name: read again, and redrawn
-- when it's there (only the one listing, if the game says which).
function UI.FillPartialCards(id)
    local f = frame
    if not (f and f.cards) then return end
    local relayout = false
    for _, c in ipairs(f.cards) do
        local g = c.group
        if c:IsShown() and g and g.partial and (id == nil or g.id == id) then
            local before = 0
            for _, m in ipairs(g.members or {}) do if m.name then before = before + 1 end end
            MS:GroupDetails(g)
            local after = 0
            for _, m in ipairs(g.members or {}) do if m.name then after = after + 1 end end
            if after ~= before then
                -- (a name can bring a badge, such as the blacklist's: if the
                -- card grows, everything below moves, so all is laid out again)
                local h0 = c:GetHeight()
                if Paint(c, g) ~= h0 then relayout = true end
            end
        end
    end
    if relayout then UI.RefreshGroupFinder() end
end

-- The line beside the title: your level, whether you're listed (and how
-- long), and the search.
function UI.PaintHeaderLine()
    local f = frame
    if not (f and f.you) then return end
    local parts = { _fmt(L["Level %d"], UnitLevel("player") or 0) }
    local t = MS:ListedFor()
    if t then
        local c = P.verdHi
        parts[#parts + 1] = _fmt("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, _fmt(L["Listed %s"], Clock(t)))
    end
    -- (listed: the shorter search line, to fit)
    parts[#parts + 1] = f.status or (t and f.foundShort or f.foundLine) or ""
    f.you:SetText(table.concat(parts, "   ·   "))
end

function UI.RefreshGroupFinder()
    local f = frame
    if not (f and f:IsShown()) then return end
    -- Read from the game once per search; filters work on what was read.
    f.listings = f.listings or MS:GroupListings()
    local list, total, hidden = MS:GroupFinderList(f.listings, f.searchBox:GetText())
    f.filtersLine:SetText(FiltersLine(hidden))
    local found = f.searchedAt and _fmt(L["%d dungeon groups, searched at %s"], total, MS.ClockTime(f.searchedAt))
        or _fmt(L["%d dungeon groups"], total)
    f.foundLine, f.foundShort = found, _fmt(L["%d dungeon groups"], total)
    UI.PaintHeaderLine()
    local y, col, rowH = 0, 0, 0
    local n = _min(#list, f.limit or PAGE)
    for i = 1, n do
        local g = list[i]
        local c = f.cards[i] or MakeCard(f.content)
        f.cards[i] = c
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", f.content, "TOPLEFT", PAD + col * (CARD_W + GAP), -y)
        local h = Paint(c, g)
        c:Show()
        rowH = _max(rowH, h)
        col = col + 1
        if col == 2 then col, y, rowH = 0, y + rowH + GAP, 0 end
    end
    if col == 1 then y = y + rowH + GAP end
    for i = n + 1, #f.cards do f.cards[i]:Hide() end
    -- More than a page: a button for the next.
    f.more:ClearAllPoints(); f.more:SetPoint("TOP", f.content, "TOPLEFT", W / 2, -y)
    f.more.label:SetText(_fmt(L["Show more (%d left)"], #list - n))
    f.more:SetWidth(_max(140, _ceil((f.more.label:GetStringWidth() or 0) + 24)))
    f.more:SetShown(#list > n)
    if #list > n then y = y + 24 + GAP end
    f.content:SetHeight(_max(1, y))
    f.scroll.UpdateRange()
    f.empty:SetShown(#list == 0)
    f.empty:SetText(total == 0 and L["No groups yet. Click Refresh to search."]
        or L["No groups match your filters."])
    if f.listPage and f.listPage:IsShown() then f.empty:Hide() end
    PaintListButton()
    f.shown = { unpack(list, 1, n) }                          -- (for tests)
end

function MS:ShowGroupFinder()
    frame = frame or Build()
    if frame:IsShown() then frame:Raise() else frame:Show() end
    return frame
end
function MS:ToggleGroupFinder()
    if frame and frame:IsShown() then frame:Hide() else MS:ShowGroupFinder() end
end
function MS:GroupsCommand(arg)
    if arg == "dump" then MS:GroupFinderDump() return end
    MS:ToggleGroupFinder()
end

-- ── A way in from the scoreboard: "Groups", beside "Raids" ────────────────
local buildUI = MS.BuildUI
MS.BuildUI = function(...)
    local r = buildUI(...)
    local sb = UI.frame
    if sb and not sb.groupsButton and sb.CloseButton then
        local b = Box(Btn(sb.CloseButton:GetParent()), true)
        local t = Text(b, "medium", 13, P.ash, "CENTER"); t:SetPoint("CENTER", 0, 0); t:SetText(L["Groups"])
        b:SetSize(_max(68, _ceil((t:GetStringWidth() or 0) + 24)), 24)
        b:HookScript("OnEnter", function(self)
            t:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3])
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText(L["Open the group finder"]); GameTooltip:Show()
        end)
        b:HookScript("OnLeave", function() t:SetTextColor(P.ash[1], P.ash[2], P.ash[3]); GameTooltip:Hide() end)
        b:SetScript("OnClick", function() MS:ShowGroupFinder() end)
        if sb.raidButton then b:SetPoint("RIGHT", sb.raidButton, "LEFT", -6, 0)
        else b:SetPoint("TOPRIGHT", sb.CloseButton, "BOTTOMRIGHT", 0, -6) end
        b:SetShown(not UI.statsOpen)
        sb.groupsButton = b
    end
    return r
end
