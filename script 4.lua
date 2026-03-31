local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local LocalPlayer = Players.LocalPlayer

-- SETTINGS
local espEnabled = false
local tpAuraEnabled = false
local speedEnabled = false
local speedValue = 50
local noclipEnabled = false
local infJumpEnabled = false
local shiftLockUIEnabled = false

-- FEATURE FLAGS
local moneyFarmEnabled = false
local noclipBeforeFarm = false -- tracks if noclip was already on before farm enabled it

local highlights = {}

-- TP AURA GLOBALS
local auraTarget = nil
local auraSkipList = {}

-- TRIGGERBOT GLOBALS (built into TP Aura)
local triggerFailCount = 0
local lastTriggerTime = 0
local TRIGGER_COOLDOWN = 1.1
local hitAttempts = 0

-- MONEY FARM POSITIONS
local FARM_FREEZE_POS = Vector3.new(315.5, 269.0, 193.2)
local FARM_OFF_POS    = Vector3.new(310.9, 290.0, 190.3)

-- SHIFT LOCK GLOBALS
local shiftLockActive = false
local movingMode = false
local isHolding = false
local holdStartTime = 0
local DEFAULT_SL_POS = UDim2.new(0.85, 0, 0.7, 0)

-- Logic Functions
local function getPlayerFromCharacter(character)
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character == character then return player end
    end
    return nil
end

local function hasGlove(character)
    if not character then return false end
    for _, v in ipairs(character:GetChildren()) do
        if v:IsA("Tool") then return true end
    end
    return false
end

local function hasGloveInBackpack(player)
    if not player then return false end
    local backpack = player:FindFirstChild("Backpack")
    if not backpack then return false end
    for _, v in ipairs(backpack:GetChildren()) do
        if v:IsA("Tool") then return true end
    end
    return false
end

local function isSeeker(character)
    if not character then return false end
    local player = getPlayerFromCharacter(character)
    if not player then return false end
    return hasGlove(character) or hasGloveInBackpack(player)
end

local function localPlayerHasGlove()
    return hasGlove(LocalPlayer.Character) or hasGloveInBackpack(LocalPlayer)
end

local function autoEquipGlove()
    local char = LocalPlayer.Character
    if not char then return end
    if hasGlove(char) then return end
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not backpack then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    for _, v in ipairs(backpack:GetChildren()) do
        if v:IsA("Tool") then
            pcall(function() hum:EquipTool(v) end)
            break
        end
    end
end

local function getHiders()
    local hiders = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer then continue end
        local char = player.Character
        if not char then continue end
        if not char:FindFirstChild("HumanoidRootPart") then continue end
        if not isSeeker(char) then
            table.insert(hiders, player)
        end
    end
    return hiders
end

local function getNextHider(skipList)
    local hiders = getHiders()
    for _, player in ipairs(hiders) do
        if not skipList[player] then
            return player
        end
    end
    for k in pairs(skipList) do skipList[k] = nil end
    for _, player in ipairs(hiders) do
        return player
    end
    return nil
end

local function applyHighlight(character, color)
    if highlights[character] then highlights[character]:Destroy() end
    local hl = Instance.new("Highlight")
    hl.FillColor = color
    hl.OutlineColor = color
    hl.FillTransparency = 0.5
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Adornee = character
    hl.Parent = character
    highlights[character] = hl
end

local function processCharacter(character)
    local player = getPlayerFromCharacter(character)
    if not player or player == LocalPlayer then return end
    if espEnabled then
        if isSeeker(character) then
            applyHighlight(character, Color3.fromRGB(255, 50, 50))
        else
            applyHighlight(character, Color3.fromRGB(50, 150, 255))
        end
    elseif highlights[character] then
        highlights[character]:Destroy()
        highlights[character] = nil
    end
end

