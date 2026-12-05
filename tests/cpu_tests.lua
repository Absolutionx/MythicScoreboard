-- usage: lua5.1 cpu_tests.lua DIR TOC   (/sb cpu: which addon is busy when the group changes)
table.unpack = table.unpack or unpack
local M = dofile("wowmock.lua")
-- A profiler that says SlowFrames takes 3 ms a frame and MythicScoreboard 0.1.
local per = { SlowFrames = 3, MythicScoreboard = 0.1, Quiet = 0 }
C_AddOnProfiler = { GetAddOnMetric = function(name) return per[name] or 0 end }
Enum = Enum or {}
Enum.AddOnProfilerMetric = { LastTime = 1 }
C_AddOns = C_AddOns or {}
local list = { "MythicScoreboard", "SlowFrames", "Quiet" }
C_AddOns.GetNumAddOns = function() return #list end
C_AddOns.GetAddOnInfo = function(i) return list[i] end
C_AddOns.IsAddOnLoaded = function() return true end
local clock = 0
debugprofilestop = function() return clock end
M.LoadTOC(arg[1], arg[2])
local MS = rawget(_G, "MythicScoreboard")
local fails, passes = 0, 0
local function check(name, cond, detail)
    if cond then passes = passes + 1 else fails = fails + 1; io.stdout:write("FAIL ", name, "  ", tostring(detail or ""), "\n") end
end
M.Fire("ADDON_LOADED", "MythicScoreboard"); M.RunTimers(2)
local function said(pat) for i = #M.printed, 1, -1 do if M.printed[i]:find(pat) then return M.printed[i] end end end

-- Off: a group change measures nothing.
M.Fire("GROUP_ROSTER_UPDATE")
local f
for _, w in ipairs(M.allFrames) do if w._scripts and w._scripts.OnUpdate and w._parent == UIParent and w._shown == false then f = f or w end end
SlashCmdList.MYTHICSCOREBOARD("cpu")
check("on", said("CPU check on") ~= nil)
-- A group change: ten frames, one of them slow (80 ms).
M.Fire("GROUP_ROSTER_UPDATE")
local cf
for _, w in ipairs(M.allFrames) do if w._scripts and w._scripts.OnUpdate and w._parent == UIParent and w._shown ~= false and w ~= f then cf = w end end
M.Fire("UNIT_NAME_UPDATE", "raid3")
for i = 1, 10 do
    clock = clock + (i == 4 and 80 or 16)
    if i == 10 then M.now = M.now + 2.1 end
    for _, w in ipairs(M.allFrames) do
        if w._scripts and w._scripts.OnUpdate and w._parent == UIParent and w._shown ~= false then pcall(w._scripts.OnUpdate, w, 0.016) end
    end
end
local head = said("Group change: slowest frame")
check("a report", head ~= nil, head)
check("the slowest frame", head and head:find("80 ms", 1, true), head)
local top = said("SlowFrames:")
check("the busiest addon named, with its time", top and top:find("30.0 ms", 1, true), top)
check("an addon taking nothing isn't listed", not said("Quiet:"))
check("the check's own time said, not counted", said("this check itself") ~= nil)
check("ours by event", said("MythicScoreboard by event") ~= nil and said("times%)") ~= nil)
SlashCmdList.MYTHICSCOREBOARD("cpu")
check("off", said("CPU check off") ~= nil and MS._eventTimer == nil)

-- /sb cpu 30: a timed look, anywhere, per second.
SlashCmdList.MYTHICSCOREBOARD("cpu 30")
check("timed: started", said("Measuring for 30 s") ~= nil)
for i = 1, 20 do
    clock = clock + 16
    if i == 20 then M.now = M.now + 31 end
    for _, w in ipairs(M.allFrames) do
        if w._scripts and w._scripts.OnUpdate and w._parent == UIParent and w._shown ~= false then pcall(w._scripts.OnUpdate, w, 0.016) end
    end
end
local timed = said("Out in the world, 30 s:")
check("timed: a report, where you were", timed ~= nil, timed)
check("timed: per second", said("SlowFrames: 2.00 ms a second") ~= nil, said("SlowFrames:"))
check("timed: ours otherwise (frame updates, timers)", said("otherwise %(frame updates") ~= nil)
check("timed: the event timer left off after", MS._eventTimer == nil)

-- Without the profiler and script profiling off: how to turn it on.
C_AddOnProfiler = nil
GetCVar = function() return "0" end
SlashCmdList.MYTHICSCOREBOARD("cpu")
check("no profiler: how to turn script profiling on", said("scriptProfile 1") ~= nil)

io.stdout:write(("cpu_tests: %d passed, %d failed\n"):format(passes, fails))
os.exit(fails == 0 and 0 or 1)
