local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local LP = Players.LocalPlayer

local REMOTE_FILTER = ""
local COLORS = {
    {name = "kuning", rgb = Color3.fromRGB(255, 205, 0),  alias = {"yellow"}},
    {name = "merah",  rgb = Color3.fromRGB(225, 45, 45),  alias = {"red"}},
    {name = "biru",   rgb = Color3.fromRGB(45, 110, 225), alias = {"blue"}},
    {name = "ungu",   rgb = Color3.fromRGB(150, 70, 200), alias = {"purple"}},
    {name = "oranye", rgb = Color3.fromRGB(255, 140, 20), alias = {"orange", "jingga"}},
    {name = "hijau",  rgb = Color3.fromRGB(60, 185, 80),  alias = {"green"}},
}

local LANG = "en"
local I18N = {
    en = {
        opp = "profile %s (%d rounds)",
        wait = "WAITING FOR DICE...",
        seen = "colors detected: %d/%d",
        win = "WIN",
        lose = "LOSE",
        pick = "PICK: %s  (dice active)",
        acc = "actual accuracy %.0f%% across %d guesses",
        nodata = "no data yet (random)",
        pattern = "pattern + recent results, after %s",
        trend = "recent trend + overall",
        lock = "LOCK",
        locked = "LOCKED",
        colors = {
            kuning = "yellow",
            merah = "red",
            biru = "blue",
            ungu = "purple",
            oranye = "orange",
            hijau = "green"
        }
    }
}
local function T(key) return I18N.en[key] end
local function dn(colorName) return I18N.en.colors[colorName] or colorName end

local WEAK_ATTRIBUTION = true
local RELOAD_URL = ""
local MIN_SAMPLES = 1
local DEDUPE_SECONDS = 0.35

local S = {total = 0, counts = {}, since = {}, history = {}, streakName = nil, streak = 0, log = {}, showLog = false, lastKey = "", lastT = 0, trans = {}, prev = nil, inDice = false, colorsSeen = 0, recent = {}, servers = {}, roundGuess = nil, hits = 0, attempts = 0, sumP = 0, lastPred = nil, lastPredP = 0, hist = {}, remotes = {}, armHit = {}, armMiss = {}, shown = {}, opps = {}, opp = nil, oppUntil = 0, ui = {scale = 1, locked = false, x = nil, y = nil}}
for _, c in ipairs(COLORS) do S.counts[c.name] = 0; S.since[c.name] = nil end

local HttpService = game:GetService("HttpService")
local DATA_FILE = "SABDiceTracker_data.json"
local function saveData()
    if not writefile then return end
    pcall(function()
        writefile(DATA_FILE, HttpService:JSONEncode({
            total = S.total, counts = S.counts, since = S.since, trans = S.trans, prev = S.prev,
            recent = S.recent, servers = S.servers, streakName = S.streakName, streak = S.streak,
            hits = S.hits, attempts = S.attempts, sumP = S.sumP, hist = S.hist, remotes = S.remotes, armHit = S.armHit, armMiss = S.armMiss, opps = S.opps, ui = S.ui,
        }))
    end)