local function tryTrigger(target, skipList, getHits, setHits, getLastT, setLastT, onSkip)
    if not target or not target.Character then return end
    local now = tick()
    if now - getLastT() < TRIGGER_COOLDOWN then return end

    local myChar = LocalPlayer.Character
    if not myChar then return end
    local myRoot = myChar:FindFirstChild("HumanoidRootPart")
    if not myRoot then return end
    local targetRoot = target.Character:FindFirstChild("HumanoidRootPart")
    if not targetRoot then return end

    local dist = (myRoot.Position - targetRoot.Position).Magnitude
    if dist > 6 then return end

    setLastT(now)
    setHits(getHits() + 1)

    autoEquipGlove()
    local tool = myChar:FindFirstChildOfClass("Tool")
    if tool then
        pcall(function() tool:Activate() end)
        for _, v in ipairs(tool:GetDescendants()) do
            if v:IsA("RemoteEvent") then
                pcall(function() v:FireServer(targetRoot.CFrame.Position) end)
            end
        end
    end

    if getHits() >= 3 then
        setHits(0)
        skipList[target] = true
        onSkip()
    end
end

local function tryTriggerBot()
    tryTrigger(
        auraTarget, auraSkipList,
        function() return hitAttempts end,
        function(v) hitAttempts = v end,
        function() return lastTriggerTime end,
        function(v) lastTriggerTime = v end,
        function() auraTarget = nil end
    )
end

-- MISC FEATURES
RunService.Stepped:Connect(function()
    -- Noclip (manual toggle OR farm-forced)
    if noclipEnabled and LocalPlayer.Character then
        for _, part in pairs(LocalPlayer.Character:GetDescendants()) do
            if part:IsA("BasePart") then part.CanCollide = false end
        end
    end

    -- MONEY FARM: hard-freeze at fixed position every step
    if moneyFarmEnabled and LocalPlayer.Character then
        local root = LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        local hum  = LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if root and hum then
            root.CFrame = CFrame.new(FARM_FREEZE_POS)
            root.Velocity = Vector3.new(0, 0, 0)
            root.RotVelocity = Vector3.new(0, 0, 0)
            hum.PlatformStand = true
        end
    end
end)

RunService.Heartbeat:Connect(function()
    -- Speed
    if speedEnabled and LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Humanoid") then
        LocalPlayer.Character.Humanoid.WalkSpeed = speedValue
    elseif not speedEnabled and LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Humanoid") then
        LocalPlayer.Character.Humanoid.WalkSpeed = 16
    end

    -- ESP
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character then processCharacter(p.Character) end
    end

    -- TP AURA (with built-in triggerbot)
    if tpAuraEnabled then
        if not localPlayerHasGlove() then
            auraTarget = nil
            return
        end
        autoEquipGlove()

        local myChar = LocalPlayer.Character
        if not myChar then return end
        local myRoot = myChar:FindFirstChild("HumanoidRootPart")
        if not myRoot then return end

        if auraTarget then
            local targetChar = auraTarget.Character
            if not targetChar
                or not targetChar:FindFirstChild("HumanoidRootPart")
                or isSeeker(targetChar)
                or not auraTarget.Parent then
                auraSkipList[auraTarget] = true
                auraTarget = nil
                hitAttempts = 0
            end
        end

        if not auraTarget then
            auraTarget = getNextHider(auraSkipList)
            hitAttempts = 0
        end

        if auraTarget and auraTarget.Character then
            local targetRoot = auraTarget.Character:FindFirstChild("HumanoidRootPart")
            if targetRoot then
                myRoot.CFrame = targetRoot.CFrame * CFrame.new(0, 0, 2)
                tryTriggerBot()
            end
        end
    else
        auraTarget = nil
        hitAttempts = 0
        triggerFailCount = 0
    end
end)

UserInputService.JumpRequest:Connect(function()
    if infJumpEnabled and LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid") then
        LocalPlayer.Character:FindFirstChildOfClass("Humanoid"):ChangeState(Enum.HumanoidStateType.Jumping)
    end
end)

-- GUI Setup
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "GeminiGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
pcall(function() screenGui.Parent = game:GetService("CoreGui") end)
if not screenGui.Parent then screenGui.Parent = LocalPlayer.PlayerGui end

