local KEY = "VEXTRIAL-7F2A9"
local WORKER_URL = "https://" .. "broad-morning-f6cb.sodun235.workers.dev"

local ok, result = pcall(function()
    return game:HttpGet(WORKER_URL .. "/?key=" .. KEY)
end)

if not ok or not result then
    warn("[Vexoria] HTTP request failed:", tostring(result))
    return
end

local fn, err = loadstring(result)
if not fn then
    warn("[Vexoria] Worker returned non-Lua:", tostring(err))
    warn("[Vexoria] Response body:", result:sub(1, 300))
    return
end

fn()
