-- Blade Ball Auto Parry
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/jaydenanayat-droid/blade-ball/main/aimbot.luau"))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer

-- cleanup previous instance completely
if _G.__BladeBallAPConn then
    pcall(function() _G.__BladeBallAPConn:Disconnect() end)
end
if _G.__BladeBallAPInputConn then
    pcall(function() _G.__BladeBallAPInputConn:Disconnect() end)
end
if _G.__BladeBallAPSliderConn then
    pcall(function() _G.__BladeBallAPSliderConn:Disconnect() end)
end
_G.__BladeBallAPLoaded = true

-- ============================================================
-- CONFIG
-- ============================================================
local Config = {
    Enabled    = true,
    ParryDist  = 14,
    ToggleKey  = Enum.KeyCode.X,
    UIKey      = Enum.KeyCode.RightShift,
}

-- ============================================================
-- STATE
-- ============================================================
local parrying = false
local lastBallPos = nil
local lastBallTime = 0
local lastParryTime = nil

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

-- Ball finder — confirmed: Workspace.Balls.<number> (Size 3,3,3)
-- The number changes each round. It's a direct child of "Balls".
-- Previous bug: fallback grabbed character "Torso" parts — removed fallback.
local cachedBall = nil
local function findBall()
    -- check cache
    if cachedBall and cachedBall.Parent and cachedBall:IsDescendantOf(workspace) then
        return cachedBall
    end
    cachedBall = nil

    local ballsFolder = workspace:FindFirstChild("Balls")
    if not ballsFolder then return nil end

    -- scan children of Balls — the ball is a direct child with a numeric name
    for _, c in ballsFolder:GetChildren() do
        -- direct BasePart child (the ball itself)
        if c:IsA("BasePart") then
            cachedBall = c
            return c
        end
        -- could be a Model — grab its PrimaryPart or first BasePart descendant
        if c:IsA("Model") or c:IsA("Folder") then
            if c:IsA("Model") and c.PrimaryPart then
                cachedBall = c.PrimaryPart
                return c.PrimaryPart
            end
            for _, sub in c:GetDescendants() do
                if sub:IsA("BasePart") then
                    cachedBall = sub
                    return sub
                end
            end
        end
    end

    return nil
end

-- Remote — confirmed path from in-game: ReplicatedStorage.Remotes.ParryAttempt
local cachedRemote = nil
local function getParryRemote()
    if cachedRemote and cachedRemote.Parent then return cachedRemote end
    -- hardcoded confirmed path first
    local ok, r = pcall(function()
        return ReplicatedStorage:WaitForChild("Remotes", 5):WaitForChild("ParryAttempt", 5)
    end)
    if ok and r and r:IsA("RemoteEvent") then
        cachedRemote = r
        return r
    end
    -- fallback scan just in case
    for _, d in ReplicatedStorage:GetDescendants() do
        if d:IsA("RemoteEvent") then
            local l = string.lower(d.Name)
            if string.find(l, "parry") or string.find(l, "deflect") then
                cachedRemote = d return d
            end
        end
    end
    return nil
end

-- ============================================================
-- IMPROVED APPROACH CHECK
-- uses both velocity AND position delta to catch CFrame-moved balls
-- ============================================================
local function isBallComingAtMe(ball, hrp)
    local ballPos = ball.Position
    local myPos = hrp.Position
    local toMe = myPos - ballPos
    local dist = toMe.Magnitude

    if dist > Config.ParryDist * 3 then
        return false
    end

    local direction = toMe.Unit

    -- method 1: check AssemblyLinearVelocity
    local vel = ball.AssemblyLinearVelocity
    if vel.Magnitude > 5 then
        local dot = direction:Dot(vel.Unit)
        if dot > 0.5 then
            return true
        end
    end

    -- method 2: position delta (catches CFrame-lerped balls)
    local now = tick()
    if lastBallPos and (now - lastBallTime) > 0 and (now - lastBallTime) < 0.5 then
        local moveDelta = ballPos - lastBallPos
        local dt = now - lastBallTime
        if moveDelta.Magnitude / dt > 5 then
            local moveDir = moveDelta.Unit
            local dot = direction:Dot(-moveDir)
            -- negative because moveDelta points where ball came FROM relative to where it IS
            -- actually we want: is ball moving toward me
            local dot2 = direction:Dot(moveDelta.Unit)
            if dot2 > 0.5 then
                return true
            end
        end
    end

    lastBallPos = ballPos
    lastBallTime = now
    return false
end