-- SHIFT LOCK BUTTON
local slButton = Instance.new("TextButton")
slButton.Size = UDim2.new(0, 65, 0, 65)
slButton.Position = DEFAULT_SL_POS
slButton.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
slButton.BackgroundTransparency = 0.85
slButton.BorderSizePixel = 0
slButton.Text = ""
slButton.Visible = false
slButton.ZIndex = 10
slButton.Parent = screenGui
Instance.new("UICorner", slButton).CornerRadius = UDim.new(1, 0)

local outline = Instance.new("UIStroke")
outline.Thickness = 1.2
outline.Color = Color3.fromRGB(255, 255, 255)
outline.Transparency = 0.3
outline.Parent = slButton

local innerCircle = Instance.new("Frame")
innerCircle.Size = UDim2.new(0, 50, 0, 50)
innerCircle.Position = UDim2.new(0.5, -25, 0.5, -25)
innerCircle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
innerCircle.BackgroundTransparency = 0.5
innerCircle.ZIndex = 11
innerCircle.Parent = slButton
Instance.new("UICorner", innerCircle).CornerRadius = UDim.new(1, 0)

local progressFill = Instance.new("Frame")
progressFill.Size = UDim2.new(0, 0, 0, 0)
progressFill.Position = UDim2.new(0.5, 0, 0.5, 0)
progressFill.BackgroundColor3 = Color3.fromRGB(0, 255, 127)
progressFill.BackgroundTransparency = 0.4
progressFill.ZIndex = 12
progressFill.Parent = slButton
Instance.new("UICorner", progressFill).CornerRadius = UDim.new(1, 0)

local currentTween
slButton.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        isHolding = true
        holdStartTime = tick()
        if not movingMode then
            progressFill.Size = UDim2.new(0,0,0,0)
            progressFill.Position = UDim2.new(0.5,0,0.5,0)
            currentTween = TweenService:Create(progressFill, TweenInfo.new(2, Enum.EasingStyle.Linear), {
                Size = UDim2.new(1, 0, 1, 0),
                Position = UDim2.new(0, 0, 0, 0)
            })
        else
            progressFill.Size = UDim2.new(1,0,1,0)
            progressFill.Position = UDim2.new(0,0,0,0)
            currentTween = TweenService:Create(progressFill, TweenInfo.new(2, Enum.EasingStyle.Linear), {
                Size = UDim2.new(0, 0, 0, 0),
                Position = UDim2.new(0.5, 0, 0.5, 0)
            })
        end
        currentTween:Play()
        task.delay(2, function()
            if isHolding then
                movingMode = not movingMode
                progressFill.BackgroundTransparency = movingMode and 0.1 or 0.4
            end
        end)
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        if not isHolding then return end
        local heldTime = tick() - holdStartTime
        isHolding = false
        if currentTween then currentTween:Cancel() end
        if heldTime < 2 then
            TweenService:Create(progressFill, TweenInfo.new(0.2), {Size = UDim2.new(0, 0, 0, 0), Position = UDim2.new(0.5, 0, 0.5, 0)}):Play()
            if heldTime < 0.4 and not movingMode then
                shiftLockActive = not shiftLockActive
                innerCircle.BackgroundColor3 = shiftLockActive and Color3.fromRGB(0, 150, 255) or Color3.fromRGB(255, 255, 255)
            end
        end
    end
end)

RunService.RenderStepped:Connect(function()
    if movingMode then
        local pos = UserInputService:GetMouseLocation()
        slButton.Position = UDim2.new(0, pos.X - 32, 0, pos.Y - 32)
    end
    if shiftLockActive and not movingMode and shiftLockUIEnabled then
        UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
        if LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
            local _, y = workspace.CurrentCamera.CFrame:ToEulerAnglesYXZ()
            LocalPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(LocalPlayer.Character.HumanoidRootPart.Position) * CFrame.Angles(0, y, 0)
        end
    elseif not shiftLockActive or not shiftLockUIEnabled then
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
    end
end)

