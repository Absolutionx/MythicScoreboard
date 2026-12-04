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
    local n = { 0, 0, 0 }
    for _, m in ipairs(UI._medLayout or {}) do n[m.row] = n[m.row] + 1 end
    return n
end

-- /sb demo brd: sixteen bosses, many close together.
SlashCmdList.MYTHICSCOREBOARD("demo brd"); M.RunTimers(3)
local r = MS.displayRun
local deaths = 0
for _, p in pairs(r.players) do deaths = deaths + #p.deathEvents end
check("demo brd: a long Blackrock Depths", r.dungeonName == "Blackrock Depths" and #r.bosses == 16 and deaths == 18,
    #r.bosses .. " bosses, " .. deaths .. " deaths")
local n = rows()
check("crowded: the third row used", n[3] > 0, n[3])
local named = 0
for _, m in ipairs(UI._medLayout) do if not m.bare then named = named + 1 end end
check("crowded: spread out, every boss keeps its name", named == 16, named)
check("crowded: spread out (long trash drawn shorter)", UI.TL.Spread(r, UI.GetTimelineDuration(r), 1000) ~= nil)
check("crowded: the timeline and window taller", UI.frame.timelineContainer:GetHeight() == UI.TL_H + UI.TL.TALL_EXTRA
    and UI.frame:GetHeight() == UI.FRAME_H + UI.TL.TALL_EXTRA, UI.frame:GetHeight())
-- Nothing on the third row touches, and its stems clear the rows below.
local row3 = {}
for _, m in ipairs(UI._medLayout) do if m.row == 3 then row3[#row3 + 1] = m end end
table.sort(row3, function(a, b) return a.x1 < b.x1 end)
local touching = 0
for i = 2, #row3 do if row3[i].x1 < row3[i - 1].x2 + 10 then touching = touching + 1 end end
check("third row: nothing touches", touching == 0, touching)

-- Lines: straight up to their medallions; one passing another boss's name
-- is broken there, never drawn through it.
local bent = 0
for _, m in ipairs(UI._medLayout) do if math.abs(m.cx - m.mx) >= 1 then bent = bent + 1 end end
check("crowded: no line bent aside", bent == 0, bent)
local through, crossings = 0, 0
local TL = UI.TL
for _, m in ipairs(UI._medLayout) do
    for _, o in ipairs(UI._medLayout) do
        if o ~= m and o.l1 and not o.bare and TL.MED_ROWS[m.row] > TL.MED_ROWS[o.row]
                and m.cx > o.l1 - 4 and m.cx < o.l2 + 4 then crossings = crossings + 1 end
    end
end
for _, w in ipairs(M.allFrames) do
    if w._kind == "Texture" and w._shown ~= false and w._w == 1 and w._at and w._at[1] == "BOTTOMLEFT"
            and w._at[5] and w._at[4] and w._at[5] >= TL.TRACK_Y + TL.TRACK_H then
        local x, y1, y2 = w._at[4], w._at[5], w._at[5] + (w._h or 0)
        for _, o in ipairs(UI._medLayout) do
            local cy = TL.MED_ROWS[o.row]
            if o.l1 and not o.bare and x > o.l1 and x < o.l2 and y2 > cy - 12 and y1 < cy + 12 then through = through + 1 end
        end
    end
end
check("crowded: some lines pass behind a name (else this proves nothing)", crossings > 0, crossings)
check("crowded: no line drawn through a name", through == 0, through)

-- A usual run: two rows, the usual height.
SlashCmdList.MYTHICSCOREBOARD("demo"); M.RunTimers(3)
n = rows()
check("a usual run: no third row", n[3] == 0, n[3])
check("a usual run: to scale, not spread", UI.TL.Spread(MS.displayRun, UI.GetTimelineDuration(MS.displayRun), 1000) == nil)
-- Spread: the time at a place on the track and back again agree.
do
    local knots = UI.TL.Spread(r, 9090, 1000)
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