-- ============================================================
-- CORE LOOP
-- ============================================================
local ballFoundPrinted = false
local ballLostPrinted = false
local parryCount = 0

local function onHeartbeat()
    if not Config.Enabled then return end
    local hrp = getHRP()
    if not hrp then return end
    local ball = findBall()
    if not ball then
        lastBallPos = nil
        parrying = false
        lastParryTime = nil
        if not ballLostPrinted then
            print("[AutoParry] ball not found — waiting for next round...")
            ballLostPrinted = true
            ballFoundPrinted = false
        end
        return
    end
    if not ballFoundPrinted then
        print("[AutoParry] found ball:", ball:GetFullName())
        ballFoundPrinted = true
        ballLostPrinted = false
    end
    local dist = (ball.Position - hrp.Position).Magnitude
    if dist <= Config.ParryDist and isBallComingAtMe(ball, hrp) and not parrying then
        parrying = true
        parryCount += 1

        -- simulate F keypress (the game's actual block key)
        local ok = pcall(function()
            local VIM = game:GetService("VirtualInputManager")
            VIM:SendKeyEvent(true, Enum.KeyCode.F, false, game)
            task.delay(0.05, function()
                pcall(function()
                    VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game)
                end)
            end)
        end)

        -- backup: fire remote too
        pcall(function()
            local remote = getParryRemote()
            if remote then remote:FireServer() end
        end)

        print("[AutoParry] PARRIED! dist=" .. math.floor(dist) .. " count=" .. parryCount .. (if ok then "" else " (VIM failed!)"))

        -- short cooldown, then force-unlock parry state
        task.delay(0.3, function() parrying = false end)
    end

    -- safety: if parrying is stuck for over 1 second, force reset
    if parrying and lastParryTime and (tick() - lastParryTime) > 1 then
        parrying = false
    end
    if parrying and not lastParryTime then
        lastParryTime = tick()
    end
    if not parrying then
        lastParryTime = nil
    end
end

-- ============================================================
-- CLEANUP OLD GUI
-- ============================================================
pcall(function()
    for _, g in game:GetService("CoreGui"):GetChildren() do
        if g.Name == "BladeBallAP" then g:Destroy() end
    end
end)
pcall(function()
    if gethui then
        for _, g in gethui():GetChildren() do
            if g.Name == "BladeBallAP" then g:Destroy() end
        end
    end
end)
pcall(function()
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if pg then
        for _, g in pg:GetChildren() do
            if g.Name == "BladeBallAP" then g:Destroy() end
        end
    end
end)

-- ============================================================
-- GUI — absolute simplest possible, PlayerGui only
-- ============================================================
local playerGui = LocalPlayer:WaitForChild("PlayerGui", 5)
if not playerGui then
    warn("[AutoParry] no PlayerGui found")
    RunService.Heartbeat:Connect(onHeartbeat)
    return
end

local gui = Instance.new("ScreenGui")
gui.Name = "BladeBallAP"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.IgnoreGuiInset = false
gui.Parent = playerGui

-- Main window
local main = Instance.new("Frame")
main.Name = "W"
main.Size = UDim2.fromOffset(240, 260)
main.Position = UDim2.new(0.5, -120, 0.3, 0)
main.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
main.BorderColor3 = Color3.fromRGB(80, 50, 180)
main.BorderSizePixel = 2
main.Active = true
main.Draggable = true
main.Visible = true
main.Parent = gui

-- Title
local t = Instance.new("TextLabel")
t.Size = UDim2.new(1, -36, 0, 30)
t.Position = UDim2.fromOffset(8, 2)
t.BackgroundTransparency = 1
t.Text = "Blade Ball Auto Parry"
t.TextColor3 = Color3.fromRGB(200, 160, 255)
t.TextSize = 14
t.Font = Enum.Font.GothamBold
t.TextXAlignment = Enum.TextXAlignment.Left
t.Visible = true
t.Parent = main

-- Close
local cb = Instance.new("TextButton")
cb.Size = UDim2.fromOffset(24, 20)
cb.Position = UDim2.new(1, -28, 0, 5)
cb.BackgroundColor3 = Color3.fromRGB(180, 40, 40)
cb.BorderSizePixel = 0
cb.Text = "X"
cb.TextColor3 = Color3.fromRGB(255, 255, 255)
cb.TextSize = 11
cb.Font = Enum.Font.GothamBold
cb.Visible = true
cb.Parent = main
cb.MouseButton1Click:Connect(function() gui:Destroy() end)