-- DRAGGABLE MENU
local function makeDraggable(frame)
    local dragging, dragStart, startPos
    frame.InputBegan:Connect(function(input)
        if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            dragging = true dragStart = input.Position startPos = frame.Position
            UserInputService.ModalEnabled = true
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            dragging = false UserInputService.ModalEnabled = false
        end
    end)
end

local navBar = Instance.new("Frame")
navBar.Size = UDim2.new(0, 260, 0, 40)
navBar.Position = UDim2.new(0, 50, 0, 50)
navBar.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
navBar.Active = true
navBar.Parent = screenGui
Instance.new("UICorner", navBar).CornerRadius = UDim.new(0, 8)
makeDraggable(navBar)

local combatNavBtn = Instance.new("TextButton", navBar)
combatNavBtn.Size = UDim2.new(0, 94, 1, -8)
combatNavBtn.Position = UDim2.new(0, 4, 0, 4)
combatNavBtn.Text = "Combat"
combatNavBtn.Font = Enum.Font.GothamBold
combatNavBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
combatNavBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
Instance.new("UICorner", combatNavBtn).CornerRadius = UDim.new(0, 6)

local micsNavBtn = Instance.new("TextButton", navBar)
micsNavBtn.Size = UDim2.new(0, 94, 1, -8)
micsNavBtn.Position = UDim2.new(0, 102, 0, 4)
micsNavBtn.Text = "Misc"
micsNavBtn.Font = Enum.Font.GothamBold
micsNavBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
micsNavBtn.TextColor3 = Color3.fromRGB(180, 180, 180)
Instance.new("UICorner", micsNavBtn).CornerRadius = UDim.new(0, 6)

local arrowBtn = Instance.new("TextButton", navBar)
arrowBtn.Size = UDim2.new(0, 32, 1, -8)
arrowBtn.Position = UDim2.new(1, -36, 0, 4)
arrowBtn.Text = "▼"
arrowBtn.Font = Enum.Font.GothamBold
arrowBtn.BackgroundColor3 = Color3.fromRGB(55, 55, 55)
arrowBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
Instance.new("UICorner", arrowBtn).CornerRadius = UDim.new(0, 6)

local function createPanel()
    local p = Instance.new("ScrollingFrame", navBar)
    p.Size = UDim2.new(1, 0, 0, 260)
    p.Position = UDim2.new(0, 0, 0, 45)
    p.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
    p.ScrollBarThickness = 4
    p.CanvasSize = UDim2.new(0, 0, 0, 700)
    p.Visible = false
    Instance.new("UICorner", p).CornerRadius = UDim.new(0, 8)
    return p
end

local combatPanel = createPanel()
combatPanel.Visible = true
local micsPanel = createPanel()

-- HELPERS
local function createToggle(parent, text, y, default, callback)
    local btn = Instance.new("TextButton", parent)
    btn.Size = UDim2.new(1, -20, 0, 40)
    btn.Position = UDim2.new(0, 10, 0, y)
    btn.BackgroundColor3 = default and Color3.fromRGB(50, 180, 80) or Color3.fromRGB(180, 50, 50)
    btn.Text = text .. ": " .. (default and "ON" or "OFF")
    btn.Font = Enum.Font.GothamBold
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    local state = default
    btn.MouseButton1Click:Connect(function()
        state = not state
        btn.BackgroundColor3 = state and Color3.fromRGB(50, 180, 80) or Color3.fromRGB(180, 50, 50)
        btn.Text = text .. ": " .. (state and "ON" or "OFF")
        callback(state)
    end)
    return y + 50
end

