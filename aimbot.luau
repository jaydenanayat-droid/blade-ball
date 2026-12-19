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
    Enabled    = true,
    ParryDist  = 15,
    ToggleKey  = Enum.KeyCode.X,
    UIKey      = Enum.KeyCode.RightShift,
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
        if r and r:IsA("RemoteEvent") then cachedRemote = r return r end
    end
    for _, d in ReplicatedStorage:GetDescendants() do
        if d:IsA("RemoteEvent") then
            local l = string.lower(d.Name)
            if string.find(l, "parry") or string.find(l, "deflect") or string.find(l, "hit") then
                cachedRemote = d return d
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
        if remote then remote:FireServer() end
        task.delay(0.3, function() parrying = false end)
    end
end

-- ============================================================
-- CLEANUP
-- ============================================================
for _, g in game:GetService("CoreGui"):GetChildren() do
    if g.Name == "BladeBallAP" then g:Destroy() end
end
local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
if pg then
    for _, g in pg:GetChildren() do
        if g.Name == "BladeBallAP" then g:Destroy() end
    end
end

-- ============================================================
-- GUI SETUP
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "BladeBallAP"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 999

if gethui then
    gui.Parent = gethui()
elseif syn and syn.protect_gui then
    syn.protect_gui(gui)
    gui.Parent = game:GetService("CoreGui")
elseif pg then
    gui.Parent = pg
else
    gui.Parent = game:GetService("CoreGui")
end

-- ============================================================
-- MAIN FRAME — no UICorner, no clipping
-- ============================================================
local main = Instance.new("Frame")
main.Name = "MainWindow"
main.Size = UDim2.fromOffset(250, 280)
main.Position = UDim2.new(0.5, -125, 0.3, 0)
main.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
main.BorderColor3 = Color3.fromRGB(60, 60, 80)
main.BorderSizePixel = 1
main.ClipsDescendants = false
main.Active = true
main.Draggable = true
main.Parent = gui

-- ============================================================
-- TITLE BAR
-- ============================================================
local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 32)
titleBar.Position = UDim2.fromOffset(0, 0)
titleBar.BackgroundColor3 = Color3.fromRGB(30, 30, 42)
titleBar.BorderSizePixel = 0
titleBar.Parent = main

local titleText = Instance.new("TextLabel")
titleText.Size = UDim2.new(1, -40, 1, 0)
titleText.Position = UDim2.fromOffset(10, 0)
titleText.BackgroundTransparency = 1
titleText.Text = "⚔ Blade Ball"
titleText.TextColor3 = Color3.fromRGB(230, 230, 240)
titleText.TextSize = 14
titleText.Font = Enum.Font.GothamBold
titleText.TextXAlignment = Enum.TextXAlignment.Left
titleText.Parent = titleBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(28, 24)
closeBtn.Position = UDim2.new(1, -32, 0, 4)
closeBtn.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
closeBtn.BorderSizePixel = 0
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.TextSize = 12
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Parent = titleBar
closeBtn.MouseButton1Click:Connect(function() gui:Destroy() end)

-- ============================================================
-- SEPARATOR
-- ============================================================
local sep1 = Instance.new("Frame")
sep1.Size = UDim2.new(1, -16, 0, 1)
sep1.Position = UDim2.new(0, 8, 0, 36)
sep1.BackgroundColor3 = Color3.fromRGB(50, 50, 70)
sep1.BorderSizePixel = 0
sep1.Parent = main

-- ============================================================
-- SECTION: AUTO PARRY label
-- ============================================================
local secLabel = Instance.new("TextLabel")
secLabel.Size = UDim2.new(1, -16, 0, 20)
secLabel.Position = UDim2.new(0, 8, 0, 42)
secLabel.BackgroundTransparency = 1
secLabel.Text = "AUTO PARRY"
secLabel.TextColor3 = Color3.fromRGB(140, 140, 160)
secLabel.TextSize = 10
secLabel.Font = Enum.Font.GothamBold
secLabel.TextXAlignment = Enum.TextXAlignment.Left
secLabel.Parent = main

-- ============================================================
-- ENABLED TOGGLE
-- ============================================================
local toggleRow = Instance.new("Frame")
toggleRow.Size = UDim2.new(1, -16, 0, 28)
toggleRow.Position = UDim2.new(0, 8, 0, 64)
toggleRow.BackgroundColor3 = Color3.fromRGB(30, 30, 42)
toggleRow.BorderSizePixel = 0
toggleRow.Parent = main