-- Line
local ln = Instance.new("Frame")
ln.Size = UDim2.new(1, -12, 0, 1)
ln.Position = UDim2.new(0, 6, 0, 32)
ln.BackgroundColor3 = Color3.fromRGB(80, 50, 180)
ln.BorderSizePixel = 0
ln.Visible = true
ln.Parent = main

-- Enabled row
local er = Instance.new("TextButton")
er.Size = UDim2.new(1, -16, 0, 26)
er.Position = UDim2.new(0, 8, 0, 40)
er.BackgroundColor3 = Color3.fromRGB(35, 35, 50)
er.BorderSizePixel = 0
er.Text = "  Enabled:  ON"
er.TextColor3 = Color3.fromRGB(80, 220, 140)
er.TextSize = 13
er.Font = Enum.Font.GothamBold
er.TextXAlignment = Enum.TextXAlignment.Left
er.Visible = true
er.Parent = main
er.MouseButton1Click:Connect(function()
    Config.Enabled = not Config.Enabled
    er.Text = "  Enabled:  " .. (if Config.Enabled then "ON" else "OFF")
    er.TextColor3 = if Config.Enabled then Color3.fromRGB(80, 220, 140) else Color3.fromRGB(255, 80, 80)
end)

-- Distance label
local dl = Instance.new("TextLabel")
dl.Size = UDim2.new(1, -16, 0, 20)
dl.Position = UDim2.new(0, 8, 0, 74)
dl.BackgroundTransparency = 1
dl.Text = "Parry Distance: " .. Config.ParryDist
dl.TextColor3 = Color3.fromRGB(220, 220, 240)
dl.TextSize = 12
dl.Font = Enum.Font.GothamMedium
dl.TextXAlignment = Enum.TextXAlignment.Left
dl.Visible = true
dl.Parent = main

-- Distance slider track
local st = Instance.new("Frame")
st.Size = UDim2.new(1, -20, 0, 10)
st.Position = UDim2.new(0, 10, 0, 96)
st.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
st.BorderSizePixel = 0
st.Visible = true
st.Parent = main

-- Distance slider fill
local pct = (Config.ParryDist - 5) / 45
local sf = Instance.new("Frame")
sf.Size = UDim2.new(pct, 0, 1, 0)
sf.BackgroundColor3 = Color3.fromRGB(120, 80, 255)
sf.BorderSizePixel = 0
sf.Visible = true
sf.Parent = st

-- Slider button overlay
local sliding = false
local sb = Instance.new("TextButton")
sb.Size = UDim2.new(1, -20, 0, 18)
sb.Position = UDim2.new(0, 10, 0, 90)
sb.BackgroundTransparency = 1
sb.Text = ""
sb.Visible = true
sb.Parent = main

local function updSlider(ix)
    local ap = st.AbsolutePosition.X
    local as = st.AbsoluteSize.X
    if as <= 0 then return end
    local r = math.clamp((ix - ap) / as, 0, 1)
    local v = math.floor(5 + r * 45 + 0.5)
    sf.Size = UDim2.new((v - 5) / 45, 0, 1, 0)
    dl.Text = "Parry Distance: " .. v
    Config.ParryDist = v
end

sb.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        sliding = true
        updSlider(input.Position.X)
    end
end)
sb.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        sliding = false
    end
end)
_G.__BladeBallAPSliderConn = UserInputService.InputChanged:Connect(function(input)
    if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        updSlider(input.Position.X)
    end
end)

-- Line 2
local ln2 = Instance.new("Frame")
ln2.Size = UDim2.new(1, -12, 0, 1)
ln2.Position = UDim2.new(0, 6, 0, 114)
ln2.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
ln2.BorderSizePixel = 0
ln2.Visible = true
ln2.Parent = main

-- Info rows as simple TextLabels
local function infoRow(text, y)
    local l = Instance.new("TextLabel")
    l.Name = text
    l.Size = UDim2.new(1, -16, 0, 18)
    l.Position = UDim2.new(0, 8, 0, y)
    l.BackgroundTransparency = 1
    l.Text = text
    l.TextColor3 = Color3.fromRGB(160, 160, 180)
    l.TextSize = 11
    l.Font = Enum.Font.Gotham
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Visible = true
    l.Parent = main
    return l
end

local remoteInfo = infoRow("Remote: ...", 120)
local ballInfo = infoRow("Ball: ...", 140)
infoRow("Toggle: " .. Config.ToggleKey.Name, 160)
infoRow("Hide UI: " .. Config.UIKey.Name, 180)