local function makeValueInput(parent, labelText, yPos, default, minVal, maxVal, callback)
    local lbl = Instance.new("TextLabel", parent)
    lbl.Size = UDim2.new(1, -20, 0, 18)
    lbl.Position = UDim2.new(0, 10, 0, yPos)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3 = Color3.fromRGB(200, 200, 200)
    lbl.Text = labelText .. ": " .. default
    lbl.Font = Enum.Font.Gotham
    local box = Instance.new("TextBox", parent)
    box.Size = UDim2.new(1, -20, 0, 34)
    box.Position = UDim2.new(0, 10, 0, yPos + 20)
    box.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
    box.TextColor3 = Color3.fromRGB(255, 255, 255)
    box.Text = tostring(default)
    box.Font = Enum.Font.Gotham
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)
    local applyBtn = Instance.new("TextButton", parent)
    applyBtn.Size = UDim2.new(1, -20, 0, 30)
    applyBtn.Position = UDim2.new(0, 10, 0, yPos + 58)
    applyBtn.BackgroundColor3 = Color3.fromRGB(50, 120, 200)
    applyBtn.Text = "Apply"
    applyBtn.Font = Enum.Font.GothamBold
    applyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    Instance.new("UICorner", applyBtn).CornerRadius = UDim.new(0, 6)
    applyBtn.MouseButton1Click:Connect(function()
        local v = tonumber(box.Text)
        if v then
            v = math.clamp(v, minVal, maxVal)
            callback(v)
            lbl.Text = labelText .. ": " .. v
            box.Text = tostring(v)
        end
    end)
    return yPos + 100
end

local function makeDivider(parent, y)
    local d = Instance.new("Frame", parent)
    d.Size = UDim2.new(1, -20, 0, 1)
    d.Position = UDim2.new(0, 10, 0, y + 4)
    d.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
    d.BorderSizePixel = 0
    return y + 14
end

-- =====================
-- COMBAT TAB
-- =====================
local curY = 10

curY = createToggle(combatPanel, "ESP", curY, false, function(s) espEnabled = s end)

curY = createToggle(combatPanel, "TP Aura", curY, false, function(s)
    tpAuraEnabled = s
    if not s then
        auraTarget = nil
        auraSkipList = {}
        hitAttempts = 0
        triggerFailCount = 0
    end
end)

-- Aura status label
local auraStatusLabel = Instance.new("TextLabel", combatPanel)
auraStatusLabel.Size = UDim2.new(1, -20, 0, 28)
auraStatusLabel.Position = UDim2.new(0, 10, 0, curY)
auraStatusLabel.BackgroundTransparency = 1
auraStatusLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
auraStatusLabel.Text = "Aura Target: None"
auraStatusLabel.Font = Enum.Font.Gotham
auraStatusLabel.TextSize = 13
auraStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
curY = curY + 32

-- Hit attempt counter label
local hitAttemptsLabel = Instance.new("TextLabel", combatPanel)
hitAttemptsLabel.Size = UDim2.new(1, -20, 0, 22)
hitAttemptsLabel.Position = UDim2.new(0, 10, 0, curY)
hitAttemptsLabel.BackgroundTransparency = 1
hitAttemptsLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
hitAttemptsLabel.Text = "Hits: 0/3  |  Auto-skip after 3"
hitAttemptsLabel.Font = Enum.Font.Gotham
hitAttemptsLabel.TextSize = 12
hitAttemptsLabel.TextXAlignment = Enum.TextXAlignment.Left
curY = curY + 26

RunService.Heartbeat:Connect(function()
    if tpAuraEnabled then
        if not localPlayerHasGlove() then
            auraStatusLabel.Text = "Aura Target: No glove!"
            auraStatusLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
            hitAttemptsLabel.Text = "Hits: 0/3  |  Auto-skip after 3"
            hitAttemptsLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
        elseif auraTarget then
            auraStatusLabel.Text = "Aura Target: " .. auraTarget.Name
            auraStatusLabel.TextColor3 = Color3.fromRGB(80, 220, 120)
            hitAttemptsLabel.Text = "Hits: " .. hitAttempts .. "/3  |  Auto-skip after 3"
            hitAttemptsLabel.TextColor3 = hitAttempts >= 2 and Color3.fromRGB(255, 140, 0) or Color3.fromRGB(80, 220, 120)
        else
            auraStatusLabel.Text = "Aura Target: Searching..."
            auraStatusLabel.TextColor3 = Color3.fromRGB(220, 180, 60)
            hitAttemptsLabel.Text = "Hits: 0/3  |  Auto-skip after 3"
            hitAttemptsLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
        end
    else
        auraStatusLabel.Text = "Aura Target: None"
        auraStatusLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
        hitAttemptsLabel.Text = "Hits: 0/3  |  Auto-skip after 3"
        hitAttemptsLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
    end
end)

