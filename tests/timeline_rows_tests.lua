-- usage: lua5.1 timeline_rows_tests.lua DIR TOC   (a crowded run's third row of medallions)
table.unpack = table.unpack or unpack
local M = dofile("wowmock.lua")
M.LoadTOC(arg[1], arg[2])
local MS = rawget(_G, "MythicScoreboard")
local fails, passes = 0, 0
local function check(name, cond, detail)
    if cond then passes = passes + 1 else fails = fails + 1; io.stdout:write("FAIL ", name, "  ", tostring(detail or ""), "\n") end
end
if MS.FLAVOR ~= "forever" then io.stdout:write("retail: 0 passed, 0 failed (WoW Forever only)\n"); os.exit(0) end
M.Fire("ADDON_LOADED", "MythicScoreboard"); M.Fire("PLAYER_LOGIN"); M.RunTimers(2)
local UI = MS.UI
local function rows()
    local n = { 0, 0, 0, 0 }
    for _, m in ipairs(UI._medLayout or {}) do n[m.row] = n[m.row] + 1 end
    return n
end

-- /sb demo brd: sixteen bosses, many close together.
SlashCmdList.MYTHICSCOREBOARD("demo brd"); M.RunTimers(3)
local r = MS.displayRun
local deaths = 0
for _, p in pairs(r.players) do deaths = deaths + #p.deathEvents end
check("demo brd: a long Blackrock Depths, every boss", r.dungeonName == "Blackrock Depths" and #r.bosses == 19 and deaths == 18,
    #r.bosses .. " bosses, " .. deaths .. " deaths")
local n = rows()
check("crowded: the rows above the second used", n[3] > 0 and n[4] > 0, n[3] .. "/" .. n[4])
local named = 0
for _, m in ipairs(UI._medLayout) do if not m.bare then named = named + 1 end end
check("crowded: spread out, nearly every boss keeps its name", named >= 17, named)
check("crowded: spread out (long trash drawn shorter)", UI.TL.Spread(r, UI.GetTimelineDuration(r), 1000) ~= nil)
check("crowded: the timeline and window taller, a row's worth for each row added",
    UI.frame.timelineContainer:GetHeight() == UI.TL_H + 2 * UI.TL.TALL_EXTRA
    and UI.frame:GetHeight() == UI.FRAME_H + 2 * UI.TL.TALL_EXTRA, UI.frame:GetHeight())
-- Nothing on the third row touches, and its stems clear the rows below.
local row3 = {}
for _, m in ipairs(UI._medLayout) do if m.row == 3 then row3[#row3 + 1] = m end end
table.sort(row3, function(a, b) return a.x1 < b.x1 end)
local touching = 0
for i = 2, #row3 do if row3[i].x1 < row3[i - 1].x2 + 10 then touching = touching + 1 end end
check("third row: nothing touches", touching == 0, touching)

-- Lines never cross a name; a crowded run's names are on one line (when
-- each was killed: in its tooltip).
local through = 0
local TL = UI.TL
for _, w in ipairs(M.allFrames) do
    if w._kind == "Texture" and w._shown ~= false and w._w == 1 and w._at and w._at[1] == "BOTTOMLEFT"
            and w._at[5] and w._at[4] and w._at[5] >= TL.TRACK_Y + TL.TRACK_H then
        local x, y1, y2 = w._at[4], w._at[5], w._at[5] + (w._h or 0)
        for _, o in ipairs(UI._medLayout) do
            local cy = TL.MED_ROWS[o.row]
            if o.l1 and not o.bare and x > o.l1 and x < o.l2 and y2 > cy - 8 and y1 < cy + 8 then through = through + 1 end
        end
    end
end
check("crowded: no line drawn through a name", through == 0, through)
local twoLine = 0
for _, m in ipairs(UI._medLayout) do if m.sub and m.sub ~= "" then twoLine = twoLine + 1 end end
check("crowded: names on one line, no 'Killed at' under them", twoLine == 0, twoLine)

-- Hovering a medallion: its line and its fight on the bar lit up.
do
    local boss = r.bosses[8]
    local Light = UI._lightStem and UI._lightStem[boss]
    check("hover: a light-up for each boss", Light ~= nil)
    if Light then
        local before = {}
        for _, w in ipairs(M.allFrames) do if w._kind == "Texture" and w._color then before[w] = w._color[4] end end
        Light(true)
        local brighter = 0
        for w, a in pairs(before) do if w._color and w._color[4] > a then brighter = brighter + 1 end end
        check("hover: its line and fight lit", brighter >= 2, brighter)
        Light(false)
        local back = 0
        for w, a in pairs(before) do if w._color and w._color[4] == a then back = back + 1 end end
        check("hover off: back as it was", back == (function() local n = 0 for _ in pairs(before) do n = n + 1 end return n end)())
    end
end

-- A usual run: two rows, the usual height.
SlashCmdList.MYTHICSCOREBOARD("demo"); M.RunTimers(3)
n = rows()
check("a usual run: no third row", n[3] == 0, n[3])
check("a usual run: to scale, not spread", UI.TL.Spread(MS.displayRun, UI.GetTimelineDuration(MS.displayRun), 1000) == nil)
-- Spread: the time at a place on the track and back again agree.
do
    -- (sixteen of its bosses: room enough to spare that long stretches get shorter)
    local knots = UI.TL.Spread({ bosses = { unpack(r.bosses, 1, 16) } }, 9090, 1000)
    local function Pos(t)
        for i = 2, #knots do
            local a, b = knots[i - 1], knots[i]
            if t <= b.t then return a.u + (b.u - a.u) * (t - a.t) / (b.t - a.t) end
        end
    end
    local ok = knots[1].u == 0 and math.abs(knots[#knots].u - 1000) < 0.01
    for i = 2, #knots do if knots[i].u < knots[i - 1].u or knots[i].t <= knots[i - 1].t then ok = false end end
    check("spread: in order, from the start of the track to its end", ok)
    check("spread: some stretches marked shorter than they were", (function()
        for _, k in ipairs(knots) do if k.squeezed then return true end end end)())
    check("spread: a boss's fight still where it was in time", Pos(r.bosses[8].killTime) > Pos(r.bosses[7].killTime))
end
check("a usual run: the usual height again", UI.frame.timelineContainer:GetHeight() == UI.TL_H
    and UI.frame:GetHeight() == UI.FRAME_H, UI.frame:GetHeight())

local function errorsPrinted() for _, p in ipairs(M.printed) do if p:find("rror") then return p end end end
check("no errors", not errorsPrinted(), errorsPrinted())
io.stdout:write(("%s: %d passed, %d failed\n"):format(MS.FLAVOR, passes, fails))
os.exit(fails == 0 and 0 or 1)
