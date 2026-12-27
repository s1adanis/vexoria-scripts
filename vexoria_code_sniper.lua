-- Vexoria 3-Part Code Sniper (Max Speed + Reward Column Edition)
-- 1. Caches the code TextBox & Submit button to eliminate UI scan lag on arrival.
-- 2. Types all 3 parts instantly, triggers FocusLost (Enter) + instant Submit click on the 3rd part.
-- 3. Includes a draggable "Clear Sniper (0/3)" button and a separate "Redeemed Codes" column with "Clear All".

local Players = game:GetService("Players")
local VIM = game:GetService("VirtualInputManager")
local LP = Players.LocalPlayer

local REQUIRED_PARTS = 3
local COOLDOWN = 3          -- Seconds to prevent duplicate full-code submissions
local REWARD_WINDOW = 5     -- Seconds after submission to listen for reward confirmation text

local codeParts = {}
local lastFullCode = nil
local lastSubmitTime = 0

-- Cached UI targets for zero-delay typing & clicking
local cachedBox = nil
local cachedSubmitBtn = nil

-- State for tracking pending reward verification
local pendingRewardCode = nil
local pendingRewardTime = 0
local savedCodes = {}
local savedCodesSet = {}

local REWARD_KEYWORDS = {
    "redeemed", "reward", "success", "claimed", "received", "unlocked", "granted", "bonus", "added"
}
local FAILURE_KEYWORDS = {
    "invalid", "expired", "already", "error", "failed", "incorrect", "not found", "limit", "max"
}

-- Strips rich-text tags and extracts anything after "CODE:"
local function extractPart(raw)
    if not raw or raw == "" then return nil end
    local clean = raw:find("<", 1, true) and raw:gsub("<[^>]->", "") or raw
    return clean:match("[Cc][Oo][Dd][Ee]%s*:%s*([%w_%-]+)")
end

-- Finds and caches the code TextBox and Submit button inside PlayerGui
local function getRedeemUI(forceRefresh)
    if not forceRefresh and cachedBox and cachedBox.Parent and cachedSubmitBtn and cachedSubmitBtn.Parent then
        return cachedBox, cachedSubmitBtn
    end

    local gui = LP:FindFirstChild("PlayerGui")
    if not gui then return nil, nil end

    local box, submitBtn
    for _, d in ipairs(gui:GetDescendants()) do
        if not box and d:IsA("TextBox") then
            local ph = (d.PlaceholderText or ""):lower()
            local nm = d.Name:lower()
            if ph:find("code", 1, true) or nm:find("code", 1, true) then
                box = d
            end
        end
        if not submitBtn and d:IsA("TextButton") then
            local txt = (d.Text or ""):lower()
            local nm = d.Name:lower()
            if txt:find("submit", 1, true) or txt:find("redeem", 1, true)
                or nm:find("submit", 1, true) or nm:find("redeem", 1, true) then
                submitBtn = d
            end
        end
        if box and submitBtn then break end
    end

    if box and not submitBtn and box.Parent then
        for _, d in ipairs(box.Parent:GetDescendants()) do
            if d:IsA("TextButton") then
                submitBtn = d
                break
            end
        end
    end

    cachedBox = box
    cachedSubmitBtn = submitBtn
    return box, submitBtn
end

-- Instantaneous 0-delay typing and dual-trigger submission (Enter key + Button Click)
local function instantTypeAndSubmit(box, submitBtn, fullCode, isFinalPart)
    if box then
        if isFinalPart then
            pcall(function() box:CaptureFocus() end)
            box.Text = fullCode
            pcall(function() box:ReleaseFocus(true) end) -- Triggers FocusLost with enterPressed = true
        else
            box.Text = fullCode
        end
    end

    if isFinalPart and submitBtn then
        local pos = submitBtn.AbsolutePosition
        local size = submitBtn.AbsoluteSize
        local x, y = pos.X + size.X * 0.5, pos.Y + size.Y * 0.5
        VIM:SendMouseButtonEvent(x, y, 0, true, game, 0)
        VIM:SendMouseButtonEvent(x, y, 0, false, game, 0)
    end
end

-- Checks if an on-screen text string indicates a reward was granted
local function isRewardMessage(rawText)
    if not rawText or rawText == "" then return false end
    local clean = (rawText:find("<", 1, true) and rawText:gsub("<[^>]->", "") or rawText):lower()

    for _, badWord in ipairs(FAILURE_KEYWORDS) do
        if clean:find(badWord, 1, true) then
            return false
        end
    end

    for _, goodWord in ipairs(REWARD_KEYWORDS) do
        if clean:find(goodWord, 1, true) then
            return true
        end
    end

    if clean:match("%+%s*%d+") then
        return true
    end

    return false
end