local nextBtn = Instance.new("TextButton", combatPanel)
nextBtn.Size = UDim2.new(1, -20, 0, 40)
nextBtn.Position = UDim2.new(0, 10, 0, curY)
nextBtn.BackgroundColor3 = Color3.fromRGB(50, 120, 200)
nextBtn.Text = "Next Target"
nextBtn.Font = Enum.Font.GothamBold
nextBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
Instance.new("UICorner", nextBtn).CornerRadius = UDim.new(0, 6)
nextBtn.MouseButton1Click:Connect(function()
    if auraTarget then
        auraSkipList[auraTarget] = true
        auraTarget = nil
        hitAttempts = 0
        triggerFailCount = 0
    end
end)
curY = curY + 50

curY = makeDivider(combatPanel, curY)

-- MONEY FARM toggle (forward-declared farmStatusLabel ref needed in callback)
local farmStatusLabel
local farmToggleBtn

-- We build the toggle manually so we can reference farmStatusLabel in the callback
do
    local btn = Instance.new("TextButton", combatPanel)
    btn.Size = UDim2.new(1, -20, 0, 40)
    btn.Position = UDim2.new(0, 10, 0, curY)
    btn.BackgroundColor3 = Color3.fromRGB(180, 50, 50)
    btn.Text = "MoneyFarm: OFF"
    btn.Font = Enum.Font.GothamBold
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    farmToggleBtn = btn

    btn.MouseButton1Click:Connect(function()
        moneyFarmEnabled = not moneyFarmEnabled
        btn.BackgroundColor3 = moneyFarmEnabled and Color3.fromRGB(50, 180, 80) or Color3.fromRGB(180, 50, 50)
        btn.Text = "MoneyFarm: " .. (moneyFarmEnabled and "ON" or "OFF")

        if moneyFarmEnabled then
            -- Remember if noclip was already on
            noclipBeforeFarm = noclipEnabled
            noclipEnabled = true

            local char = LocalPlayer.Character
            if char then
                local root = char:FindFirstChild("HumanoidRootPart")
                if root then root.CFrame = CFrame.new(FARM_FREEZE_POS) end
            end
        else
            -- Only turn off noclip if farm was the one that turned it on
            if not noclipBeforeFarm then
                noclipEnabled = false
            end

            local char = LocalPlayer.Character
            if char then
                local hum  = char:FindFirstChildOfClass("Humanoid")
                local root = char:FindFirstChild("HumanoidRootPart")
                if hum  then hum.PlatformStand = false end
                if root then root.CFrame = CFrame.new(FARM_OFF_POS) end
            end
        end
    end)
    curY = curY + 50
end

-- MoneyFarm status label
farmStatusLabel = Instance.new("TextLabel", combatPanel)
farmStatusLabel.Size = UDim2.new(1, -20, 0, 22)
farmStatusLabel.Position = UDim2.new(0, 10, 0, curY)
farmStatusLabel.BackgroundTransparency = 1
farmStatusLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
farmStatusLabel.Text = "Status: Off"
farmStatusLabel.Font = Enum.Font.Gotham
farmStatusLabel.TextSize = 12
farmStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
curY = curY + 26

RunService.Heartbeat:Connect(function()
    if moneyFarmEnabled then
        local myChar = LocalPlayer.Character
        local amSeeker = myChar and isSeeker(myChar)
        if amSeeker then
            farmStatusLabel.Text = "Status: Seeker"
            farmStatusLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
        else
            farmStatusLabel.Text = "Status: Frozen"
            farmStatusLabel.TextColor3 = Color3.fromRGB(255, 215, 0)
        end
    else
        farmStatusLabel.Text = "Status: Off"
        farmStatusLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
    end
end)

