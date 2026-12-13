-- WoW Forever: the addon's own group finder. A window with three tabs:
--   Find a group: the groups from the game's Looking For Group list
--     (GroupFinder.lua), one line each, best fit first: the dungeon and how
--     it fits your level, who listed it and how, who's in it and the open
--     slots; your record there, people you've played with, your limit and
--     your blacklist. A click opens a group: its members, the comment,
--     Message and Directions.
--   Your listing: while you're listed, what for and since when, and who
--     wants in; Edit (or List a group) for the dungeons, your role, the
--     play style and the comment.
--   Requests: whispers while you're listed, people asking to join, and
--     invites to you.
-- /sb groups, the Groups button beside Raids on the scoreboard, the floating
-- button, or the game's Looking For Group key (each one a setting).

local MS = _G["MythicScoreboard"]
local L, UI, LK = MS.L, MS.UI, MS.LK
local P, Text, Solid, Outline, Box, Btn, Art = UI.P, UI.Text, UI.Solid, UI.Outline, UI.Box, UI.Btn, UI.Art
local _fmt, _floor, _max, _min, _ceil = string.format, math.floor, math.max, math.min, math.ceil
local CLASS_TEX = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

local W, H, HDR = 900, 620, 60
local CW = W                               -- the page area
local PAD = 18
local LIST_W = CW - 2 * PAD
local ROW_H, PAGE = 52, 40
local AMBER, RED, WHITE = { 1, 0.66, 0.2 }, { 0.92, 0.25, 0.22 }, { 1, 1, 1 }
local FIT_COL = { fits = { 0.50, 0.75, 0.42 }, stretch = { 0.90, 0.72, 0.30 }, high = P.ash, low = P.ash }
local FIT_TEXT = { fits = LK("Right for your level"), stretch = LK("A stretch"), high = LK("Above your level"), low = LK("Below your level") }
local ROLE_LABELS = { TANK = LK("Tank"), HEALER = LK("Healer"), DAMAGER = LK("Damage") }
local ROLES = { "TANK", "HEALER", "DAMAGER" }

local frame
local float, PaintFloat           -- (the floating button: further down)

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
local function Hex(c) return _fmt("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
local function Coloured(text, c) return Hex(c) .. text .. "|r" end
local function Short(name) return name and (name:match("^([^%-]+)") or name) or "?" end

-- A role's icon (tank, healer, damage).
local function RoleIcon(parent, size, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(UI.ROLE_ICON_TEX); t:SetSize(size, size)
    return t
end
local function SetRole(t, role)
    local c = UI.ROLE_ICON_COORDS[role or "DAMAGER"] or UI.ROLE_ICON_COORDS.DAMAGER
    t:SetTexCoord(c[1], c[2], c[3], c[4])
end

local function Button(parent, label, primary)
    local b = Box(Btn(parent), true)
    local t = Text(b, "medium", 12, primary and P.ivory or P.ash, "CENTER"); t:SetPoint("CENTER", 0, 0)
    t:SetText(label)
    b:SetSize(_max(78, _ceil((t:GetStringWidth() or 0) + 22)), 24)
    -- (its own bronze edge: Box's hover recolours Box's edge, not this one)
    if primary then b._lit = Outline(b, P.bronze, 1, "OVERLAY", 2) end
    b:HookScript("OnEnter", function() t:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3]) end)
    b:HookScript("OnLeave", function()
        local c = primary and P.ivory or P.ash
        t:SetTextColor(c[1], c[2], c[3])
    end)
    b.label = t
    function b.Label(text, minW)
        t:SetText(text)
        b:SetWidth(_max(minW or 78, _ceil((t:GetStringWidth() or 0) + 22)))
    end
    return b
end

local function Heading(parent, text)
    local t = Text(parent, "semibold", 14, P.ivory); t:SetText(text)
    return t
end

-- A small panel: a darker fill and a hairline.
local function Panel(parent)
    local p = CreateFrame("Frame", nil, parent)
    Solid(p, "BACKGROUND", 0, 0.114, 0.098, 0.082, 1):SetAllPoints()
    p.line = Outline(p, P.line, 1)
    return p
end

-- A ticked-or-not row: a box, a label, and what a click does.
local function CheckRow(parent, w)
    local row = Btn(parent)
    row:SetSize(w, 24)
    local box = CreateFrame("Frame", nil, row); box:SetSize(14, 14); box:SetPoint("LEFT", 4, 0)
    Solid(box, "BACKGROUND", 0, 0.035, 0.03, 0.026, 1):SetAllPoints()
    Outline(box, { 0.33, 0.30, 0.27 }, 1)
    local mark = Art(box, "Check", "OVERLAY"); mark:SetSize(12, 12); mark:SetPoint("CENTER")
    row.label = Text(row, "regular", 13, P.ivory); row.label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    row.label:SetWordWrap(false)
    row.right = Text(row, "medium", 12, P.ash, "RIGHT"); row.right:SetPoint("RIGHT", -6, 0)
    row.label:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    -- Hovered: a lighter band, and the label lit.
    row.hover = Solid(row, "BACKGROUND", 0, 1, 1, 1, 0.06); row.hover:SetAllPoints(); row.hover:Hide()
    local function Paint()
        local c = (row.on or row.over) and P.ivory or P.ash
        row.label:SetTextColor(c[1], c[2], c[3])
    end
    row:HookScript("OnEnter", function() row.over = true; row.hover:Show(); Paint() end)
    row:HookScript("OnLeave", function() row.over = false; row.hover:Hide(); Paint() end)
    function row.Set(on)
        row.on = on and true or false
        mark:SetShown(row.on)
        Paint()
    end
    return row
end

-- A row of choices, one picked (the play style; Fits me / All).
local function Segments(parent, labels, w, perRow)
    local s = CreateFrame("Frame", nil, parent)
    perRow = perRow or #labels
    local rows = _ceil(#labels / perRow)
    local bw = _floor(w / perRow)
    s:SetSize(bw * perRow, rows * 26)
    s.parts = {}
    for i, label in ipairs(labels) do
        local b = Btn(s)
        b:SetSize(bw - 2, 24)
        b:SetPoint("TOPLEFT", ((i - 1) % perRow) * bw, -_floor((i - 1) / perRow) * 26)
        b.bg = Solid(b, "BACKGROUND", 0, 0.13, 0.105, 0.086, 1); b.bg:SetAllPoints()
        b.line = Outline(b, { 0.29, 0.235, 0.17 }, 1)
        b.t = Text(b, "medium", 12, P.ash, "CENTER"); b.t:SetPoint("CENTER", 0, 0); b.t:SetText(label)
        b:SetScript("OnClick", function() if s.OnPick then s.OnPick(i) end end)
        b:HookScript("OnEnter", function() if s.value ~= i then b.line:SetColor(P.bronze, 0.6); b.t:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3]) end end)
        b:HookScript("OnLeave", function() s.Set(s.value) end)
        s.parts[i] = b
    end
    function s.Set(i)
        s.value = i
        for j, b in ipairs(s.parts) do
            local on = j == i
            b.bg:SetColorTexture(on and 0.17 or 0.13, on and 0.137 or 0.105, on and 0.106 or 0.086, 1)
            b.line:SetColor(on and P.bronze or { 0.29, 0.235, 0.17 }, 1)
            local c = on and P.ivory or P.ash
            b.t:SetTextColor(c[1], c[2], c[3])
        end
    end
    return s
end

-- ── Find a group: one line per group ───────────────────────────────────────
-- Who leads it: the listing's leader, or (when the game hasn't said yet)
-- the member marked as leader, or the first one.
-- Who buttons say how long until the next /who (the game allows one every few seconds).
UI.whoButtons = setmetatable({}, { __mode = "k" })
function UI.PaintWhoButtons()
    local wait = MS:WhoReadyIn()
    local label = wait > 0 and _fmt(L["%d s"], wait) or L["Who"]
    for b in pairs(UI.whoButtons) do
        if b:IsVisible() and b.label:GetText() ~= label then b.Label(label, 52) end
    end
    -- (and Refresh, while searches are held for going too fast)
    local f = frame
    if f and f.refresh then
        local sw = MS:GroupSearchReadyIn()
        -- The wait over after a held search: "Search now", in green, pulsing,
        -- until it's clicked (the game wants the click: it can't search by itself).
        if sw == 0 and f.heldNote then
            f.heldNote, f.readyNow = nil, true
            f.status = L["Ready to search again."]
            UI.RefreshGroupFinder()
        end
        local rl = sw > 0 and _fmt(L["%d s"], sw) or f.readyNow and L["Search now"] or L["Refresh"]
        if f.refresh.label:GetText() ~= rl then f.refresh.Label(rl, 78) end
        local edge, tc = P.bronze, P.ivory
        local a = 1
        if f.readyNow then
            edge, tc = P.verdHi, P.verdHi
            a = 0.55 + 0.45 * math.abs(math.sin(GetTime() * 3))
        end
        if f.refresh._lit then f.refresh._lit:SetColor(edge, a) end
        f.refresh.label:SetTextColor(tc[1], tc[2], tc[3])
    end
end

-- How far someone is from where the group's going: "at the dungeon" or
-- "~12 min from the dungeon", or for a raid "at the raid" / "from the raid"
-- (a raid isn't a dungeon). Nil when it isn't known.
local function FlatName(s) return (tostring(s or ""):lower():gsub("[^%w]", "")) end
function UI.IsRaidName(name)
    local f = FlatName(name)
    if f == "" or not MS.RaidEntrances then return false end
    for _, e in ipairs(MS:RaidEntrances()) do
        if FlatName(e[1]) == f then return true end
    end
    return false
end
function UI.Arrival(secs, isRaid)
    if secs == 0 then return Coloured(isRaid and L["at the raid"] or L["at the dungeon"], P.verdHi) end
    if secs then return _fmt(isRaid and L["~%s from the raid"] or L["~%s from the dungeon"], MS.MinutesFrom(secs)) end
end
-- Where a listing's group is going: its dungeon, or its raid (by the
-- activity's name, as the raid's entrances have it). Name, and whether
-- it's a raid.
function UI.ListingDestination(a)
    if not a then return nil end
    if a.dungeon then return a.dungeon, UI.IsRaidName(a.dungeon) end
    if not MS.RaidEntrances then return nil end
    for _, text in ipairs({ a.name, a.info and a.info.fullName }) do
        local f = FlatName(text)
        if f ~= "" then
            for _, e in ipairs(MS:RaidEntrances()) do
                if f:find(FlatName(e[1]), 1, true) then return e[1], true end
            end
        end
    end
end