-- Builds both GUIs:
-- 1. Top-center "Clear Sniper (0/3)" button
-- 2. Right-side "Redeemed Codes" column panel with a "Clear All" button
local function createSniperGUIs(playerGui)
    local existingMain = playerGui:FindFirstChild("VexoriaSniperUI")
    if existingMain then existingMain:Destroy() end

    local existingLog = playerGui:FindFirstChild("VexoriaRedeemedLogUI")
    if existingLog then existingLog:Destroy() end

    local mainGui = Instance.new("ScreenGui")
    mainGui.Name = "VexoriaSniperUI"
    mainGui.ResetOnSpawn = false
    mainGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local clearBtn = Instance.new("TextButton")
    clearBtn.Name = "ClearButton"
    clearBtn.Size = UDim2.new(0, 150, 0, 36)
    clearBtn.Position = UDim2.new(0.5, -75, 0.05, 0)
    clearBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
    clearBtn.BorderSizePixel = 0
    clearBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    clearBtn.Font = Enum.Font.GothamBold
    clearBtn.TextSize = 14
    clearBtn.Text = "Clear Sniper (0/3)"
    clearBtn.Active = true
    clearBtn.Draggable = true
    clearBtn.Parent = mainGui

    local mainCorner = Instance.new("UICorner")
    mainCorner.CornerRadius = UDim.new(0, 8)
    mainCorner.Parent = clearBtn

    local mainStroke = Instance.new("UIStroke")
    mainStroke.Color = Color3.fromRGB(220, 65, 65)
    mainStroke.Thickness = 1.5
    mainStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    mainStroke.Parent = clearBtn

    mainGui.Parent = playerGui

    local logGui = Instance.new("ScreenGui")
    logGui.Name = "VexoriaRedeemedLogUI"
    logGui.ResetOnSpawn = false
    logGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local panel = Instance.new("Frame")
    panel.Name = "RedeemedPanel"
    panel.Size = UDim2.new(0, 210, 0, 260)
    panel.Position = UDim2.new(1, -225, 0.3, 0)
    panel.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
    panel.BorderSizePixel = 0
    panel.Active = true
    panel.Draggable = true
    panel.Parent = logGui

    local panelCorner = Instance.new("UICorner")
    panelCorner.CornerRadius = UDim.new(0, 8)
    panelCorner.Parent = panel

    local panelStroke = Instance.new("UIStroke")
    panelStroke.Color = Color3.fromRGB(70, 195, 115)
    panelStroke.Thickness = 1.5
    panelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    panelStroke.Parent = panel

    local header = Instance.new("TextLabel")
    header.Name = "Header"
    header.Size = UDim2.new(1, -16, 0, 30)
    header.Position = UDim2.new(0, 8, 0, 6)
    header.BackgroundTransparency = 1
    header.TextColor3 = Color3.fromRGB(95, 230, 140)
    header.Font = Enum.Font.GothamBold
    header.TextSize = 14
    header.TextXAlignment = Enum.TextXAlignment.Left
    header.Text = "Redeemed Codes (0)"
    header.Parent = panel

    local scroll = Instance.new("ScrollingFrame")
    scroll.Name = "CodeList"
    scroll.Size = UDim2.new(1, -16, 1, -82)
    scroll.Position = UDim2.new(0, 8, 0, 38)
    scroll.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 4
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = panel

    local scrollCorner = Instance.new("UICorner")
    scrollCorner.CornerRadius = UDim.new(0, 6)
    scrollCorner.Parent = scroll

    local listLayout = Instance.new("UIListLayout")
    listLayout.SortOrder = Enum.SortOrder.LayoutOrder
    listLayout.Padding = UDim.new(0, 4)
    listLayout.Parent = scroll

    local listPadding = Instance.new("UIPadding")
    listPadding.PaddingTop = UDim.new(0, 6)
    listPadding.PaddingBottom = UDim.new(0, 6)
    listPadding.PaddingLeft = UDim.new(0, 6)
    listPadding.PaddingRight = UDim.new(0, 6)
    listPadding.Parent = scroll

    local clearAllBtn = Instance.new("TextButton")
    clearAllBtn.Name = "ClearAllButton"
    clearAllBtn.Size = UDim2.new(1, -16, 0, 30)
    clearAllBtn.Position = UDim2.new(0, 8, 1, -38)
    clearAllBtn.BackgroundColor3 = Color3.fromRGB(185, 50, 50)
    clearAllBtn.BorderSizePixel = 0
    clearAllBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    clearAllBtn.Font = Enum.Font.GothamBold
    clearAllBtn.TextSize = 13
    clearAllBtn.Text = "Clear All"
    clearAllBtn.Parent = panel

    local clearAllCorner = Instance.new("UICorner")
    clearAllCorner.CornerRadius = UDim.new(0, 6)
    clearAllCorner.Parent = clearAllBtn

    logGui.Parent = playerGui

    return mainGui, logGui, clearBtn, header, scroll, clearAllBtn
end

local gui = LP:WaitForChild("PlayerGui")
local mainGui, logGui, statusBtn, logHeader, logScroll, clearAllBtn = createSniperGUIs(gui)

-- Pre-cache the TextBox and Submit button at startup so zero search time is spent when a code drops
getRedeemUI(true)