-- =====================
-- MISC TAB
-- =====================
local misY = 10
misY = makeValueInput(micsPanel, "Speed", misY, 50, 1, 500, function(v) speedValue = v end)
misY = createToggle(micsPanel, "Speed", misY, false, function(s) speedEnabled = s end)

-- Noclip toggle (need reference to sync with farm)
local noclipToggleBtn
do
    local btn = Instance.new("TextButton", micsPanel)
    btn.Size = UDim2.new(1, -20, 0, 40)
    btn.Position = UDim2.new(0, 10, 0, misY)
    btn.BackgroundColor3 = Color3.fromRGB(180, 50, 50)
    btn.Text = "Noclip: OFF"
    btn.Font = Enum.Font.GothamBold
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    noclipToggleBtn = btn
    btn.MouseButton1Click:Connect(function()
        noclipEnabled = not noclipEnabled
        -- If farm is on and player tries to turn noclip off, keep it on
        if moneyFarmEnabled and not noclipEnabled then
            noclipEnabled = true
        end
        btn.BackgroundColor3 = noclipEnabled and Color3.fromRGB(50, 180, 80) or Color3.fromRGB(180, 50, 50)
        btn.Text = "Noclip: " .. (noclipEnabled and "ON" or "OFF")
        -- Remember their manual choice for when farm turns off
        if not moneyFarmEnabled then
            noclipBeforeFarm = noclipEnabled
        end
    end)
    misY = misY + 50
end

misY = createToggle(micsPanel, "Inf Jump", misY, false, function(s) infJumpEnabled = s end)
misY = createToggle(micsPanel, "ShiftLock [For Mobile]", misY, false, function(s)
    shiftLockUIEnabled = s
    slButton.Visible = s
    slButton.Position = DEFAULT_SL_POS
    shiftLockActive = false
    innerCircle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
end)

-- Sync noclip button visually when farm changes it
RunService.Heartbeat:Connect(function()
    if noclipToggleBtn then
        noclipToggleBtn.BackgroundColor3 = noclipEnabled and Color3.fromRGB(50, 180, 80) or Color3.fromRGB(180, 50, 50)
        noclipToggleBtn.Text = "Noclip: " .. (noclipEnabled and "ON" or "OFF")
    end
end)

-- GET COORDS BUTTON (double-click confirm within 2 sec)
local coordsLabel = Instance.new("TextLabel", micsPanel)
coordsLabel.Size = UDim2.new(1, -20, 0, 28)
coordsLabel.Position = UDim2.new(0, 10, 0, misY)
coordsLabel.BackgroundTransparency = 1
coordsLabel.TextColor3 = Color3.fromRGB(180, 180, 180)
coordsLabel.Text = "Stand somewhere & press Copy Coords"
coordsLabel.Font = Enum.Font.Gotham
coordsLabel.TextSize = 12
coordsLabel.TextWrapped = true
coordsLabel.TextXAlignment = Enum.TextXAlignment.Left
misY = misY + 32

local getCoordsBtn = Instance.new("TextButton", micsPanel)
getCoordsBtn.Size = UDim2.new(1, -20, 0, 40)
getCoordsBtn.Position = UDim2.new(0, 10, 0, misY)
getCoordsBtn.BackgroundColor3 = Color3.fromRGB(120, 60, 200)
getCoordsBtn.Text = "Copy Coords"
getCoordsBtn.Font = Enum.Font.GothamBold
getCoordsBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
Instance.new("UICorner", getCoordsBtn).CornerRadius = UDim.new(0, 6)
misY = misY + 50

local coordsConfirmPending = false
local coordsConfirmTime = 0