-- What /who said about someone, and how far that is from a dungeon.
function UI.WhereLine(w, dungeon)
    if not w then return "" end
    if w.pending then return L["Asking /who..."] end
    if w.offline then return L["/who didn't find them (offline?)"] end
    local parts = {}
    if w.zone and w.zone ~= "" then parts[#parts + 1] = Coloured(w.zone, P.ivory) end
    local secs = dungeon and w.zone and MS:TravelFromZone(w.zone, dungeon)
    local arrive = UI.Arrival(secs, dungeon and UI.IsRaidName(dungeon))
    if arrive then parts[#parts + 1] = arrive end
    if w.guild and w.guild ~= "" then parts[#parts + 1] = "<" .. w.guild .. ">" end
    return table.concat(parts, "  ·  ")
end

local function Leader(g)
    if g.leader then return g.leader end
    for _, m in ipairs(g.members or {}) do if m.leader and m.name then return m.name end end
    return g.members and g.members[1] and g.members[1].name or nil
end

-- Colour-coded, as the game's own list is: the leader (or the player on
-- their own) in their class colour, the play style in its own colour.
local STYLE_COL = { P.kick, P.verdHi, P.avoid, P.gold }   -- Learning, Relaxed, Competitive, Carry Offered
local function ClassName(g, name)
    local cls
    for _, m in ipairs(g.members or {}) do
        if m.name and Short(m.name) == Short(name) then cls = m.class; break end
    end
    if not cls then return Coloured(Short(name), P.ivory) end
    local cr, cg, cb = UI.ClassColor(cls)
    -- (their class icon before the name, as in the opened group)
    local cc = UI.CLASS_ICON_COORDS[cls]
    local icon = cc and _fmt("|T%s:20:20:0:0:256:256:%d:%d:%d:%d|t ", CLASS_TEX,
        cc[1] * 256, cc[2] * 256, cc[3] * 256, cc[4] * 256) or ""
    return icon .. Coloured(Short(name), { cr, cg, cb })
end

-- (the leader goes on its own, a size up: UI.Paint puts it before these)
local function Sub(g)
    local parts = {}
    if g.playstyle then parts[#parts + 1] = Coloured(g.playstyle, STYLE_COL[g.styleId] or P.ash) end
    parts[#parts + 1] = Ago((g.age or 0) + GetTime() - (g.seenAt or GetTime()))
    local travel = MS:GroupTravel(g)
    if travel then parts[#parts + 1] = _fmt(L["~%s away"], MS.MinutesFrom(travel)) end
    -- What the addon knows: your blacklist, your limit, people you know, your record.
    if #(g.blacklisted or {}) > 0 then parts[#parts + 1] = Coloured(_fmt(L["On your blacklist: %s"], Short(g.blacklisted[1])), RED) end
    if g.atLimit then
        parts[#parts + 1] = Coloured(g.nextFree and _fmt(L["At your limit: frees at %s"], MS.ClockTime(g.nextFree))
            or L["At your limit"], AMBER)
    end
    -- A raid you can't enter yet (Onyxia's Lair, without the Drakefire Amulet).
    local key = MS.RaidKeyFor and (MS:RaidKeyFor(g.name) or (g.dungeon and MS:RaidKeyFor(g.dungeon)))
    local need = key and MS:RaidAttunement(key)
    if need and MS:RaidAttuned(key) == false then
        parts[#parts + 1] = Coloured(_fmt(L["You need %s to enter"], (((C_Item and C_Item.GetItemInfo) or GetItemInfo or function() end)(need.item)) or need.name), RED)
    end
    if #(g.played or {}) > 0 then
        local p = g.played[1]
        parts[#parts + 1] = Coloured(#g.played > 1 and _fmt(L["Played with %d of them"], #g.played)
            or _fmt(L["Played with %s"], Short(p.name)), P.bronzeHi)
    end
    if g.dungeon and g.record then
        local r = g.record
        parts[#parts + 1] = Coloured((r.clears or 0) > 0 and _fmt(L["%d clears, best %s"], r.clears, Clock(r.best))
            or (r.runs or 0) > 0 and L["Not cleared yet"] or L["First time"], WHITE)
    end
    return table.concat(parts, "  ·  ")
end

local function Tip(self)
    local g = self.group
    if not g then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")                -- (at your mouse)
    GameTooltip:SetText(g.name, 1, 1, 1)
    if g.lo and g.hi then
        GameTooltip:AddLine(_fmt("%d-%d  ·  %s", g.lo, g.hi, L[FIT_TEXT[g.fit] or FIT_TEXT.fits]), 0.8, 0.8, 0.8)
    end
    for i = 2, #(g.activities or {}) do GameTooltip:AddLine(g.activities[i].name, 0.8, 0.8, 0.8) end
    -- The listing's description (shown even when the game keeps it from addons).
    local has = not rawequal(g.comment, nil)
        and (MS.IsSecret(g.comment) or (type(g.comment) == "string" and g.comment ~= ""))
    if has then
        GameTooltip:AddLine(" ")
        pcall(GameTooltip.AddLine, GameTooltip, g.comment, P.ivory[1], P.ivory[2], P.ivory[3], true)
        GameTooltip:AddLine(" ")
    end
    for _, p in ipairs(g.played or {}) do
        GameTooltip:AddLine(_fmt(L["%s: %d runs together, %d cleared."], p.name, p.runs or 0, p.cleared or 0),
            P.bronzeHi[1], P.bronzeHi[2], P.bronzeHi[3], true)
    end
    GameTooltip:AddLine(L["Click for who's in it."], P.ash[1], P.ash[2], P.ash[3])
    GameTooltip:Show()
end

local MEMBERS = 5          -- role slots on a group's line (a five-player group)
local MEMBER_LINES = 10    -- members listed when opened (up to a ten-player group)
local function MakeRow(parent)
    local c = Btn(parent)
    c:SetWidth(LIST_W)
    c.hover = Solid(c, "BACKGROUND", 0, 1, 1, 1, 0.04); c.hover:SetAllPoints(); c.hover:Hide()
    c.rule = Solid(c, "BORDER", 0, 0.165, 0.137, 0.11, 1)
    c.rule:SetPoint("BOTTOMLEFT", 0, 0); c.rule:SetPoint("BOTTOMRIGHT", 0, 0); c.rule:SetHeight(1)
    c.fit = Solid(c, "ARTWORK", 0, 1, 1, 1, 1); c.fit:SetSize(4, 34); c.fit:SetPoint("TOPLEFT", 4, -9)
    c.title = Text(c, "semibold", 14, P.ivory); c.title:SetPoint("TOPLEFT", 18, -10)
    c.title:SetWidth(LIST_W - 250); c.title:SetWordWrap(false)
    -- (the leader: their class icon and name, a size up; then the rest)
    c.lead = Text(c, "medium", 13, P.ivory); c.lead:SetPoint("TOPLEFT", 18, -27); c.lead:SetWordWrap(false)
    c.sub = Text(c, "medium", 11, P.ash); c.sub:SetPoint("LEFT", c.lead, "RIGHT", 0, -1)
    c.sub:SetWidth(LIST_W - 250); c.sub:SetWordWrap(false)
    -- Who's in it (their roles), then the open slots.
    c.slots = {}
    for i = 1, MEMBERS do
        local t = RoleIcon(c, 18)
        t:SetPoint("TOPLEFT", LIST_W - 214 + (i - 1) * 21, -17)
        c.slots[i] = t
    end
    -- (a bigger group: a count beside each role, and how full it is)
    c.counts = {}
    for i = 1, 3 do
        c.counts[i] = Text(c, "medium", 11, P.ivory); c.counts[i]:SetPoint("LEFT", c.slots[i], "RIGHT", 2, 0)
    end
    c.of = Text(c, "medium", 11, P.ash); c.of:SetPoint("LEFT", c.counts[3], "RIGHT", 8, 0)
    c.alone = Text(c, "medium", 11, P.ash); c.alone:SetPoint("RIGHT", c.slots[1], "LEFT", -6, 0)
    c.alone:SetText(L["on their own"])
    c.signUp = Button(c, L["Sign up"], true)
    c.signUp:SetPoint("TOPRIGHT", -8, -14)
    c.fullText = Text(c, "medium", 12, P.ash, "RIGHT"); c.fullText:SetPoint("TOPRIGHT", -14, -19)
    c.fullText:SetText(L["Full"])
    -- Opened: the members, the comment, and Message and Directions.
    c.members = {}
    for i = 1, MEMBER_LINES do
        local m = {}
        m.role = RoleIcon(c, 14)
        m.icon = c:CreateTexture(nil, "ARTWORK"); m.icon:SetTexture(CLASS_TEX); m.icon:SetSize(14, 14)
        m.name = Text(c, "medium", 12, P.ivory); m.name:SetWidth(170); m.name:SetWordWrap(false)
        m.level = Text(c, "medium", 12, P.ash, "RIGHT")
        c.members[i] = m
    end
    c.comment = Text(c, "medium", 12, P.ivory); c.comment:SetWidth(LIST_W - 36); c.comment:SetWordWrap(true)
    c.message = Button(c, L["Message"])
    c.directions = Button(c, L["Directions"])
    c.signUp:SetScript("OnClick", function()
        local g = c.group
        if not g then return end
        if not g.solo and MS:PendingJoin(Leader(g)) and (MS.groupParty or {}).n and MS.groupParty.n > 1 then
            UI.JoinNow(true)
        else
            MS:GroupFinderSignUp(Leader(g), g.solo, g)
        end
    end)
    c.directions:SetScript("OnClick", function() if c.group then MS:GroupFinderDirections(c.group.dungeon) end end)
    c.message:SetScript("OnClick", function() if c.group then MS:GroupFinderMessage(Leader(c.group)) end end)
    c:SetScript("OnClick", function(self)
        local f = frame
        if not (f and self.group) then return end
        f.opened = (f.opened ~= self.group.id) and self.group.id or nil
        UI.RefreshGroupFinder()
    end)
    c:SetScript("OnEnter", function(self) self.hover:Show(); Tip(self) end)
    c:SetScript("OnLeave", function(self) self.hover:Hide(); GameTooltip:Hide() end)
    return c
end

-- Fills a row from a listing (opened: with its members); returns its height.
local function Paint(c, g, open)
    MS:GroupDetails(g)                                   -- (members: for rows on screen only)
    c.group = g
    c:SetAlpha(g.atLimit and 0.55 or 1)
    local fc = #(g.blacklisted or {}) > 0 and RED or (FIT_COL[g.fit] or P.ash)
    c.fit:SetColorTexture(fc[1], fc[2], fc[3], 1)
    -- (searching for a dungeon: the one it names, when the listing has several)
    local f = frame
    local hit = f and f.searchBox and MS.GroupMatchedActivity(g, f.searchBox:GetText())
    local title = hit and hit.name or g.name
    if g.solo then title = title .. "  " .. Coloured(L["looking for a group"], P.ash) end
    if #(g.activities or {}) > 1 then title = title .. "  " .. Coloured(_fmt(L["+%d more"], #g.activities - 1), P.ash) end
    c.title:SetText(title)
    local leader = Leader(g)
    c.lead:SetText(leader and ClassName(g, leader) or "")
    local lw = leader and _ceil(c.lead:GetStringWidth() or 0) or 0
    c.lead:SetWidth(_max(1, lw))
    c.sub:SetText((leader and "  ·  " or "") .. Sub(g))
    c.sub:SetWidth(_max(60, LIST_W - 250 - lw))
    -- The slots: members' roles, then the open ones (dim). A group of more
    -- than five: each role with how many have it, and how full it is.
    local big = (g.size or 5) > MEMBERS and not g.solo
    for i = 1, MEMBERS do
        c.slots[i]:ClearAllPoints()
        c.slots[i]:SetPoint("TOPLEFT", LIST_W - 214 + (i - 1) * 21, -17)
    end
    -- (a bigger group: laid out from the right, "17/20" a little way before
    -- the Sign up button and each role and count before it, whatever the
    -- numbers' widths)
    if big then
        c.of:ClearAllPoints(); c.of:SetPoint("RIGHT", c.signUp, "LEFT", -10, 0)
        local right = c.of
        for i = 3, 1, -1 do
            c.counts[i]:ClearAllPoints(); c.counts[i]:SetPoint("RIGHT", right, "LEFT", -8, 0)
            c.slots[i]:ClearAllPoints(); c.slots[i]:SetPoint("RIGHT", c.counts[i], "LEFT", -2, 0)
            right = c.slots[i]
        end
    end
    for i = 1, 3 do c.counts[i]:SetShown(big) end
    c.of:SetShown(big)
    local n = 0
    if big then
        local have = { TANK = 0, HEALER = 0, DAMAGER = 0 }
        local k = g.counts
        if k then
            have.TANK, have.HEALER, have.DAMAGER = k.TANK, k.HEALER, k.DAMAGER + (k.NOROLE or 0)
        else
            for _, m in ipairs(g.members) do local r = m.role or "DAMAGER"; have[r] = (have[r] or 0) + 1 end
        end
        for i, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
            local t = c.slots[i]
            SetRole(t, role); t:SetAlpha(have[role] > 0 and 1 or 0.3); t:Show()
            c.counts[i]:SetText(tostring(have[role]))
        end
        c.of:SetText(_fmt("%d/%d", g.numMembers or #g.members, g.size))
        n = 3
    end
    -- (on their own: every role they're down for, one icon each)
    local soloRoles = g.solo and (g.soloRoles or (g.members[1] and g.members[1].roles))
    if soloRoles and #soloRoles > 0 then
        for _, r in ipairs(soloRoles) do
            if n < MEMBERS then n = n + 1; SetRole(c.slots[n], r); c.slots[n]:SetAlpha(1); c.slots[n]:Show() end
        end
    else
        for _, m in ipairs(big and {} or g.members) do
            if n < MEMBERS then
                n = n + 1
                local t = c.slots[n]
                SetRole(t, m.role); t:SetAlpha(m.role and 1 or 0.5); t:Show()
            end
        end
    end
    if not g.solo and not big then
        for _, role in ipairs(g.open or {}) do
            if n < MEMBERS then
                n = n + 1
                local t = c.slots[n]
                SetRole(t, role); t:SetAlpha(0.22); t:Show()
            end
        end
    end
    for i = n + 1, MEMBERS do c.slots[i]:Hide() end
    c.alone:SetShown(g.solo == true)
    -- On their own: their icons sit flush with the right of the role column,
    -- in the same places as a group's last slots, "on their own" just before.
    if g.solo and n > 0 then
        for i = 1, n do
            c.slots[i]:ClearAllPoints()
            c.slots[i]:SetPoint("TOPLEFT", LIST_W - 214 + (MEMBERS - n + i - 1) * 21, -17)
        end
    end
    -- In a group of your own: no room for you all says so; and the button
    -- dimmed where it's not yours to press (not the leader), saying why on a click.
    local party = MS.groupParty or { n = 1, leader = true, canInvite = true }
    local joining = not g.solo and party.n > 1 and party.leader and MS:PendingJoin(Leader(g)) ~= nil
    c.signUp.Label(g.solo and L["Invite"] or (joining and L["We're joining"]) or L["Sign up"], 78)
    c.signUp:SetShown(not (g.full or g.noRoom))
    c.fullText:SetText(g.noRoom and L["No room"] or L["Full"])
    c.fullText:SetShown(g.full == true or g.noRoom == true)
    -- (Sign up when you're not the leader opens a whisper to theirs: not dimmed)
    local notMine = party.n > 1 and g.solo and not party.canInvite
    c.signUp:SetAlpha(notMine and 0.45 or 1)
    -- Opened.
    local y = -ROW_H
    -- (opened: one member a line, with Who: where they are, and how far
    -- that is from the dungeon)
    local MEMBER_H = 24
    for i, m in ipairs(c.members) do
        local who = open and g.members[i]
        if who then
            local x, yy = 18, y - 4 - (i - 1) * MEMBER_H
            m.role:ClearAllPoints(); m.role:SetPoint("TOPLEFT", x, yy)
            SetRole(m.role, who.role); m.role:SetShown(who.role ~= nil)
            m.icon:ClearAllPoints(); m.icon:SetPoint("LEFT", m.role, "RIGHT", 4, 0)
            local cc = UI.CLASS_ICON_COORDS[who.class or "UNKNOWN"] or UI.CLASS_ICON_COORDS.UNKNOWN
            m.icon:SetTexCoord(cc[1], cc[2], cc[3], cc[4]); m.icon:SetShown(who.class ~= nil)
            m.name:ClearAllPoints(); m.name:SetPoint("LEFT", m.icon, "RIGHT", 6, 0)
            m.name:SetText(who.name or "?")
            local cr, cg, cb = UI.ClassColor(who.class or "UNKNOWN")
            m.name:SetTextColor(cr, cg, cb)
            m.level:ClearAllPoints(); m.level:SetPoint("TOPLEFT", x + 230, yy - 1)
            m.level:SetText(who.level and tostring(who.level) or "")
            m.name:Show(); m.level:Show()
            if not m.who then
                m.who = Button(c, L["Who"]); m.who:SetSize(52, 20); UI.whoButtons[m.who] = true
                m.where = Text(c, "medium", 12, P.ash); m.where:SetWidth(LIST_W - 360); m.where:SetWordWrap(false)
            end
            m.who:ClearAllPoints(); m.who:SetPoint("TOPLEFT", x + 250, yy + 3)
            m.where:ClearAllPoints(); m.where:SetPoint("LEFT", m.who, "RIGHT", 10, 0)
            local name = who.name
            m.who:SetScript("OnClick", function() if name then MS:WhoLookup(name) end end)
            m.who:SetShown(name ~= nil)
            m.where:SetText(UI.WhereLine(MS:WhoFor(name), g.dungeon))
            m.where:Show()
        else
            m.role:Hide(); m.icon:Hide(); m.name:Hide(); m.level:Hide()
            if m.who then m.who:Hide(); m.where:Hide() end
        end
    end
    if open then
        y = y - 4 - _min(#g.members, MEMBER_LINES) * MEMBER_H - 6
        -- The comment (the game may keep its text to itself: then just shown).
        local has = not rawequal(g.comment, nil)
            and (MS.IsSecret(g.comment) or (type(g.comment) == "string" and g.comment ~= ""))
        c.comment:ClearAllPoints(); c.comment:SetPoint("TOPLEFT", 18, y)
        local okC = has and pcall(c.comment.SetText, c.comment, g.comment)
        c.comment:SetShown(okC and true or false)
        if okC then y = y - _max(16, (c.comment:GetStringHeight() or 14)) - 8 end
        c.directions:ClearAllPoints(); c.directions:SetPoint("TOPLEFT", 18, y)
        c.directions:SetShown(g.dungeon ~= nil)
        c.message:ClearAllPoints()
        if g.dungeon then c.message:SetPoint("LEFT", c.directions, "RIGHT", 6, 0)
        else c.message:SetPoint("TOPLEFT", 18, y) end
        c.message:SetShown(Leader(g) ~= nil)
        y = y - 24 - 12
    else
        c.comment:Hide(); c.directions:Hide(); c.message:Hide()
    end
    c.opened = open and true or false
    c:SetHeight(-y)
    c.paintedH = -y
    return -y
end

-- ── Filters: a row of chips under the search ─────────────────────────────
-- Each a click to turn on or off (lit when on), in three groups: what to
-- show, what a group has, and what to hide. A tooltip says each in full.
local FILTER_LABELS = {
    fitsMe = LK("Right for my level"), needsMe = LK("Needs a role I can play"),
    hasTank = LK("Has a tank"), hasHealer = LK("Has a healer"),
    hideLimit = LK("Hide dungeons I'm at my limit for"), hideSolo = LK("Hide players on their own"),
    noMyClass = LK("Hide groups with my class"), noDupes = LK("Hide groups with a class twice"),
    noMyArmor = LK("Hide groups with someone in my armor (cloth, leather, mail or plate)"),
}
local CHIP_ROWS = {
    { { label = LK("Show") }, { key = "fitsMe", chip = LK("My level") }, { key = "needsMe", chip = LK("Needs my role") },
      { label = LK("Has") }, { key = "hasTank", chip = LK("Tank") }, { key = "hasHealer", chip = LK("Healer") } },
    { { label = LK("Hide") }, { key = "hideLimit", chip = LK("At my limit") }, { key = "hideSolo", chip = LK("On their own") }, { key = "noMyClass", chip = LK("My class") },
      { key = "noDupes", chip = LK("Class twice") }, { key = "noMyArmor", chip = LK("My armor") } },
}
local CHIP_H = 22

local function Chip(parent, key, label)
    local c = Btn(parent)
    c:SetHeight(CHIP_H)
    c.bg = Solid(c, "BACKGROUND", 0, 0.114, 0.098, 0.082, 1); c.bg:SetAllPoints()
    c.line = Outline(c, { 0.29, 0.235, 0.17 }, 1)
    c.mark = Art(c, "Check", "OVERLAY"); c.mark:SetSize(11, 11); c.mark:SetPoint("LEFT", 9, 0)
    c.t = Text(c, "medium", 12, P.ash); c.t:SetText(label)
    c.key = key
    function c.Paint()
        local on = MS:GetGroupFilter(key)
        c.on = on
        c.mark:SetShown(on)
        c.t:ClearAllPoints(); c.t:SetPoint("LEFT", on and 24 or 11, 0)
        c:SetWidth(_ceil((c.t:GetStringWidth() or 40) + (on and 35 or 22)))
        c.bg:SetColorTexture(on and 0.17 or 0.114, on and 0.137 or 0.098, on and 0.106 or 0.082, 1)
        c.line:SetColor(on and P.bronze or { 0.29, 0.235, 0.17 }, 1)
        local col = (on or c.over) and P.ivory or P.ash
        c.t:SetTextColor(col[1], col[2], col[3])
    end
    c:SetScript("OnClick", function()
        MS:SetGroupFilter(key, not MS:GetGroupFilter(key))
        local f = frame
        -- (My level also decides which dungeons are searched.)
        if key == "fitsMe" and f and f.searchedAt then f.status = L["Refresh to search with this"] end
        UI.RefreshGroupFinder()
    end)
    c:SetScript("OnEnter", function(self)
        self.over = true; self.Paint()
        if not self.on then self.line:SetColor(P.bronze, 0.6) end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L[FILTER_LABELS[key]], 1, 1, 1)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function(self) self.over = false; self.Paint(); GameTooltip:Hide() end)
    return c
end

local function BuildChips(f, pg, top)
    f.chips = {}
    f.chipRows = {}
    for r, row in ipairs(CHIP_ROWS) do
        local items = {}
        for _, e in ipairs(row) do
            local it
            if e.label then
                it = Text(pg, "semibold", 12, WHITE); it:SetText(L[e.label]); it.isLabel = true
            else
                it = Chip(pg, e.key, L[e.chip]); f.chips[e.key] = it; f.chips[#f.chips + 1] = it
            end
            items[#items + 1] = it
        end
        f.chipRows[r] = { items = items, y = top - (r - 1) * (CHIP_H + 6) }
    end
    -- How many they hide, and Clear (turns them all off).
    f.hiddenText = Text(pg, "medium", 12, P.bronzeHi)
    f.clear = Btn(pg)
    f.clear:SetHeight(CHIP_H)
    f.clear.t = Text(f.clear, "medium", 12, P.ash); f.clear.t:SetPoint("LEFT", 0, 0); f.clear.t:SetText(L["Clear"])
    f.clear:SetWidth(_ceil((f.clear.t:GetStringWidth() or 30) + 4))
    f.clear:SetScript("OnEnter", function(self) self.t:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3]) end)
    f.clear:SetScript("OnLeave", function(self) self.t:SetTextColor(P.ash[1], P.ash[2], P.ash[3]) end)
    f.clear:SetScript("OnClick", function()
        for _, key in ipairs(MS.GROUP_FILTERS) do MS:SetGroupFilter(key, false) end
        UI.RefreshGroupFinder()
    end)
end

-- The chips as they stand, laid out in their rows; then how many are hidden.
local function PaintChips(f, hidden)
    for _, row in ipairs(f.chipRows) do
        local x = PAD
        for i, it in ipairs(row.items) do
            if it.isLabel then
                if i > 1 then x = x + 10 end
                it:ClearAllPoints(); it:SetPoint("LEFT", it:GetParent(), "TOPLEFT", x, row.y - CHIP_H / 2)
                x = x + _ceil(it:GetStringWidth() or 30) + 8
            else
                it.Paint()
                it:ClearAllPoints(); it:SetPoint("TOPLEFT", x, row.y)
                x = x + it:GetWidth() + 6
            end
        end
        row.right = x
    end
    local any = false
    for _, key in ipairs(MS.GROUP_FILTERS) do if MS:GetGroupFilter(key) then any = true end end
    local last = f.chipRows[#f.chipRows]
    f.hiddenText:ClearAllPoints(); f.hiddenText:SetPoint("LEFT", f.hiddenText:GetParent(), "TOPLEFT", last.right + 8, last.y - CHIP_H / 2)
    f.hiddenText:SetText((hidden or 0) > 0 and _fmt(L["%d hidden"], hidden) or "")
    f.clear:ClearAllPoints()
    f.clear:SetPoint("LEFT", f.hiddenText, "RIGHT", (hidden or 0) > 0 and 10 or 0, 0)
    f.clear:SetShown(any)
end

-- /sb groups trace: every search (the addon's or the game's) and what came
-- back, said in chat, to see where one goes missing.
local function Trace(...)
    if MS._groupTrace then print(_fmt("|cffd4a85aMS trace|r %.1f ", GetTime()) .. _fmt(...)) end
end
local function ResultCount()
    local C = rawget(_G, "C_LFGList")
    local ok, a, b = pcall(C and C.GetSearchResults or error)
    local ids = ok and (type(a) == "table" and a or type(b) == "table" and b) or {}
    return #ids
end
-- The slow-frame watcher (with the trace on): for a few seconds after a
-- search, any frame that took long is said, with how much of it was the
-- addon's (reading, drawing, names filling in, travel times, the map look)
-- and how much memory was made: the rest is the game's, or other addons'.
-- Memory by addon (the game keeps it; asked only with the trace on, as
-- asking takes a moment): which made the memory in a slow frame.
function MS._gfMemSnapshot()
    local upd, A = rawget(_G, "UpdateAddOnMemoryUsage"), rawget(_G, "C_AddOns")
    local n = (A and A.GetNumAddOns) or rawget(_G, "GetNumAddOns")
    local info = (A and A.GetAddOnInfo) or rawget(_G, "GetAddOnInfo")
    local mem = (A and A.GetAddOnMemoryUsage) or rawget(_G, "GetAddOnMemoryUsage")
    if not (upd and n and info and mem) then return nil end
    pcall(upd)
    local out = { total = collectgarbage("count") }
    for i = 1, n() do
        local name = info(i)
        local ok, kb = pcall(mem, i)
        if name and ok and kb then out[name] = kb end
    end
    return out
end
local function MemReport(before)
    local after = MS._gfMemSnapshot()
    if not (before and after) then return end
    local grew, sum = {}, 0
    for name, kb in pairs(after) do
        if name ~= "total" then
            local d = kb - (before[name] or kb)
            sum = sum + d
            if d > 256 then grew[#grew + 1] = { name = name, d = d } end
        end
    end
    table.sort(grew, function(a, b) return a.d > b.d end)
    local parts = {}
    for i = 1, math.min(4, #grew) do parts[#parts + 1] = _fmt("%s +%d KB", grew[i].name, grew[i].d) end
    local rest = (after.total - before.total) - sum
    parts[#parts + 1] = _fmt("the game's own UI %+d KB", rest)
    Trace("  memory since the search, by addon: %s", table.concat(parts, ", "))
end

local watcher
local function Watch()
    if watcher then return end
    watcher = CreateFrame("Frame", nil, UIParent)
    local last, mem
    watcher:SetScript("OnUpdate", function()
        local clock = rawget(_G, "debugprofilestop")
        if not (MS._groupTrace and clock) then last = nil; return end
        local now, kb = clock(), collectgarbage("count")
        local w = MS._gfWork
        if last and MS._gfWatchUntil and GetTime() < MS._gfWatchUntil then
            local frameMs = now - last
            if frameMs > 25 then
                local ours = w.read + w.draw + w.travel + w.details + w.scan
                Trace("Slow frame: %.0f ms. Ours %.1f (read %.1f, draw %.1f, names %.1f x%d, travel %.1f, maps %.1f); memory %+d KB",
                    frameMs, ours, w.read, w.draw, w.details, w.updates, w.travel, w.scan, math.floor(kb - (mem or kb)))
                if MS._gfMemBefore then MemReport(MS._gfMemBefore); MS._gfMemBefore = nil end
            end
        end
        w.read, w.draw, w.travel, w.details, w.updates, w.scan = 0, 0, 0, 0, 0, 0
        last, mem = clock(), collectgarbage("count")
    end)
end

function MS:GroupTrace()
    MS._groupTrace = not MS._groupTrace
    if MS._groupTrace then Watch() end
    MS.Say(MS._groupTrace and "Group finder trace on: /sb groups trace again to stop." or "Group finder trace off.")
    local C = rawget(_G, "C_LFGList")
    if MS._groupTrace and not MS._groupTraceHooked and C and C.Search and hooksecurefunc then
        MS._groupTraceHooked = true
        hooksecurefunc(C, "Search", function(cat, _, _, _, _, _, ids)
            local list = {}
            for i, id in ipairs(type(ids) == "table" and ids or {}) do if i <= 6 then list[#list + 1] = tostring(id) end end
            MS._gfMemBefore = MS._gfMemSnapshot and MS._gfMemSnapshot()
            Trace("Search sent: category %s, %d activities (%s%s)", tostring(cat),
                type(ids) == "table" and #ids or 0, table.concat(list, ","), (type(ids) == "table" and #ids > 6) and ",..." or "")
        end)
    end
end

-- The dungeon list under the Dungeons button: All dungeons, then each one
-- (highest first, its levels coloured by how they fit you). A click puts
-- its name in the search and searches for it.
local PICK_W, PICK_ROW = 300, 22
function UI.BuildDungeonPicker(f, anchor)
    local d = CreateFrame("Frame", nil, f)
    d:SetFrameStrata("FULLSCREEN_DIALOG")
    d:SetSize(PICK_W, 380)
    d:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
    UI.BuildChrome(d, 20)
    d:EnableMouse(true)
    d.list = UI.MakeScrollFrame(d)
    d.list:SetPoint("TOPLEFT", 4, -6); d.list:SetPoint("BOTTOMRIGHT", 6, 6)
    local content = d.list.scrollContent
    content:SetWidth(PICK_W - 12)
    d.rows = {}
    -- (searched first, while the click is still going: the list put away after)
    local function Pick(name)
        Trace("Picked from the list: %s", tostring(name or "all"))
        f.searchBox:SetText(name or "")
        f.searchBox:GetScript("OnTextChanged")(f.searchBox)
        f.refresh:GetScript("OnClick")(f.refresh)
        d:Hide()
    end
    -- (another kind of group, the game's own categories: picked, then searched)
    local function PickCategory(cat)
        Trace("Picked a category: %s", tostring(cat.name))
        MS:SetGroupCategory(cat.id)
        UI.PaintCategoryButton()
        f.listings, f.narrowedTo, f.narrowedIDs = nil, nil, nil
        f.searchBox:SetText("")
        f.searchBox:GetScript("OnTextChanged")(f.searchBox)
        f.refresh:GetScript("OnClick")(f.refresh)
        d:Hide()
    end
    function d.Fill()
        -- The game's categories first (the one in use marked), then, for
        -- dungeons, each of them.
        local list = {}
        local current = MS:GroupCategory()
        local onDungeons = true
        for _, cat in ipairs(MS:GroupCategories()) do
            local on = (current == nil and cat.dungeons) or (current ~= nil and current == cat.id)
            if on and not cat.dungeons then onDungeons = false end
            list[#list + 1] = { cat = cat, name = cat.name, on = on }
        end
        if onDungeons then
            list[#list + 1] = { all = true, name = L["All dungeons"] }
            for _, x in ipairs(MS:ListableDungeons()) do list[#list + 1] = x end
        elseif current then
            -- (another category, raids say: all of it, then each of its own,
            -- as the dungeons are; a click searches for that one)
            list[#list + 1] = { all = true, name = L["All"] }
            for _, x in ipairs(MS:ListableActivities(current)) do list[#list + 1] = x end
        end
        for i, x in ipairs(list) do
            local r = d.rows[i]
            if not r then
                r = Btn(content); r:SetSize(PICK_W - 16, PICK_ROW)
                r:SetPoint("TOPLEFT", 2, -(i - 1) * PICK_ROW)
                r.hover = Solid(r, "BACKGROUND", 0, 1, 1, 1, 0.06); r.hover:SetAllPoints(); r.hover:Hide()
                r.t = Text(r, "medium", 13, P.ivory); r.t:SetPoint("LEFT", 8, 0)
                r.lv = Text(r, "medium", 12, P.ash, "RIGHT"); r.lv:SetPoint("RIGHT", -8, 0)
                r:SetScript("OnEnter", function(self) self.hover:Show() end)
                r:SetScript("OnLeave", function(self) self.hover:Hide() end)
                d.rows[i] = r
            end
            if x.cat then
                -- (a category: in gold, the one in use marked)
                r.t:SetText(x.name)
                r.t:SetTextColor(P.bronze[1], P.bronze[2], P.bronze[3])
                r.lv:SetText(x.on and L["In use"] or "")
                r.lv:SetTextColor(P.ash[1], P.ash[2], P.ash[3])
                r:SetScript("OnClick", function() PickCategory(x.cat) end)
            else
                r.t:SetText(x.name)
                r.t:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3])
                r.lv:SetText(x.lo and (x.lo == x.hi and tostring(x.lo) or _fmt("%d-%d", x.lo, x.hi)) or "")
                local fc = FIT_COL[x.fit] or P.ash
                r.lv:SetTextColor(fc[1], fc[2], fc[3])
                local name = (not x.all) and x.name or nil
                r:SetScript("OnClick", function() Pick(name) end)
            end
            r:Show()
        end
        for i = #list + 1, #d.rows do d.rows[i]:Hide() end
        content:SetHeight(#list * PICK_ROW)
        d.list.UpdateRange()
    end
    d:SetScript("OnShow", function(self)
        self.Fill()
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    d:SetScript("OnHide", function(self) pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
    -- A click anywhere else closes it.
    d:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not anchor:IsMouseOver() then self:Hide() end
    end)
    d:Hide()
    return d
end

-- ── Who wants in (a row) ───────────────────────────────────────────────────
local REQ_H = 70
local FRIEND_COL, GUILD_COL = { 0.51, 0.77, 1 }, { 0.25, 1, 0.25 }
local function MakeRequestRow(parent, w)
    local r = Panel(parent)
    r:SetSize(w, REQ_H - 6)
    r.name = Text(r, "semibold", 15, P.ivory); r.name:SetPoint("TOPLEFT", 12, -8)
    r.tags = Text(r, "semibold", 12, P.ash); r.tags:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
    r.what = Text(r, "regular", 13, P.ash); r.what:SetPoint("TOPLEFT", 12, -27)
    -- (a long whisper wraps, up to four lines, and the row grows to fit)
    r.what:SetWordWrap(true)
    if r.what.SetMaxLines then r.what:SetMaxLines(4) end
    r.about = Text(r, "medium", 12, P.ash); r.about:SetPoint("TOPLEFT", 12, -45)
    r.about:SetWordWrap(false)
    -- (what they listed for, the full list: under the rest, as many lines as it takes)
    r.listed = Text(r, "medium", 12, P.ash); r.listed:SetPoint("TOPLEFT", 12, -63)
    r.listed:SetWidth(w - 24); r.listed:SetWordWrap(true)
    r.b1 = Button(r, L["Invite"], true); r.b1:SetPoint("TOPRIGHT", -8, -20)
    r.b1:HookScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(self.tip, 1, 1, 1); GameTooltip:Show()
    end)
    r.b1:HookScript("OnLeave", function(self) if self.tip then GameTooltip:Hide() end end)
    -- (they carry the raid's item: Invite's edge brighter, no fill; the row
    -- itself edged in bronze, below)
    r.b1.glowEdge = Outline(r.b1, P.bronzeHi, 1, "OVERLAY", 1)
    for _, t in ipairs(r.b1.glowEdge) do t:Hide() end
    r.b2 = Button(r, L["Message"]); r.b2:SetPoint("RIGHT", r.b1, "LEFT", -6, 0)
    -- (listed for a raid that needs an item: ask them, by their name)
    r.ask = Button(r, ""); r.ask:Hide()
    -- (white, to stand out from the other buttons, hovered or not)
    r.ask.label:SetTextColor(1, 1, 1)
    r.ask:HookScript("OnLeave", function() r.ask.label:SetTextColor(1, 1, 1) end)
    r.who = Button(r, L["Who"]); r.who:SetPoint("RIGHT", r.b2, "LEFT", -6, 0); UI.whoButtons[r.who] = true
    r.black = Button(r, L["Blacklist"]); r.black:SetPoint("RIGHT", r.who, "LEFT", -6, 0)
    r.x = Box(Btn(r), true); r.x:SetSize(24, 24); r.x:SetPoint("RIGHT", r.black, "LEFT", -6, 0)
    -- (the whole box, centred both ways: the letter sits in the middle)
    local xt = Text(r.x, "semibold", 12, P.ash, "CENTER"); xt:SetAllPoints(); xt:SetText("x")
    if xt.SetJustifyV then xt:SetJustifyV("MIDDLE") end
    -- (Ask about the amulet: first of the buttons, before the x)
    r.ask:SetPoint("RIGHT", r.x, "LEFT", -6, 0)
    r.about:SetPoint("RIGHT", r.x, "LEFT", -8, 0)
    r:Hide()
    return r
end
-- The line about them: who they are, what they listed, your history with
-- them, your blacklist, and what /who said.
local function About(q)
    local i, w, parts = q.info or {}, q.who, {}
    local level = (w and w.level) or i.level
    local class = i.classText or (w and w.classText)
    local race = i.race or (w and w.race)
    local who = {}
    if level then who[#who + 1] = _fmt(L["Level %d"], level) end
    if race then who[#who + 1] = race end
    if class then who[#who + 1] = class end
    if #who > 0 then parts[#parts + 1] = table.concat(who, " ") end
    if i.role then parts[#parts + 1] = L[ROLE_LABELS[i.role]] end
    if w and w.guild and w.guild ~= "" then parts[#parts + 1] = "<" .. w.guild .. ">" end
    if w and w.zone and w.zone ~= "" then
        parts[#parts + 1] = w.zone
        -- (how far from your listing's first dungeon, or its raid)
        local mine = MS:MyListing()
        local a = mine and mine.ids[1] and MS._GroupActivity(mine.ids[1])
        local dest, isRaid = UI.ListingDestination(a)
        local arrive = UI.Arrival(dest and MS:TravelFromZone(w.zone, dest), isRaid)
        if arrive then parts[#parts + 1] = arrive end
    end
    if w and w.offline then parts[#parts + 1] = L["/who didn't find them (offline?)"] end
    if w and w.pending then parts[#parts + 1] = L["Asking /who..."] end
    if i.played then
        parts[#parts + 1] = Coloured(_fmt(L["%d runs together, %d cleared"], i.played.runs, i.played.cleared), P.bronzeHi)
    end
    if i.black then
        local note = i.black.note and i.black.note ~= "" and (": " .. i.black.note) or ""
        parts[#parts + 1] = Coloured(L["On your blacklist"] .. note, RED)
    end
    if #parts == 0 then return Coloured(L["Nothing known yet: Who looks them up."], P.ash) end
    return table.concat(parts, "  ·  ")
end
local function FillRequestRow(row, q)
    -- (their whole name: on WoW Forever the part after the dash is their
    -- surname, "Apollo-Dawnseeker" shown as "Apollo Dawnseeker")
    local whole = (q.name or "?"):gsub("%-", " ", 1)
    row.name:SetText(whole)
    local cls = (q.info and q.info.class) or (q.who and q.who.class)
    local cr, cg, cb = UI.ClassColor(cls or "UNKNOWN")
    if cls then row.name:SetTextColor(cr, cg, cb) else row.name:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3]) end
    local tags = {}
    if q.kind == "declined" then tags[#tags + 1] = Coloured(L["Turned down"], RED)
    elseif q.info and q.info.black then tags[#tags + 1] = Coloured(L["Blacklist"], RED) end
    if q.info and q.info.friend then tags[#tags + 1] = Coloured(L["Friend"], FRIEND_COL) end
    if q.info and q.info.guild then tags[#tags + 1] = Coloured(L["Guild"], GUILD_COL) end
    if q.test then tags[#tags + 1] = Coloured(L["Test"], P.ash) end
    -- (a raid that needs an item: whether they carry it)
    local item = q.attRaid and MS:AttunementName(q.attRaid)
    if item then
        if q.att == "yes" then tags[#tags + 1] = Coloured(_fmt(L["Has the %s"], item), P.verdHi)
        elseif q.att == "no" then tags[#tags + 1] = Coloured(_fmt(L["No %s"], item), RED)
        elseif q.attAsked then tags[#tags + 1] = Coloured(_fmt(L["Asked about the %s"], item), P.ash) end
    end
    row.tags:SetText(table.concat(tags, "  "))
    local canAsk = item and not q.att and not q.attAsked and q.kind ~= "declined"
    row.ask:SetShown(canAsk and true or false)
    if canAsk then
        row.ask.Label(_fmt(L["Ask about the %s"], item), nil)
        row.ask:SetScript("OnClick", function() MS:GroupRequestAskAttunement(q) end)
    end
    -- (the lines about them end before whichever button comes first)
    local edge = canAsk and row.ask or row.x
    row.about:SetPoint("RIGHT", edge, "LEFT", -8, 0)
    local lit = q.att == "yes" and q.kind ~= "declined"
    for _, t in ipairs(row.b1.glowEdge) do t:SetShown(lit) end
    local when = Coloured(Ago(time() - (q.at or time())), P.ash)
    row.b2:Show()
    if q.kind == "declined" then
        -- (turned down for you: what it was, and Undo)
        row.what:SetText((q.was == "asks" and L["asked to join"] or L["invited you"]) .. "  ·  "
            .. Coloured(L["turned down: they're on your blacklist"], RED) .. "  ·  " .. when)
        row.b1.Label(L["Undo"], 70)
        row.b1:SetScript("OnClick", function() MS:GroupRequestUndo(q) end)
        row.b1.tip = q.was == "asks" and L["Invite them after all."] or L["Ask them for an invite after all."]
        row.b2:Hide()
    elseif q.kind == "whisper" then
        row.what:SetText(Coloured("\"" .. (q.text or "") .. "\"", P.ivory) .. "  ·  " .. Coloured(L["whispered"], P.ash) .. " " .. when)
        row.b1.Label(L["Invite"], 70); row.b2.Label(L["Message"], 70)
        row.b1.tip = nil
        row.b1:SetScript("OnClick", function() MS:GroupRequestInvite(q) end)
        row.b2:SetScript("OnClick", function() MS:GroupFinderMessage(q.name) end)
    else
        -- (their reply about the amulet, as they wrote it)
        local said = q.attReply and ("  ·  " .. Coloured(L["replied"], P.ash) .. " "
            .. Coloured("\"" .. q.attReply .. "\"", P.ivory)) or ""
        row.what:SetText((q.kind == "asks" and L["asks to join"] or L["invited you"]) .. "  ·  " .. when .. said)
        row.b1.Label(q.kind == "asks" and L["Invite"] or L["Accept"], 70); row.b2.Label(L["Decline"], 70)
        row.b1.tip = nil
        row.b1:SetScript("OnClick", function() MS:GroupRequestAnswer(q, true) end)
        row.b2:SetScript("OnClick", function() MS:GroupRequestAnswer(q, false) end)
    end
    row.about:SetText(About(q))
    local lf = q.info and q.info.listedFor
    row.listed:SetText(lf and _fmt(L["Listed for %s"], lf) or "")
    row.listed:SetShown(lf and true or false)
    local extra = 0
    if lf then
        local h = row.listed.GetStringHeight and row.listed:GetStringHeight() or 0
        extra = _max(15, h or 0) + 6
    end
    row:SetHeight(REQ_H - 6 + extra)
    row.h = REQ_H + extra
    row.who.Label(MS:WhoReadyIn() > 0 and _fmt(L["%d s"], MS:WhoReadyIn()) or L["Who"], 52)
    row.who:SetScript("OnClick", function() MS:GroupRequestWho(q) end)
    -- (on your blacklist already: the button takes them off it; the row edged in red)
    local black = q.info and q.info.black
    -- (they carry the raid's item: the row edged in bronze)
    row.line:SetColor((black or q.kind == "declined") and RED or (q.att == "yes" and P.bronzeHi) or P.line, 1)
    row.black.Label(black and L["Unblacklist"] or L["Blacklist"], black and 92 or 76)
    row.black:SetScript("OnClick", function() MS:GroupRequestBlacklist(q) end)
    -- (x: an invite or ask to join turned down, as Decline; anything else just cleared)
    row.x:SetScript("OnClick", function()
        if q.kind == "invited" or q.kind == "asks" then MS:GroupRequestAnswer(q, false) else MS:DropGroupRequest(q) end
    end)
    -- (the line of what they said: as wide as the room left of the buttons,
    -- wrapped; the lines under it moved down by what it took past one line)
    local bw = 0
    for _, b in ipairs({ row.b1, row.b2, row.who, row.black, row.x }) do bw = bw + (b:GetWidth() or 0) + 6 end
    if canAsk then bw = bw + (row.ask:GetWidth() or 0) + 6 end
    row.what:ClearAllPoints()
    row.what:SetPoint("TOPLEFT", 12, -27)
    row.what:SetWidth(_max(120, (row:GetWidth() or 0) - 12 - 8 - bw - 8))
    local _, fh = row.what:GetFont()
    local more = _max(0, _ceil((row.what:GetStringHeight() or 0) - (fh or 13) - 3))
    row.about:SetPoint("TOPLEFT", 12, -45 - more)
    row.listed:SetPoint("TOPLEFT", 12, -63 - more)
    row:SetHeight((row:GetHeight() or 0) + more)
    row.h = row.h + more
    row.req = q
    row:Show()
end
-- A scrolling list of request rows: all of them, a row each (made as needed).
local function RequestList(parent)
    local sl = UI.MakeScrollFrame(parent)
    local content = sl.scrollContent
    content:SetWidth(CW - 2 * PAD)
    sl.rows = {}
    function sl.Fill(list)
        local y = 0
        for i, q in ipairs(list) do
            local row = sl.rows[i]
            if not row then
                row = MakeRequestRow(content, CW - 2 * PAD)
                sl.rows[i] = row
            end
            FillRequestRow(row, q)
            row:ClearAllPoints(); row:SetPoint("TOPLEFT", 4, -y)
            y = y + row.h
        end
        for i = #list + 1, #sl.rows do sl.rows[i].req = nil; sl.rows[i]:Hide() end
        content:SetHeight(_max(1, y))
        sl.UpdateRange()
        return #list
    end
    return sl
end

-- ── Your group (a list) ────────────────────────────────────────────────────
-- One line a member: role, class icon, name in their class colour, what's
-- known of them (Leader, Friend, Guild, runs together, your blacklist), and
-- at the right their level and where they are, or Offline or Dead.
local GM_H = 30
local function GroupMemberList(parent)
    local sl = UI.MakeScrollFrame(parent)
    local content = sl.scrollContent
    local w = CW - 2 * PAD
    content:SetWidth(w)
    sl.rows = {}
    local function MakeMemberRow()
        local r = CreateFrame("Frame", nil, content)
        r:SetSize(w - 8, GM_H - 4)
        r.bg = Solid(r, "BACKGROUND", 0, 1, 1, 1, 0.025); r.bg:SetAllPoints()
        r.role = RoleIcon(r, 16); r.role:SetPoint("LEFT", 10, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetTexture(CLASS_TEX); r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", r.role, "RIGHT", 6, 0)
        r.name = Text(r, "semibold", 13, P.ivory); r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetWidth(170); r.name:SetWordWrap(false)
        r.tags = Text(r, "medium", 12, P.ash); r.tags:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
        r.tags:SetWidth(w - 620); r.tags:SetWordWrap(false)
        r.where = Text(r, "medium", 12, P.ash, "RIGHT"); r.where:SetPoint("RIGHT", -10, 0)
        r.where:SetWidth(270); r.where:SetWordWrap(false)
        r.level = Text(r, "medium", 12, P.ash, "RIGHT"); r.level:SetPoint("RIGHT", r.where, "LEFT", -14, 0)
        r.level:SetWidth(60)
        return r
    end
    -- The dungeon your group is listed for (or was last, while you're still
    -- in the group): each member's zone gets how far that is from its
    -- entrance, as /who's answers do on the other tabs (no /who needed: the
    -- game gives your group's zones).
    -- Not listed (or the listing forgotten over a /reload): the dungeon
    -- most of the group is standing in, if any is in one.
    local function Flat(s) return (tostring(s or ""):lower():gsub("[^%w]", "")) end
    local function DungeonAt(zone)
        local f = Flat(zone)
        if f == "" then return nil end
        for _, e in ipairs(MS.ForeverData and MS.ForeverData.ENTRANCES or {}) do
            local name = e[1]
            if Flat(name) == f or Flat(name:match("^(.-):") or "") == f then return name:match("^(.-):") or name end
        end
        for _, e in ipairs(MS.RaidEntrances and MS:RaidEntrances() or {}) do
            if Flat(e[1]) == f then return e[1] end
        end
    end
    local function ListedDungeon(list)
        local mine = MS:MyListing() or MS.groupLastListing
        local id = mine and mine.ids and mine.ids[1]
        local a = id and MS._GroupActivity and MS._GroupActivity(id)
        local dest = UI.ListingDestination(a)
        if dest then return dest end
        local count, best, most = {}, nil, 0
        for _, m in ipairs(list or {}) do
            local d = m.online ~= false and DungeonAt(m.zone)
            if d then
                count[d] = (count[d] or 0) + 1
                if count[d] > most then best, most = d, count[d] end
            end
        end
        return best
    end
    local function ZoneText(zone, dungeon, isRaid)
        if not zone or zone == "" then return "" end
        local secs = dungeon and MS:TravelFromZone(zone, dungeon)
        if secs == 0 then return zone .. "  " .. UI.Arrival(0, isRaid) end
        if secs then return zone .. "  " .. Coloured(UI.Arrival(secs, isRaid), P.ivory) end
        return zone
    end
    function sl.Fill(list)
        local y = 0
        local dungeon = ListedDungeon(list)
        local isRaid = dungeon and UI.IsRaidName(dungeon)
        for i, m in ipairs(list) do
            local r = sl.rows[i] or MakeMemberRow()
            sl.rows[i] = r
            SetRole(r.role, m.role); r.role:SetShown(m.role ~= nil)
            local cc = UI.CLASS_ICON_COORDS[m.class or "UNKNOWN"] or UI.CLASS_ICON_COORDS.UNKNOWN
            r.icon:SetTexCoord(cc[1], cc[2], cc[3], cc[4]); r.icon:SetShown(m.class ~= nil)
            r.name:SetText((m.name:gsub("%-", " ", 1)))
            local cr, cg, cb = UI.ClassColor(m.class or "UNKNOWN")
            if m.class then r.name:SetTextColor(cr, cg, cb) else r.name:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3]) end
            local tags, i2 = {}, m.info or {}
            if m.leader then tags[#tags + 1] = Coloured(L["Leader"], P.bronzeHi) end
            if i2.black then tags[#tags + 1] = Coloured(L["Blacklist"], RED) end
            if i2.friend then tags[#tags + 1] = Coloured(L["Friend"], FRIEND_COL) end
            if i2.guild then tags[#tags + 1] = Coloured(L["Guild"], GUILD_COL) end
            if i2.played and (i2.played.runs or 0) > 0 then
                tags[#tags + 1] = Coloured(_fmt(L["%d runs together, %d cleared"], i2.played.runs, i2.played.cleared or 0), P.bronzeHi)
            end
            r.tags:SetText(table.concat(tags, "  "))
            r.level:SetText(m.level and _fmt(L["Level %d"], m.level) or "")
            if not m.online then r.where:SetText(Coloured(L["Offline"], P.ash)); r.name:SetAlpha(0.5)
            else
                r.name:SetAlpha(1)
                local zt = ZoneText(m.zone, dungeon, isRaid)
                r.where:SetText(m.dead and Coloured(L["Dead"], RED) .. (zt ~= "" and ("  ·  " .. zt) or "") or zt)
            end
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 4, -y)
            r:Show()
            y = y + GM_H
        end
        for i = #list + 1, #sl.rows do sl.rows[i]:Hide() end
        content:SetHeight(_max(1, y))
        sl.UpdateRange()
        -- (how many of each role: for the count by the heading)
        sl.roles = { n = #list }
        for _, m in ipairs(list) do
            local k = m.role or "NONE"
            sl.roles[k] = (sl.roles[k] or 0) + 1
        end
        return #list
    end
    -- The count by the heading: everyone, then each role as its icon and a
    -- number (the icons the rows have); anyone without a role last.
    local function Icon(role)
        local c = UI.ROLE_ICON_COORDS[role] or UI.ROLE_ICON_COORDS.DAMAGER
        local function px(v) return _floor(v * 64 + 0.5) end
        return _fmt("|T%s:16:16:0:-1:64:64:%d:%d:%d:%d|t", UI.ROLE_ICON_TEX, px(c[1]), px(c[2]), px(c[3]), px(c[4]))
    end
    function sl.CountText()
        local c = sl.roles
        if not c or c.n == 0 then return "" end
        local out = { Coloured(tostring(c.n), P.ash) }
        for _, role in ipairs(ROLES) do
            if (c[role] or 0) > 0 then out[#out + 1] = Icon(role) .. " " .. c[role] end
        end
        if (c.NONE or 0) > 0 then out[#out + 1] = Coloured(_fmt("%s %d", L["No role"], c.NONE), P.ash) end
        return table.concat(out, "      ")
    end
    return sl
end

-- ── The pages ──────────────────────────────────────────────────────────────
local function Page(f)
    local pg = CreateFrame("Frame", nil, f)
    pg:SetPoint("TOPLEFT", 0, -HDR); pg:SetPoint("BOTTOMRIGHT", 0, 0)
    pg:EnableMouse(true)                     -- (no clicking through to the world)
    pg:Hide()
    return pg
end

-- Find a group.
local function BuildFind(f)
    local pg = Page(f)
    -- The search box: dungeons or a leader's name, as you type.
    local sbx = CreateFrame("EditBox", nil, pg)
    sbx:SetHeight(24); sbx:SetPoint("TOPLEFT", PAD, -16)
    sbx:SetAutoFocus(false); sbx:SetTextInsets(24, 8, 0, 0)
    UI.SetFont(sbx, "medium", 12)
    sbx:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3])
    Box(sbx)
    local glass = sbx:CreateTexture(nil, "OVERLAY")
    glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); glass:SetSize(14, 14); glass:SetPoint("LEFT", 6, -1)
    glass:SetVertexColor(P.ash[1], P.ash[2], P.ash[3])
    local hint = Text(sbx, "medium", 12, P.ash2 or P.ash); hint:SetPoint("LEFT", 24, 0)
    hint:SetText(L["Search dungeons, raids or leaders"])
    sbx:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        hint:SetShown(text == "")
        f.limit = PAGE
        -- Names a dungeon: the last search may not hold all its groups; Enter
        -- (or Refresh) asks the game for that dungeon alone.
        if not f.searching then
            local _, _, narrowed = MS:GroupSearchIDs(text)
            if narrowed and f.narrowedTo ~= text then f.status = L["Press Enter to search for this"]
            elseif not narrowed and f.narrowedTo then f.status = L["Refresh to search every dungeon"]
            else f.status = nil end
        end
        -- (drawn a moment after typing stops, not once for each letter)
        f.typedAt = GetTime()
    end)
    sbx:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    sbx:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        f.refresh:GetScript("OnClick")(f.refresh)
    end)
    f.searchBox = sbx

    f.refresh = Button(pg, L["Refresh"], true)
    f.refresh:SetPoint("TOPRIGHT", -PAD, -16)
    f.refresh:SetScript("OnClick", function()
        if InCombatLockdown and InCombatLockdown() then
            MS.Say(L["Search after the fight."])
            return
        end
        -- (too fast: held, with how long to wait; the search box is kept)
        f.readyNow = nil
        local wait = MS:GroupSearchReadyIn()
        if wait > 0 then
            Trace("Held: too fast, %d s", wait)
            f.status = _fmt(L["Searching too fast: ready again in %d s"], wait)
            f.heldNote = true
            UI.RefreshGroupFinder()
            return
        end
        f.searching = true
        f.status = L["Searching..."]
        UI.RefreshGroupFinder()
        local text = f.searchBox:GetText()
        Trace("Refresh: \"%s\", %d results before", text, ResultCount())
        local how, narrowed = MS:GroupFinderSearch(text)
        Trace("  asked: %s, narrowed %s", tostring(how), tostring(narrowed))
        f.searchHow = how
        f.narrowedTo = narrowed and text or nil
        local _, ids = MS:GroupSearchIDs(text)
        f.narrowedIDs = narrowed and table.concat(ids, ",") or nil
        if not how then
            f.searching, f.status = false, L["No results yet"]
            f.narrowedTo, f.narrowedIDs = nil, nil
            MS.Say(L["The search didn't go through. Try Refresh again."])
            UI.RefreshGroupFinder()
            return
        end
        -- No answer in a few seconds: say so (the next click tries again).
        -- (a search that finds nothing may send no word at all: an empty
        -- list, or a new one, after it means it did go through)
        C_Timer.After(5, function()
            local now = MS:GroupResultsMark()
            Trace("5 s on: still waiting %s, %d results", tostring(f.searching), ResultCount())
            if f.searching and now:match("^0:") then
                f.listings, f.searchedAt, f.searching, f.status, f.mark = nil, time(), false, nil, now
                UI.RefreshGroupFinder()
                return
            end
            if f.searching then
                f.searching, f.status = false, L["No results yet"]
                f.narrowedTo, f.narrowedIDs = nil, nil
                MS.Say(L["The search didn't go through. Try Refresh again."])
                UI.RefreshGroupFinder()
            end
        end)
    end)
    sbx:SetWidth(280)
    -- Beside it: every dungeon in a list; picking one searches for it.
    -- (it says which kind of group is searched for: the game's category name)
    f.pick = Button(pg, L["Dungeons"])
    f.pick:SetHeight(24); f.pick:SetPoint("LEFT", sbx, "RIGHT", 8, 0)
    f.pick.Label(L["Dungeons"], 108)
    function UI.PaintCategoryButton()
        local cur, name = MS:GroupCategory(), nil
        if cur then
            for _, cat in ipairs(MS:GroupCategories()) do if cat.id == cur then name = cat.name end end
        end
        name = name or L["Dungeons"]
        f.pick.Label(name, 108)
        local w = f.pick.label:GetStringWidth() or 0
        if w + 40 > 108 then f.pick.Label(name, w + 40) end
    end
    -- (a drawn arrow: the font has no arrow letter)
    local chev = Art(f.pick, "Chevron", "OVERLAY")
    chev:SetSize(10, 10); chev:SetPoint("RIGHT", -10, 0); UI.Tint(chev, P.ash)
    f.pick:SetScript("OnClick", function(self)
        f.picker = f.picker or UI.BuildDungeonPicker(f, self)
        f.picker:SetShown(not f.picker:IsShown())
    end)
    -- The filters, as chips; how many groups and when searched, on the right.
    BuildChips(f, pg, -52)
    f.filtersLine = Text(pg, "medium", 12, P.ash, "RIGHT"); f.filtersLine:SetPoint("TOPRIGHT", -PAD, -56)
    f.filtersLine:SetWidth(300); f.filtersLine:SetWordWrap(false)

    local LIST_TOP = -52 - 2 * (CHIP_H + 6) - 4
    local rule = Solid(pg, "BORDER", 0, P.line[1], P.line[2], P.line[3], 1)
    rule:SetPoint("TOPLEFT", PAD, LIST_TOP); rule:SetPoint("TOPRIGHT", -PAD, LIST_TOP); rule:SetHeight(1)
    f.scroll = UI.MakeScrollFrame(pg)
    f.scroll:SetPoint("TOPLEFT", PAD - 4, LIST_TOP - 1); f.scroll:SetPoint("BOTTOMRIGHT", -PAD + 12, 10)
    f.content = f.scroll.scrollContent
    f.content:SetWidth(LIST_W)
    f.rows = {}
    f.cards = f.rows                          -- (older name, for tests)
    f.empty = Text(pg, "medium", 14, P.ash, "CENTER"); f.empty:SetPoint("CENTER", f.scroll, "CENTER", 0, 20)
    f.empty:SetWidth(LIST_W - 80)
    -- A page at a time: the game's list can hold hundreds.
    f.limit = PAGE
    f.more = Button(f.content, L["Show more"])
    f.more:SetScript("OnClick", function() f.limit = f.limit + PAGE; UI.RefreshGroupFinder() end)
    -- A dungeon typed that the last search wasn't for: a band at the top of
    -- the list saying so, with the search for it a click away.
    local band = Panel(f.content)
    band:SetSize(LIST_W, 40); band:SetPoint("TOPLEFT", 4, -4)
    band.t = Text(band, "medium", 13, P.ivory); band.t:SetPoint("LEFT", 14, 0)
    band.go = Button(band, L["Search for it"], true); band.go:SetPoint("RIGHT", -8, 0)
    band.go:SetScript("OnClick", function() f.refresh:GetScript("OnClick")(f.refresh) end)
    band:Hide()
    f.band = band
    -- An invite waiting (someone invited you, or the group you signed up
    -- for): answered here, at the top of the list, as on the Requests page.
    local inv = Panel(f.content)
    inv:SetSize(LIST_W, 40)
    inv.edge = Outline(inv, P.bronzeHi, 1, "OVERLAY", 2)          -- (a highlighted border)
    inv.t = Text(inv, "medium", 13, P.ivory); inv.t:SetPoint("LEFT", 14, 0)
    inv.no = Button(inv, L["Decline"]); inv.no:SetPoint("RIGHT", -8, 0)
    inv.yes = Button(inv, L["Accept"]); inv.yes:SetPoint("RIGHT", inv.no, "LEFT", -6, 0)
    inv.yes.label:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3])
    inv:Hide()
    f.inviteBand = inv
    return pg
end

-- Your listing: the summary (while listed) and the edit screen.
local function BuildListing(f)
    local pg = Page(f)
    pg.st = { ids = {} }

    -- ── The summary ──
    local sum = CreateFrame("Frame", nil, pg)
    sum:SetAllPoints()
    pg.summary = sum
    local card = Panel(sum)
    card:SetPoint("TOPLEFT", PAD, -16); card:SetPoint("TOPRIGHT", -PAD, -16); card:SetHeight(120)
    local stripe = Solid(card, "ARTWORK", 0, P.verdHi[1], P.verdHi[2], P.verdHi[3], 1)
    stripe:SetPoint("TOPLEFT", 0, 0); stripe:SetPoint("BOTTOMLEFT", 0, 0); stripe:SetWidth(3)
    pg.listed = Text(card, "semibold", 16, P.verdHi); pg.listed:SetPoint("TOPLEFT", 16, -14)
    pg.listedTime = Text(card, "medium", 12, P.ash); pg.listedTime:SetPoint("LEFT", pg.listed, "RIGHT", 10, -1)
    pg.edit = Button(card, L["Edit listing"], true); pg.edit:SetPoint("TOPRIGHT", -10, -10)
    pg.remove = Button(card, L["Remove"]); pg.remove:SetPoint("RIGHT", pg.edit, "LEFT", -6, 0)
    pg.tags = Text(card, "medium", 13, P.ivory); pg.tags:SetPoint("TOPLEFT", 16, -46)
    pg.tags:SetPoint("RIGHT", -16, 0); pg.tags:SetWordWrap(true)
    pg.me = Text(card, "medium", 12, P.ash); pg.me:SetPoint("LEFT", 16, 0)
    pg.me:SetPoint("RIGHT", -16, 0); pg.me:SetWordWrap(false)
    -- (the description: a line of its own under that, wrapped, the card as
    -- tall as it needs)
    pg.desc = Text(card, "medium", 12, P.ivory); pg.desc:SetPoint("LEFT", 16, 0)
    pg.desc:SetPoint("RIGHT", -16, 0); pg.desc:SetWordWrap(true)
    if pg.desc.SetJustifyH then pg.desc:SetJustifyH("LEFT") end
    if pg.desc.SetNonSpaceWrap then pg.desc:SetNonSpaceWrap(true) end
    pg.card = card
    -- (laid out again once the card has its width: the text wraps to it)
    card:HookScript("OnSizeChanged", function(_, w) if w and w > 0 and pg.LayoutCard then pg.LayoutCard() end end)
    pg.edit:SetScript("OnClick", function() pg.ShowEdit(true) end)
    pg.remove:SetScript("OnClick", function()
        MS:RemoveMyListing()                     -- (the page shows it: nothing in chat)
        C_Timer.After(0.5, function() if pg:IsShown() then pg.Refresh() end end)
    end)
    local wh = Heading(sum, L["Who wants in"]); wh:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -20)
    pg.wantCount = Text(sum, "medium", 12, P.ash); pg.wantCount:SetPoint("LEFT", wh, "RIGHT", 8, -1)
    pg.wantEmpty = Text(sum, "medium", 12, P.ash); pg.wantEmpty:SetPoint("TOPLEFT", wh, "BOTTOMLEFT", 0, -10)
    pg.wantEmpty:SetText(L["Whispers and requests to join show here while you're listed."])
    pg.wantList = RequestList(sum)
    pg.wantList:SetPoint("TOPLEFT", wh, "BOTTOMLEFT", -4, -10)
    pg.wantList:SetPoint("BOTTOMRIGHT", sum, "BOTTOMRIGHT", -PAD + 12, 12)
    pg.want = pg.wantList.rows                  -- (for tests)
    -- (your group, when someone else leads it: its members, in place of who
    -- wants in, which goes to the leader)
    pg.groupHead = Heading(sum, L["Your group"]); pg.groupHead:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -20)
    pg.groupCount = Text(sum, "semibold", 14, P.ivory); pg.groupCount:SetPoint("LEFT", pg.groupHead, "RIGHT", 12, 0)
    pg.groupList = GroupMemberList(sum)
    pg.groupList:SetPoint("TOPLEFT", pg.groupHead, "BOTTOMLEFT", -4, -10)
    pg.groupList:SetPoint("BOTTOMRIGHT", sum, "BOTTOMRIGHT", -PAD + 12, 12)
    pg.wantHead = wh

    -- ── The edit screen ──
    local ed = CreateFrame("Frame", nil, pg)
    ed:SetAllPoints()
    pg.editor = ed
    local LEFT_W = 360
    local RX = PAD + LEFT_W + 32
    local RW = _min(420, CW - RX - PAD)
    -- What it's for: the dungeons, or another of the game's categories
    -- (quests and zones, battlegrounds, custom), picked from a list.
    pg.catBtn = Button(ed, L["Dungeons"])
    pg.catBtn:SetHeight(24); pg.catBtn:SetPoint("TOPLEFT", PAD, -14)
    pg.catBtn.Label(L["Dungeons"], 140)
    local catChev = Art(pg.catBtn, "Chevron", "OVERLAY")
    catChev:SetSize(10, 10); catChev:SetPoint("RIGHT", -10, 0); UI.Tint(catChev, P.ash)
    local dh = pg.catBtn
    pg.count = Text(ed, "medium", 12, P.ash); pg.count:SetPoint("LEFT", dh, "RIGHT", 8, 0)
    pg.catMenu = CreateFrame("Frame", nil, ed)
    pg.catMenu:SetFrameStrata("FULLSCREEN_DIALOG"); pg.catMenu:EnableMouse(true); UI.KeepOnTop(pg.catMenu)
    pg.catMenu:SetPoint("TOPLEFT", pg.catBtn, "BOTTOMLEFT", 0, -4)
    UI.BuildChrome(pg.catMenu, 20)
    pg.catMenu.rows = {}
    pg.catMenu:Hide()
    local function CatName(cat)
        if not cat then return L["Dungeons"] end
        for _, c in ipairs(MS:GroupCategories()) do if c.id == cat then return c.name end end
        return L["Dungeons"]
    end
    function pg.PaintCategory()
        local name = CatName(pg.st.cat)
        pg.catBtn.Label(name, 140)
        local w = pg.catBtn.label:GetStringWidth() or 0
        if w + 40 > 140 then pg.catBtn.Label(name, w + 40) end
    end
    pg.catBtn:SetScript("OnClick", function()
        local m = pg.catMenu
        if m:IsShown() then m:Hide(); return end
        local cats = MS:GroupCategories()
        for i, c in ipairs(cats) do
            local r = m.rows[i]
            if not r then
                r = Btn(m); r:SetSize(196, 22); r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 22)
                r.hover = Solid(r, "BACKGROUND", 0, 1, 1, 1, 0.06); r.hover:SetAllPoints(); r.hover:Hide()
                r.t = Text(r, "medium", 13, P.ivory); r.t:SetPoint("LEFT", 8, 0)
                r:SetScript("OnEnter", function(self) self.hover:Show() end)
                r:SetScript("OnLeave", function(self) self.hover:Hide() end)
                m.rows[i] = r
            end
            r.t:SetText(c.name)
            r:SetScript("OnClick", function()
                local cat = (not c.dungeons) and c.id or nil
                -- (another category: what was ticked was for the one before)
                if cat ~= pg.st.cat then pg.st.cat, pg.st.ids = cat, {} end
                m:Hide(); pg.PaintCategory(); pg.Fill()
            end)
            r:Show()
        end
        for i = #cats + 1, #m.rows do m.rows[i]:Hide() end
        m:SetSize(208, 12 + #cats * 22)
        m:Show()
    end)
    pg.levels = Segments(ed, { L["Fits me"], L["All"] }, 120)
    pg.levels:SetPoint("TOPRIGHT", ed, "TOPLEFT", PAD + LEFT_W, -14)
    pg.levels.OnPick = function(i)
        MS:SetSetting("groupListAll", i == 2); pg.levels.Set(i); pg.Fill()
    end
    local box = Panel(ed)
    box:SetPoint("TOPLEFT", PAD, -46); box:SetPoint("BOTTOMLEFT", PAD, 14); box:SetWidth(LEFT_W)
    pg.list = UI.MakeScrollFrame(box)
    pg.list:SetPoint("TOPLEFT", 2, -4); pg.list:SetPoint("BOTTOMRIGHT", 8, 4)
    local lc = pg.list.scrollContent
    lc:SetWidth(LEFT_W - 8)
    pg.rows = {}

    local rh = Heading(ed, L["Your role"]); rh:SetPoint("TOPLEFT", RX, -18)
    pg.roles = {}
    local TILE = _floor((RW - 12) / 3)
    for i, role in ipairs(ROLES) do
        local t = Btn(ed)
        t:SetSize(TILE, 58); t:SetPoint("TOPLEFT", RX + (i - 1) * (TILE + 6), -42)
        t.bg = Solid(t, "BACKGROUND", 0, 0.114, 0.098, 0.082, 1); t.bg:SetAllPoints()
        t.line = Outline(t, P.line, 1)
        t.icon = RoleIcon(t, 26); t.icon:SetPoint("TOP", 0, -7); SetRole(t.icon, role)
        t.label = Text(t, "medium", 12, P.ash, "CENTER"); t.label:SetPoint("BOTTOM", 0, 7)
        t.label:SetText(L[ROLE_LABELS[role]])
        t.role = role
        t:HookScript("OnEnter", function(self) if self.enabled and not self.on then self.line:SetColor(P.bronze, 0.6) end end)
        t:HookScript("OnLeave", function(self) self.Set(self.on, self.enabled) end)
        t:SetScript("OnClick", function(self)
            if not self.enabled then return end
            MS:SetMyRole(role, not self.on)
            pg.Fill()
        end)
        function t.Set(on, enabled)
            t.on, t.enabled = on and true or false, enabled ~= false
            t.line:SetColor(t.on and P.bronze or P.line, 1)
            t.bg:SetColorTexture(t.on and 0.17 or 0.114, t.on and 0.137 or 0.098, t.on and 0.106 or 0.082, 1)
            local c = t.on and P.ivory or P.ash
            t.label:SetTextColor(c[1], c[2], c[3])
            t:SetAlpha(t.enabled and 1 or 0.35)
        end
        pg.roles[i] = t
    end
    local sh = Heading(ed, L["Play style"]); sh:SetPoint("TOPLEFT", RX, -118)
    local styles = {}
    for i, label in ipairs(MS.GROUP_PLAYSTYLES) do styles[i] = L[label] end
    pg.style = Segments(ed, styles, RW, 2)
    pg.style:SetPoint("TOPLEFT", RX, -142)
    pg.style.OnPick = function(i) pg.st.playstyle = i; pg.style.Set(i) end
    local ch = Heading(ed, L["Comment"]); ch:SetPoint("TOPLEFT", RX, -210)
    local COMMENT_Y, COMMENT_H = -234, 64
    -- Our box: typed in when the game's own isn't to be had; else the frame
    -- round the game's own box, which is borrowed while the page is open (the
    -- game only takes a comment typed there). Given back as it was.
    local eb = CreateFrame("EditBox", nil, ed)
    eb:SetSize(RW, COMMENT_H); eb:SetPoint("TOPLEFT", RX, COMMENT_Y)
    eb:SetAutoFocus(false); eb:SetTextInsets(8, 8, 0, 0); eb:SetMaxLetters(200)
    UI.SetFont(eb, "medium", 12)
    eb:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3])
    Box(eb)
    eb:SetScript("OnTextChanged", function(self) pg.st.comment = self:GetText() end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    pg.comment = eb
    local ART = { NineSlice = 1, Border = 1, Background = 1, Bg = 1, ScrollBar = 1, CharCount = 1 }
    local function Place(holder)
        pg.placing = true
        holder:ClearAllPoints()
        holder:SetPoint("TOPLEFT", ed, "TOPLEFT", RX + 4, COMMENT_Y - 4)
        holder:SetPoint("BOTTOMRIGHT", ed, "TOPLEFT", RX + RW - 4, COMMENT_Y - COMMENT_H + 4)
        pg.placing = false
    end
    function pg.Borrow()
        local holder, gbox = MS:GameCommentBox()
        if not holder then eb:Show(); eb:EnableMouse(true); return end
        if pg.borrowed ~= holder then
            local saved = { parent = holder:GetParent(), points = {}, w = holder:GetWidth(), h = holder:GetHeight(),
                            level = holder:GetFrameLevel(), alphas = {} }
            for i = 1, (holder.GetNumPoints and holder:GetNumPoints() or 0) do saved.points[i] = { holder:GetPoint(i) } end
            local okF, font, size, flags = pcall(gbox.GetFont, gbox)
            if okF then saved.font = { font, size, flags } end
            local okC, r, g, b2, a2 = pcall(gbox.GetTextColor, gbox)
            if okC then saved.color = { r, g, b2, a2 } end
            pg.saved, pg.borrowed, pg.gameBox = saved, holder, gbox
            if hooksecurefunc then
                hooksecurefunc(holder, "SetPoint", function(self)
                    if pg.borrowed == self and self:GetParent() == ed and not pg.placing then Place(self) end
                end)
            end
        end
        local saved = pg.saved
        holder:SetParent(ed)
        Place(holder)
        holder:SetFrameLevel(eb:GetFrameLevel() + 3)
        for _, r in ipairs({ holder:GetRegions() }) do
            if r.SetAlpha and r.GetObjectType and r:GetObjectType() == "Texture" then
                saved.alphas[r] = saved.alphas[r] or (r.GetAlpha and r:GetAlpha() or 1); r:SetAlpha(0)
            end
        end
        for k in pairs(ART) do
            local part = holder[k]
            if type(part) == "table" and part.SetAlpha and part ~= gbox then
                saved.alphas[part] = saved.alphas[part] or (part.GetAlpha and part:GetAlpha() or 1); part:SetAlpha(0)
            end
        end
        UI.SetFont(gbox, "medium", 12)
        gbox:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3])
        holder:Show()
        eb:SetText(""); eb:EnableMouse(false); eb:Show()
    end
    function pg.GiveBack()
        local holder, saved = pg.borrowed, pg.saved
        if not (holder and saved) or holder:GetParent() ~= ed then return end
        holder:SetParent(saved.parent)
        pg.placing = true
        holder:ClearAllPoints()
        for _, pt in ipairs(saved.points) do holder:SetPoint(unpack(pt)) end
        pg.placing = false
        holder:SetSize(saved.w, saved.h)
        if saved.level then holder:SetFrameLevel(saved.level) end
        for part, a in pairs(saved.alphas) do part:SetAlpha(a) end
        saved.alphas = {}
        local gbox = pg.gameBox
        if saved.font and gbox then pcall(gbox.SetFont, gbox, saved.font[1], saved.font[2], saved.font[3]) end
        if saved.color and gbox then gbox:SetTextColor(saved.color[1], saved.color[2], saved.color[3], saved.color[4]) end
    end
    ed:SetScript("OnHide", function() pg.GiveBack() end)

    pg.newFriendly = CheckRow(ed, RW)
    pg.newFriendly:SetPoint("TOPLEFT", RX - 4, COMMENT_Y - COMMENT_H - 10)
    pg.newFriendly.label:SetText(L["New players welcome"])
    pg.newFriendly:SetScript("OnClick", function(self) pg.st.newFriendly = not self.on; self.Set(pg.st.newFriendly) end)

    pg.post = Button(ed, L["List"], true)
    pg.post:SetPoint("BOTTOMRIGHT", -PAD, 14)
    pg.cancel = Button(ed, L["Cancel"])
    pg.cancel:SetPoint("RIGHT", pg.post, "LEFT", -6, 0)
    pg.cancel:SetScript("OnClick", function() pg.ShowEdit(false) end)
    -- (in a group you don't lead: only the leader can list it, said beside
    -- the button, which is dimmed and says so on a click)
    pg.notLeader = Text(ed, "medium", 12, P.ash, "RIGHT")
    pg.notLeader:SetPoint("RIGHT", pg.post, "LEFT", -12, 0)
    pg.notLeader:SetText(L["Only your group's leader can list the group."]); pg.notLeader:Hide()
    pg.post:SetScript("OnClick", function()
        if not MS:LeadsOwnGroup() then MS.Say(L["Only your group's leader can list the group."]) return end
        if InCombatLockdown and InCombatLockdown() then MS.Say(L["List after the fight."]) return end
        local ids = {}
        for _, d in ipairs(pg.dungeons or {}) do if pg.st.ids[d.id] then ids[#ids + 1] = d.id end end
        local roles = MS:MyRoles()
        if #ids == 0 then MS.Say(L["Tick at least one dungeon."]) return end
        if not (roles.TANK or roles.HEALER or roles.DAMAGER) then MS.Say(L["Pick at least one role."]) return end
        if pg.gameBox and pg.borrowed and pg.borrowed:GetParent() == ed then pg.st.comment = pg.gameBox:GetText() or "" end
        local ok = MS:PostListing({ ids = ids, playstyle = pg.st.playstyle, comment = pg.st.comment,
                                         newFriendly = pg.st.newFriendly })
        if not ok then MS.Say(L["The game didn't take the listing. Try again, or list in its own window."]) return end
        -- (the comment: checked, in case the game didn't take it)
        local sent = pg.st.comment or ""
        C_Timer.After(1.5, function()
            local mine = MS:MyListing()
            if mine and not mine.hidden and sent ~= "" and mine.comment == "" then
                MS.Say(L["The game didn't take the comment: add it in its own window if you want one."])
            end
            if pg:IsShown() then pg.Refresh() end
        end)
        pg.ShowEdit(false)
    end)

    -- The dungeon list, roles and choices from the state.
    function pg.Fill()
        local all = MS:GetSetting("groupListAll") ~= false
        pg.levels.Set(all and 2 or 1)
        pg.dungeons = MS:ListableActivities(pg.st.cat)
        -- (Fits me / All: for dungeons; another category's are all shown)
        pg.levels:SetShown(pg.st.cat == nil)
        if pg.st.cat ~= nil then all = true end
        pg.PaintCategory()
        local y, n, ticked = 0, 0, 0
        for _, d in ipairs(pg.dungeons) do
            if all or d.fit == "fits" or d.fit == "stretch" or pg.st.ids[d.id] then
                n = n + 1
                local r = pg.rows[n]
                if not r then
                    r = CheckRow(lc, LEFT_W - 12)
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
                y = y + 26
            end
            if pg.st.ids[d.id] then ticked = ticked + 1 end
        end
        for i = n + 1, #pg.rows do pg.rows[i]:Hide() end
        lc:SetHeight(_max(1, y))
        pg.list.UpdateRange()
        pg.count:SetText(ticked > 0 and _fmt(L["%d picked"], ticked) or "")
        local can, have = MS:RolesICanPlay(), MS:MyRoles()
        for _, t in ipairs(pg.roles) do t.Set(have[t.role], can[t.role] and true or false) end
        pg.style.Set(pg.st.playstyle)
        pg.newFriendly.Set(pg.st.newFriendly)
        local mine = MS:MyListing()
        pg.post.Label(mine and L["Save changes"] or L["List"], 90)
        pg.cancel:SetShown(mine ~= nil)
        local lead = MS:LeadsOwnGroup()
        pg.post:SetAlpha(lead and 1 or 0.45)
        pg.notLeader:SetShown(not lead)
        if not lead then pg.cancel:Hide() end
    end

    -- The summary: what you're listed for and since when, and who wants in.
    -- Each second: the time you've been listed; the rest only when the
    -- listing (or your roles) changed. Requests fill it as they come.
    local function Sig(mine)
        local have, s = MS:MyRoles(), { tostring(mine.comment), tostring(mine.playstyle), tostring(mine.newFriendly), tostring(mine.hidden) }
        for _, id in ipairs(mine.ids or {}) do s[#s + 1] = id end
        for _, role in ipairs(ROLES) do s[#s + 1] = have[role] and role or "" end
        return table.concat(s, "|")
    end
    -- (your group's members: kept up every few seconds)
    local function KeepMembers()
        if pg.groupList:IsShown() and GetTime() - (pg.membersAt or 0) >= 5 then
            pg.membersAt = GetTime()
            pg.groupList.Fill(MS:MyGroupMembers())
            pg.groupCount:SetText(pg.groupList.CountText())
        end
    end
    function pg.TickSummary()
        local mine = MS:MyListing()
        -- (no longer listed, still in the group: its members kept up; listed
        -- again: the summary drawn afresh)
        if not mine then if pg.offList then KeepMembers() end return end
        if pg.offList then pg.FillSummary() return end
        local left = mine.duration and mine.duration > 0 and ("  ·  " .. _fmt(L["%d min left."], _ceil(mine.duration / 60))) or ""
        pg.listedTime:SetText(Clock(MS:ListedFor() or 0) .. left)
        if Sig(mine) ~= pg.sig then pg.FillSummary() return end
        KeepMembers()
    end
    -- The card's lines one under another, the card as tall as they are.
    function pg.LayoutCard()
        local w = (pg.card:GetWidth() or 0) - 32
        if w > 0 then pg.tags:SetWidth(w); pg.me:SetWidth(w); pg.desc:SetWidth(w) end
        local y = 46 + _max(16, pg.tags:GetStringHeight() or 16) + 14
        pg.me:ClearAllPoints()
        pg.me:SetPoint("TOPLEFT", 16, -y); pg.me:SetPoint("RIGHT", -16, 0)
        y = y + _max(14, pg.me:GetStringHeight() or 14)
        if pg.desc:IsShown() then
            y = y + 6
            pg.desc:ClearAllPoints()
            pg.desc:SetPoint("TOPLEFT", 16, -y); pg.desc:SetPoint("RIGHT", -16, 0)
            y = y + _max(14, pg.desc:GetStringHeight() or 14)
        end
        pg.card:SetHeight(_max(120, y + 14))
    end
    local namesFor, namesLevel                   -- (dungeon names by id, for your level)
    function pg.FillSummary()
        local mine = MS:MyListing()
        -- (taken off the list, the group full or the leader's doing, while
        -- you're in it and don't lead it: what it was listed for, and its
        -- members and roles, still shown)
        pg.offList = not mine and IsInGroup() and not MS:LeadsOwnGroup() or nil
        if not mine and not pg.offList then return end
        if mine then pg.lastMine = mine end
        mine = mine or pg.lastMine or MS.groupLastListing or { ids = {}, comment = "", playstyle = 0 }
        pg.sig = (not pg.offList) and Sig(mine) or nil
        -- (your group, listed by its leader: theirs to change or take down)
        local lead = MS:LeadsOwnGroup()
        pg.listed:SetText(pg.offList and L["Your group is no longer listed"]
            or lead and L["You're listed"] or L["Your group is listed"])
        pg.edit:SetShown(lead and not pg.offList); pg.remove:SetShown(lead and not pg.offList)
        local left = mine.duration and mine.duration > 0 and ("  ·  " .. _fmt(L["%d min left."], _ceil(mine.duration / 60))) or ""
        pg.listedTime:SetText(pg.offList and "" or (Clock(MS:ListedFor() or 0) .. left))
        local level = UnitLevel("player")
        if namesLevel ~= level or not namesFor then
            namesFor, namesLevel = {}, level
            for _, d in ipairs(MS:ListableDungeons()) do namesFor[d.id] = d.name end
        end
        local byID = namesFor
        local names = {}
        for _, id in ipairs(mine.ids) do names[#names + 1] = byID[id] or MS:ActivityName(id) end
        pg.tags:SetText(table.concat(names, "   ·   "))
        local have, roles = MS:MyRoles(), {}
        for _, role in ipairs(ROLES) do if have[role] then roles[#roles + 1] = L[ROLE_LABELS[role]] end end
        local style = MS.GROUP_PLAYSTYLES[mine.playstyle or 0]
        local me = { table.concat(roles, ", ") }
        if style then me[#me + 1] = L[style] end
        if mine.newFriendly then me[#me + 1] = L["New players welcome"] end
        pg.me:SetText(table.concat(me, "   ·   "))
        -- (hidden by the game in combat: shown as it is, without the quotes)
        local okD = (mine.shownComment and pcall(pg.desc.SetText, pg.desc, mine.shownComment))
            or (mine.comment ~= "" and pcall(pg.desc.SetText, pg.desc, "\"" .. mine.comment .. "\""))
        pg.desc:SetShown(okD and true or false)
        pg.LayoutCard()
        -- (who wants in goes to the leader; anyone else sees the group)
        pg.wantHead:SetShown(lead); pg.wantCount:SetShown(lead); pg.wantList:SetShown(lead)
        pg.groupHead:SetShown(not lead); pg.groupCount:SetShown(not lead); pg.groupList:SetShown(not lead)
        if not lead then
            pg.wantEmpty:Hide()
            pg.groupList.Fill(MS:MyGroupMembers())
            pg.groupCount:SetText(pg.groupList.CountText())
            return
        end
        local list = {}
        for _, q in ipairs(MS:GroupRequests()) do if q.kind ~= "declined" then list[#list + 1] = q end end
        pg.wantList.Fill(list)
        pg.wantEmpty:SetShown(#list == 0)
        pg.wantCount:SetText(#list > 0 and tostring(#list) or "")
    end

    -- The summary while you're listed; the edit screen when asked, or when
    -- you're not listed.
    function pg.ShowEdit(on)
        pg.editing = on and true or false
        local mine = MS:MyListing()
        -- (not listed: the edit screen; but in a group you don't lead, the
        -- group itself, as it was while listed)
        if not IsInGroup() then pg.lastMine = nil end
        if not mine and not (IsInGroup() and not MS:LeadsOwnGroup()) then on = true end
        if on and not pg.editor:IsShown() then pg.Load() end
        pg.editor:SetShown(on); pg.summary:SetShown(not on)
        if on then pg.Borrow(); pg.Fill() else pg.GiveBack(); pg.FillSummary() end
    end
    function pg.Refresh() pg.ShowEdit(pg.editing) end

    -- Opening the edit screen: your listing as it stands, or what you listed last time.
    function pg.Load()
        local from = MS:MyListing() or MS:LastListing()
        pg.st = { ids = {}, playstyle = (from.playstyle and from.playstyle > 0) and from.playstyle or 2,
                  comment = from.comment or "", newFriendly = from.newFriendly and true or false }
        for _, id in ipairs(from.ids or {}) do pg.st.ids[id] = true end
        -- (listed, or last listed, for another category: that one)
        pg.st.cat = from.ids and from.ids[1] and MS:ActivityCategory(from.ids[1]) or nil
        pg.catMenu:Hide()
        pg.comment:SetText(pg.st.comment)
    end
    pg.editor:Hide()
    pg:SetScript("OnHide", function() pg.GiveBack() end)
    -- (joining a group, leaving it, or the lead passing: shown at once)
    for _, ev in ipairs({ "PARTY_LEADER_CHANGED", "GROUP_ROSTER_UPDATE" }) do pcall(pg.RegisterEvent, pg, ev) end
    pg:SetScript("OnEvent", function(self)
        if self:IsShown() and not self.leadSoon then
            self.leadSoon = true
            C_Timer.After(0.2, function() self.leadSoon = nil; if self:IsShown() then self.Refresh() end end)
        end
    end)
    return pg
end

-- Requests: everyone who wants in, and invites to you.
local function BuildRequests(f)
    local pg = Page(f)
    local h = Heading(pg, L["Requests"]); h:SetPoint("TOPLEFT", PAD, -20)
    pg.note = Text(pg, "medium", 12, P.ash); pg.note:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -6)
    pg.note:SetWidth(CW - 2 * PAD); pg.note:SetWordWrap(true)
    pg.note:SetText(L["Whispers and requests to join show here while you're listed, and invites to you."])
    pg.list = RequestList(pg)
    pg.list:SetPoint("TOPLEFT", PAD - 4, -70)
    pg.list:SetPoint("BOTTOMRIGHT", -PAD + 12, 12)
    pg.rows = pg.list.rows                      -- (for tests)
    function pg.Fill() pg.list.Fill(MS:GroupRequests()) end
    return pg
end

-- ── The header: the title, the tabs, whether you're listed ────────────────
local NAV = { { key = "find", label = LK("Find a group") }, { key = "listing", label = LK("Your listing") },
              { key = "requests", label = LK("Requests") } }

local function BuildHeader(f)
    local title = Text(f, "title", 24, P.ivory); title:SetPoint("TOPLEFT", PAD, -18); title:SetText(L["Groups"])
    title:SetShadowOffset(0, -2); title:SetShadowColor(0, 0, 0, 1)
    local rule = Solid(f, "BORDER", 0, P.line[1], P.line[2], P.line[3], 1)
    rule:SetPoint("TOPLEFT", 2, -HDR); rule:SetPoint("TOPRIGHT", -2, -HDR); rule:SetHeight(1)
    -- The tabs: a bronze line under the one open.
    f.nav = {}
    local prev
    for i, e in ipairs(NAV) do
        local b = Btn(f)
        b.t = Text(b, "medium", 14, P.ash); b.t:SetPoint("LEFT", 12, 0); b.t:SetText(L[e.label])
        b.count = Text(b, "semibold", 12, P.bronzeHi); b.count:SetPoint("LEFT", b.t, "RIGHT", 6, 0)
        b.bar = Solid(b, "ARTWORK", 0, P.bronze[1], P.bronze[2], P.bronze[3], 1)
        b.bar:SetPoint("BOTTOMLEFT", 6, 0); b.bar:SetPoint("BOTTOMRIGHT", -6, 0); b.bar:SetHeight(2)
        -- While something new waits there: a soft bronze light rising from
        -- under the tab (the top half of a round glow, so it fades out to the
        -- sides and the top alike), a brighter core under the name, and a
        -- thin line along the bottom that fades out to both ends. They
        -- breathe together (the window's OnUpdate).
        b.glow = {}
        local function Soft(layer, sub, top, bottom, a)
            local t = Art(b, "Glow", layer, sub)
            t:SetBlendMode("ADD"); t:SetTexCoord(0, 1, top, bottom)
            t:SetVertexColor(P.bronzeHi[1], P.bronzeHi[2], P.bronzeHi[3], a)
            t:Hide()
            b.glow[#b.glow + 1] = t
            return t
        end
        Soft("BACKGROUND", 1, 0, 0.5, 0.55):SetHeight(40)      -- (the light)
        Soft("BACKGROUND", 2, 0, 0.5, 0.45):SetHeight(20)      -- (its core)
        Soft("ARTWORK", 1, 0.47, 0.53, 1):SetHeight(2)         -- (the line)
        b:SetHeight(HDR - 14)
        if prev then b:SetPoint("BOTTOMLEFT", prev, "BOTTOMRIGHT", 4, 0)
        else b:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 170, -HDR) end
        function b.Fit()
            local w = _ceil((b.t:GetStringWidth() or 60) + (b.count:GetStringWidth() or 0) + 30)
            b:SetWidth(w)
            local g = b.glow
            for j, inset in ipairs({ -6, _ceil(w * 0.18), 2 }) do
                g[j]:ClearAllPoints(); g[j]:SetPoint("BOTTOMLEFT", inset, 0); g[j]:SetPoint("BOTTOMRIGHT", -inset, 0)
            end
        end
        b.Fit()
        b.key = e.key
        b:SetScript("OnClick", function() UI.ShowGroupPage(e.key) end)
        b:SetScript("OnEnter", function(self) if not self.on then self.t:SetTextColor(P.ivory[1], P.ivory[2], P.ivory[3]) end end)
        b:SetScript("OnLeave", function(self) if not self.on then self.t:SetTextColor(P.ash[1], P.ash[2], P.ash[3]) end end)
        function b.Set(on)
            b.on = on
            b.bar:SetShown(on)
            local c = on and P.ivory or P.ash
            b.t:SetTextColor(c[1], c[2], c[3])
        end
        f.nav[e.key] = b
        f.nav[i] = b
        prev = b
    end
    -- Your level, and whether you're listed (and for how long): click for your listing.
    local st = Btn(f)
    st:SetHeight(24); st:SetPoint("TOPRIGHT", -50, -18)
    f.statusMain = Text(st, "semibold", 13, P.ash, "RIGHT"); f.statusMain:SetPoint("RIGHT", 0, 0)
    f.you = Text(st, "medium", 12, P.ash, "RIGHT"); f.you:SetPoint("RIGHT", f.statusMain, "LEFT", -10, 0)
    -- (sized to its text, so it never lies over the button beside it)
    function st.Fit()
        st:SetWidth(_ceil((f.statusMain:GetStringWidth() or 0) + (f.you:GetStringWidth() or 0) + 12))
    end
    st:SetWidth(120)
    f.statusButton = st
    st:SetScript("OnClick", function() UI.ShowGroupPage("listing") end)
    -- The game's own window, still a click away.
    f.gameWindow = Button(f, L["Game's window"])
    f.gameWindow:SetHeight(22); f.gameWindow:SetPoint("RIGHT", st, "LEFT", -14, 0)
    f.gameWindow:SetFrameLevel(st:GetFrameLevel() + 2)
    f.gameWindow:SetScript("OnClick", function()
        if InCombatLockdown and InCombatLockdown() then return end
        f:Hide(); MS:OpenGameGroupFinder()
    end)
end

-- The header's level, request count and listed line.
function UI.PaintHeaderLine()
    local f = frame
    if not (f and f.you) then return end
    f.you:SetText(_fmt(L["Level %d"], UnitLevel("player") or 0))
    local n = MS:GroupRequestCount()
    f.nav.requests.count:SetText(n > 0 and tostring(n) or "")
    local t = MS:ListedFor()
    f.statusMain:SetText(t and Coloured(_fmt(L["Listed  ·  %s"], Clock(t)), P.verdHi) or L["Not listed"])
    f.nav.listing.t:SetText(MS:MyListing() and L["Your listing"] or L["List a group"])
    f.statusButton.Fit()
    for _, e in ipairs(NAV) do f.nav[e.key].Fit() end
end
local PaintListButton = UI.PaintHeaderLine
UI._PaintListButton = PaintListButton

-- One page at a time.
function UI.ShowGroupPage(key)
    local f = frame
    if not f then return end
    f.page = key
    if f.picker then f.picker:Hide() end
    for k, pg in pairs(f.pages) do pg:SetShown(k == key) end
    for _, e in ipairs(NAV) do f.nav[e.key].Set(e.key == key) end
    if key == "requests" then f.requestsNew = false end
    if key == "find" then UI.RefreshGroupFinder()
    elseif key == "listing" then f.listPage.Refresh()
    elseif key == "requests" then f.pages.requests.Fill() end
    UI.PaintHeaderLine()
end
-- (older name: the listing page in place of the groups, or back)
function UI.ShowListPage(on) UI.ShowGroupPage(on and "listing" or "find") end

-- A /who back: the open group redrawn (where its members are).
MS.OnWhoResult = function()
    local f = frame
    if f and f:IsShown() and f.page == "find" and f.opened then UI.RefreshGroupFinder() end
end

-- Travel times worked out (a few each frame): the rows redrawn with them.
MS.OnGroupTravel = function()
    local f = frame
    if f and f:IsShown() and f.page == "find" then UI.RefreshGroupFinder() end
end

-- New requests: the header's count, and the pages showing them.
MS.OnGroupRequests = function()
    PaintFloat()
    local f = frame
    if not f then return end
    -- (one more than before, while you're elsewhere: the Requests tab pulses
    -- until you open it)
    local n = MS:GroupRequestCount()
    if n > (f.lastRequestCount or 0) and f.page ~= "requests" then f.requestsNew = true end
    if n == 0 then f.requestsNew = false end
    f.lastRequestCount = n
    UI.PaintHeaderLine()
    if f.page == "listing" and f.listPage.summary:IsShown() then f.listPage.FillSummary() end
    if f.page == "requests" then f.pages.requests.Fill() end
    if f.page == "find" and f:IsShown() then UI.RefreshGroupFinder() end      -- (an invite's bar)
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

    BuildHeader(f)
    f.pages = { find = BuildFind(f), listing = BuildListing(f), requests = BuildRequests(f) }
    f.listPage = f.pages.listing

    local close = Box(Btn(f), true)
    close:SetSize(24, 24); close:SetPoint("TOPRIGHT", -14, -18)
    local x = Text(close, "semibold", 14, P.ash, "CENTER"); x:SetPoint("CENTER", 0, 1); x:SetText("x")
    close:SetScript("OnClick", function() f:Hide() end)
    close:SetFrameLevel(f:GetFrameLevel() + 10)

    -- (older names, for tests: the sidebar's Your listing)
    f.listButton = f.nav.listing
    f.listButton.label = f.nav.listing.t
    f.listButton:SetScript("OnClick", function()
        UI.ShowGroupPage(f.page == "listing" and "find" or "listing")
    end)

    -- New results (the game's search, or a listing changing) redraw it.
    -- A new search's results: read once (the game's per-listing updates,
    -- which come all the time, aren't followed: Refresh for fresh ones).
    f:SetScript("OnEvent", function(self, event, id)
        if event ~= "LFG_LIST_SEARCH_RESULT_UPDATED" then Trace("%s %s: %d results", event, tostring(id or ""), ResultCount())
        elseif MS._groupTrace then MS._gfWork.updates = MS._gfWork.updates + 1 end
        if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then MS._gfWatchUntil = GetTime() + 4 end
        if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
            UI.PaintHeaderLine()
            if self.page == "listing" then self.listPage.Refresh() end
            return
        end
        if event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
            -- (a listing's details arriving, such as a member's name: rows
            -- still missing something redone, once a frame for however
            -- many arrived: they come by the hundred after a search)
            if self:IsShown() then self.namesSoon = true end
            return
        end
        self.searching = false
        if event == "LFG_LIST_SEARCH_FAILED" then
            self.status = L["No results yet"]
            self.narrowedTo, self.narrowedIDs = nil, nil
            -- (searching again too soon: the game turns it down for a moment)
            if id == "throttled" then
                MS.Say(L["The game wants a moment between searches. Try again in a few seconds."])
            else
                MS.Say(L["The search didn't go through. Try Refresh again."] .. (id and id ~= "" and (" (" .. tostring(id) .. ")") or ""))
            end
        else
            -- (noted as seen, so the once-a-second check doesn't read it all again)
            self.listings, self.searchedAt, self.status, self.mark = nil, time(), nil, MS:GroupResultsMark()
            -- Read now, drawn on the next frame: the two together could take
            -- longer than a frame has, which shows as a hitch.
            if self:IsShown() then
                local clock = MS._groupTrace and rawget(_G, "debugprofilestop")
                local t0 = clock and clock()
                self.listings = MS:GroupListings()
                if clock then
                    local spent = clock() - t0
                    MS._gfWork.read = MS._gfWork.read + spent
                    Trace("Read: %.1f ms for %d listings (drawn next frame)", spent, #self.listings)
                end
                -- (the frame after this one: this frame's update comes right
                -- after the event, so wait one out)
                self.relayoutSoon, self.relayoutWait = true, true
                return
            end
        end
        if self:IsShown() then UI.RefreshGroupFinder() end
    end)
    for _, ev in ipairs({ "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULT_UPDATED",
                          "LFG_LIST_ACTIVE_ENTRY_UPDATE" }) do
        pcall(f.RegisterEvent, f, ev)
    end
    -- While it's open: new results (from any search, here or in the game's
    -- own window) noticed within a second; the time you've been listed.
    local tick, fill = 0, 0
    f:SetScript("OnUpdate", function(self, elapsed)
        tick, fill = tick + (elapsed or 0), fill + (elapsed or 0)
        if self.namesSoon then self.namesSoon = nil; UI.FillPartialCards() end
        if self.typedAt and GetTime() - self.typedAt >= 0.15 then self.typedAt = nil; UI.RefreshGroupFinder() end
        if self.relayoutWait then
            self.relayoutWait = nil
        elseif self.relayoutSoon then
            self.relayoutSoon = nil; UI.RefreshGroupFinder()
        end
        -- Names still on their way: looked for a few times a second.
        if fill >= 0.2 then fill = 0; UI.FillPartialCards(); UI.PaintWhoButtons() end
        -- (a click anywhere on this window or the scoreboard, buttons
        -- included, brings that one to the front)
        local isDown = rawget(_G, "IsMouseButtonDown")
        local down = isDown and (isDown("LeftButton") or isDown("RightButton")) or false
        if down and not self.wasDown then
            local okF, fo = pcall(function()
                local foci, focus = rawget(_G, "GetMouseFoci"), rawget(_G, "GetMouseFocus")
                local list = foci and foci()
                return list and list[1] or (focus and focus())
            end)
            fo = okF and fo or nil
            for _ = 1, 30 do
                if not fo then break end
                if fo == self then
                    if self:GetFrameStrata() ~= "DIALOG" then UI.GroupFinderFront(true) end
                    break
                elseif fo == UI.frame then
                    if self:GetFrameStrata() == "DIALOG" then UI.GroupFinderFront(false) end
                    break
                end
                fo = fo.GetParent and fo:GetParent() or nil
            end
        end
        self.wasDown = down
        -- (the Requests tab's pulse, while something new waits there)
        local rq = self.nav and self.nav.requests
        if rq then
            if self.requestsNew then
                -- (a slow, even breath: eased in and out, never quite gone)
                if not rq.glowFrom then rq.glowFrom = GetTime() end
                local t = GetTime() - rq.glowFrom
                local k = 0.5 - 0.5 * math.cos(t * 2 * math.pi / 2.6)
                local a = (0.35 + 0.65 * k) * math.min(1, t / 0.4)
                for _, g in ipairs(rq.glow) do g:SetAlpha(a); g:Show() end
            elseif rq.glowFrom then
                rq.glowFrom = nil
                for _, g in ipairs(rq.glow) do g:Hide() end
            end
        end
        -- (Search now's pulse, smooth)
        if self.readyNow and self.refresh._lit then
            self.refresh._lit:SetColor(P.verdHi, 0.55 + 0.45 * math.abs(math.sin(GetTime() * 3)))
        end
        if tick < 1 then return end
        tick = 0
        UI.PaintHeaderLine()
        if self.page == "listing" and self.listPage.summary:IsShown() then self.listPage.TickSummary() end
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
        UI.GroupFinderFront(true)
        MS:QuietGameGroupFinder(true, self)          -- (the game's window: not rebuilding behind ours)
        UI.ShowGroupPage(self.page or "find")
    end)
    f:HookScript("OnHide", function() MS:QuietGameGroupFinder(false) end)
    tinsert(UISpecialFrames, f:GetName())
    f:Hide()
    return f
end

-- Rows on screen still missing a member's name: read again, and redrawn
-- when it's there (only the one listing, if the game says which).
function UI.FillPartialCards(id)
    local clock = MS._groupTrace and rawget(_G, "debugprofilestop")
    local t0 = clock and clock()
    UI._FillPartialCards(id)
    if t0 then MS._gfWork.details = MS._gfWork.details + (clock() - t0) end
end
function UI._FillPartialCards(id)
    local f = frame
    if not (f and f.rows) then return end
    local relayout = false
    for _, c in ipairs(f.rows) do
        local g = c.group
        if c:IsShown() and g and g.partial and (id == nil or g.id == id) then
            local before = 0
            for _, m in ipairs(g.members or {}) do if m.name then before = before + 1 end end
            MS:GroupDetails(g)
            local after = 0
            for _, m in ipairs(g.members or {}) do if m.name then after = after + 1 end end
            if after ~= before then
                local h0 = c.paintedH
                if math.abs((Paint(c, g, c.opened) or 0) - (h0 or 0)) > 0.5 then relayout = true end
            end
        end
    end
    -- (names come in a burst as a search's results fill in, one listing
    -- at a time: the list laid out again once, on the next frame, not
    -- once for each of them)
    if relayout then f.relayoutSoon = true end
end

function UI.RefreshGroupFinder()
    local f = frame
    if not (f and f:IsShown()) then return end
    f.relayoutSoon = nil
    UI.PaintHeaderLine()
    -- Read from the game once per search; filters work on what was read.
    -- (/sb groups trace: how long each part takes, in milliseconds)
    local clock = MS._groupTrace and rawget(_G, "debugprofilestop")
    local t0 = clock and clock()
    local fresh = not f.listings
    f.listings = f.listings or MS:GroupListings()
    local t1 = clock and clock()
    local text = f.searchBox:GetText()
    local list, total, hidden = MS:GroupFinderList(f.listings, text)
    local t2 = clock and clock()
    -- A dungeon typed that the last search wasn't for alone: what's loaded
    -- holds only some of its groups (or none), so the band says so first.
    local _, ids, names = MS:GroupSearchIDs(text)
    local other = names and table.concat(ids, ",") ~= f.narrowedIDs
    local found = f.searchedAt and _fmt(L["%d dungeon groups, searched at %s"], total, MS.ClockTime(f.searchedAt))
        or _fmt(L["%d dungeon groups"], total)
    f.foundLine = found
    PaintChips(f, hidden)
    f.filtersLine:SetText(f.status or found)
    local y = 0
    -- (an invite waiting: first)
    local invite
    for _, q in ipairs(MS.groupRequests or {}) do if q.kind == "invited" then invite = q end end
    f.inviteBand:SetShown(invite and f.page == "find" and true or false)
    if invite then
        f.inviteBand:ClearAllPoints(); f.inviteBand:SetPoint("TOPLEFT", f.content, "TOPLEFT", 4, -4)
        f.inviteBand.t:SetText(_fmt(L["%s invited you to their group."], MS.DisplayName and MS.DisplayName(invite.name) or invite.name))
        f.inviteBand.yes:SetScript("OnClick", function() MS:GroupRequestAnswer(invite, true); UI.RefreshGroupFinder() end)
        f.inviteBand.no:SetScript("OnClick", function() MS:GroupRequestAnswer(invite, false); UI.RefreshGroupFinder() end)
        y = 52
    end
    f.band:SetShown(other and f.page == "find" and true or false)
    if other then
        f.band:ClearAllPoints(); f.band:SetPoint("TOPLEFT", f.content, "TOPLEFT", 4, -4 - y)
        f.band.t:SetText(#list > 0 and _fmt(L["Only %d from the last search. Press Enter for all of them."], #list)
            or L["None in the last search. Press Enter to search for this dungeon."])
        y = y + 52
    end
    local n = _min(#list, f.limit or PAGE)
    for i = 1, n do
        local g = list[i]
        local c = f.rows[i] or MakeRow(f.content)
        f.rows[i] = c
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", f.content, "TOPLEFT", 4, -y)
        -- (a card showing this listing just as it was: not painted again;
        -- an opened one always is, for its members' Who answers)
        local open = f.opened == g.id
        local sig
        if not open then
            MS:GroupDetails(g)
            local named = 0
            for _, m in ipairs(g.members or {}) do if m.name then named = named + 1 end end
            local travel = MS:GroupTravel(g)
            sig = table.concat({ tostring(g), text, named, #(g.blacklisted or {}), tostring(g.atLimit), tostring(g.noRoom),
                tostring(g.full), _floor(((g.age or 0) + GetTime() - (g.seenAt or GetTime())) / 60),
                travel and _floor(travel / 30) or "-" }, "|")
        end
        if sig and c.sig == sig and c.group == g and c.paintedH then
            y = y + c.paintedH
        else
            y = y + Paint(c, g, open)
            c.sig = sig
        end
        c:Show()
    end
    for i = n + 1, #f.rows do f.rows[i]:Hide() end
    if clock then
        MS._gfWork.draw = MS._gfWork.draw + (clock() - t0)
        Trace("Redraw: %s%.1f ms reading %d listings, %.1f ms filtering, %.1f ms drawing %d rows",
            fresh and "" or "(no re-read) ", t1 - t0, #f.listings, t2 - t1, clock() - t2, n)
    end
    -- More than a page: a button for the next.
    f.more:ClearAllPoints(); f.more:SetPoint("TOP", f.content, "TOPLEFT", LIST_W / 2, -y - 8)
    f.more.Label(_fmt(L["Show more (%d left)"], #list - n), 140)
    f.more:SetShown(#list > n)
    if #list > n then y = y + 24 + 16 end
    f.content:SetHeight(_max(1, y))
    f.scroll.UpdateRange()
    f.empty:SetShown(#list == 0 and f.page == "find" and not other)
    f.empty:SetText((total == 0 and f.narrowedTo and f.searchedAt) and L["Nobody is listed for this right now."]
        or total == 0 and L["No groups yet. Click Refresh to search."]
        or L["No groups match your filters."])
    f.shown = { unpack(list, 1, n) }                          -- (for tests)
end

function MS:ShowGroupFinder()
    frame = frame or Build()
    if frame:IsShown() then UI.GroupFinderFront(true) else frame:Show() end
    return frame
end

-- This window and the scoreboard: whichever was opened or clicked last is
-- in front. Each sits in its own layer (frame levels from one window would
-- otherwise reach through the other), so it's this window's layer that
-- moves: DIALOG in front, MEDIUM behind. Its menus keep theirs.
local keepOnTop = {}
function UI.KeepOnTop(menu) keepOnTop[#keepOnTop + 1] = menu end
function UI.GroupFinderFront(front)
    if not frame then return end
    frame:SetFrameStrata(front and "DIALOG" or "MEDIUM")
    for _, m in ipairs(keepOnTop) do m:SetFrameStrata("FULLSCREEN_DIALOG") end
    if front then frame:Raise() end
end
function MS:ToggleGroupFinder()
    if frame and frame:IsShown() then frame:Hide() else MS:ShowGroupFinder() end
end
function MS:GroupsCommand(arg)
    if arg == "dump" then MS:GroupFinderDump() return end
    local place = arg and arg:match("^where%s+(.+)$")
    if place then MS:GroupWhereCheck(place) return end
    if arg == "trace" then MS:GroupTrace() return end
    if arg == "listeners" then MS:GroupListeners() return end
    if arg == "test" or arg == "test invite" or arg == "test accept" then MS:GroupJoinTest(arg:match("^test (%a+)")) return end
    if arg == "listeners all" then MS:AllListeners() return end
    if arg == "test" then
        MS:GroupRequestTests()
        MS:ShowGroupFinder(); UI.ShowGroupPage("requests")
        return
    end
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

-- ── The floating button ────────────────────────────────────────────────────
-- A button on screen (a setting) that opens the group finder: green-edged
-- while you're listed, with how many want in. Dragged to move (unless the
-- window is locked); where it is is kept.
PaintFloat = function()
    if not float then return end
    local n = MS:GroupRequestCount()
    float.count:SetText(n > 0 and tostring(n) or "")
    float.edge:SetColor(MS:MyListing() and P.verdHi or P.bronze, 1)
end
local function BuildFloat()
    local b = Box(Btn(UIParent), true)
    b:SetSize(40, 40)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    b:SetMovable(true); b:RegisterForDrag("LeftButton")
    local pos = MS:GetSetting("groupButtonPos")
    if type(pos) == "table" and pos[1] then b:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else b:SetPoint("RIGHT", UIParent, "RIGHT", -240, 120) end
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore")
    b.icon:SetPoint("TOPLEFT", 4, -4); b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.edge = Outline(b, P.bronze, 2, "OVERLAY", 2)
    b.count = Text(b, "semibold", 13, P.bronzeHi, "RIGHT"); b.count:SetPoint("BOTTOMRIGHT", -3, 3)
    b.count:SetShadowOffset(1, -1); b.count:SetShadowColor(0, 0, 0, 1)
    b:SetScript("OnClick", function() MS:ToggleGroupFinder() end)
    b:SetScript("OnDragStart", function(self) if not MS:GetWindowLocked() then self:StartMoving() end end)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p1, _, p2, x, y = self:GetPoint(1)
        MS:SetSetting("groupButtonPos", { p1, p2, x, y })
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L["Group finder"], 1, 1, 1)
        local t = MS:ListedFor()
        if t then GameTooltip:AddLine(_fmt(L["Listed  ·  %s"], Clock(t)), P.verdHi[1], P.verdHi[2], P.verdHi[3]) end
        local n = MS:GroupRequestCount()
        if n > 0 then GameTooltip:AddLine(_fmt(L["%d want in"], n), P.bronzeHi[1], P.bronzeHi[2], P.bronzeHi[3]) end
        if not MS:GetWindowLocked() then GameTooltip:AddLine(L["Drag to move it."], P.ash[1], P.ash[2], P.ash[3]) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local tick = 0
    b:SetScript("OnUpdate", function(_, e)
        tick = tick + (e or 0)
        if tick >= 1 then tick = 0; PaintFloat() end
    end)
    return b
end
function UI.UpdateGroupButton()
    if MS:GetGroupButton() then
        float = float or BuildFloat()
        PaintFloat(); float:Show()
    elseif float then
        float:Hide()
    end
end
UI._GroupFloat = function() return float end              -- (for tests)

-- ── The Looking For Group key ──────────────────────────────────────────────
-- With the setting on, the key bound to the game's Looking For Group window
-- opens this one instead (an override binding: the player's own bindings
-- are left as they are, and it goes when the setting is turned off). Not
-- changeable in combat: then done as soon as it's over.
local KEY_COMMANDS = { "TOGGLEGROUPFINDER", "TOGGLELFGPARENT", "TOGGLELFGBROWSE", "TOGGLELFG" }
local keyOwner = CreateFrame("Frame")
local keyButton = CreateFrame("Button", "MythicScoreboardGroupsKey", UIParent)
keyButton:SetScript("OnClick", function() MS:ToggleGroupFinder() end)
local function GameKeys()
    local keys = {}
    local get = rawget(_G, "GetBindingKey")
    if not get then return keys end
    for _, cmd in ipairs(KEY_COMMANDS) do
        local ok, k1, k2 = pcall(get, cmd)
        if ok then
            if k1 then keys[#keys + 1] = k1 end
            if k2 then keys[#keys + 1] = k2 end
        end
    end
    return keys
end
function UI.UpdateGroupKey(announce)
    local clear, set = rawget(_G, "ClearOverrideBindings"), rawget(_G, "SetOverrideBindingClick")
    if not (clear and set) then return end
    if InCombatLockdown and InCombatLockdown() then
        pcall(keyOwner.RegisterEvent, keyOwner, "PLAYER_REGEN_ENABLED")
        return
    end
    pcall(clear, keyOwner)
    UI._groupKeys = {}
    if not MS:GetGroupKey() then return end
    local keys = GameKeys()
    for _, key in ipairs(keys) do
        if pcall(set, keyOwner, false, key, "MythicScoreboardGroupsKey") then UI._groupKeys[#UI._groupKeys + 1] = key end
    end
    if announce then
        if #UI._groupKeys > 0 then MS.Say(_fmt(L["%s now opens the group finder."], table.concat(UI._groupKeys, ", ")))
        else MS.Say(L["The Looking For Group window has no key bound: bind one in the game's Key Bindings first."]) end
    end
end
keyOwner:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then pcall(self.UnregisterEvent, self, "PLAYER_REGEN_ENABLED") end
    UI.UpdateGroupKey()
    UI.UpdateGroupButton()
end)
for _, ev in ipairs({ "PLAYER_LOGIN", "UPDATE_BINDINGS" }) do pcall(keyOwner.RegisterEvent, keyOwner, ev) end
MS:OnSettingChanged("groupKey", function() UI.UpdateGroupKey(true) end)
MS:OnSettingChanged("groupButton", function() UI.UpdateGroupButton() end)

-- ── The sign-up box ────────────────────────────────────────────────────────
-- Sign up in a group of your own (you its leader): before the whisper goes,
-- a box with each of you and the roles your class can play, filled from
-- what's known (your pick, the game's tank or healer, a role remembered,
-- the only one the class plays). You set the rest, see the whisper and
-- whether it fits their open spots, and Send. Roles set are remembered by
-- name (Remember these roles). Someone still unknown at Send: said once;
-- Send again sends their class.
local SU_W, SU_ROW, SU_PAD = 500, 40, 16
local ROLE_TINT = { TANK = { 0.35, 0.55, 0.85 }, HEALER = { 0.42, 0.72, 0.38 }, DAMAGER = { 0.85, 0.35, 0.30 } }
local SRC_TEXT = { mine = LK("Your pick"), game = LK("From the game"), remembered = LK("Remembered"),
                   class = LK("Only role for the class"), set = LK("Set by you") }
local signUp, joinAsk
-- A name as the game shows it (on WoW Forever: both its parts).
local function Full(name) return name and MS.DisplayName(name) or "?" end

-- A role to pick: its icon and name; picked, outlined in the role's colour.
local function RolePick(parent)
    local b = Box(Btn(parent), true)
    b:SetSize(84, 24)
    b.ring = Outline(b, P.bronze, 1, "OVERLAY", 1)
    b.icon = RoleIcon(b, 14); b.icon:SetPoint("LEFT", 6, 0)
    b.t = Text(b, "medium", 12, P.ash); b.t:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
    function b.Paint(role, on)
        SetRole(b.icon, role); b.t:SetText(L[ROLE_LABELS[role]])
        local c = ROLE_TINT[role]
        b.ring:SetColor(c, on and 1 or 0)
        local tc = on and P.ivory or P.ash
        b.t:SetTextColor(tc[1], tc[2], tc[3])
        b.icon:SetDesaturated(not on)
    end
    return b
end

local function OpenWords(g)
    local n, out = { TANK = 0, HEALER = 0, DAMAGER = 0 }, {}
    for _, r in ipairs(g and g.open or {}) do if n[r] then n[r] = n[r] + 1 end end
    for _, r in ipairs(ROLES) do
        if n[r] == 1 then out[#out + 1] = L[ROLE_LABELS[r]]
        elseif n[r] > 1 then out[#out + 1] = _fmt("%s ×%d", L[ROLE_LABELS[r]], n[r]) end
    end
    return table.concat(out, ", ")
end

local function BuildSignUp()
    local d = CreateFrame("Frame", "MythicScoreboardSignUp", UIParent)
    d:SetFrameStrata("FULLSCREEN_DIALOG"); d:SetToplevel(true)
    d:SetWidth(SU_W)
    d:EnableMouse(true); d:SetMovable(true); d:SetClampedToScreen(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    UI.BuildChrome(d, 40)
    tinsert(UISpecialFrames, "MythicScoreboardSignUp")
    d.title = Text(d, "title", 16, P.bronzeHi); d.title:SetPoint("TOPLEFT", SU_PAD, -14)
    d.title:SetPoint("RIGHT", -SU_PAD, 0); d.title:SetWordWrap(false)
    d.sub = Text(d, "regular", 12, P.ash); d.sub:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -4)
    d.sub:SetPoint("RIGHT", -SU_PAD, 0); d.sub:SetWordWrap(false)
    d.rows = {}
    d.remember = CheckRow(d, SU_W - 2 * SU_PAD)
    d.remember.label:SetText(L["Remember these roles"])
    d.remember:SetScript("OnClick", function(self)
        self.Set(not self.on)
        MS:SetSetting("groupRememberRoles", self.on)
    end)
    d.toLabel = Text(d, "regular", 11, P.ash)
    d.msgPanel = Panel(d)
    d.msg = Text(d.msgPanel, "regular", 12, P.ivory); d.msg:SetWordWrap(true)
    -- (a set width, not anchored to the panel's right: its height is measured
    -- to size the panel, before the panel has a width of its own)
    d.msg:SetPoint("TOPLEFT", 8, -6); d.msg:SetWidth(SU_W - 2 * SU_PAD - 16); d.msg:SetJustifyH("LEFT")
    d.room = Text(d, "medium", 12, P.ash)
    d.err = Text(d, "regular", 12, RED); d.err:SetWordWrap(true); d.err:SetWidth(SU_W - 2 * SU_PAD)
    d.wait = Text(d, "regular", 13, P.ivory); d.wait:SetWordWrap(true); d.wait:SetWidth(SU_W - 2 * SU_PAD)
    d.wait:SetPoint("TOPLEFT", SU_PAD, -56)
    d.send = Button(d, L["Send"], true)
    d.cancel = Button(d, L["Cancel"])
    d.send:SetPoint("BOTTOMRIGHT", -SU_PAD, 14)
    d.cancel:SetPoint("RIGHT", d.send, "LEFT", -8, 0)
    d.cancel:SetScript("OnClick", function() d:Hide() end)
    d.send:SetScript("OnClick", function()
        if d.waiting then UI.JoinNow() else UI.SignUpSend() end
    end)
    return d
end

local function SignUpRow(d, i)
    local r = d.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, d)
    r:SetSize(SU_W - 2 * SU_PAD, SU_ROW)
    r.line = Solid(r, "ARTWORK", 0, P.line[1], P.line[2], P.line[3], 1)
    r.line:SetPoint("TOPLEFT"); r.line:SetPoint("TOPRIGHT"); r.line:SetHeight(1)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetTexture(CLASS_TEX); r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 0, 0)
    -- (the name on its own line, as wide as the picks leave; the class and
    -- where the role came from below it)
    local nameW = SU_W - 2 * SU_PAD - 26 - (3 * 88 - 4) - 8
    r.name = Text(r, "medium", 13, P.ivory); r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 3)
    r.name:SetWidth(nameW); r.name:SetWordWrap(false)
    r.src = Text(r, "regular", 11, P.ash); r.src:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.src:SetWidth(nameW); r.src:SetWordWrap(false)
    r.picks = {}
    for k = 1, 3 do
        local b = RolePick(r)
        b:SetPoint("RIGHT", -(3 - k) * 88, 0)
        r.picks[k] = b
    end
    r.fixed = Text(r, "medium", 12, P.ivory, "RIGHT"); r.fixed:SetPoint("RIGHT", -8, 0)
    r.fixedIcon = RoleIcon(r, 14); r.fixedIcon:SetPoint("RIGHT", r.fixed, "LEFT", -4, 0)
    d.rows[i] = r
    return r
end

-- Paints the box from its party: the rows, the whisper, the room line.
local function PaintSignUp()
    local d = signUp
    local party, g = d.party, d.g
    local y = -56
    for i, m in ipairs(party.members) do
        local r = SignUpRow(d, i)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", SU_PAD, y); r:Show()
        y = y - SU_ROW
        local cc = UI.CLASS_ICON_COORDS[m.classFile or "UNKNOWN"] or UI.CLASS_ICON_COORDS.UNKNOWN
        r.icon:SetTexCoord(cc[1], cc[2], cc[3], cc[4]); r.icon:SetShown(m.classFile ~= nil)
        r.name:SetText(Full(m.name))
        local cls = _fmt("|cff%s%s|r", UI.ClassHex(m.classFile or "UNKNOWN"), m.class or "?")
        if m.role then
            r.src:SetText(cls .. " · " .. L[SRC_TEXT[m.src or "set"]]); r.src:SetTextColor(P.ash[1], P.ash[2], P.ash[3])
        else
            r.src:SetText(cls .. " · " .. Coloured(L["Not known: pick one"], AMBER))
        end
        local can = MS.ClassRoles(m.classFile)
        local one = #can == 1
        r.fixed:SetShown(one); r.fixedIcon:SetShown(one)
        if one then r.fixed:SetText(L[ROLE_LABELS[can[1]]]); SetRole(r.fixedIcon, can[1]) end
        for k = 1, 3 do
            local b, role = r.picks[k], can[k - (3 - #can)]
            b:SetShown(not one and role ~= nil)
            if role and not one then
                b.Paint(role, m.role == role)
                b:SetScript("OnClick", function()
                    m.role, m.src = role, "set"
                    d.err:SetText("")
                    PaintSignUp()
                end)
            end
        end
    end
    for i = #party.members + 1, #d.rows do d.rows[i]:Hide() end
    party.roles, party.unknown = MS.PartyCount(party.members)
    d.send:SetAlpha(party.roles.NONE > 0 and 0.45 or 1)
    y = y - 8
    d.remember:ClearAllPoints(); d.remember:SetPoint("TOPLEFT", SU_PAD - 4, y)
    d.remember.Set(MS:GetSetting("groupRememberRoles") ~= false)
    y = y - 30
    d.toLabel:ClearAllPoints(); d.toLabel:SetPoint("TOPLEFT", SU_PAD, y)
    d.toLabel:SetText(_fmt(L["Whisper to %s"], Full(d.leader)))
    y = y - 16
    d.msg:SetText(MS:GroupSignUpMessage(party, g))
    local mh = _ceil((d.msg:GetStringHeight() or 14) + 12)
    d.msgPanel:ClearAllPoints(); d.msgPanel:SetPoint("TOPLEFT", SU_PAD, y); d.msgPanel:SetSize(SU_W - 2 * SU_PAD, mh)
    y = y - mh - 8
    d.room:ClearAllPoints(); d.room:SetPoint("TOPLEFT", SU_PAD, y)
    if g and g.open and #g.open > 0 then
        local fits = MS._GroupRoomFor(g, party)
        d.room:SetText(fits and L["Fits their open spots"] or L["No room for these roles"])
        local c = fits and FIT_COL.fits or AMBER
        d.room:SetTextColor(c[1], c[2], c[3]); d.room:Show()
        y = y - 18
    else
        d.room:Hide()
    end
    d.err:ClearAllPoints(); d.err:SetPoint("TOPLEFT", SU_PAD, y)
    if (d.err:GetText() or "") ~= "" then y = y - _ceil((d.err:GetStringHeight() or 14) + 4) end
    d:SetHeight(-y + 50)
end

function UI.OpenSignUpBox(leader, party, g)
    if not (party and party.members and #party.members > 1) then return false end
    signUp = signUp or BuildSignUp()
    local d = signUp
    d.leader, d.party, d.g, d.demo, d.waiting = leader, party, g, nil, nil
    UI.SignUpMode(false)
    d.err:SetText("")
    d.title:SetText(_fmt(L["Sign up for %s"], (g and (g.name or g.dungeon)) or "?"))
    local open = OpenWords(g)
    d.sub:SetText(open ~= "" and _fmt(L["Leader: %s · Open: %s"], Full(leader), open) or _fmt(L["Leader: %s"], Full(leader)))
    PaintSignUp()
    d:ClearAllPoints()
    if frame and frame:IsShown() then d:SetPoint("CENTER", frame, "CENTER", 0, 20)
    else d:SetPoint("CENTER", UIParent, "CENTER", 0, 80) end
    d:Show(); d:Raise()
    return true
end

-- Send: someone unknown is said once; then the whisper goes (their class
-- for the unknown), and the roles set are remembered.
function UI.SignUpSend()
    local d = signUp
    if not (d and d.party) then return false end
    -- (not sent until everyone has a role)
    local missing = {}
    for _, m in ipairs(d.party.members) do if not m.role then missing[#missing + 1] = Full(m.name) end end
    if #missing > 0 then
        d.err:SetText(_fmt(L["Pick a role for %s first."], table.concat(missing, ", ")))
        PaintSignUp()
        return false
    end
    d.party.roles, d.party.unknown = MS.PartyCount(d.party.members)
    if d.demo then
        -- (the demo: the whisper printed, nothing sent or remembered)
        MS.Say(_fmt(L["A sample, not sent: %s"], MS:GroupSignUpMessage(d.party, d.g)))
        UI.OpenJoinWaiting(d.leader, true)
        return true
    end
    if MS:GetSetting("groupRememberRoles") ~= false then MS:RememberRoles(d.party.members) end
    local ok = MS:GroupSignUpSend(d.leader, d.party, d.g)
    if ok then UI.OpenJoinWaiting(d.leader) else d:Hide() end
    return ok
end

-- The box's two faces: the roles and the whisper (before Send), or waiting
-- for their leader's yes, with We're joining.
function UI.SignUpMode(waiting)
    local d = signUp
    d.waiting = waiting or nil
    for _, r in ipairs(d.rows) do if waiting then r:Hide() end end
    for _, w in ipairs({ d.remember, d.toLabel, d.msgPanel, d.room, d.err }) do w:SetShown(not waiting) end
    d.wait:SetShown(waiting and true or false)
    d.send.Label(waiting and L["We're joining"] or L["Send"], 78)
    if waiting then d.send:SetAlpha(1) end
    d.cancel.Label(waiting and L["Close"] or L["Cancel"], 78)
end

-- Waiting for their leader's yes: what We're joining does, and the button.
-- (Shown after Send, and again when they whisper back.)
function UI.OpenJoinWaiting(leader, demo)
    signUp = signUp or BuildSignUp()
    local d = signUp
    d.leader = leader
    if not demo then d.demo = nil end
    UI.SignUpMode(true)
    d.title:SetText(_fmt(L["Waiting for %s"], Full(leader)))
    d.sub:SetText(L["Everyone in your group leaves, then joins theirs."])
    d.wait:SetText(_fmt(L["When %s says yes, press We're joining: they're sent your names to invite, your group is told to leave, and their invite is accepted for anyone running this addon."], Full(leader)))
    d:SetHeight(56 + _ceil(d.wait:GetStringHeight() or 40) + 60)
    if not d:IsShown() then
        d:ClearAllPoints()
        if frame and frame:IsShown() then d:SetPoint("CENTER", frame, "CENTER", 0, 20)
        else d:SetPoint("CENTER", UIParent, "CENTER", 0, 80) end
    end
    d:Show(); d:Raise()
    return true
end
function UI.JoinNow(real)
    local d = signUp
    if d and d.demo and not real then
        -- (the demo: what would be sent, and the ask your group would see)
        local names = {}
        for _, m in ipairs(d.party.members) do names[#names + 1] = Full(m.name) end
        MS.Say(_fmt(L["A sample, not sent: %s"], _fmt(L["Please invite: %s"], table.concat(names, ", "))))
        MS.Say(_fmt(L["A sample, not sent: %s"], _fmt(L["Joining %s's group: leave the group and accept their invite."], Full(d.leader))))
        d:Hide()
        UI.OpenJoinAsk(Full(d.party.members[1].name), d.leader, true)
        return true
    end
    if d then d:Hide() end
    return MS:JoinTheirGroup()
end
MS.onJoinReply = function()
    local p = MS:PendingJoin()
    if p and not (signUp and signUp:IsShown()) then UI.OpenJoinWaiting(p.leader) end
end

-- Your leader pressed We're joining: leave now (and their invite is
-- accepted for you), or stay.
local function BuildJoinAsk()
    local d = CreateFrame("Frame", "MythicScoreboardJoinAsk", UIParent)
    d:SetFrameStrata("FULLSCREEN_DIALOG"); d:SetToplevel(true)
    d:SetWidth(380)
    d:EnableMouse(true); d:SetMovable(true); d:SetClampedToScreen(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    UI.BuildChrome(d, 40)
    tinsert(UISpecialFrames, "MythicScoreboardJoinAsk")
    d.title = Text(d, "title", 16, P.bronzeHi); d.title:SetPoint("TOPLEFT", SU_PAD, -14)
    d.title:SetPoint("RIGHT", -SU_PAD, 0); d.title:SetWordWrap(false)
    d.text = Text(d, "regular", 13, P.ivory); d.text:SetWordWrap(true); d.text:SetWidth(380 - 2 * SU_PAD)
    d.text:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -10)
    d.leave = Button(d, L["Leave group"], true)
    d.stay = Button(d, L["Stay"])
    d.leave:SetPoint("BOTTOMRIGHT", -SU_PAD, 14)
    d.stay:SetPoint("RIGHT", d.leave, "LEFT", -8, 0)
    d.stay:SetScript("OnClick", function() d:Hide() end)
    d.leave:SetScript("OnClick", function()
        d:Hide()
        if d.demo then MS.Say(L["A sample: you didn't leave your group."]); return end
        MS:LeaveToJoin(d.leader, d.guid)
    end)
    return d
end
function UI.OpenJoinAsk(from, leader, demo, guid)
    joinAsk = joinAsk or BuildJoinAsk()
    local d = joinAsk
    d.leader, d.demo, d.guid = leader, demo or nil, guid
    d.title:SetText(_fmt(L["Joining %s's group"], Full(leader)))
    d.text:SetText(_fmt(L["%s is taking your group to %s's group. Leave now, and their invite is accepted for you."], Full(from), Full(leader)))
    d:SetHeight(50 + _ceil(d.text:GetStringHeight() or 40) + 56)
    d:ClearAllPoints(); d:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    d:Show(); d:Raise()
    return true
end
MS.onJoinAsked = function(from, leader, guid, demo) UI.OpenJoinAsk(from, leader, demo, guid) end
UI._JoinAsk = function() return joinAsk end      -- (for tests)
-- /sb demo signup: the box with a made-up group of four (you, a Priest
-- whose role isn't known, a Rogue, a Paladin remembered as a tank) for a
-- five-player dungeon; Send only prints the whisper.
function UI.SignUpDemo()
    local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE") or {}
    local function M(name, file, role, src)
        return { name = name, class = names[file] or (file:sub(1, 1) .. file:sub(2):lower()), classFile = file, role = role, src = src }
    end
    local okC, myClass, myFile = pcall(UnitClass, "player")
    local mine
    for k, on in pairs(MS:MyRoles()) do if on then mine = (mine == nil) and k or false end end
    mine = mine or nil
    -- (your name as a real group has it: on WoW Forever, with your surname)
    local okN, myName = pcall(MS.UnitPlayerName, MS, "player")
    myName = okN and myName or "You"
    myFile = okC and myFile or "WARRIOR"
    local can = MS.ClassRoles(myFile)
    local myRole = (#can == 1 and can[1]) or mine
    local members = {
        { name = myName, class = okC and myClass or "Warrior", classFile = myFile, role = myRole,
          src = myRole and (#can == 1 and "class" or "mine") or nil, me = true },
        M("Lumina-Brightwater", "PRIEST"), M("Shadestep-Ravenshadow", "ROGUE", "DAMAGER", "class"),
        M("Aldric-Stonehelm", "PALADIN", "TANK", "remembered"),
    }
    local party = { n = #members, leader = true, canInvite = true, members = members }
    party.roles, party.unknown = MS.PartyCount(members)
    local g = { name = "Upper Blackrock Spire", open = { "TANK", "HEALER", "DAMAGER", "DAMAGER" } }
    if not UI.OpenSignUpBox("Chew", party, g) then return false end
    signUp.demo = true
    return true
end
UI._SignUpBox = function() return signUp end      -- (for tests)
MS.signUpBox = UI.OpenSignUpBox                    -- (Sign up in a group of your own opens it)
