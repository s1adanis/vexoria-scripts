-- Vexoria Dice Tracker — key-gated loader
-- Replace the KEY below with whichever key you hand out.

local KEY = "VEXTRIAL-7F2A9"
local WORKER_URL = "https://broad-morning-f6cb.sodun235.workers.dev/"

local ok, result = pcall(function()
    return game:HttpGet(WORKER_URL .. "?key=" .. KEY)
end)

if not ok or not result or result:find("Invalid or missing key") then
    warn("[Vexoria] Key check failed. Check your key and try again.")
    return
end

loadstring(result)()