local toggleLabel = Instance.new("TextLabel")
toggleLabel.Size = UDim2.new(0.6, 0, 1, 0)
toggleLabel.Position = UDim2.fromOffset(8, 0)
toggleLabel.BackgroundTransparency = 1
toggleLabel.Text = "Enabled"
toggleLabel.TextColor3 = Color3.fromRGB(230, 230, 240)
toggleLabel.TextSize = 12
toggleLabel.Font = Enum.Font.GothamMedium
toggleLabel.TextXAlignment = Enum.TextXAlignment.Left
toggleLabel.Parent = toggleRow

local toggleStatus = Instance.new("TextLabel")
toggleStatus.Name = "ToggleStatus"
toggleStatus.Size = UDim2.new(0.35, 0, 1, 0)
toggleStatus.Position = UDim2.new(0.6, 0, 0, 0)
toggleStatus.BackgroundTransparency = 1
toggleStatus.Text = "ON"
toggleStatus.TextColor3 = Color3.fromRGB(80, 220, 140)
toggleStatus.TextSize = 12
toggleStatus.Font = Enum.Font.GothamBold
toggleStatus.TextXAlignment = Enum.TextXAlignment.Right
toggleStatus.Parent = toggleRow

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(1, 0, 1, 0)
toggleBtn.BackgroundTransparency = 1
toggleBtn.Text = ""
toggleBtn.Parent = toggleRow
toggleBtn.MouseButton1Click:Connect(function()
    Config.Enabled = not Config.Enabled
    toggleStatus.Text = if Config.Enabled then "ON" else "OFF"
    toggleStatus.TextColor3 = if Config.Enabled then Color3.fromRGB(80, 220, 140) else Color3.fromRGB(255, 80, 80)
end)

-- ============================================================
-- PARRY DISTANCE SLIDER
-- ============================================================
local sliderLabel = Instance.new("TextLabel")
sliderLabel.Size = UDim2.new(0.6, 0, 0, 20)
sliderLabel.Position = UDim2.new(0, 16, 0, 98)
sliderLabel.BackgroundTransparency = 1
sliderLabel.Text = "Parry Distance"
sliderLabel.TextColor3 = Color3.fromRGB(230, 230, 240)
sliderLabel.TextSize = 12
sliderLabel.Font = Enum.Font.GothamMedium
sliderLabel.TextXAlignment = Enum.TextXAlignment.Left
sliderLabel.Parent = main

local sliderVal = Instance.new("TextLabel")
sliderVal.Name = "SliderVal"
sliderVal.Size = UDim2.new(0.3, 0, 0, 20)
sliderVal.Position = UDim2.new(0.65, 0, 0, 98)
sliderVal.BackgroundTransparency = 1
sliderVal.Text = tostring(Config.ParryDist)
sliderVal.TextColor3 = Color3.fromRGB(120, 80, 255)
sliderVal.TextSize = 12
sliderVal.Font = Enum.Font.GothamBold
sliderVal.TextXAlignment = Enum.TextXAlignment.Right
sliderVal.Parent = main

-- Track
local sTrack = Instance.new("Frame")
sTrack.Size = UDim2.new(1, -32, 0, 8)
sTrack.Position = UDim2.new(0, 16, 0, 120)
sTrack.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
sTrack.BorderSizePixel = 0
sTrack.Parent = main

-- Fill
local pct = (Config.ParryDist - 5) / 45
local sFill = Instance.new("Frame")
sFill.Size = UDim2.new(pct, 0, 1, 0)
sFill.BackgroundColor3 = Color3.fromRGB(120, 80, 255)
sFill.BorderSizePixel = 0
sFill.Parent = sTrack

-- Slider interaction
local sliding = false

local sBtn = Instance.new("TextButton")
sBtn.Size = UDim2.new(1, -32, 0, 20)
sBtn.Position = UDim2.new(0, 16, 0, 114)
sBtn.BackgroundTransparency = 1
sBtn.Text = ""
sBtn.Parent = main

local function updateSlider(ix)
    local ap = sTrack.AbsolutePosition.X
    local as = sTrack.AbsoluteSize.X
    if as <= 0 then return end
    local r = math.clamp((ix - ap) / as, 0, 1)
    local v = math.floor(5 + r * 45 + 0.5)
    local np = (v - 5) / 45
    sFill.Size = UDim2.new(np, 0, 1, 0)
    sliderVal.Text = tostring(v)
    Config.ParryDist = v
