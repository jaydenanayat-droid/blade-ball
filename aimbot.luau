-- Blade Ball Auto Parry
-- Loaded via: loadstring(game:HttpGet("https://raw.githubusercontent.com/jaydenanayat-droid/blade-ball/main/aimbot.luau"))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

-- ============================================================
-- CONFIG — values are UNCALIBRATED defaults
-- ============================================================
local Config = {
    Enabled        = true,
    ParryDistance   = 15,     -- studs — uncalibrated, adjust per build/ping
    ToggleKey      = Enum.KeyCode.X,          -- toggle auto parry
    UIToggleKey    = Enum.KeyCode.RightShift, -- show/hide UI
}

-- ============================================================
-- STATE
-- ============================================================
local parrying = false
local heartbeatConn: RBXScriptConnection? = nil
local inputConn: RBXScriptConnection? = nil

-- ============================================================
-- THEME
-- ============================================================
local Theme = {
    Background     = Color3.fromRGB(18, 18, 24),
    Surface        = Color3.fromRGB(28, 28, 38),
    Accent         = Color3.fromRGB(120, 80, 255),
    AccentDim      = Color3.fromRGB(80, 50, 180),
    TextPrimary    = Color3.fromRGB(230, 230, 240),
    TextSecondary  = Color3.fromRGB(140, 140, 160),
    ToggleOn       = Color3.fromRGB(80, 220, 140),
    ToggleOff      = Color3.fromRGB(70, 70, 90),
    SliderTrack    = Color3.fromRGB(40, 40, 55),
    SliderFill     = Color3.fromRGB(120, 80, 255),
    Border         = Color3.fromRGB(50, 50, 70),
    Danger         = Color3.fromRGB(255, 80, 90),
    Corner         = UDim.new(0, 8),
    CornerSmall    = UDim.new(0, 5),
    CornerPill     = UDim.new(1, 0),
    Font           = Enum.Font.GothamBold,
    FontMedium     = Enum.Font.GothamMedium,
    FontRegular    = Enum.Font.Gotham,
}

-- ============================================================
-- CHARACTER / HRP
-- ============================================================
local function getCharacter(): Model?
    local char = LocalPlayer.Character
    if not char then return nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum then return nil end
    if hum.Health <= 0 then return nil end
    return char
end

local function getHRP(): BasePart?
    local char = getCharacter()
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- ============================================================
-- BALL FINDER
-- build-dependent: confirm names in-game
-- ============================================================
local BALL_CONTAINER_CANDIDATES = { "Balls", "BallStorage", "GameItems" }
local BALL_NAME_CANDIDATES = { "Ball", "BladeBall", "TheBall" }

local function findBallContainer(): Instance?
    for _, name in BALL_CONTAINER_CANDIDATES do
        local container = Workspace:FindFirstChild(name)
        if container then return container end
    end
    return Workspace
end

local function findBall(): BasePart?
    local container = findBallContainer()
    if not container then return nil end

    for _, child in container:GetChildren() do
        for _, candidate in BALL_NAME_CANDIDATES do
            if child.Name == candidate then
                local part = if child:IsA("BasePart") then child
                    elseif child:IsA("Model") then child:FindFirstChildWhichIsA("BasePart")
                    else nil
                if part then return part :: BasePart end
            end
        end
    end
    return nil
end

-- ============================================================
-- PARRY REMOTE
-- build-dependent: confirm via Simple Spy / Hydroxide
-- ============================================================
local PARRY_REMOTE_CANDIDATES = { "Parry", "ParryBall", "Hit", "Deflect" }

local function findParryRemote(): RemoteEvent?
    for _, name in PARRY_REMOTE_CANDIDATES do
        local remote = ReplicatedStorage:FindFirstChild(name, true)
        if remote and remote:IsA("RemoteEvent") then
            return remote :: RemoteEvent
        end
    end
    for _, desc in ReplicatedStorage:GetDescendants() do
        if desc:IsA("RemoteEvent") then
            local lower = string.lower(desc.Name)
            if string.find(lower, "parry") or string.find(lower, "deflect") or string.find(lower, "hit") then
                return desc :: RemoteEvent
            end
        end
    end
    return nil
end

