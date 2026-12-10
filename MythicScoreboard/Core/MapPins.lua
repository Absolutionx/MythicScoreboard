local MS = _G["MythicScoreboard"]
local L = MS.L

-- ── Dungeon entrances on the world map (WoW Forever) ──────────────────────
-- Forever's world map is the old one, with no dungeon entrances on it. A
-- marker for each (ForeverData.ENTRANCES), on its zone's map and on the
-- continent's; wings that share an entrance share a marker. Hover one for
-- the dungeon and its levels.

local _fmt, _ins = string.format, table.insert

local function Levels(name, levels) return MS.DungeonLevels(name, levels) end   -- (MapSearch.lua)

-- Where a spot on a zone's map is on another map (the continent's), or nil.
local function OnMap(zone, x, y, mapID)
    if zone == mapID then return x, y end
    local C = rawget(_G, "C_Map")
    if not (C and C.GetMapRectOnMap) then return nil end
    local ok, minX, maxX, minY, maxY = pcall(C.GetMapRectOnMap, zone, mapID)
    if not (ok and minX and maxX and minY and maxY) or maxX <= minX or maxY <= minY then return nil end
    return minX + x * (maxX - minX), minY + y * (maxY - minY)
end

-- The markers for a map: { x, y, list of { name, lo, hi } }, one per spot.
function MS:EntrancePins(mapID)
    local pins, at = {}, {}
    if not MS:GetMapEntrances() then return pins end        -- (turned off in settings)
    for _, e in ipairs(MS.ForeverData and MS.ForeverData.ENTRANCES or {}) do
        local x, y = OnMap(e.map, e.x, e.y, mapID)
        if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            local spot = _fmt("%d:%.3f:%.3f", e.map, e.x, e.y)
            local pin = at[spot]
            if not pin then
                pin = { x = x, y = y, dungeons = {} }
                at[spot] = pin
                _ins(pins, pin)
            end
            local lo, hi = Levels(e[1], e.levels)
            _ins(pin.dungeons, { name = e[1], lo = lo, hi = hi, entrance = { map = e.map, x = e.x, y = e.y } })
            -- Wings that share it: the dungeon's own name ("Scarlet Monastery").
            local base = e[1]:match("^(.-):")
            if #pin.dungeons == 1 then pin.group = base
            elseif pin.group ~= base then pin.group = nil end
        end
    end
    -- Raids: their own markers (green), those known and those learned as
    -- you walked in (RaidRun.lua).
    -- A raid entered from inside a dungeon (Barrow Deeps, from Blackmaw Hold)
    -- goes with that dungeon's marker, said to be inside.
    local raids = MS.RaidEntrances and MS:RaidEntrances() or {}
    for _, e in ipairs(raids) do
        local x, y = OnMap(e.map, e.x, e.y, mapID)
        local spot = _fmt("raid:%s:%d:%.2f:%.2f", tostring(e.raid or e[1]), e.map, e.x, e.y)
        local host = e.inside and at[_fmt("%d:%.3f:%.3f", e.map, e.x, e.y)]
        if host then
            local def = MS.ForeverData.RAIDS and MS.ForeverData.RAIDS[e.raid or ""]
            _ins(host.dungeons, { name = e[1], size = def and def.size, inside = e.inside,
                                  entrance = { map = e.map, x = e.x, y = e.y } })
            host.group = nil
        elseif x and x >= 0 and x <= 1 and y >= 0 and y <= 1 and not at[spot] and not e.inside then
            local def = MS.ForeverData.RAIDS and MS.ForeverData.RAIDS[e.raid or ""]
            local pin = { x = x, y = y, raid = true,
                          dungeons = { { name = e[1], size = def and def.size, cave = e.cave, entrance = { map = e.map, x = e.x, y = e.y } } } }
            at[spot] = pin
            _ins(pins, pin)
        end
    end
    return pins
end

-- The marker's tooltip lines: { left, right } per dungeon.
function MS:EntrancePinLines(pin)
    local out = {}
    for _, d in ipairs(pin.dungeons) do
        local right = d.lo and _fmt(L["Levels %d-%d"], d.lo, d.hi) or d.size and _fmt(L["%d players"], d.size) or ""
        if d.inside then right = right .. ", " .. L["entrance inside"] end
        if d.cave then right = right .. ", " .. L["in a cave"] end
        _ins(out, { d.name, right })
    end
    return out
end

-- ── On the map ─────────────────────────────────────────────────────────────
-- Drawn on frames of our own laid over the map's canvas, the way other
-- guides draw theirs: nothing of ours goes into the map's own pin system.
-- (Adding a data provider and pins there writes into the map's own tables;
-- the map's quest markers then run "tainted" and the game blocks them in
-- combat: "tried to call the protected function SetPassThroughButtons".)

local SCALE_OUT, SCALE_IN = 1.0, 1.2      -- a marker's size, zoomed out and in

-- Which mouse buttons go through one of our frames to what's under it: the
-- game allows setting it only out of combat. In combat, left as it was.
function MS.SafePassThrough(frame, ...)
    local InCombat = rawget(_G, "InCombatLockdown")
    if InCombat and InCombat() then return end
    if frame and frame.SetPassThroughButtons then pcall(frame.SetPassThroughButtons, frame, ...) end
end

-- The game's dungeon icon, or the old texture without it.
function MS._EntranceIcon(icon)
    local CT = rawget(_G, "C_Texture")
    if icon.SetAtlas and CT and CT.GetAtlasInfo and CT.GetAtlasInfo("Dungeon") then
        icon:SetAtlas("Dungeon")
    else
        icon:SetTexture("Interface\\Minimap\\Dungeon")
    end