-- Minus / Plus buttons for distance (backup if slider doesn't work)
local minusBtn = Instance.new("TextButton")
minusBtn.Size = UDim2.fromOffset(30, 22)
minusBtn.Position = UDim2.new(0, 8, 0, 206)
minusBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
minusBtn.BorderSizePixel = 0
minusBtn.Text = "-"
minusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
minusBtn.TextSize = 16
minusBtn.Font = Enum.Font.GothamBold
minusBtn.Visible = true
minusBtn.Parent = main
minusBtn.MouseButton1Click:Connect(function()
    Config.ParryDist = math.max(5, Config.ParryDist - 1)
    dl.Text = "Parry Distance: " .. Config.ParryDist
    sf.Size = UDim2.new((Config.ParryDist - 5) / 45, 0, 1, 0)
end)

local plusBtn = Instance.new("TextButton")
plusBtn.Size = UDim2.fromOffset(30, 22)
plusBtn.Position = UDim2.new(0, 44, 0, 206)
plusBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
plusBtn.BorderSizePixel = 0
plusBtn.Text = "+"
plusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
plusBtn.TextSize = 16
plusBtn.Font = Enum.Font.GothamBold
plusBtn.Visible = true
plusBtn.Parent = main
plusBtn.MouseButton1Click:Connect(function()
    Config.ParryDist = math.min(50, Config.ParryDist + 1)
    dl.Text = "Parry Distance: " .. Config.ParryDist
    sf.Size = UDim2.new((Config.ParryDist - 5) / 45, 0, 1, 0)
end)

local distBtnLabel = Instance.new("TextLabel")
distBtnLabel.Size = UDim2.new(0.5, 0, 0, 22)
distBtnLabel.Position = UDim2.new(0, 80, 0, 206)
distBtnLabel.BackgroundTransparency = 1
distBtnLabel.Text = "adjust distance"
distBtnLabel.TextColor3 = Color3.fromRGB(100, 100, 120)
distBtnLabel.TextSize = 10
distBtnLabel.Font = Enum.Font.Gotham
distBtnLabel.TextXAlignment = Enum.TextXAlignment.Left
distBtnLabel.Visible = true
distBtnLabel.Parent = main

-- Credits
local cr = Instance.new("TextLabel")
cr.Size = UDim2.new(1, 0, 0, 16)
cr.Position = UDim2.new(0, 0, 0, 238)
cr.BackgroundTransparency = 1
cr.Text = "jaydenanayat-droid"
cr.TextColor3 = Color3.fromRGB(80, 80, 100)
cr.TextSize = 9
cr.Font = Enum.Font.Gotham
cr.Visible = true
cr.Parent = main

-- ============================================================
-- LIVE STATUS
-- ============================================================
task.spawn(function()
    while gui and gui.Parent do
        local r = getParryRemote()
        if r then
            remoteInfo.Text = "Remote: " .. r.Name
            remoteInfo.TextColor3 = Color3.fromRGB(80, 220, 140)
        else
            remoteInfo.Text = "Remote: Not Found"
            remoteInfo.TextColor3 = Color3.fromRGB(255, 80, 80)
        end

        local b = findBall()
        if b then
            ballInfo.Text = "Ball: " .. b.Name
            ballInfo.TextColor3 = Color3.fromRGB(80, 220, 140)
        else
            ballInfo.Text = "Ball: Not Found"
            ballInfo.TextColor3 = Color3.fromRGB(160, 160, 180)
        end

        task.wait(1)
    end
end)

-- ============================================================
-- INPUT
-- ============================================================
_G.__BladeBallAPInputConn = UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Config.ToggleKey then
        Config.Enabled = not Config.Enabled
        er.Text = "  Enabled:  " .. (if Config.Enabled then "ON" else "OFF")
        er.TextColor3 = if Config.Enabled then Color3.fromRGB(80, 220, 140) else Color3.fromRGB(255, 80, 80)
    elseif input.KeyCode == Config.UIKey then
        gui.Enabled = not gui.Enabled
    end
end)

-- ============================================================
-- START — store connections in _G so re-execute can clean them up
-- ============================================================
_G.__BladeBallAPConn = RunService.Heartbeat:Connect(onHeartbeat)
local r = getParryRemote()
if r then
    print("[AutoParry] found parry remote:", r:GetFullName(), "🌸")
else
    print("[AutoParry] parry remote not found yet — will retry each frame")
end
print("[AutoParry] loaded~ press", Config.ToggleKey.Name, "to toggle uwu")-- Blade Ball Auto Parry
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/jaydenanayat-droid/blade-ball/main/aimbot.luau"))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer

