-- Blade Ball Auto Parry
-- Loaded via: loadstring(game:HttpGet("https://raw.githubusercontent.com/jaydenanayat-droid/roblox-rivals/main/aimbot.luau"))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

-- ============================================================
-- CONFIG — tune these in-game, values are UNCALIBRATED defaults
-- ============================================================
local Config = {
    Enabled           = true,
    ParryDistance      = 15,    -- studs — uncalibrated, adjust per build/ping
    AutoParryKey       = Enum.KeyCode.X, -- toggle on/off
    ShowStatus         = true,  -- simple screen gui status
}

-- ============================================================
-- STATE
-- ============================================================
local parrying = false
local connection: RBXScriptConnection? = nil
local statusGui: ScreenGui? = nil
local statusLabel: TextLabel? = nil

-- ============================================================
-- UTILS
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
-- nuu, ball instance name and container depend on the game build~
-- these are common patterns but you gotta confirm in-game :3
-- check Workspace for a folder or the ball model name
-- ============================================================
local BALL_CONTAINER_CANDIDATES = { "Balls", "BallStorage", "GameItems" }
local BALL_NAME_CANDIDATES = { "Ball", "BladeBall", "TheBall" }

local function findBallContainer(): Instance?
    for _, name in BALL_CONTAINER_CANDIDATES do
        local container = Workspace:FindFirstChild(name)
        if container then return container end
    end
    -- fallback: scan workspace direct children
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
-- nuu, the remote name and args are build-dependent~
-- you MUST confirm the actual RemoteEvent/RemoteFunction name
-- in ReplicatedStorage (or wherever the game keeps them)
-- by checking network traffic or decompiling the client scripts
-- ============================================================
local PARRY_REMOTE_CANDIDATES = { "Parry", "ParryBall", "Hit", "Deflect" }

local function findParryRemote(): RemoteEvent?
    for _, name in PARRY_REMOTE_CANDIDATES do
        local remote = ReplicatedStorage:FindFirstChild(name, true)
        if remote and remote:IsA("RemoteEvent") then
            return remote :: RemoteEvent
        end
    end
    -- deeper search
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
-- STATUS GUI
-- ============================================================
local function createStatusGui()
    if statusGui then return end

    statusGui = Instance.new("ScreenGui")
    statusGui.Name = "AutoParryStatus"
    statusGui.ResetOnSpawn = false
    statusGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    statusLabel = Instance.new("TextLabel")
    statusLabel.Size = UDim2.new(0, 200, 0, 30)
    statusLabel.Position = UDim2.new(0.5, -100, 0, 10)
    statusLabel.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    statusLabel.BackgroundTransparency = 0.3
    statusLabel.TextColor3 = Color3.fromRGB(0, 255, 100)
    statusLabel.Font = Enum.Font.GothamBold
    statusLabel.TextSize = 14
    statusLabel.Text = "Auto Parry: ON"
    statusLabel.Parent = statusGui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = statusLabel

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(0, 255, 100)
    stroke.Thickness = 1
    stroke.Parent = statusLabel

    -- gotta use the right parent for your executor uwu
    local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if playerGui then
        statusGui.Parent = playerGui
    elseif gethui then
        statusGui.Parent = gethui()
    elseif syn and syn.protect_gui then
        syn.protect_gui(statusGui)
        statusGui.Parent = game:GetService("CoreGui")
    else
        statusGui.Parent = game:GetService("CoreGui")
    end
end

local function updateStatusGui()
    if not statusLabel then return end
    if Config.Enabled then
        statusLabel.Text = "Auto Parry: ON"
        statusLabel.TextColor3 = Color3.fromRGB(0, 255, 100)
    else
        statusLabel.Text = "Auto Parry: OFF"
        statusLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
    end
end

-- ============================================================
-- BALL TRAJECTORY CHECK
-- is the ball coming toward us specifically?
-- ============================================================
local function isBallApproaching(ball: BasePart, hrp: BasePart): boolean
    local toPlayer = (hrp.Position - ball.Position)
    local dist = toPlayer.Magnitude

    if dist > Config.ParryDistance * 3 then return false end -- too far to care

    local ballVel = ball.AssemblyLinearVelocity
    if ballVel.Magnitude < 1 then return false end -- ball is idle

    local dot = toPlayer.Unit:Dot(ballVel.Unit)
    return dot > 0.6 -- ball is heading roughly our way~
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
                -- fire the parry~ the args might need adjusting per build
                -- some builds send no args, some send the ball instance
                remote:FireServer()
            else
                warn("[AutoParry] nuu, couldn't find parry remote~ check ReplicatedStorage >w<")
            end

            -- cooldown so we don't spam fire uwu
            task.delay(0.3, function()
                parrying = false
            end)
        end
    end
end

-- ============================================================
-- TOGGLE KEYBIND
-- ============================================================
local function onInput(input: InputObject, gameProcessed: boolean)
    if gameProcessed then return end
    if input.KeyCode == Config.AutoParryKey and input.UserInputState == Enum.UserInputState.Begin then
        Config.Enabled = not Config.Enabled
        updateStatusGui()
    end
end

-- ============================================================
-- INIT
-- ============================================================
local function init()
    -- cleanup previous load if re-executed
    if connection then
        connection:Disconnect()
        connection = nil
    end
    if statusGui then
        statusGui:Destroy()
        statusGui = nil
        statusLabel = nil
    end

    if Config.ShowStatus then
        createStatusGui()
        updateStatusGui()
    end

    connection = RunService.Heartbeat:Connect(onHeartbeat)

    local UIS = game:GetService("UserInputService")
    UIS.InputBegan:Connect(onInput)

    -- let you know it loaded~ :3
    local remote = getParryRemote()
    if remote then
        print("[AutoParry] found parry remote:", remote:GetFullName(), "🌸")
    else
        warn("[AutoParry] nuu~ parry remote not found yet, will keep looking each frame >w<")
    end
    print("[AutoParry] loaded~ press", Config.AutoParryKey.Name, "to toggle uwu")
end

init()