end

sBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        sliding = true
        updateSlider(input.Position.X)
    end
end)
sBtn.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        sliding = false
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        updateSlider(input.Position.X)
    end
end)

-- ============================================================
-- SEPARATOR 2
-- ============================================================
local sep2 = Instance.new("Frame")
sep2.Size = UDim2.new(1, -16, 0, 1)
sep2.Position = UDim2.new(0, 8, 0, 138)
sep2.BackgroundColor3 = Color3.fromRGB(50, 50, 70)
sep2.BorderSizePixel = 0
sep2.Parent = main

-- ============================================================
-- INFO SECTION
-- ============================================================
local infoLabel = Instance.new("TextLabel")
infoLabel.Size = UDim2.new(1, -16, 0, 20)
infoLabel.Position = UDim2.new(0, 8, 0, 142)
infoLabel.BackgroundTransparency = 1
infoLabel.Text = "INFO"
infoLabel.TextColor3 = Color3.fromRGB(140, 140, 160)
infoLabel.TextSize = 10
infoLabel.Font = Enum.Font.GothamBold
infoLabel.TextXAlignment = Enum.TextXAlignment.Left
infoLabel.Parent = main

local function makeInfoRow(label, val, y)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.45, 0, 0, 18)
    lbl.Position = UDim2.new(0, 16, 0, y)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.TextColor3 = Color3.fromRGB(140, 140, 160)
    lbl.TextSize = 10
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = main

    local vl = Instance.new("TextLabel")
    vl.Name = label
    vl.Size = UDim2.new(0.45, 0, 0, 18)
    vl.Position = UDim2.new(0.5, 0, 0, y)
    vl.BackgroundTransparency = 1
    vl.Text = val
    vl.TextColor3 = Color3.fromRGB(230, 230, 240)
    vl.TextSize = 10
    vl.Font = Enum.Font.GothamMedium
    vl.TextXAlignment = Enum.TextXAlignment.Right
    vl.Parent = main
end

makeInfoRow("Remote", "...", 164)
makeInfoRow("Ball", "...", 184)
makeInfoRow("Toggle Parry", Config.ToggleKey.Name, 204)
makeInfoRow("Hide UI", Config.UIKey.Name, 224)

-- ============================================================
-- CREDITS
-- ============================================================
local cred = Instance.new("TextLabel")
cred.Size = UDim2.new(1, 0, 0, 18)
cred.Position = UDim2.new(0, 0, 0, 252)
cred.BackgroundTransparency = 1
cred.Text = "jaydenanayat-droid"
cred.TextColor3 = Color3.fromRGB(100, 100, 120)
cred.TextSize = 9
cred.Font = Enum.Font.Gotham
cred.Parent = main

-- ============================================================
-- LIVE STATUS
-- ============================================================
task.spawn(function()
    while gui and gui.Parent do
        local rl = main:FindFirstChild("Remote")
        if rl then
            local r = getParryRemote()
            if r then
                rl.Text = r.Name
                rl.TextColor3 = Color3.fromRGB(80, 220, 140)
            else
                rl.Text = "Not Found"
                rl.TextColor3 = Color3.fromRGB(255, 80, 80)
            end
        end
        local bl = main:FindFirstChild("Ball")
        if bl then
            local b = findBall()
            if b then
                bl.Text = b.Name
                bl.TextColor3 = Color3.fromRGB(80, 220, 140)
            else
                bl.Text = "Not Found"
                bl.TextColor3 = Color3.fromRGB(140, 140, 160)
            end
        end
        task.wait(1)
    end
end)

-- ============================================================
-- INPUT
-- ============================================================
UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Config.ToggleKey then
        Config.Enabled = not Config.Enabled
        local ts = main:FindFirstChild("MainWindow") and toggleStatus or toggleStatus
        if toggleStatus then
            toggleStatus.Text = if Config.Enabled then "ON" else "OFF"
            toggleStatus.TextColor3 = if Config.Enabled then Color3.fromRGB(80, 220, 140) else Color3.fromRGB(255, 80, 80)
        end
    elseif input.KeyCode == Config.UIKey then
        gui.Enabled = not gui.Enabled
    end
end)

-- ============================================================
-- START
-- ============================================================
RunService.Heartbeat:Connect(onHeartbeat)
print("[AutoParry] loaded —", Config.ToggleKey.Name, "= toggle |", Config.UIKey.Name, "= hide UI")