-- cleanup previous instance completely
if _G.__BladeBallAPConn then
    pcall(function() _G.__BladeBallAPConn:Disconnect() end)
end
if _G.__BladeBallAPInputConn then
    pcall(function() _G.__BladeBallAPInputConn:Disconnect() end)
end
if _G.__BladeBallAPSliderConn then
    pcall(function() _G.__BladeBallAPSliderConn:Disconnect() end)
end
_G.__BladeBallAPLoaded = true

-- ============================================================
-- CONFIG
-- ============================================================
local Config = {
    Enabled    = true,
    ParryDist  = 14,
    ToggleKey  = Enum.KeyCode.X,
    UIKey      = Enum.KeyCode.RightShift,
}

-- ============================================================
-- STATE
-- ============================================================
local parrying = false
local lastBallPos = nil
local lastBallTime = 0
local lastParryTime = nil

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

-- Ball finder — confirmed: Workspace.Balls.<number> (Size 3,3,3)
-- The number changes each round. It's a direct child of "Balls".
-- Previous bug: fallback grabbed character "Torso" parts — removed fallback.
local cachedBall = nil
local function findBall()
    -- check cache
    if cachedBall and cachedBall.Parent and cachedBall:IsDescendantOf(workspace) then
        return cachedBall
    end
    cachedBall = nil

    local ballsFolder = workspace:FindFirstChild("Balls")
    if not ballsFolder then return nil end

    -- scan children of Balls — the ball is a direct child with a numeric name
    for _, c in ballsFolder:GetChildren() do
        -- direct BasePart child (the ball itself)
        if c:IsA("BasePart") then
            cachedBall = c
            return c
        end
        -- could be a Model — grab its PrimaryPart or first BasePart descendant
        if c:IsA("Model") or c:IsA("Folder") then
            if c:IsA("Model") and c.PrimaryPart then
                cachedBall = c.PrimaryPart
                return c.PrimaryPart
            end
            for _, sub in c:GetDescendants() do
                if sub:IsA("BasePart") then
                    cachedBall = sub
                    return sub
                end
            end
        end
    end

    return nil
end

-- Remote — confirmed path from in-game: ReplicatedStorage.Remotes.ParryAttempt
local cachedRemote = nil
local function getParryRemote()
    if cachedRemote and cachedRemote.Parent then return cachedRemote end
    -- hardcoded confirmed path first
    local ok, r = pcall(function()
        return ReplicatedStorage:WaitForChild("Remotes", 5):WaitForChild("ParryAttempt", 5)
    end)
    if ok and r and r:IsA("RemoteEvent") then
        cachedRemote = r
        return r
    end
    -- fallback scan just in case
    for _, d in ReplicatedStorage:GetDescendants() do
        if d:IsA("RemoteEvent") then
            local l = string.lower(d.Name)
            if string.find(l, "parry") or string.find(l, "deflect") then
                cachedRemote = d return d
            end
        end
    end
    return nil
end

-- ============================================================
-- IMPROVED APPROACH CHECK
-- uses both velocity AND position delta to catch CFrame-moved balls
-- ============================================================
local function isBallComingAtMe(ball, hrp)
    local ballPos = ball.Position
    local myPos = hrp.Position
    local toMe = myPos - ballPos
    local dist = toMe.Magnitude

    if dist > Config.ParryDist * 3 then
        return false
    end

    local direction = toMe.Unit

    -- method 1: check AssemblyLinearVelocity
    local vel = ball.AssemblyLinearVelocity
    if vel.Magnitude > 5 then
        local dot = direction:Dot(vel.Unit)
        if dot > 0.5 then
            return true
        end
    end

    -- method 2: position delta (catches CFrame-lerped balls)
    local now = tick()
    if lastBallPos and (now - lastBallTime) > 0 and (now - lastBallTime) < 0.5 then
        local moveDelta = ballPos - lastBallPos
        local dt = now - lastBallTime
        if moveDelta.Magnitude / dt > 5 then
            local moveDir = moveDelta.Unit
            local dot = direction:Dot(-moveDir)
            -- negative because moveDelta points where ball came FROM relative to where it IS
            -- actually we want: is ball moving toward me
            local dot2 = direction:Dot(moveDelta.Unit)
            if dot2 > 0.5 then
                return true
            end
        end
    end

    lastBallPos = ballPos
    lastBallTime = now
    return false
end

