-- Blade Ball Auto Parry
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/jaydenanayat-droid/blade-ball/main/aimbot.luau"))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer

-- ============================================================
-- CONFIG
-- ============================================================
local Config = {
    Enabled      = true,
    ParryDist    = 15,
    ToggleKey    = Enum.KeyCode.X,
    UIKey        = Enum.KeyCode.RightShift,
}

-- ============================================================
-- STATE
-- ============================================================
local parrying = false

-- ============================================================
-- UTILS
-- ============================================================
local function getHRP()
    local char = LocalPlayer.Character
    if not char then return nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then return nil end
    return hrp
end

local function findBall()
    for _, name in {"Balls", "BallStorage", "GameItems"} do
        local f = workspace:FindFirstChild(name)
        if f then
            for _, c in f:GetChildren() do
                for _, bn in {"Ball", "BladeBall", "TheBall"} do
                    if c.Name == bn then
                        if c:IsA("BasePart") then return c end
                        local p = c:FindFirstChildWhichIsA("BasePart")
                        if p then return p end
                    end
                end
            end
        end
    end
    for _, c in workspace:GetChildren() do
        for _, bn in {"Ball", "BladeBall", "TheBall"} do
            if c.Name == bn then
                if c:IsA("BasePart") then return c end
                local p = c:FindFirstChildWhichIsA("BasePart")
                if p then return p end
            end
        end
    end
    return nil
end

local cachedRemote = nil
local function getParryRemote()
    if cachedRemote and cachedRemote.Parent then return cachedRemote end
    for _, name in {"Parry", "ParryBall", "Hit", "Deflect"} do
        local r = ReplicatedStorage:FindFirstChild(name, true)
        if r and r:IsA("RemoteEvent") then cachedRemote = r; return r end
    end
    for _, d in ReplicatedStorage:GetDescendants() do
        if d:IsA("RemoteEvent") then
            local l = string.lower(d.Name)
            if string.find(l, "parry") or string.find(l, "deflect") or string.find(l, "hit") then
                cachedRemote = d; return d
            end
        end
    end
    return nil
end

local function isBallApproaching(ball, hrp)
    local toP = hrp.Position - ball.Position
    if toP.Magnitude > Config.ParryDist * 3 then return false end
    local vel = ball.AssemblyLinearVelocity
    if vel.Magnitude < 1 then return false end
    return toP.Unit:Dot(vel.Unit) > 0.6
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
    if dist <= Config.ParryDist and isBallApproaching(ball, hrp) and not parrying then
        parrying = true
        local remote = getParryRemote()
        if remote then
            remote:FireServer()
        end
        task.delay(0.3, function() parrying = false end)
    end
end

-- ============================================================
-- CLEANUP OLD
-- ============================================================
local oldGui = (gethui and gethui() or game:GetService("CoreGui")):FindFirstChild("BladeBallAP")
if oldGui then oldGui:Destroy() end
local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
if pg then
    local old2 = pg:FindFirstChild("BladeBallAP")
    if old2 then old2:Destroy() end
end

-- ============================================================
-- UI
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "BladeBallAP"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 999

if pg then
    gui.Parent = pg
elseif gethui then
    gui.Parent = gethui()
elseif syn and syn.protect_gui then
    syn.protect_gui(gui)
    gui.Parent = game:GetService("CoreGui")
else
    gui.Parent = game:GetService("CoreGui")
end

-- Colors
local BG = Color3.fromRGB(18, 18, 24)
local SURF = Color3.fromRGB(28, 28, 38)
local ACC = Color3.fromRGB(120, 80, 255)
local TXT = Color3.fromRGB(230, 230, 240)
local TXT2 = Color3.fromRGB(140, 140, 160)
local GREEN = Color3.fromRGB(80, 220, 140)
local GRAY = Color3.fromRGB(70, 70, 90)
local RED = Color3.fromRGB(255, 80, 90)
local BORDER = Color3.fromRGB(50, 50, 70)

local function corner(p, r) local c = Instance.new("UICorner"); c.CornerRadius = r or UDim.new(0,8); c.Parent = p end
local function stroke(p, col) local s = Instance.new("UIStroke"); s.Color = col or BORDER; s.Thickness = 1; s.Parent = p end

-- Main window — fixed size
local main = Instance.new("Frame")
main.Size = UDim2.new(0, 260, 0, 290)
main.Position = UDim2.new(0.5, -130, 0.3, 0)
main.BackgroundColor3 = BG
main.BorderSizePixel = 0
main.Parent = gui
corner(main)
stroke(main)

-- ======== DRAG ========
local dragging, dragStart, startPos = false, nil, nil

local function beginDrag(input)
    dragging = true
    dragStart = input.Position
    startPos = main.Position
end

main.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        beginDrag(input)
    end
end)
main.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and startPos and dragStart and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local d = input.Position - dragStart
        main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)