local cachedRemote: RemoteEvent? = nil
local function getParryRemote(): RemoteEvent?
    if cachedRemote and cachedRemote.Parent then return cachedRemote end
    cachedRemote = findParryRemote()
    return cachedRemote
end

-- ============================================================
-- BALL TRAJECTORY
-- ============================================================
local function isBallApproaching(ball: BasePart, hrp: BasePart): boolean
    local toPlayer = (hrp.Position - ball.Position)
    if toPlayer.Magnitude > Config.ParryDistance * 3 then return false end

    local ballVel = ball.AssemblyLinearVelocity
    if ballVel.Magnitude < 1 then return false end

    local dot = toPlayer.Unit:Dot(ballVel.Unit)
    return dot > 0.6
end

-- ============================================================
-- CORE LOOP
-- ============================================================
local function onHeartbeat()
    if not Config.Enabled then return end

    local hrp = getHRP()
    if not hrp then return end

    local ball = findBall()
    if not ball then return end

    local dist = (ball.Position - hrp.Position).Magnitude

    if dist <= Config.ParryDistance and isBallApproaching(ball, hrp) then
        if not parrying then
            parrying = true

            local remote = getParryRemote()
            if remote then
                remote:FireServer()
            else
                warn("[AutoParry] parry remote not found — check ReplicatedStorage")
            end

            task.delay(0.3, function()
                parrying = false
            end)
        end
    end
end

-- ============================================================
-- UI BUILDER
-- ============================================================
local screenGui: ScreenGui? = nil

local function cleanup()
    if heartbeatConn then heartbeatConn:Disconnect(); heartbeatConn = nil end
    if inputConn then inputConn:Disconnect(); inputConn = nil end
    if screenGui then screenGui:Destroy(); screenGui = nil end
end