-- ============================================================
-- CORE LOOP
-- ============================================================
local ballFoundPrinted = false
local ballLostPrinted = false
local parryCount = 0

local function onHeartbeat()
    if not Config.Enabled then return end
    local hrp = getHRP()
    if not hrp then return end
    local ball = findBall()
    if not ball then
        lastBallPos = nil
        parrying = false
        lastParryTime = nil
        if not ballLostPrinted then
            print("[AutoParry] ball not found — waiting for next round...")
            ballLostPrinted = true
            ballFoundPrinted = false
        end
        return
    end
    if not ballFoundPrinted then
        print("[AutoParry] found ball:", ball:GetFullName())
        ballFoundPrinted = true
        ballLostPrinted = false
    end
    local dist = (ball.Position - hrp.Position).Magnitude
    if dist <= Config.ParryDist and isBallComingAtMe(ball, hrp) and not parrying then
        parrying = true
        parryCount += 1

        -- simulate F keypress (the game's actual block key)
        local ok = pcall(function()
            local VIM = game:GetService("VirtualInputManager")
            VIM:SendKeyEvent(true, Enum.KeyCode.F, false, game)
            task.delay(0.05, function()
                pcall(function()
                    VIM:SendKeyEvent(false, Enum.KeyCode.F, false, game)
                end)
            end)
        end)

        -- backup: fire remote too
        pcall(function()
            local remote = getParryRemote()
            if remote then remote:FireServer() end
        end)

        print("[AutoParry] PARRIED! dist=" .. math.floor(dist) .. " count=" .. parryCount .. (if ok then "" else " (VIM failed!)"))

        -- short cooldown, then force-unlock parry state
        task.delay(0.3, function() parrying = false end)
    end

    -- safety: if parrying is stuck for over 1 second, force reset
    if parrying and lastParryTime and (tick() - lastParryTime) > 1 then
        parrying = false
    end
    if parrying and not lastParryTime then
        lastParryTime = tick()
    end
    if not parrying then
        lastParryTime = nil
    end
end

-- ============================================================
-- CLEANUP OLD GUI
-- ============================================================
pcall(function()
    for _, g in game:GetService("CoreGui"):GetChildren() do
        if g.Name == "BladeBallAP" then g:Destroy() end
    end
end)
pcall(function()
    if gethui then
        for _, g in gethui():GetChildren() do
            if g.Name == "BladeBallAP" then g:Destroy() end
        end
    end
end)
pcall(function()
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if pg then
        for _, g in pg:GetChildren() do
            if g.Name == "BladeBallAP" then g:Destroy() end
        end
    end
end)

-- ============================================================
-- GUI — absolute simplest possible, PlayerGui only
-- ============================================================
local playerGui = LocalPlayer:WaitForChild("PlayerGui", 5)
if not playerGui then
    warn("[AutoParry] no PlayerGui found")
    RunService.Heartbeat:Connect(onHeartbeat)
    return
end

local gui = Instance.new("ScreenGui")
gui.Name = "BladeBallAP"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.IgnoreGuiInset = false
gui.Parent = playerGui

-- Main window
local main = Instance.new("Frame")
main.Name = "W"
main.Size = UDim2.fromOffset(240, 260)
main.Position = UDim2.new(0.5, -120, 0.3, 0)
main.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
main.BorderColor3 = Color3.fromRGB(80, 50, 180)
main.BorderSizePixel = 2
main.Active = true
main.Draggable = true
main.Visible = true
main.Parent = gui

-- Title
local t = Instance.new("TextLabel")
t.Size = UDim2.new(1, -36, 0, 30)
t.Position = UDim2.fromOffset(8, 2)
t.BackgroundTransparency = 1
t.Text = "Blade Ball Auto Parry"
t.TextColor3 = Color3.fromRGB(200, 160, 255)
t.TextSize = 14
t.Font = Enum.Font.GothamBold
t.TextXAlignment = Enum.TextXAlignment.Left
t.Visible = true
t.Parent = main

-- Close
local cb = Instance.new("TextButton")
cb.Size = UDim2.fromOffset(24, 20)
cb.Position = UDim2.new(1, -28, 0, 5)
cb.BackgroundColor3 = Color3.fromRGB(180, 40, 40)
cb.BorderSizePixel = 0
cb.Text = "X"
cb.TextColor3 = Color3.fromRGB(255, 255, 255)
cb.TextSize = 11
cb.Font = Enum.Font.GothamBold
cb.Visible = true
cb.Parent = main
cb.MouseButton1Click:Connect(function() gui:Destroy() end)

-- Line
local ln = Instance.new("Frame")
ln.Size = UDim2.new(1, -12, 0, 1)
ln.Position = UDim2.new(0, 6, 0, 32)
ln.BackgroundColor3 = Color3.fromRGB(80, 50, 180)
ln.BorderSizePixel = 0
ln.Visible = true
ln.Parent = main

-- Enabled row
local er = Instance.new("TextButton")
er.Size = UDim2.new(1, -16, 0, 26)
er.Position = UDim2.new(0, 8, 0, 40)
er.BackgroundColor3 = Color3.fromRGB(35, 35, 50)
er.BorderSizePixel = 0
er.Text = "  Enabled:  ON"
er.TextColor3 = Color3.fromRGB(80, 220, 140)
er.TextSize = 13
er.Font = Enum.Font.GothamBold
er.TextXAlignment = Enum.TextXAlignment.Left
er.Visible = true
er.Parent = main
er.MouseButton1Click:Connect(function()
    Config.Enabled = not Config.Enabled
    er.Text = "  Enabled:  " .. (if Config.Enabled then "ON" else "OFF")
    er.TextColor3 = if Config.Enabled then Color3.fromRGB(80, 220, 140) else Color3.fromRGB(255, 80, 80)
end)

-- Distance label
local dl = Instance.new("TextLabel")
dl.Size = UDim2.new(1, -16, 0, 20)
dl.Position = UDim2.new(0, 8, 0, 74)
dl.BackgroundTransparency = 1
dl.Text = "Parry Distance: " .. Config.ParryDist
dl.TextColor3 = Color3.fromRGB(220, 220, 240)
dl.TextSize = 12
dl.Font = Enum.Font.GothamMedium
dl.TextXAlignment = Enum.TextXAlignment.Left
dl.Visible = true
dl.Parent = main

-- Distance slider track
local st = Instance.new("Frame")
st.Size = UDim2.new(1, -20, 0, 10)
st.Position = UDim2.new(0, 10, 0, 96)
st.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
st.BorderSizePixel = 0
st.Visible = true
st.Parent = main

-- Distance slider fill
local pct = (Config.ParryDist - 5) / 45
local sf = Instance.new("Frame")
sf.Size = UDim2.new(pct, 0, 1, 0)
sf.BackgroundColor3 = Color3.fromRGB(120, 80, 255)
sf.BorderSizePixel = 0
sf.Visible = true
sf.Parent = st

-- Slider button overlay
local sliding = false
local sb = Instance.new("TextButton")
sb.Size = UDim2.new(1, -20, 0, 18)
sb.Position = UDim2.new(0, 10, 0, 90)
sb.BackgroundTransparency = 1
sb.Text = ""
sb.Visible = true
sb.Parent = main

local function updSlider(ix)
    local ap = st.AbsolutePosition.X
    local as = st.AbsoluteSize.X
    if as <= 0 then return end
    local r = math.clamp((ix - ap) / as, 0, 1)
    local v = math.floor(5 + r * 45 + 0.5)
    sf.Size = UDim2.new((v - 5) / 45, 0, 1, 0)
    dl.Text = "Parry Distance: " .. v
    Config.ParryDist = v
end

sb.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        sliding = true
        updSlider(input.Position.X)
    end
end)
sb.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        sliding = false
    end