-- ======== TITLE BAR ========
local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 36)
titleBar.BackgroundColor3 = SURF
titleBar.BorderSizePixel = 0
titleBar.Parent = main
corner(titleBar)

local titleMask = Instance.new("Frame")
titleMask.Size = UDim2.new(1, 0, 0, 10)
titleMask.Position = UDim2.new(0, 0, 1, -10)
titleMask.BackgroundColor3 = SURF
titleMask.BorderSizePixel = 0
titleMask.Parent = titleBar

local icon = Instance.new("TextLabel")
icon.Size = UDim2.new(0, 28, 1, 0)
icon.Position = UDim2.new(0, 8, 0, 0)
icon.BackgroundTransparency = 1
icon.Text = "⚔"
icon.TextSize = 14
icon.TextColor3 = ACC
icon.Font = Enum.Font.GothamBold
icon.Parent = titleBar

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -70, 1, 0)
title.Position = UDim2.new(0, 34, 0, 0)
title.BackgroundTransparency = 1
title.Text = "Blade Ball"
title.TextSize = 13
title.TextColor3 = TXT
title.Font = Enum.Font.GothamBold
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = titleBar

-- Close btn
local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 26, 0, 26)
closeBtn.Position = UDim2.new(1, -31, 0, 5)
closeBtn.BackgroundColor3 = BG
closeBtn.Text = "✕"
closeBtn.TextSize = 11
closeBtn.TextColor3 = TXT2
closeBtn.Font = Enum.Font.GothamBold
closeBtn.BorderSizePixel = 0
closeBtn.Parent = titleBar
corner(closeBtn, UDim.new(0, 5))

closeBtn.MouseButton1Click:Connect(function()
    gui:Destroy()
end)

-- ======== CONTENT AREA ========
local yPos = 44 -- below title bar

-- Section label helper
local function sectionLabel(text, y)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -24, 0, 22)
    l.Position = UDim2.new(0, 12, 0, y)
    l.BackgroundTransparency = 1
    l.Text = string.upper(text)
    l.TextSize = 10
    l.TextColor3 = TXT2
    l.Font = Enum.Font.GothamBold
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = main
    return y + 22
end

-- Toggle helper
local function toggleRow(text, default, y, callback)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -24, 0, 32)
    row.Position = UDim2.new(0, 12, 0, y)
    row.BackgroundColor3 = SURF
    row.BorderSizePixel = 0
    row.Parent = main
    corner(row, UDim.new(0, 6))

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -56, 1, 0)
    label.Position = UDim2.new(0, 10, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextSize = 12
    label.TextColor3 = TXT
    label.Font = Enum.Font.GothamMedium
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(0, 36, 0, 18)
    track.Position = UDim2.new(1, -46, 0.5, -9)
    track.BackgroundColor3 = if default then GREEN else GRAY
    track.BorderSizePixel = 0
    track.Parent = row
    corner(track, UDim.new(1, 0))

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.Position = if default then UDim2.new(1, -16, 0.5, -7) else UDim2.new(0, 2, 0.5, -7)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.BorderSizePixel = 0
    knob.Parent = track
    corner(knob, UDim.new(1, 0))

    local state = default
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 1, 0)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = row

    btn.MouseButton1Click:Connect(function()
        state = not state
        TweenService:Create(track, TweenInfo.new(0.2), { BackgroundColor3 = if state then GREEN else GRAY }):Play()
        TweenService:Create(knob, TweenInfo.new(0.2), { Position = if state then UDim2.new(1, -16, 0.5, -7) else UDim2.new(0, 2, 0.5, -7) }):Play()
        callback(state)
    end)

    return y + 36
end