getCoordsBtn.MouseButton1Click:Connect(function()
    if not coordsConfirmPending then
        -- First click: ask for confirmation
        coordsConfirmPending = true
        coordsConfirmTime = tick()
        getCoordsBtn.Text = "Are you sure?"
        getCoordsBtn.BackgroundColor3 = Color3.fromRGB(210, 120, 30)
        task.delay(2, function()
            if coordsConfirmPending then
                -- Timed out, reset
                coordsConfirmPending = false
                getCoordsBtn.Text = "Copy Coords"
                getCoordsBtn.BackgroundColor3 = Color3.fromRGB(120, 60, 200)
            end
        end)
    else
        -- Second click within 2 sec: copy coords
        if tick() - coordsConfirmTime <= 2 then
            coordsConfirmPending = false
            local char = LocalPlayer.Character
            if char and char:FindFirstChild("HumanoidRootPart") then
                local pos = char.HumanoidRootPart.Position
                local coordStr = string.format("X=%.1f, Y=%.1f, Z=%.1f", pos.X, pos.Y, pos.Z)
                coordsLabel.Text = "Copied: " .. coordStr
                pcall(function() setclipboard(coordStr) end)
                getCoordsBtn.Text = "Copied!"
                getCoordsBtn.BackgroundColor3 = Color3.fromRGB(50, 180, 80)
                task.delay(2, function()
                    getCoordsBtn.Text = "Copy Coords"
                    getCoordsBtn.BackgroundColor3 = Color3.fromRGB(120, 60, 200)
                end)
            else
                coordsLabel.Text = "Error: No character found!"
                getCoordsBtn.Text = "Copy Coords"
                getCoordsBtn.BackgroundColor3 = Color3.fromRGB(120, 60, 200)
            end
        else
            -- Somehow got here after 2 sec, reset
            coordsConfirmPending = false
            getCoordsBtn.Text = "Copy Coords"
            getCoordsBtn.BackgroundColor3 = Color3.fromRGB(120, 60, 200)
        end
    end
end)

-- FOOTER: Made by xxumix
local footerLabel = Instance.new("TextLabel", micsPanel)
footerLabel.Size = UDim2.new(1, -20, 0, 18)
footerLabel.Position = UDim2.new(0, 10, 0, misY)
footerLabel.BackgroundTransparency = 1
footerLabel.TextColor3 = Color3.fromRGB(120, 120, 120)
footerLabel.Text = "Made by xxumix"
footerLabel.Font = Enum.Font.GothamBold
footerLabel.TextSize = 12
footerLabel.TextXAlignment = Enum.TextXAlignment.Center
misY = misY + 22

local bugLabel = Instance.new("TextLabel", micsPanel)
bugLabel.Size = UDim2.new(1, -20, 0, 18)
bugLabel.Position = UDim2.new(0, 10, 0, misY)
bugLabel.BackgroundTransparency = 1
bugLabel.TextColor3 = Color3.fromRGB(100, 100, 100)
bugLabel.Text = "Bugs/Ideas? - dc xxumix"
bugLabel.Font = Enum.Font.Gotham
bugLabel.TextSize = 11
bugLabel.TextXAlignment = Enum.TextXAlignment.Center
misY = misY + 22

-- =====================
-- NAV LOGIC
-- =====================
local guiOpen = true
arrowBtn.MouseButton1Click:Connect(function()
    guiOpen = not guiOpen
    arrowBtn.Text = guiOpen and "▼" or "▲"
    combatPanel.Visible = guiOpen and (combatNavBtn.TextColor3 == Color3.fromRGB(255,255,255))
    micsPanel.Visible = guiOpen and (micsNavBtn.TextColor3 == Color3.fromRGB(255,255,255))
end)
combatNavBtn.MouseButton1Click:Connect(function()
    combatPanel.Visible = guiOpen micsPanel.Visible = false
    combatNavBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60) combatNavBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    micsNavBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50) micsNavBtn.TextColor3 = Color3.fromRGB(180, 180, 180)
end)
micsNavBtn.MouseButton1Click:Connect(function()
    micsPanel.Visible = guiOpen combatPanel.Visible = false
    micsNavBtn.BackgroundColor3 = Color3.fromRGB(60, 130, 200) micsNavBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    combatNavBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50) combatNavBtn.TextColor3 = Color3.fromRGB(180, 180, 180)
end)