local function tween(obj: GuiObject, props: {[string]: any}, duration: number?)
    local t = TweenService:Create(obj, TweenInfo.new(duration or 0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
    t:Play()
    return t
end

local function buildUI()
    -- ScreenGui
    screenGui = Instance.new("ScreenGui")
    screenGui.Name = "BladeBallAutoParry"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screenGui.DisplayOrder = 999

    local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if playerGui then
        screenGui.Parent = playerGui
    elseif gethui then
        screenGui.Parent = gethui()
    elseif syn and syn.protect_gui then
        syn.protect_gui(screenGui)
        screenGui.Parent = game:GetService("CoreGui")
    else
        screenGui.Parent = game:GetService("CoreGui")
    end

    -- Main frame
    local mainFrame = Instance.new("Frame")
    mainFrame.Name = "Main"
    mainFrame.Size = UDim2.new(0, 280, 0, 0)
    mainFrame.Position = UDim2.new(0.5, -140, 0.5, -150)
    mainFrame.BackgroundColor3 = Theme.Background
    mainFrame.BorderSizePixel = 0
    mainFrame.Parent = screenGui

    local mainCorner = Instance.new("UICorner")
    mainCorner.CornerRadius = Theme.Corner
    mainCorner.Parent = mainFrame

    local mainStroke = Instance.new("UIStroke")
    mainStroke.Color = Theme.Border
    mainStroke.Thickness = 1.5
    mainStroke.Parent = mainFrame

    -- Drop shadow
    local shadow = Instance.new("ImageLabel")
    shadow.Name = "Shadow"
    shadow.Size = UDim2.new(1, 30, 1, 30)
    shadow.Position = UDim2.new(0, -15, 0, -15)
    shadow.BackgroundTransparency = 1
    shadow.ImageColor3 = Color3.fromRGB(0, 0, 0)
    shadow.ImageTransparency = 0.6
    shadow.ScaleType = Enum.ScaleType.Slice
    shadow.SliceCenter = Rect.new(50, 50, 50, 50)
    shadow.Image = "rbxassetid://6014261993"
    shadow.ZIndex = -1
    shadow.Parent = mainFrame

    -- Layout
    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 0)
    layout.Parent = mainFrame

    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        mainFrame.Size = UDim2.new(0, 280, 0, layout.AbsoluteContentSize.Y)
    end)

    -- ======== TITLE BAR ========
    local titleBar = Instance.new("Frame")
    titleBar.Name = "TitleBar"
    titleBar.Size = UDim2.new(1, 0, 0, 40)
    titleBar.BackgroundColor3 = Theme.Surface
    titleBar.BorderSizePixel = 0
    titleBar.LayoutOrder = 1
    titleBar.Parent = mainFrame

    local titleCorner = Instance.new("UICorner")
    titleCorner.CornerRadius = Theme.Corner
    titleCorner.Parent = titleBar

    local titleMask = Instance.new("Frame")
    titleMask.Size = UDim2.new(1, 0, 0, 10)
    titleMask.Position = UDim2.new(0, 0, 1, -10)
    titleMask.BackgroundColor3 = Theme.Surface
    titleMask.BorderSizePixel = 0
    titleMask.Parent = titleBar

    local titleIcon = Instance.new("TextLabel")
    titleIcon.Size = UDim2.new(0, 30, 1, 0)
    titleIcon.Position = UDim2.new(0, 10, 0, 0)
    titleIcon.BackgroundTransparency = 1
    titleIcon.Text = "⚔"
    titleIcon.TextSize = 16
    titleIcon.TextColor3 = Theme.Accent
    titleIcon.Font = Theme.Font
    titleIcon.Parent = titleBar

    local titleLabel = Instance.new("TextLabel")
    titleLabel.Size = UDim2.new(1, -80, 1, 0)
    titleLabel.Position = UDim2.new(0, 38, 0, 0)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Text = "Blade Ball"
    titleLabel.TextSize = 14
    titleLabel.TextColor3 = Theme.TextPrimary
    titleLabel.Font = Theme.Font
    titleLabel.TextXAlignment = Enum.TextXAlignment.Left
    titleLabel.Parent = titleBar

    -- Close button
    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 30, 0, 30)
    closeBtn.Position = UDim2.new(1, -35, 0, 5)
    closeBtn.BackgroundColor3 = Theme.Background
    closeBtn.Text = "✕"
    closeBtn.TextSize = 12
    closeBtn.TextColor3 = Theme.TextSecondary
    closeBtn.Font = Theme.Font
    closeBtn.BorderSizePixel = 0
    closeBtn.Parent = titleBar

    local closeBtnCorner = Instance.new("UICorner")
    closeBtnCorner.CornerRadius = Theme.CornerSmall
    closeBtnCorner.Parent = closeBtn

    closeBtn.MouseEnter:Connect(function()
        tween(closeBtn, { BackgroundColor3 = Theme.Danger, TextColor3 = Color3.fromRGB(255, 255, 255) }, 0.15)
    end)
    closeBtn.MouseLeave:Connect(function()
        tween(closeBtn, { BackgroundColor3 = Theme.Background, TextColor3 = Theme.TextSecondary }, 0.15)
    end)
    closeBtn.MouseButton1Click:Connect(function()
        cleanup()
    end)

    -- Minimize button
    local minBtn = Instance.new("TextButton")
    minBtn.Size = UDim2.new(0, 30, 0, 30)
    minBtn.Position = UDim2.new(1, -68, 0, 5)
    minBtn.BackgroundColor3 = Theme.Background
    minBtn.Text = "—"
    minBtn.TextSize = 12
    minBtn.TextColor3 = Theme.TextSecondary
    minBtn.Font = Theme.Font
    minBtn.BorderSizePixel = 0
    minBtn.Parent = titleBar

    local minBtnCorner = Instance.new("UICorner")
    minBtnCorner.CornerRadius = Theme.CornerSmall
    minBtnCorner.Parent = minBtn

    minBtn.MouseEnter:Connect(function()
        tween(minBtn, { BackgroundColor3 = Theme.AccentDim }, 0.15)
    end)
    minBtn.MouseLeave:Connect(function()
        tween(minBtn, { BackgroundColor3 = Theme.Background }, 0.15)
    end)

    -- Content container
    local content = Instance.new("Frame")
    content.Name = "Content"
    content.Size = UDim2.new(1, 0, 0, 0)
    content.BackgroundTransparency = 1
    content.BorderSizePixel = 0
    content.AutomaticSize = Enum.AutomaticSize.Y
    content.LayoutOrder = 2
    content.Parent = mainFrame

    local contentLayout = Instance.new("UIListLayout")
    contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
    contentLayout.Padding = UDim.new(0, 2)
    contentLayout.Parent = content

    local contentPadding = Instance.new("UIPadding")
    contentPadding.PaddingLeft = UDim.new(0, 12)
    contentPadding.PaddingRight = UDim.new(0, 12)
    contentPadding.PaddingTop = UDim.new(0, 8)
    contentPadding.PaddingBottom = UDim.new(0, 12)
    contentPadding.Parent = content

    local minimized = false
    minBtn.MouseButton1Click:Connect(function()
        minimized = not minimized
        content.Visible = not minimized
        minBtn.Text = if minimized then "+" else "—"
    end)

    -- ======== DRAGGING ========
    local dragging = false
    local dragStart: Vector3? = nil
    local startPos: UDim2? = nil

    titleBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = mainFrame.Position
        end
    end)

    titleBar.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            if dragStart and startPos then
                local delta = input.Position - dragStart
                mainFrame.Position = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + delta.X,
                    startPos.Y.Scale, startPos.Y.Offset + delta.Y
                )
            end
        end
    end)

    -- ======== COMPONENT BUILDERS ========

    local function createSectionLabel(text: string, order: number): TextLabel
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, 0, 0, 28)
        label.BackgroundTransparency = 1
        label.Text = string.upper(text)
        label.TextSize = 10
        label.TextColor3 = Theme.TextSecondary
        label.Font = Theme.Font
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.LayoutOrder = order
        label.Parent = content
        return label
    end

    local function createToggleRow(label: string, default: boolean, order: number, callback: (boolean) -> ()): Frame
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 36)
        row.BackgroundColor3 = Theme.Surface
        row.BorderSizePixel = 0
        row.LayoutOrder = order
        row.Parent = content

        local rowCorner = Instance.new("UICorner")
        rowCorner.CornerRadius = Theme.CornerSmall
        rowCorner.Parent = row

        local rowLabel = Instance.new("TextLabel")
        rowLabel.Size = UDim2.new(1, -60, 1, 0)
        rowLabel.Position = UDim2.new(0, 12, 0, 0)
        rowLabel.BackgroundTransparency = 1
        rowLabel.Text = label
        rowLabel.TextSize = 13
        rowLabel.TextColor3 = Theme.TextPrimary
        rowLabel.Font = Theme.FontMedium
        rowLabel.TextXAlignment = Enum.TextXAlignment.Left
        rowLabel.Parent = row

        local track = Instance.new("Frame")
        track.Size = UDim2.new(0, 40, 0, 20)
        track.Position = UDim2.new(1, -52, 0.5, -10)
        track.BackgroundColor3 = if default then Theme.ToggleOn else Theme.ToggleOff
        track.BorderSizePixel = 0
        track.Parent = row

        local trackCorner = Instance.new("UICorner")
        trackCorner.CornerRadius = Theme.CornerPill
        trackCorner.Parent = track

        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0, 16, 0, 16)
        knob.Position = if default then UDim2.new(1, -18, 0.5, -8) else UDim2.new(0, 2, 0.5, -8)
        knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        knob.BorderSizePixel = 0
        knob.Parent = track

        local knobCorner = Instance.new("UICorner")
        knobCorner.CornerRadius = Theme.CornerPill
        knobCorner.Parent = knob

        local state = default
        local toggleBtn = Instance.new("TextButton")
        toggleBtn.Size = UDim2.new(1, 0, 1, 0)
        toggleBtn.BackgroundTransparency = 1
        toggleBtn.Text = ""
        toggleBtn.Parent = row

        toggleBtn.MouseButton1Click:Connect(function()
            state = not state
            tween(track, { BackgroundColor3 = if state then Theme.ToggleOn else Theme.ToggleOff }, 0.2)
            tween(knob, { Position = if state then UDim2.new(1, -18, 0.5, -8) else UDim2.new(0, 2, 0.5, -8) }, 0.2)
            callback(state)
        end)

        return row
    end

    local function createSliderRow(label: string, min: number, max: number, default: number, order: number, callback: (number) -> ()): Frame
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 52)
        row.BackgroundColor3 = Theme.Surface
        row.BorderSizePixel = 0
        row.LayoutOrder = order
        row.Parent = content

        local rowCorner = Instance.new("UICorner")
        rowCorner.CornerRadius = Theme.CornerSmall
        rowCorner.Parent = row

        local rowLabel = Instance.new("TextLabel")
        rowLabel.Size = UDim2.new(0.6, 0, 0, 24)
        rowLabel.Position = UDim2.new(0, 12, 0, 2)
        rowLabel.BackgroundTransparency = 1
        rowLabel.Text = label
        rowLabel.TextSize = 13
        rowLabel.TextColor3 = Theme.TextPrimary
        rowLabel.Font = Theme.FontMedium
        rowLabel.TextXAlignment = Enum.TextXAlignment.Left
        rowLabel.Parent = row

        local valueLabel = Instance.new("TextLabel")
        valueLabel.Size = UDim2.new(0.3, 0, 0, 24)
        valueLabel.Position = UDim2.new(0.7, -12, 0, 2)
        valueLabel.BackgroundTransparency = 1
        valueLabel.Text = tostring(default)
        valueLabel.TextSize = 13
        valueLabel.TextColor3 = Theme.Accent
        valueLabel.Font = Theme.Font
        valueLabel.TextXAlignment = Enum.TextXAlignment.Right
        valueLabel.Parent = row

        local sliderTrack = Instance.new("Frame")
        sliderTrack.Size = UDim2.new(1, -24, 0, 6)
        sliderTrack.Position = UDim2.new(0, 12, 0, 34)
        sliderTrack.BackgroundColor3 = Theme.SliderTrack
        sliderTrack.BorderSizePixel = 0
        sliderTrack.Parent = row

        local sliderTrackCorner = Instance.new("UICorner")
        sliderTrackCorner.CornerRadius = Theme.CornerPill
        sliderTrackCorner.Parent = sliderTrack

        local pct = (default - min) / (max - min)
        local sliderFill = Instance.new("Frame")
        sliderFill.Size = UDim2.new(pct, 0, 1, 0)
        sliderFill.BackgroundColor3 = Theme.SliderFill
        sliderFill.BorderSizePixel = 0
        sliderFill.Parent = sliderTrack

        local sliderFillCorner = Instance.new("UICorner")
        sliderFillCorner.CornerRadius = Theme.CornerPill
        sliderFillCorner.Parent = sliderFill

        local sliderKnob = Instance.new("Frame")
        sliderKnob.Size = UDim2.new(0, 14, 0, 14)
        sliderKnob.Position = UDim2.new(pct, -7, 0.5, -7)
        sliderKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        sliderKnob.BorderSizePixel = 0
        sliderKnob.ZIndex = 2
        sliderKnob.Parent = sliderTrack

        local sliderKnobCorner = Instance.new("UICorner")
        sliderKnobCorner.CornerRadius = Theme.CornerPill
        sliderKnobCorner.Parent = sliderKnob

        local sliding = false

        local sliderBtn = Instance.new("TextButton")
        sliderBtn.Size = UDim2.new(1, 0, 0, 20)
        sliderBtn.Position = UDim2.new(0, 0, 0, 24)
        sliderBtn.BackgroundTransparency = 1
        sliderBtn.Text = ""
        sliderBtn.Parent = row

        local function updateSlider(inputX: number)
            local trackAbsPos = sliderTrack.AbsolutePosition.X
            local trackAbsSize = sliderTrack.AbsoluteSize.X
            local relX = math.clamp((inputX - trackAbsPos) / trackAbsSize, 0, 1)
            local value = math.floor(min + relX * (max - min) + 0.5)
            local newPct = (value - min) / (max - min)

            sliderFill.Size = UDim2.new(newPct, 0, 1, 0)
            sliderKnob.Position = UDim2.new(newPct, -7, 0.5, -7)
            valueLabel.Text = tostring(value)
            callback(value)
        end

        sliderBtn.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                sliding = true
                updateSlider(input.Position.X)
            end
        end)

        sliderBtn.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                sliding = false
            end
        end)

        UserInputService.InputChanged:Connect(function(input)
            if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                updateSlider(input.Position.X)
            end
        end)

        return row
    end

    local function createInfoRow(label: string, value: string, order: number): Frame
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 28)
        row.BackgroundTransparency = 1
        row.LayoutOrder = order
        row.Parent = content

        local infoLabel = Instance.new("TextLabel")
        infoLabel.Size = UDim2.new(0.5, 0, 1, 0)
        infoLabel.Position = UDim2.new(0, 4, 0, 0)
        infoLabel.BackgroundTransparency = 1
        infoLabel.Text = label
        infoLabel.TextSize = 11
        infoLabel.TextColor3 = Theme.TextSecondary
        infoLabel.Font = Theme.FontRegular
        infoLabel.TextXAlignment = Enum.TextXAlignment.Left
        infoLabel.Parent = row

        local infoValue = Instance.new("TextLabel")
        infoValue.Name = "Value"
        infoValue.Size = UDim2.new(0.5, 0, 1, 0)
        infoValue.Position = UDim2.new(0.5, -4, 0, 0)
        infoValue.BackgroundTransparency = 1
        infoValue.Text = value
        infoValue.TextSize = 11
        infoValue.TextColor3 = Theme.TextPrimary
        infoValue.Font = Theme.FontMedium
        infoValue.TextXAlignment = Enum.TextXAlignment.Right
        infoValue.Parent = row

        return row
    end

    -- ======== BUILD SECTIONS ========

    createSectionLabel("Auto Parry", 10)

    createToggleRow("Enabled", Config.Enabled, 11, function(state)
        Config.Enabled = state
    end)

    createSliderRow("Parry Distance", 5, 50, Config.ParryDistance, 12, function(value)
        Config.ParryDistance = value
    end)

    createSectionLabel("Info", 20)

    local remoteRow = createInfoRow("Remote", "Searching...", 21)
    local ballRow = createInfoRow("Ball", "Searching...", 22)
    createInfoRow("Toggle Parry", Config.ToggleKey.Name, 23)
    createInfoRow("Hide UI", Config.UIToggleKey.Name, 24)

    -- ======== CREDITS BAR ========
    local credits = Instance.new("Frame")
    credits.Size = UDim2.new(1, 0, 0, 24)
    credits.BackgroundColor3 = Theme.Surface
    credits.BorderSizePixel = 0
    credits.LayoutOrder = 100
    credits.Parent = content

    local creditsCorner = Instance.new("UICorner")
    creditsCorner.CornerRadius = Theme.CornerSmall
    creditsCorner.Parent = credits

    local creditsLabel = Instance.new("TextLabel")
    creditsLabel.Size = UDim2.new(1, 0, 1, 0)
    creditsLabel.BackgroundTransparency = 1
    creditsLabel.Text = "jaydenanayat-droid"
    creditsLabel.TextSize = 10
    creditsLabel.TextColor3 = Theme.TextSecondary
    creditsLabel.Font = Theme.FontRegular
    creditsLabel.Parent = credits

    -- ======== LIVE STATUS UPDATER ========
    task.spawn(function()
        while screenGui and screenGui.Parent do
            local remote = getParryRemote()
            local remoteValue = remoteRow:FindFirstChild("Value") :: TextLabel?
            if remoteValue then
                if remote then
                    remoteValue.Text = remote.Name
                    remoteValue.TextColor3 = Theme.ToggleOn
                else
                    remoteValue.Text = "Not Found"
                    remoteValue.TextColor3 = Theme.Danger
                end
            end

            local ball = findBall()
            local ballValue = ballRow:FindFirstChild("Value") :: TextLabel?
            if ballValue then
                if ball then
                    ballValue.Text = ball.Name
                    ballValue.TextColor3 = Theme.ToggleOn
                else
                    ballValue.Text = "Not Found"
                    ballValue.TextColor3 = Theme.TextSecondary
                end
            end

            task.wait(1)
        end
    end)

    return screenGui
end

-- ============================================================
-- INPUT HANDLING
-- ============================================================
local function setupInput()
    inputConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end

        if input.KeyCode == Config.ToggleKey then
            Config.Enabled = not Config.Enabled
        elseif input.KeyCode == Config.UIToggleKey then
            if screenGui then
                screenGui.Enabled = not screenGui.Enabled
            end
        end
    end)
end

-- ============================================================
-- INIT
-- ============================================================
local function init()
    cleanup()
    buildUI()
    heartbeatConn = RunService.Heartbeat:Connect(onHeartbeat)
    setupInput()

    local remote = getParryRemote()
    if remote then
        print("[AutoParry] found parry remote:", remote:GetFullName())
    else
        warn("[AutoParry] parry remote not found yet, will keep looking each frame")
    end
    print("[AutoParry] loaded — press", Config.ToggleKey.Name, "to toggle,", Config.UIToggleKey.Name, "to hide UI")
end

init()