-- Slider helper
local function sliderRow(text, min, max, default, y, callback)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -24, 0, 48)
    row.Position = UDim2.new(0, 12, 0, y)
    row.BackgroundColor3 = SURF
    row.BorderSizePixel = 0
    row.Parent = main
    corner(row, UDim.new(0, 6))

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.6, 0, 0, 22)
    label.Position = UDim2.new(0, 10, 0, 2)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextSize = 12
    label.TextColor3 = TXT
    label.Font = Enum.Font.GothamMedium
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local valLabel = Instance.new("TextLabel")
    valLabel.Size = UDim2.new(0.35, 0, 0, 22)
    valLabel.Position = UDim2.new(0.65, -10, 0, 2)
    valLabel.BackgroundTransparency = 1
    valLabel.Text = tostring(default)
    valLabel.TextSize = 12
    valLabel.TextColor3 = ACC
    valLabel.Font = Enum.Font.GothamBold
    valLabel.TextXAlignment = Enum.TextXAlignment.Right
    valLabel.Parent = row

    local sTrack = Instance.new("Frame")
    sTrack.Size = UDim2.new(1, -20, 0, 6)
    sTrack.Position = UDim2.new(0, 10, 0, 32)
    sTrack.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
    sTrack.BorderSizePixel = 0
    sTrack.Parent = row
    corner(sTrack, UDim.new(1, 0))

    local pct = (default - min) / (max - min)

    local sFill = Instance.new("Frame")
    sFill.Size = UDim2.new(pct, 0, 1, 0)
    sFill.BackgroundColor3 = ACC
    sFill.BorderSizePixel = 0
    sFill.Parent = sTrack
    corner(sFill, UDim.new(1, 0))

    local sKnob = Instance.new("Frame")
    sKnob.Size = UDim2.new(0, 12, 0, 12)
    sKnob.Position = UDim2.new(pct, -6, 0.5, -6)
    sKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    sKnob.BorderSizePixel = 0
    sKnob.ZIndex = 2
    sKnob.Parent = sTrack
    corner(sKnob, UDim.new(1, 0))

    local sliding = false

    local function update(ix)
        local ap = sTrack.AbsolutePosition.X
        local as = sTrack.AbsoluteSize.X
        local r = math.clamp((ix - ap) / as, 0, 1)
        local v = math.floor(min + r * (max - min) + 0.5)
        local np = (v - min) / (max - min)
        sFill.Size = UDim2.new(np, 0, 1, 0)
        sKnob.Position = UDim2.new(np, -6, 0.5, -6)
        valLabel.Text = tostring(v)
        callback(v)
    end

    row.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            if input.Position.Y >= sTrack.AbsolutePosition.Y - 8 then
                sliding = true
                update(input.Position.X)
            end
        end
    end)
    row.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            sliding = false
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            update(input.Position.X)
        end
    end)

    return y + 52
end

-- Info row helper
local function infoRow(text, val, y)
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.5, -12, 0, 20)
    label.Position = UDim2.new(0, 16, 0, y)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextSize = 10
    label.TextColor3 = TXT2
    label.Font = Enum.Font.Gotham
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = main

    local v = Instance.new("TextLabel")
    v.Name = text
    v.Size = UDim2.new(0.5, -16, 0, 20)
    v.Position = UDim2.new(0.5, 0, 0, y)
    v.BackgroundTransparency = 1
    v.Text = val
    v.TextSize = 10
    v.TextColor3 = TXT
    v.Font = Enum.Font.GothamMedium
    v.TextXAlignment = Enum.TextXAlignment.Right
    v.Parent = main

    return y + 22
end

-- ======== BUILD ========
yPos = sectionLabel("AUTO PARRY", yPos)
yPos = toggleRow("Enabled", Config.Enabled, yPos, function(s) Config.Enabled = s end)
yPos = yPos + 4
yPos = sliderRow("Parry Distance", 5, 50, Config.ParryDist, yPos, function(v) Config.ParryDist = v end)
yPos = yPos + 6
yPos = sectionLabel("INFO", yPos)
yPos = infoRow("Remote", "...", yPos)
yPos = infoRow("Ball", "...", yPos)
yPos = infoRow("Toggle Parry", Config.ToggleKey.Name, yPos)
yPos = infoRow("Hide UI", Config.UIKey.Name, yPos)
yPos = yPos + 6

-- Credits
local cred = Instance.new("TextLabel")
cred.Size = UDim2.new(1, 0, 0, 18)
cred.Position = UDim2.new(0, 0, 0, yPos)
cred.BackgroundTransparency = 1
cred.Text = "jaydenanayat-droid"
cred.TextSize = 9
cred.TextColor3 = TXT2
cred.Font = Enum.Font.Gotham
cred.Parent = main

-- Resize to fit
main.Size = UDim2.new(0, 260, 0, yPos + 24)

-- ======== LIVE STATUS ========
task.spawn(function()
    while gui and gui.Parent do
        local remoteLabel = main:FindFirstChild("Remote")
        if remoteLabel then
            local r = getParryRemote()
            if r then
                remoteLabel.Text = r.Name
                remoteLabel.TextColor3 = GREEN
            else
                remoteLabel.Text = "Not Found"
                remoteLabel.TextColor3 = RED
            end
        end

        local ballLabel = main:FindFirstChild("Ball")
        if ballLabel then
            local b = findBall()
            if b then
                ballLabel.Text = b.Name
                ballLabel.TextColor3 = GREEN
            else
                ballLabel.Text = "Not Found"
                ballLabel.TextColor3 = TXT2
            end
        end

        task.wait(1)
    end
end)

-- ======== INPUT ========
UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Config.ToggleKey then
        Config.Enabled = not Config.Enabled
    elseif input.KeyCode == Config.UIKey then
        gui.Enabled = not gui.Enabled
    end
end)

-- ======== START ========
RunService.Heartbeat:Connect(onHeartbeat)

local r = getParryRemote()
if r then
    print("[AutoParry] remote:", r:GetFullName())
else
    warn("[AutoParry] remote not found yet, scanning each frame")
end
print("[AutoParry] loaded —", Config.ToggleKey.Name, "= toggle,", Config.UIKey.Name, "= hide UI")