end
local function loadData()
    if not (isfile and readfile and isfile(DATA_FILE)) then return end
    pcall(function()
        local d = HttpService:JSONDecode(readfile(DATA_FILE))
        if type(d) ~= "table" then return end
        S.total = tonumber(d.total) or 0
        for name in pairs(S.counts) do S.counts[name] = tonumber(d.counts and d.counts[name]) or 0; S.since[name] = tonumber(d.since and d.since[name]) end
        if type(d.trans) == "table" then
            for a, row in pairs(d.trans) do
                if S.counts[a] ~= nil and type(row) == "table" then
                    S.trans[a] = {}
                    for b, n in pairs(row) do if S.counts[b] ~= nil then S.trans[a][b] = tonumber(n) or 0 end end
                end
            end
        end
        S.prev = (d.prev and S.counts[d.prev] ~= nil) and d.prev or nil
        S.streakName = (d.streakName and S.counts[d.streakName] ~= nil) and d.streakName or nil
        S.streak = tonumber(d.streak) or 0
        S.hits, S.attempts, S.sumP = tonumber(d.hits) or 0, tonumber(d.attempts) or 0, tonumber(d.sumP) or 0
        if type(d.hist) == "table" then for _, n in ipairs(d.hist) do if S.counts[n] ~= nil then S.hist[#S.hist + 1] = n end end end
        if type(d.remotes) == "table" then for k, v in pairs(d.remotes) do S.remotes[tostring(k)] = tonumber(v) or 0 end end
        if type(d.armHit) == "table" then for k, v in pairs(d.armHit) do if S.counts[k] ~= nil then S.armHit[k] = tonumber(v) or 0 end end end
        if type(d.armMiss) == "table" then for k, v in pairs(d.armMiss) do if S.counts[k] ~= nil then S.armMiss[k] = tonumber(v) or 0 end end end
        if type(d.opps) == "table" then
            for k, v in pairs(d.opps) do
                if type(v) == "table" then
                    local pr = {n = tostring(v.n or k), c = {}, t = {}, total = tonumber(v.total) or 0, ts = tonumber(v.ts) or 0,
                                last = (v.last and S.counts[v.last] ~= nil) and v.last or nil}
                    for cn, cnt in pairs(v.c or {}) do if S.counts[cn] ~= nil then pr.c[cn] = tonumber(cnt) or 0 end end
                    for a, row in pairs(v.t or {}) do
                        if S.counts[a] ~= nil and type(row) == "table" then
                            pr.t[a] = {}
                            for b, cnt in pairs(row) do if S.counts[b] ~= nil then pr.t[a][b] = tonumber(cnt) or 0 end end
                        end
                    end
                    S.opps[tostring(k)] = pr
                end
            end
        end
        if type(d.ui) == "table" then
            S.ui.scale = math.clamp(tonumber(d.ui.scale) or 1, 0.5, 2.5)
            S.ui.locked = d.ui.locked == true
            S.ui.x, S.ui.y = tonumber(d.ui.x), tonumber(d.ui.y)
        end
        if type(d.recent) == "table" then for _, n in ipairs(d.recent) do if S.counts[n] ~= nil then S.recent[#S.recent + 1] = n end end end
        if type(d.servers) == "table" then for k, v in pairs(d.servers) do S.servers[tostring(k)] = true end end
    end)
end
loadData()
S.servers[game.JobId ~= "" and game.JobId or "studio"] = true
local function serverCount() local n = 0; for _ in pairs(S.servers) do n += 1 end; return n end

local function nearestColorName(col)
    local best, bd = nil, math.huge
    for _, c in ipairs(COLORS) do
        local d = (col.R - c.rgb.R) ^ 2 + (col.G - c.rgb.G) ^ 2 + (col.B - c.rgb.B) ^ 2
        if d < bd then bd, best = d, c.name end
    end
    return best
end

local function wordFind(l, word)
    local init = 1
    while true do
        local a, b = l:find(word, init, true)
        if not a then return false end
        local before = a > 1 and l:sub(a - 1, a - 1) or ""
        local after = l:sub(b + 1, b + 1)
        if not before:match("%w") and not after:match("%w") then return true end
        init = b + 1
    end
end

local function detect(v, depth)
    depth = depth or 0
    if depth > 3 then return nil end
    local t = typeof(v)
    if t == "Color3" then return nearestColorName(v) end
    if t == "string" then
        local l = v:lower()
        for _, c in ipairs(COLORS) do
            if l:find(c.name, 1, true) then return c.name end
            for _, al in ipairs(c.alias or {}) do if l:find(al, 1, true) then return c.name end end
            local local_ = dn(c.name):lower()
            if local_ ~= c.name and wordFind(l, local_) then return c.name end
        end
    elseif t == "table" then
        for _, x in pairs(v) do local r = detect(x, depth + 1); if r then return r end end
    end
    return nil
end

local MIN_TRANS = 5
local DECAY = 0.85

local function updateProfile(plr, color)
    local key = tostring(plr.UserId)
    local pr = S.opps[key]
    if not pr then pr = {n = plr.Name, c = {}, t = {}, total = 0}; S.opps[key] = pr end
    pr.n, pr.ts = plr.Name, os.time()
    if pr.last then
        pr.t[pr.last] = pr.t[pr.last] or {}
        pr.t[pr.last][color] = (pr.t[pr.last][color] or 0) + 1
    end
    pr.last = color
    pr.c[color] = (pr.c[color] or 0) + 1
    pr.total += 1
    local n, oldK, oldT = 0, nil, math.huge
    for k, v in pairs(S.opps) do n += 1; if (v.ts or 0) < oldT then oldT, oldK = v.ts or 0, k end end
    if n > 150 and oldK then S.opps[oldK] = nil end
end

local function gauss()
    local u1, u2 = math.max(math.random(), 1e-9), math.random()
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end
local FAVORED = {oranye = true, biru = true, hijau = true}
local FAVOR_CHANCE = 0.7
local function pickRotating(P)
    local excl = {}
    for _, nm in ipairs(S.shown) do excl[nm] = true end
    local onlyFavored = math.random() < FAVOR_CHANCE
    local best, bestScore = nil, -math.huge
    for _, c in ipairs(COLORS) do
        local nm = c.name
        if not excl[nm] and (not onlyFavored or FAVORED[nm]) then
            local p = P and P[nm] or (1 / #COLORS)
            local a = 1 + 4 * p + (S.armHit[nm] or 0)
            local b = 1 + 4 * (1 - p) + (S.armMiss[nm] or 0)
            local mean = a / (a + b)
            local sd = math.sqrt(a * b / ((a + b) ^ 2 * (a + b + 1)))
            local theta = mean + sd * gauss()
            if theta > bestScore then bestScore, best = theta, nm end
        end
    end
    best = best or COLORS[math.random(#COLORS)].name
    table.insert(S.shown, best)
    while #S.shown > 2 do table.remove(S.shown, 1) end
    return best
end

local function computeGuess()
    if S.total < MIN_SAMPLES then
        S.randGuess = S.randGuess or pickRotating(nil)
        return S.randGuess, 100 / #COLORS, T("nodata")
    end
    if S.roundGuess then return S.roundGuess.name, S.roundGuess.pct, S.roundGuess.how end

    local n = #COLORS
    local rec, mk = {}, {}
    local recSum, w = 0, 1
    for _, c in ipairs(COLORS) do rec[c.name] = 0; mk[c.name] = 0 end
    for i = #S.recent, 1, -1 do rec[S.recent[i]] += w; recSum += w; w *= DECAY end
    local mkSum, t = 0, S.prev and S.trans[S.prev]
    if t then for name, cnt in pairs(t) do if mk[name] ~= nil then mk[name] = cnt; mkSum += cnt end end end
    local wm = 0.5 * mkSum / (mkSum + 10)
    local wr = 0.3
    local wg = 1 - wm - wr
    local P, maxP = {}, 0
    for _, c in ipairs(COLORS) do
        local nm = c.name
        local pg = (S.counts[nm] + 1) / (S.total + n)
        local pr = (rec[nm] + 0.5) / (recSum + 0.5 * n)
        local pm = (mk[nm] + 1) / (mkSum + n)
        P[nm] = wg * pg + wr * pr + wm * pm
        if P[nm] > maxP then maxP = P[nm] end
    end
    local oppRound
    if S.opp then
        local pr = S.opps[tostring(S.opp.id)]
        oppRound = pr
        if pr and pr.total >= 3 then
            local tr, trSum = pr.last and pr.t[pr.last], 0
            if tr then for _, v in pairs(tr) do trSum += v end end
            for _, c in ipairs(COLORS) do
                local nm = c.name
                local pf = ((pr.c[nm] or 0) + 1) / (pr.total + n)
                local pt = (tr and trSum >= 3) and (((tr[nm] or 0) + 1) / (trSum + n)) or pf
                P[nm] = 0.65 * (0.5 * pf + 0.5 * pt) + 0.35 * P[nm]
            end
        end
    end
    S.lastP = {}
    for k, v in pairs(P) do S.lastP[k] = v end
    local pick, top = nil, -1
    for _, c in ipairs(COLORS) do
        if P[c.name] > top then pick, top = c.name, P[c.name] end
    end

    local pct = P[pick] * 100
    if S.attempts >= 10 then
        local avgP = S.sumP / S.attempts
        local actual = S.hits / S.attempts
        local k = S.attempts / (S.attempts + 30)
        local ratio = 1 + k * (actual / math.max(avgP, 0.01) - 1)
        pct = math.clamp(pct * ratio, 1, 95)
    end
    S.roundGuess = {name = pick, pct = pct, how = S.opp and T("opp"):format(S.opp.name, oppRound and oppRound.total or 0) or (mkSum >= MIN_TRANS and T("pattern"):format(dn(S.prev)) or T("trend"))}
    S.lastPred, S.lastPredP = pick, P[pick]
    return S.roundGuess.name, S.roundGuess.pct, S.roundGuess.how
end
local function biasReport()
    local n = #COLORS
    if S.total < 30 then return ("Bias: data %d/30"):format(S.total), 0 end
    local e, chi, topName, topN = S.total / n, 0, nil, -1
    for _, c in ipairs(COLORS) do
        local o = S.counts[c.name]
        chi += (o - e) ^ 2 / e
        if o > topN then topName, topN = c.name, o end
    end
    if chi >= 15.09 then return ("Bias: ADA (99%%) %s %.0f%%"):format(topName, topN / S.total * 100), chi end
    if chi >= 11.07 then return ("Bias: kemungkinan (95%%) %s %.0f%%"):format(topName, topN / S.total * 100), chi end
    return "Bias: tidak ada (acak murni)", chi
end

local function rgbOf(name)
    for _, c in ipairs(COLORS) do if c.name == name then return c.rgb end end
    return Color3.fromRGB(60, 60, 70)
end

local BG_B64 = table.concat({
    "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",
})
local function b64decode(data)
    local fn = (crypt and crypt.base64decode) or (crypt and crypt.base64 and crypt.base64.decode) or base64_decode or base64decode
        or (syn and syn.crypt and syn.crypt.base64 and syn.crypt.base64.decode)
    if fn then local ok, r = pcall(fn, data); if ok and type(r) == "string" and #r > 100 then return r end end
    local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local map = {}
    for i = 1, 64 do map[chars:sub(i, i)] = i - 1 end
    local out, buf, bits = {}, 0, 0
    for i = 1, #data do
        local v = map[data:sub(i, i)]
        if v then
            buf = buf * 64 + v; bits += 6
            if bits >= 8 then
                bits -= 8
                local p2 = 2 ^ bits
                out[#out + 1] = string.char(math.floor(buf / p2) % 256)
                buf = buf % p2
            end
        end
    end
    return table.concat(out)
end
local function loadBackground()
    if not (writefile and getcustomasset) then return nil end
    local ok, asset = pcall(function()
        local path = "Vexoria_logo_v2.jpg"
        if not (isfile and isfile(path)) then writefile(path, b64decode(BG_B64)) end
        return getcustomasset(path)
    end)
    return ok and asset or nil
end

local parent = (gethui and gethui()) or game:GetService("CoreGui")
pcall(function() local old = parent:FindFirstChild("VexoriaDiceTrackerV1"); if old then old:Destroy() end end)
local gui = Instance.new("ScreenGui"); gui.Name = "VexoriaDiceTrackerV1"; gui.ResetOnSpawn = false; gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling; gui.Parent = parent

local BASE_W, BASE_H = 230, 236
local DARK = Color3.fromRGB(30, 30, 35)
local frame = Instance.new("Frame", gui)
frame.Size = UDim2.fromOffset(BASE_W, BASE_H)
frame.Position = (S.ui.x and S.ui.y) and UDim2.fromOffset(S.ui.x, S.ui.y) or UDim2.new(0, 12, 0.5, -86)
frame.BackgroundColor3 = DARK; frame.BackgroundTransparency = 0; frame.BorderSizePixel = 0
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local uiScale = Instance.new("UIScale", frame); uiScale.Scale = S.ui.scale

local header = Instance.new("Frame", frame)
header.Size = UDim2.new(1, 0, 0, 24); header.BackgroundColor3 = Color3.fromRGB(45, 45, 55); header.BorderSizePixel = 0
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 8)

local function saveUI()
    S.ui.x, S.ui.y = frame.AbsolutePosition.X, frame.AbsolutePosition.Y
    saveData()
end

local titleLbl = Instance.new("TextLabel", frame)
titleLbl.Size = UDim2.new(1, -52, 0, 18); titleLbl.Position = UDim2.fromOffset(26, 3); titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.GothamBlack; titleLbl.TextSize = 12; titleLbl.TextXAlignment = Enum.TextXAlignment.Center
titleLbl.Text = "Vexoria Dice Tracker V1"; titleLbl.TextColor3 = Color3.new(1, 1, 1); titleLbl.TextScaled = false
local dragLbl = Instance.new("TextLabel", frame)
dragLbl.Size = UDim2.new(1, -124, 0, 22); dragLbl.Position = UDim2.fromOffset(8, 26); dragLbl.BackgroundTransparency = 1
dragLbl.Font = Enum.Font.GothamBold; dragLbl.TextSize = 11; dragLbl.TextXAlignment = Enum.TextXAlignment.Left
dragLbl.Text = "x1.0"; dragLbl.TextColor3 = Color3.new(1, 1, 1)

local function mkBtn(text, w, xFromRight)
    local b = Instance.new("TextButton", frame)
    b.Size = UDim2.fromOffset(w, 22); b.Position = UDim2.new(1, -xFromRight, 0, 26)
    b.BackgroundColor3 = Color3.fromRGB(50, 50, 60); b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.GothamBold; b.TextSize = 11; b.Text = text; b.BorderSizePixel = 0; b.AutoButtonColor = true
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
    local st = Instance.new("UIStroke", b); st.Thickness = 1; st.Color = Color3.fromRGB(150, 140, 255); st.Transparency = 0.35
    return b
end
local plusBtn  = mkBtn("+", 26, 32)
local minusBtn = mkBtn("-", 26, 62)
local lockBtn  = mkBtn("LOCK", 52, 120)

local boxFrames = {}
do
    local W, GAP = 30, 6
    local startX = (BASE_W - (#COLORS * W + (#COLORS - 1) * GAP)) / 2
    for i, c in ipairs(COLORS) do
        local b = Instance.new("Frame", frame)
        b.Size = UDim2.fromOffset(W, 44); b.Position = UDim2.fromOffset(startX + (i - 1) * (W + GAP), 54)
        b.BackgroundColor3 = c.rgb; b.BorderSizePixel = 0
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
        local st = Instance.new("UIStroke", b); st.Thickness = 1; st.Color = Color3.fromRGB(255, 255, 255); st.Transparency = 0.5
        local lb = Instance.new("TextLabel", b)
        lb.Size = UDim2.fromScale(1, 1); lb.BackgroundTransparency = 1; lb.Font = Enum.Font.GothamBold
        lb.TextSize = 8; lb.TextWrapped = true; lb.Text = dn(c.name):upper(); lb.TextColor3 = Color3.new(1, 1, 1)
        boxFrames[i] = {frame = b, stroke = st, label = lb, color = c}
    end
end

local swatch = Instance.new("Frame", frame)
swatch.Size = UDim2.new(1, -16, 0, 88); swatch.Position = UDim2.fromOffset(8, 104)
swatch.BackgroundColor3 = Color3.fromRGB(0, 0, 0); swatch.BorderSizePixel = 0
Instance.new("UICorner", swatch).CornerRadius = UDim.new(0, 6)
local swatchStroke = Instance.new("UIStroke", swatch); swatchStroke.Thickness = 1.5; swatchStroke.Color = Color3.fromRGB(150, 140, 255); swatchStroke.Transparency = 0.25
local swatchLbl = Instance.new("TextLabel", swatch)
swatchLbl.Size = UDim2.fromScale(1, 1); swatchLbl.BackgroundTransparency = 1; swatchLbl.Font = Enum.Font.GothamBold
swatchLbl.TextSize = 11; swatchLbl.TextWrapped = true; swatchLbl.RichText = true; swatchLbl.Text = T("wait")
local rerollBtn = Instance.new("TextButton", swatch)
rerollBtn.Size = UDim2.fromScale(1, 1); rerollBtn.BackgroundTransparency = 1; rerollBtn.Text = ""; rerollBtn.ZIndex = 5

local function lum(c) return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B end

local choiceBtns = {}
for i = 1, 3 do
    local b = Instance.new("TextButton", frame)
    b.Size = UDim2.fromOffset(68, 32); b.Position = UDim2.fromOffset(8 + (i - 1) * 73, 198)
    b.BorderSizePixel = 0; b.Font = Enum.Font.GothamBold; b.TextSize = 10; b.Visible = false
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    local st = Instance.new("UIStroke", b); st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; st.Color = Color3.new(1, 1, 1)
    choiceBtns[i] = {btn = b, stroke = st}
end

local function render()
    local g, pct, how = computeGuess()
    local tint = g and S.inDice
    local base = tint and rgbOf(g) or DARK
    local txt = (tint and lum(base) > 0.55) and Color3.fromRGB(15, 15, 20) or Color3.fromRGB(245, 245, 250)

    frame.BackgroundColor3 = base
    header.BackgroundTransparency = tint and 1 or 0
    titleLbl.TextColor3 = txt
    dragLbl.TextColor3 = txt
    dragLbl.Text = ("x%.1f"):format(S.ui.scale)
    for _, bt in ipairs({plusBtn, minusBtn, lockBtn}) do
        bt.BackgroundColor3 = tint and base or Color3.fromRGB(50, 50, 60)
        bt.TextColor3 = tint and txt or Color3.new(1, 1, 1)
        local st = bt:FindFirstChildOfClass("UIStroke"); if st then st.Color = tint and txt or Color3.fromRGB(150, 140, 255) end
    end
    lockBtn.Text = S.ui.locked and T("locked") or T("lock")
    if S.ui.locked then lockBtn.BackgroundColor3 = Color3.fromRGB(170, 40, 40); lockBtn.TextColor3 = Color3.new(1, 1, 1) end
    local ranked = {}
    if S.lastP then
        for _, c in ipairs(COLORS) do ranked[#ranked + 1] = c end
        table.sort(ranked, function(a, b) return (S.lastP[a.name] or 0) > (S.lastP[b.name] or 0) end)
    end
    for i, cb in ipairs(choiceBtns) do
        local c = ranked[i]
        cb.btn.Visible = c ~= nil
        if c then
            cb.name = c.name
            cb.btn.BackgroundColor3 = c.rgb
            cb.btn.Text = ("%s\n%d%%"):format(dn(c.name):upper(), math.floor((S.lastP[c.name] or 0) * 100 + 0.5))
            cb.btn.TextColor3 = (lum(c.rgb) > 0.55) and Color3.fromRGB(15, 15, 20) or Color3.new(1, 1, 1)
            cb.stroke.Thickness = (c.name == g) and 3 or 0
        end
    end

    local top = {}
    if S.lastP then
        local rk = {}
        for _, c in ipairs(COLORS) do rk[#rk + 1] = {c.name, S.lastP[c.name] or 0} end
        table.sort(rk, function(a, b) return a[2] > b[2] end)
        top[rk[1][1]] = true; top[rk[2][1]] = true
    end
    for _, bx in ipairs(boxFrames) do
        local nmx = bx.color.name
        local fpct = S.total > 0 and (S.counts[nmx] / S.total * 100) or 0
        bx.label.Text = dn(nmx):upper() .. "\n" .. ("%d%%"):format(math.floor(fpct + 0.5))
        local col = tint and base or bx.color.rgb
        bx.frame.BackgroundColor3 = col
        bx.label.TextColor3 = (lum(col) > 0.55) and Color3.fromRGB(15, 15, 20) or Color3.new(1, 1, 1)
        bx.stroke.Color = tint and txt or Color3.new(1, 1, 1)
        bx.stroke.Thickness = top[nmx] and 3 or 1
        bx.stroke.Transparency = top[nmx] and 0 or 0.5
    end
    if tint then
        swatch.BackgroundColor3 = rgbOf(g)
        local accTxt = S.attempts > 0 and T("acc"):format(S.hits / S.attempts * 100, S.attempts) or ("(" .. how .. ")")
        local win = math.clamp(math.floor(pct + 0.5), 1, 99)
        swatchLbl.Text = ("<b><font size='19'>%s %d%%  |  %s %d%%</font></b>\n%s\n%s%s"):format(T("win"), win, T("lose"), 100 - win, T("pick"):format(dn(g):upper()), accTxt,
            S.opp and ("\nvs " .. T("opp"):format(S.opp.name, (S.opps[tostring(S.opp.id)] or {total = 0}).total)) or "")
        swatchLbl.TextColor3 = txt
        swatchStroke.Color = txt
    else
        swatch.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        swatchLbl.Text = T("wait") .. "\n<font size='10'>" .. T("seen"):format(S.colorsSeen or 0, #COLORS) .. "</font>"
        swatchLbl.TextColor3 = Color3.fromRGB(200, 200, 210)
        swatchStroke.Color = Color3.fromRGB(150, 140, 255)
    end
end

rerollBtn.Activated:Connect(function()
    if S.inDice then S.roundGuess, S.randGuess = nil, nil; render() end
end)

for _, cb in ipairs(choiceBtns) do
    cb.btn.Activated:Connect(function()
        local p = S.lastP and S.lastP[cb.name]
        if not p then return end
        S.roundGuess = {name = cb.name, pct = p * 100, how = "your pick"}
        S.lastPred, S.lastPredP = cb.name, p
        render()
    end)
end

lockBtn.Activated:Connect(function() S.ui.locked = not S.ui.locked; saveUI(); render() end)
local function setScale(v)
    S.ui.scale = math.clamp(math.floor(v * 10 + 0.5) / 10, 0.5, 2.5)
    uiScale.Scale = S.ui.scale
    saveUI(); render()
end
plusBtn.Activated:Connect(function() setScale(S.ui.scale + 0.1) end)
minusBtn.Activated:Connect(function() setScale(S.ui.scale - 0.1) end)

do
    local dragging, startPos, startFrame
    local function begin(i)
        if S.ui.locked then return end
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, startPos, startFrame = true, i.Position, frame.Position
        end
    end
    frame.InputBegan:Connect(begin)
    dragLbl.InputBegan:Connect(begin)
    titleLbl.InputBegan:Connect(begin)
    UIS.InputChanged:Connect(function(i)
        if dragging and not S.ui.locked and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - startPos
            frame.Position = UDim2.new(startFrame.X.Scale, startFrame.X.Offset + d.X, startFrame.Y.Scale, startFrame.Y.Offset + d.Y)
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
            dragging = false; saveUI()
        end
    end)
end

do
    local closeBtn = Instance.new("TextButton", frame)
    closeBtn.Size = UDim2.fromOffset(18, 18); closeBtn.Position = UDim2.new(1, -22, 0, 3)
    closeBtn.BackgroundColor3 = Color3.fromRGB(170, 40, 40); closeBtn.Text = "X"; closeBtn.TextColor3 = Color3.new(1, 1, 1)
    closeBtn.Font = Enum.Font.GothamBold; closeBtn.TextSize = 11
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 5)
    local logoBtn = Instance.new("ImageButton", gui)
    logoBtn.Size = UDim2.fromOffset(56, 56); logoBtn.Position = UDim2.new(0, 20, 0.5, 40)
    logoBtn.BackgroundColor3 = DARK; logoBtn.Visible = false
    Instance.new("UICorner", logoBtn).CornerRadius = UDim.new(1, 0)
    local asset = loadBackground()
    if asset then
        logoBtn.Image = asset
    else
        local lb = Instance.new("TextLabel", logoBtn)
        lb.Size = UDim2.fromScale(1, 1); lb.BackgroundTransparency = 1; lb.Text = "V"
        lb.TextColor3 = Color3.new(1, 1, 1); lb.Font = Enum.Font.GothamBold; lb.TextSize = 24
    end
    local drag, start, origin, moved
    logoBtn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            drag, moved, start, origin = input, false, input.Position, logoBtn.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End and drag == input then
                    drag = nil
                    if not moved then frame.Visible, logoBtn.Visible = true, false end
                end
            end)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if drag and (input.UserInputType == Enum.UserInputType.MouseMovement or input == drag) then
            local d = input.Position - start
            if d.Magnitude > 6 then moved = true end
            if moved then logoBtn.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y) end
        end
    end)
    closeBtn.Activated:Connect(function() frame.Visible, logoBtn.Visible = false, true end)
end

_G.SABDiceReset = function()
    S.total, S.streakName, S.streak, S.history, S.log, S.trans, S.prev, S.randGuess = 0, nil, 0, {}, {}, {}, nil, nil
    S.hits, S.attempts, S.sumP, S.lastPred, S.hist, S.remotes, S.recent, S.roundGuess = 0, 0, 0, nil, {}, {}, {}, nil
    S.armHit, S.armMiss, S.shown, S.randGuess, S.opps, S.opp = {}, {}, {}, nil, {}, nil
    S.servers = {[game.JobId ~= "" and game.JobId or "studio"] = true}
    for _, c in ipairs(COLORS) do S.counts[c.name] = 0; S.since[c.name] = nil end
    saveData(); render()
end

_G.SABDiceDump = function()
    local parts = {"== VEXORIA DICE TRACKER BETA V1 DUMP ==", ("lang=%s total=%d accuracy=%d/%d"):format(LANG, S.total, S.hits, S.attempts), "-- snapshot jendela dice --"}
    for _, x in ipairs(S.snaps or {}) do parts[#parts + 1] = x end
    parts[#parts + 1] = "-- remote masuk (terbaru di bawah) --"
    for _, x in ipairs(S.log) do parts[#parts + 1] = x end
    local text = table.concat(parts, "\n")
    if setclipboard then pcall(setclipboard, text) end
    return text
end
_G.SABDiceCopy = function()
    local parts = {("total=%d server=%d akurasi_tebakan=%d/%d"):format(S.total, serverCount(), S.hits, S.attempts)}
    for _, c in ipairs(COLORS) do parts[#parts + 1] = ("%s=%d"):format(c.name, S.counts[c.name]) end
    parts[#parts + 1] = (biasReport())
    local rs = {}
    for k, v in pairs(S.remotes) do rs[#rs + 1] = k .. "x" .. v end
    parts[#parts + 1] = "remote_pembawa_hasil: " .. (#rs > 0 and table.concat(rs, ",") or "-")
    parts[#parts + 1] = "urutan_hasil: " .. table.concat(S.hist, ",")
    local text = table.concat(parts, "\n")
    if setclipboard then pcall(setclipboard, text) end
    return text
end

local function record(name, remoteName, ref)
    local now = tick()
    local fromScreen = (remoteName == "layar")
    local win = (S.lastSrc ~= nil and S.lastSrc ~= fromScreen) and 2 or DEDUPE_SECONDS
    if name == S.lastKey and now - S.lastT < win then return end
    S.lastKey, S.lastT, S.lastSrc = name, now, fromScreen
    if S.prev then
        S.trans[S.prev] = S.trans[S.prev] or {}
        S.trans[S.prev][name] = (S.trans[S.prev][name] or 0) + 1
    end
    S.prev = name
    if S.lastPred then
        S.attempts += 1; S.sumP += S.lastPredP
        if S.lastPred == name then S.hits += 1; S.armHit[S.lastPred] = (S.armHit[S.lastPred] or 0) + 1
        else S.armMiss[S.lastPred] = (S.armMiss[S.lastPred] or 0) + 1 end
        S.lastPred = nil
    end
    local who
    if ref and ref ~= LP then who = ref
    elseif ref == nil and WEAK_ATTRIBUTION and S.opp and tick() <= S.oppUntil then who = Players:GetPlayerByUserId(S.opp.id) end
    if who then updateProfile(who, name) end
    S.total += 1
    S.randGuess, S.roundGuess = nil, nil
    S.recent[#S.recent + 1] = name
    S.hist[#S.hist + 1] = name
    if #S.hist > 500 then table.remove(S.hist, 1) end
    if remoteName then S.remotes[remoteName] = (S.remotes[remoteName] or 0) + 1 end
    if #S.recent > 30 then table.remove(S.recent, 1) end
    S.counts[name] += 1
    S.since[name] = S.total
    if S.streakName == name then S.streak += 1 else S.streakName, S.streak = name, 1 end
    saveData()
    render()
end

local function brief(v, depth)
    local t = typeof(v)
    if t == "string" then return '"' .. v:sub(1, 40) .. '"' end
    if t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
    if t == "Color3" then return ("rgb(%d,%d,%d)"):format(v.R * 255, v.G * 255, v.B * 255) end
    if t == "Instance" then return v.ClassName .. ":" .. v.Name end
    if t == "table" and depth < 2 then
        local out, n = {}, 0
        for k, x in pairs(v) do
            n += 1; if n > 8 then out[#out + 1] = "..."; break end
            out[#out + 1] = tostring(k) .. "=" .. brief(x, depth + 1)
        end
        return "{" .. table.concat(out, ",") .. "}"
    end
    return t
end
local function summarize(args)
    local out = {}
    for i, v in ipairs(args) do
        out[#out + 1] = brief(v, 0)
        if i >= 6 then break end
    end
    return table.concat(out, " | ")
end
local T0 = tick()

local function referencedPlayer(args)
    local byName = {}
    for _, p in ipairs(Players:GetPlayers()) do byName[p.Name:lower()] = p; byName[p.DisplayName:lower()] = p end
    local found = {}
    local function check(v, depth)
        local t = typeof(v)
        if t == "Instance" then
            if v:IsA("Player") then found[v] = true
            elseif v:IsA("Model") then local p = Players:GetPlayerFromCharacter(v); if p then found[p] = true end end
        elseif t == "number" and v > 1000 and v == math.floor(v) then
            local ok, p = pcall(Players.GetPlayerByUserId, Players, v); if ok and p then found[p] = true end
        elseif t == "string" and #v >= 3 and #v <= 30 then
            local p = byName[v:lower()]; if p then found[p] = true end
        elseif t == "table" and depth < 2 then
            for _, x in pairs(v) do check(x, depth + 1) end
        end
    end
    for _, v in ipairs(args) do check(v, 0) end
    local me
    for p in pairs(found) do if p ~= LP then return p else me = p end end
    return me
end

local hooked = setmetatable({}, {__mode = "k"})
local function hook(remote)
    if hooked[remote] or not (remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent")) then return end
    if REMOTE_FILTER ~= "" and remote.Name ~= REMOTE_FILTER then return end
    hooked[remote] = true
    remote.OnClientEvent:Connect(function(...)
        local args = {...}
        S.log[#S.log + 1] = ("%.1fs %s: %s"):format(tick() - T0, remote.Name, summarize(args))
        if #S.log > 120 then table.remove(S.log, 1) end
        local name = detect(args)
        if name then record(name, remote.Name, referencedPlayer(args)) elseif S.showLog then render() end
    end)
end

local RS = game:GetService("ReplicatedStorage")
for _, d in ipairs(RS:GetDescendants()) do hook(d) end
RS.DescendantAdded:Connect(hook)
for _, d in ipairs(workspace:GetDescendants()) do hook(d) end
workspace.DescendantAdded:Connect(hook)

local PG = LP:WaitForChild("PlayerGui")
local colorLabels = setmetatable({}, {__mode = "k"})
local function normText(t) return (tostring(t or ""):lower():gsub("[^%a]", "")) end
local EXACT = {}
for _, c in ipairs(COLORS) do
    EXACT[normText(c.name)] = c.name
    for _, al in ipairs(c.alias or {}) do local k = normText(al); if k ~= "" then EXACT[k] = c.name end end
    for _, lang in pairs(I18N) do local k = normText(lang.colors[c.name]); if k ~= "" and #k >= 3 then EXACT[k] = EXACT[k] or c.name end end
end
local function colorOfText(text)
    local clean = normText(text)
    if clean == "" then return nil end
    return EXACT[clean]
end

local boxCands = setmetatable({}, {__mode = "k"})
local function paletteMatch(col)
    local best, bd = nil, math.huge
    for _, c in ipairs(COLORS) do
        local d = math.sqrt((col.R - c.rgb.R) ^ 2 + (col.G - c.rgb.G) ^ 2 + (col.B - c.rgb.B) ^ 2)
        if d < bd then bd, best = d, c.name end
    end
    return (bd < 0.3) and best or nil
end
local function trackLabel(o)
    if o:IsDescendantOf(gui) then return end
    if (o:IsA("TextLabel") or o:IsA("TextButton")) and not o:GetAttribute("diceTracked") then
        o:SetAttribute("diceTracked", true)
        colorLabels[o] = colorOfText(o.Text)
        o:GetPropertyChangedSignal("Text"):Connect(function() colorLabels[o] = colorOfText(o.Text) end)
    end
    if (o:IsA("Frame") or o:IsA("TextButton") or o:IsA("ImageButton") or o:IsA("TextLabel")) and not o:GetAttribute("diceBox") then
        o:SetAttribute("diceBox", true)
        local function upd() boxCands[o] = (o.BackgroundTransparency < 0.5) and paletteMatch(o.BackgroundColor3) or nil end
        upd()
        o:GetPropertyChangedSignal("BackgroundColor3"):Connect(upd)
    end
end
local function shown(o, ignoreText)
    if not o.Parent or o.AbsoluteSize.X < 2 or o.AbsoluteSize.Y < 2 then return false end
    if not ignoreText and (o:IsA("TextLabel") or o:IsA("TextButton")) and o.TextTransparency >= 1 then return false end
    local x = o
    while x and x ~= PG do
        if x:IsA("GuiObject") then
            if not x.Visible then return false end
            if x:IsA("CanvasGroup") and x.GroupTransparency >= 1 then return false end
        end
        if x:IsA("ScreenGui") and not x.Enabled then return false end
        x = x.Parent
    end
    return x == PG
end
local function rowCount()
    local vis = {}
    for o, nm in pairs(boxCands) do
        if nm and o.Parent then
            local sz = o.AbsoluteSize
            if sz.X >= 24 and sz.X <= 220 and sz.Y >= 24 and sz.Y <= 220 and shown(o, true) then
                vis[#vis + 1] = {nm = nm, y = o.AbsolutePosition.Y, w = sz.X}
            end
        end
    end
    local best, bestY = 0, nil
    for _, a in ipairs(vis) do
        local names, n = {}, 0
        for _, b in ipairs(vis) do
            if math.abs(a.y - b.y) < 10 and math.abs(a.w - b.w) < 10 and not names[b.nm] then names[b.nm] = true; n += 1 end
        end
        if n > best then best, bestY = n, a.y end
    end
    return best, bestY
end
S.snaps = {}
local function snapshot(phase, root)
    if not root or not root.Parent then return end
    local texts, seenT = {}, {}
    for _, d in ipairs(root:GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and shown(d) and not seenT[d.Text] then
            seenT[d.Text] = true; texts[#texts + 1] = d.Text:gsub("[\r\n]+", " ")
        end
    end
    S.snaps[#S.snaps + 1] = ("[%.1fs] %s (%s): %s"):format(tick() - T0, phase, root.Name, table.concat(texts, " || "))
    if #S.snaps > 12 then table.remove(S.snaps, 1) end
end
local function trimName(t) local x = t:gsub("^[@%s]+", ""); x = x:gsub("%s+$", ""); return x end

local function findOpponent(root)
    if not root or not root.Parent then return nil end
    local byName = {}
    for _, p in ipairs(Players:GetPlayers()) do if p ~= LP then byName[p.Name:lower()] = p; byName[p.DisplayName:lower()] = p end end
    local hits, n = {}, 0
    for _, d in ipairs(root:GetDescendants()) do
        local p
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" then
            p = byName[trimName(d.Text):lower()]
        elseif d:IsA("ImageLabel") or d:IsA("ImageButton") then
            local img = tostring(d.Image)
            local id = tonumber(img:match("[?&]id=(%d+)") or img:match("users/(%d+)"))
            if id and id ~= LP.UserId then p = Players:GetPlayerByUserId(id) end
        end
        if p and not hits[p] and shown(d, true) then hits[p] = true; n += 1 end
    end
    if n == 1 then return next(hits) end
    return nil
end

local function readPicks(root, rowY)
    if not root or not root.Parent then return nil end
    local c = {}
    for o, nm in pairs(boxCands) do
        if nm and o.Parent and o:IsDescendantOf(root) then
            local sz, pos = o.AbsoluteSize, o.AbsolutePosition
            if sz.X >= 24 and sz.X <= 160 and sz.Y >= 24 and sz.Y <= 160 and math.abs(sz.X - sz.Y) <= sz.X * 0.5
                and (not rowY or pos.Y < rowY - 20) and shown(o, true) then
                local dup = false
                for _, q in ipairs(c) do if math.abs(q.x - pos.X) < 8 and math.abs(q.y - pos.Y) < 8 then dup = true; break end end
                if not dup then c[#c + 1] = {nm = nm, x = pos.X, y = pos.Y} end
            end
        end
    end
    if #c ~= 2 then return nil end
    table.sort(c, function(a, b) return a.x < b.x end)
    return c[1].nm, c[2].nm
end
local function scanAll() for _, d in ipairs(PG:GetDescendants()) do trackLabel(d) end end
scanAll()
PG.DescendantAdded:Connect(trackLabel)
task.spawn(function()
    local lastScan, lastRow, rowN, diceRoot, lastOpp = tick(), 0, 0, nil, 0
    local rowY, lastPick, lastPickSeen, pickSig, pickSince, pickDone = nil, 0, 0, nil, 0, false
    while gui.Parent do
        if tick() - lastScan > 2 then lastScan = tick(); pcall(scanAll) end
        local seen, count = {}, 0
        for o, nm in pairs(colorLabels) do
            if nm and not seen[nm] and shown(o) then seen[nm] = true; count += 1; diceRoot = o:FindFirstAncestorOfClass("ScreenGui") or diceRoot end
        end
        if tick() - lastRow > 0.3 then lastRow = tick(); local ok, n, y = pcall(rowCount); rowN = ok and n or 0; if ok and y then rowY = y end end
        local best = math.max(count, rowN)
        local active = best >= #COLORS
        local oppChanged = false
        if active then
            if tick() - lastOpp > 1.5 then
                lastOpp = tick()
                local ok, plr = pcall(findOpponent, diceRoot)
                if ok and plr and (not S.opp or S.opp.id ~= plr.UserId) then
                    S.opp = {id = plr.UserId, name = plr.Name}; S.roundGuess, S.randGuess = nil, nil; oppChanged = true
                end
            end
            S.oppUntil = tick() + 4
        elseif S.opp and tick() > S.oppUntil then
            S.opp = nil; S.roundGuess = nil; oppChanged = true
        end
        if oppChanged then render() end

        if diceRoot and tick() - lastPick > 0.2 then
            lastPick = tick()
            local ok, l, r = pcall(readPicks, diceRoot, rowY)
            if ok and l and r then
                lastPickSeen = tick()
                local sig = l .. ">" .. r
                if sig ~= pickSig then pickSig, pickSince, pickDone = sig, tick(), false
                elseif not pickDone and tick() - pickSince >= 0.25 then
                    pickDone = true
                    if l == r then
                        S.roundGuess, S.randGuess = nil, nil; render()
                    else
                        record(r, "layar", S.opp and Players:GetPlayerByUserId(S.opp.id) or nil)
                    end
                end
            elseif pickSig and tick() - lastPickSeen > 0.6 then
                pickSig, pickDone = nil, false
            end
        end
        if active ~= S.inDice or best ~= S.colorsSeen then
            if active and not S.inDice then S.roundGuess, S.randGuess = nil, nil; pickSig, pickDone = nil, false; pcall(snapshot, "MULAI", diceRoot) end
            if (not active) and S.inDice then
                local root = diceRoot
                task.delay(0.4, function() pcall(snapshot, "SELESAI+0.4s", root) end)
                task.delay(1.5, function() pcall(snapshot, "SELESAI+1.5s", root) end)
            end
            S.inDice, S.colorsSeen = active, best
            render()
        end
        task.wait(0.1)
    end
end)

if RELOAD_URL ~= "" and queue_on_teleport then
    pcall(queue_on_teleport, ('loadstring(game:HttpGet("%s"))()'):format(RELOAD_URL))
end

render()
print("[VEXORIA DICE TRACKER V1] aktif. Bahasa: " .. LANG)