end

-- Over other addons' map markers: some put theirs at the highest frame
-- level there is (10000), so ours go one strata up from the map instead
-- (HIGH: DIALOG). The map still clips them to itself.
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG" }
local function Above(strata)
    for i, s in ipairs(STRATA) do
        if s == strata then return STRATA[math.min(i + 1, #STRATA)] end
    end
    return "DIALOG"
end

local function OnEnter(self)
    if not self.pin then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local lines = MS:EntrancePinLines(self.pin)
    for i, l in ipairs(lines) do
        if i == 1 then
            GameTooltip:SetText(l[1], 1, 0.82, 0)
            if l[2] ~= "" then GameTooltip:AddLine(l[2], 0.8, 0.8, 0.8) end
        else
            GameTooltip:AddDoubleLine(l[1], l[2], 1, 0.82, 0, 0.8, 0.8, 0.8)
        end
    end
    -- (a raid's: what it needs to enter, and whether you carry it)
    if self.pin.raid and MS.AddRaidAttunementLine then
        MS:AddRaidAttunementLine(MS:RaidKeyFor(self.pin.dungeons[1].name))
    end
    if MS.ToggleNavigation then
        GameTooltip:AddLine(L["Click: the way to the entrance (Shift-click the arrow to stop)"], 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

local layer, buttons, drawnSig = nil, {}, nil
local function Button(i)
    local b = buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, layer)
    b:SetSize(20, 20)
    b.Icon = b:CreateTexture(nil, "ARTWORK")
    b.Icon:SetAllPoints()
    MS._EntranceIcon(b.Icon)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self, button)
        if button == "LeftButton" and self.pin and MS.ToggleNavigation then
            local ok, err = pcall(MS.ToggleNavigation, MS, self.pin)
            if not ok then MS:ReportError("Arrow", err) end
        end
    end)
    buttons[i] = b
    return b
end

-- The markers for the map shown now: placed on the canvas, kept the same
-- size on screen as it zooms. Redrawn when the map, its zoom or its size
-- changes (looked at a few times a second while the map's open).
local function Layout(force)
    local map = rawget(_G, "WorldMapFrame")
    local canvas = map and map.GetCanvas and map:GetCanvas()
    if not canvas then return end
    local mapID = map:GetMapID()
    local cs = (map.GetCanvasScale and map:GetCanvasScale()) or 1
    local zoom = (map.GetCanvasZoomPercent and map:GetCanvasZoomPercent()) or 0
    local W, H = canvas:GetWidth() or 0, canvas:GetHeight() or 0
    local on = MS:GetSetting("mapEntrances") ~= false
    local doors = MS.RaidDoors and #MS:RaidDoors() or 0
    local sig = table.concat({ tostring(mapID), cs, zoom, W, H, tostring(on), doors }, "|")
    if sig == drawnSig and not force then return end
    drawnSig = sig
    local pins = (on and mapID and W > 0 and H > 0) and MS:EntrancePins(mapID) or {}
    layer:SetFrameStrata(Above(map.GetFrameStrata and map:GetFrameStrata() or "HIGH"))
    local s = (SCALE_OUT + (SCALE_IN - SCALE_OUT) * zoom) / (cs > 0 and cs or 1)
    local InCombat = rawget(_G, "InCombatLockdown")
    for i, pin in ipairs(pins) do
        local b = Button(i)
        b.pin = pin
        -- (a raid's: green)
        if b.Icon.SetDesaturated then b.Icon:SetDesaturated(pin.raid == true) end
        if pin.raid then b.Icon:SetVertexColor(0.35, 1, 0.35, 1) else b.Icon:SetVertexColor(1, 1, 1, 1) end
        b:SetScale(s)
        b:ClearAllPoints()
        b:SetPoint("CENTER", layer, "TOPLEFT", pin.x * W / s, -pin.y * H / s)
        -- (right-click still zooms the map out: let through, set out of combat)
        if not b.passSet and b.SetPassThroughButtons and not (InCombat and InCombat()) then
            b.passSet = pcall(b.SetPassThroughButtons, b, "RightButton")
        end
        b:Show()
    end
    for i = #pins + 1, #buttons do buttons[i]:Hide(); buttons[i].pin = nil end
end

-- The markers shown now (for the map search's pulse).
function MS:EntranceButtons()
    local out = {}
    for _, b in ipairs(buttons) do if b:IsShown() and b.pin then out[#out + 1] = b end end
    return out
end

local function AddLayer()
    if layer then return end
    local map = rawget(_G, "WorldMapFrame")
    local canvas = map and map.GetCanvas and map:GetCanvas()
    if not canvas then return end
    layer = CreateFrame("Frame", nil, canvas)
    layer:SetAllPoints(canvas)
    local wait = 0
    layer:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - (elapsed or 0)
        if wait > 0 then return end
        wait = 0.05
        local ok, err = pcall(Layout)
        if not ok then MS:ReportError("Map", err) end
    end)
    MS._entranceLayer = layer
    MS._EntranceLayout = Layout
end

-- Turned on or off in settings: the map open now redrawn.
MS:OnSettingChanged("mapEntrances", function()
    if layer then pcall(Layout, true) end
end)

-- After login, or once Blizzard's map loads if it loads later.
MS:On("PLAYER_LOGIN", function() pcall(AddLayer) end)
MS:On("ADDON_LOADED", function(_, name)
    if name == "Blizzard_WorldMap" then pcall(AddLayer) end
end)