local function updateSniperButtonLabel()
    if statusBtn and statusBtn.Parent then
        statusBtn.Text = string.format("Clear Sniper (%d/%d)", #codeParts, REQUIRED_PARTS)
    end
end

local function updateLogHeader()
    if logHeader and logHeader.Parent then
        logHeader.Text = string.format("Redeemed Codes (%d)", #savedCodes)
    end
end

local function addSavedCodeToColumn(code, rewardDetail)
    if savedCodesSet[code] then return end
    savedCodesSet[code] = true
    table.insert(savedCodes, code)
    updateLogHeader()

    local entry = Instance.new("TextLabel")
    entry.Name = "CodeEntry_" .. code
    entry.Size = UDim2.new(1, 0, 0, 26)
    entry.BackgroundColor3 = Color3.fromRGB(32, 34, 42)
    entry.BorderSizePixel = 0
    entry.TextColor3 = Color3.fromRGB(240, 240, 245)
    entry.Font = Enum.Font.GothamSemibold
    entry.TextSize = 12
    entry.TextXAlignment = Enum.TextXAlignment.Left
    entry.TextTruncate = Enum.TextTruncate.AtEnd
    entry.LayoutOrder = #savedCodes
    entry.Text = "  " .. code
    entry.Parent = logScroll

    local entryCorner = Instance.new("UICorner")
    entryCorner.CornerRadius = UDim.new(0, 4)
    entryCorner.Parent = entry

    print(string.format("[Vexoria Code Sniper] Verified reward & saved code: %s (Trigger: %s)", code, rewardDetail or "Reward detected"))
end

-- Clears the active sniper buffer and game TextBox
statusBtn.MouseButton1Click:Connect(function()
    codeParts = {}
    lastFullCode = nil
    lastSubmitTime = 0
    pendingRewardCode = nil

    local box = getRedeemUI(false)
    if box then
        box.Text = ""
    end

    statusBtn.Text = "Cleared! (0/3)"
    task.delay(0.8, updateSniperButtonLabel)
end)

-- Clears all saved codes from the Redeemed Codes column
clearAllBtn.MouseButton1Click:Connect(function()
    savedCodes = {}
    savedCodesSet = {}
    for _, child in ipairs(logScroll:GetChildren()) do
        if child:IsA("TextLabel") then
            child:Destroy()
        end
    end
    updateLogHeader()
end)

local function handleText(text)
    if not text or text == "" then return end

    local now = os.clock()

    -- 1. Check if we are waiting for a reward confirmation after submitting a code
    if pendingRewardCode then
        if (now - pendingRewardTime) <= REWARD_WINDOW then
            if isRewardMessage(text) then
                local verifiedCode = pendingRewardCode
                pendingRewardCode = nil
                addSavedCodeToColumn(verifiedCode, text:gsub("<[^>]->", ""))
            end
        else
            pendingRewardCode = nil
        end
    end

    -- 2. Extract incoming "CODE: ..." part
    local part = extractPart(text)
    if not part then return end

    -- Ignore duplicate re-renders of the exact same part or overflow past 3 parts
    if codeParts[#codeParts] == part or #codeParts >= REQUIRED_PARTS then return end

    table.insert(codeParts, part)
    local partCount = #codeParts
    local isFinal = (partCount >= REQUIRED_PARTS)
    local currentCombined = table.concat(codeParts, "")

    -- Grab cached UI references (instant lookup, zero tree scan)
    local box, submitBtn = getRedeemUI(false)

    -- Type immediately on the exact frame the text signal fires
    if isFinal then
        if currentCombined ~= lastFullCode or (now - lastSubmitTime) >= COOLDOWN then
            lastFullCode = currentCombined
            lastSubmitTime = now
            pendingRewardCode = currentCombined
            pendingRewardTime = now

            instantTypeAndSubmit(box, submitBtn, currentCombined, true)
            print("[Vexoria Code Sniper] MAX-SPEED submitted 3-part code: " .. currentCombined)
        else
            instantTypeAndSubmit(box, nil, currentCombined, false)
        end
    else
        instantTypeAndSubmit(box, nil, currentCombined, false)
    end

    -- Update UI counter & console after typing/submission so nothing delays execution
    updateSniperButtonLabel()
    print(string.format("[Vexoria Code Sniper] Part %d/%d: %s (Current: %s)", partCount, REQUIRED_PARTS, part, currentCombined))
end

-- Watch every current and future TextLabel/TextButton under PlayerGui
local function watch(obj)
    if obj:IsA("TextLabel") or obj:IsA("TextButton") then
        if obj:IsDescendantOf(mainGui) or obj:IsDescendantOf(logGui) then return end
        obj:GetPropertyChangedSignal("Text"):Connect(function()
            handleText(obj.Text)
        end)
        handleText(obj.Text)
    elseif obj:IsA("TextBox") and not cachedBox then
        local ph = (obj.PlaceholderText or ""):lower()
        local nm = obj.Name:lower()
        if ph:find("code", 1, true) or nm:find("code", 1, true) then
            cachedBox = obj
        end
    end
end

for _, d in ipairs(gui:GetDescendants()) do watch(d) end
gui.DescendantAdded:Connect(watch)

print("[Vexoria Code Sniper] Max-Speed mode active. UI targets cached.")