end)
_G.__BladeBallAPSliderConn = UserInputService.InputChanged:Connect(function(input)
    if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        updSlider(input.Position.X)
    end
end)

-- Line 2
local ln2 = Instance.new("Frame")
ln2.Size = UDim2.new(1, -12, 0, 1)
ln2.Position = UDim2.new(0, 6, 0, 114)
ln2.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
ln2.BorderSizePixel = 0
ln2.Visible = true
ln2.Parent = main

-- Info rows as simple TextLabels
local function infoRow(text, y)
    local l = Instance.new("TextLabel")
    l.Name = text
    l.Size = UDim2.new(1, -16, 0, 18)
    l.Position = UDim2.new(0, 8, 0, y)
    l.BackgroundTransparency = 1
    l.Text = text
    l.TextColor3 = Color3.fromRGB(160, 160, 180)
    l.TextSize = 11
    l.Font = Enum.Font.Gotham
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Visible = true
    l.Parent = main
    return l
end

local remoteInfo = infoRow("Remote: ...", 120)
local ballInfo = infoRow("Ball: ...", 140)
infoRow("Toggle: " .. Config.ToggleKey.Name, 160)
infoRow("Hide UI: " .. Config.UIKey.Name, 180)

-- Minus / Plus buttons for distance (backup if slider doesn't work)
local minusBtn = Instance.new("TextButton")
minusBtn.Size = UDim2.fromOffset(30, 22)
minusBtn.Position = UDim2.new(0, 8, 0, 206)
minusBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
minusBtn.BorderSizePixel = 0
minusBtn.Text = "-"
minusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
minusBtn.TextSize = 16
minusBtn.Font = Enum.Font.GothamBold
minusBtn.Visible = true
minusBtn.Parent = main
minusBtn.MouseButton1Click:Connect(function()
    Config.ParryDist = math.max(5, Config.ParryDist - 1)
    dl.Text = "Parry Distance: " .. Config.ParryDist
    sf.Size = UDim2.new((Config.ParryDist - 5) / 45, 0, 1, 0)
end)

local plusBtn = Instance.new("TextButton")
plusBtn.Size = UDim2.fromOffset(30, 22)
plusBtn.Position = UDim2.new(0, 44, 0, 206)
plusBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
plusBtn.BorderSizePixel = 0
plusBtn.Text = "+"
plusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
plusBtn.TextSize = 16
plusBtn.Font = Enum.Font.GothamBold
plusBtn.Visible = true
plusBtn.Parent = main
plusBtn.MouseButton1Click:Connect(function()
    Config.ParryDist = math.min(50, Config.ParryDist + 1)
    dl.Text = "Parry Distance: " .. Config.ParryDist
    sf.Size = UDim2.new((Config.ParryDist - 5) / 45, 0, 1, 0)
end)

local distBtnLabel = Instance.new("TextLabel")
distBtnLabel.Size = UDim2.new(0.5, 0, 0, 22)
distBtnLabel.Position = UDim2.new(0, 80, 0, 206)
distBtnLabel.BackgroundTransparency = 1
distBtnLabel.Text = "adjust distance"
distBtnLabel.TextColor3 = Color3.fromRGB(100, 100, 120)
distBtnLabel.TextSize = 10
distBtnLabel.Font = Enum.Font.Gotham
distBtnLabel.TextXAlignment = Enum.TextXAlignment.Left
distBtnLabel.Visible = true
distBtnLabel.Parent = main

-- Credits
local cr = Instance.new("TextLabel")
cr.Size = UDim2.new(1, 0, 0, 16)
cr.Position = UDim2.new(0, 0, 0, 238)
cr.BackgroundTransparency = 1
cr.Text = "jaydenanayat-droid"
cr.TextColor3 = Color3.fromRGB(80, 80, 100)
cr.TextSize = 9
cr.Font = Enum.Font.Gotham
cr.Visible = true
cr.Parent = main

-- ============================================================
-- LIVE STATUS
-- ============================================================
task.spawn(function()
    while gui and gui.Parent do
        local r = getParryRemote()
        if r then
            remoteInfo.Text = "Remote: " .. r.Name
            remoteInfo.TextColor3 = Color3.fromRGB(80, 220, 140)
        else
            remoteInfo.Text = "Remote: Not Found"
            remoteInfo.TextColor3 = Color3.fromRGB(255, 80, 80)
        end

        local b = findBall()
        if b then
            ballInfo.Text = "Ball: " .. b.Name
            ballInfo.TextColor3 = Color3.fromRGB(80, 220, 140)
        else
            ballInfo.Text = "Ball: Not Found"
            ballInfo.TextColor3 = Color3.fromRGB(160, 160, 180)
        end

        task.wait(1)
    end
end)

-- ============================================================
-- INPUT
-- ============================================================
_G.__BladeBallAPInputConn = UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Config.ToggleKey then
        Config.Enabled = not Config.Enabled
        er.Text = "  Enabled:  " .. (if Config.Enabled then "ON" else "OFF")
        er.TextColor3 = if Config.Enabled then Color3.fromRGB(80, 220, 140) else Color3.fromRGB(255, 80, 80)
    elseif input.KeyCode == Config.UIKey then
        gui.Enabled = not gui.Enabled
    end
end)

-- ============================================================
-- START — store connections in _G so re-execute can clean them up
-- ============================================================
_G.__BladeBallAPConn = RunService.Heartbeat:Connect(onHeartbeat)
local r = getParryRemote()
if r then
    print("[AutoParry] found parry remote:", r:GetFullName(), "🌸")
else
    print("[AutoParry] parry remote not found yet — will retry each frame")
end
print("[AutoParry] loaded~ press", Config.ToggleKey.Name, "to toggle uwu")
