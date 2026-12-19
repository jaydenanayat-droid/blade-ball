--[[
    Blox Fruits Auto Farm + Auto Quest  v1.8
    Potassium-compatible · PlayerGui only · no UICorner/UIListLayout/UIStroke/UIScale
    VirtualInputManager combat · CFrame teleport · ProximityPrompt quest interaction
    NEW: RoSploit-style sidebar tab UI

    loadstring(game:HttpGet("https://raw.githubusercontent.com/jaydenanayat-droid/blade-ball/main/bloxfruits.luau"))()
]]

---------------------------------------------------------------------
-- cleanup previous instance
---------------------------------------------------------------------
if _G.__BFLoaded then
    if _G.__BFConn then
        for _, c in _G.__BFConn do pcall(function() c:Disconnect() end) end
    end
    if _G.__BFGui then pcall(function() _G.__BFGui:Destroy() end) end
end
_G.__BFLoaded = true
_G.__BFConn = {}

---------------------------------------------------------------------
-- services
---------------------------------------------------------------------
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local VIM              = game:GetService("VirtualInputManager")
local UserInputService = game:GetService("UserInputService")

local LP     = Players.LocalPlayer
local plrGui = LP:WaitForChild("PlayerGui")

---------------------------------------------------------------------
-- config
---------------------------------------------------------------------
local Config = {
    AutoFarm     = false,
    AutoQuest    = false,
    FarmRadius   = 500,
    AttackDelay  = 0.35,
    TeleportUp   = 7,
    TeleportFwd  = 4,
    QuestScanInterval = 2,
}

---------------------------------------------------------------------
-- state
---------------------------------------------------------------------
local currentTarget    = nil
local currentQuestNPC  = nil
local lastAttackTime   = 0
local lastQuestScan    = 0
local questActive      = false
local stats = {
    mobsKilled = 0,
    questsDone = 0,
    status     = "Idle",
    target     = "None",
    questNPC   = "None",
}

---------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------
local function refreshChar()
    local char = LP.Character
    if not char then return nil, nil, nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum then return nil, nil, nil end
    if hum.Health <= 0 then return nil, nil, nil end
    return char, hrp, hum
end

local function getPlayerLevel()
    local ls = LP:FindFirstChild("leaderstats")
    if ls then
        local lv = ls:FindFirstChild("Level") or ls:FindFirstChild("Lv")
        if lv then return tonumber(lv.Value) or 0 end
    end
    local data = LP:FindFirstChild("Data")
    if data then
        local lv = data:FindFirstChild("Level")
        if lv then return tonumber(lv.Value) or 0 end
    end
    for _, v in LP:GetDescendants() do
        if (v:IsA("IntValue") or v:IsA("NumberValue")) and v.Name == "Level" then
            return tonumber(v.Value) or 0
        end
    end
    return 0
end

local function isPlayer(model)
    for _, p in Players:GetPlayers() do
        if p.Character == model then return true end
    end
    return false
end

local function getRoot(model)
    return model:FindFirstChild("HumanoidRootPart")
        or model:FindFirstChild("Torso")
        or model:FindFirstChild("Head")
end

local function distTo(part)
    local _, hrp = refreshChar()
    if not hrp or not part then return math.huge end
    return (part.Position - hrp.Position).Magnitude
end

---------------------------------------------------------------------
-- friendly NPC detection
---------------------------------------------------------------------
local function isFriendlyNPC(model)
    for _, child in model:GetDescendants() do
        if child:IsA("ProximityPrompt") or child:IsA("ClickDetector")
           or child:IsA("Dialog") or child:IsA("DialogChoice")
           or child:IsA("BillboardGui") then
            return true
        end
    end
    local n = model.Name:lower()
    local friendlyKeywords = {
        "quest", "npc", "giver", "trainer", "shop", "merchant",
        "dealer", "master", "teacher", "agent", "blox fruit",
        "sword", "fighting style", "ability", "enhance", "upgrade",
        "boat", "captain", "marine", "citizen", "villager",
        "scientist", "doctor", "nurse", "guard", "officer",
        "luxury", "advanced", "mysterious", "dark step",
        "electric", "fishman", "sky", "colosseum", "cafe",
        "bartender", "manager", "boss", "king", "elder",
    }
    for _, keyword in friendlyKeywords do
        if string.find(n, keyword) then
            return true
        end
    end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if hum then
        if hum.WalkSpeed == 0 and hum.MaxHealth >= 1000000 then
            return true
        end
    end
    return false
end

---------------------------------------------------------------------
-- mob scanner
---------------------------------------------------------------------
local function findNearestMob(nameFilter)
    local _, hrp = refreshChar()
    if not hrp then return nil end

    local best, bestDist = nil, math.huge

    for _, obj in workspace:GetDescendants() do
        if obj:IsA("Humanoid") and obj.Health > 0 then
            local model = obj.Parent
            if model and model:IsA("Model") and not isPlayer(model) then
                if isFriendlyNPC(model) then
                    continue
                end
                if nameFilter and not string.find(model.Name:lower(), nameFilter:lower()) then
                    continue
                end
                local root = getRoot(model)
                if root then
                    local d = (root.Position - hrp.Position).Magnitude
                    if d < Config.FarmRadius and d < bestDist then
                        best = model
                        bestDist = d
                    end
                end
            end
        end
    end
    return best, bestDist
end

---------------------------------------------------------------------
-- teleport / float above target
---------------------------------------------------------------------
local function floatAbove(model)
    local _, hrp = refreshChar()
    if not hrp then return end
    local root = getRoot(model)
    if not root then return end
    hrp.CFrame = root.CFrame * CFrame.new(0, Config.TeleportUp, 0)
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
end

---------------------------------------------------------------------
-- attack via VirtualInputManager
---------------------------------------------------------------------
local function doAttack()
    local now = tick()
    if now - lastAttackTime < Config.AttackDelay then return end
    lastAttackTime = now
    VIM:SendMouseButtonEvent(0, 0, 0, true, game, 1)
    task.delay(0.05, function()
        VIM:SendMouseButtonEvent(0, 0, 0, false, game, 1)
    end)
end

---------------------------------------------------------------------
-- quest NPC finder
---------------------------------------------------------------------
local function findQuestNPCs()
    local npcs = {}
    local seen = {}
    local _, hrp = refreshChar()
    if not hrp then return npcs end

    for _, obj in workspace:GetDescendants() do
        if obj:IsA("ProximityPrompt") or obj:IsA("ClickDetector") then
            local model = obj.Parent
            while model and not model:IsA("Model") do
                model = model.Parent
            end
            if model and model:IsA("Model") and not isPlayer(model) and not seen[model] then
                local root = getRoot(model)
                if root then
                    seen[model] = true
                    table.insert(npcs, {
                        model = model,
                        prompt = obj:IsA("ProximityPrompt") and obj or nil,
                        click = obj:IsA("ClickDetector") and obj or nil,
                        name = model.Name,
                        dist = (root.Position - hrp.Position).Magnitude,
                    })
                end
            end
        end
    end

    for _, obj in workspace:GetDescendants() do
        if obj:IsA("Model") and not seen[obj] and not isPlayer(obj) then
            local n = obj.Name:lower()
            if string.find(n, "quest") or string.find(n, "npc")
               or string.find(n, "giver") or string.find(n, "trainer") then
                local root = getRoot(obj)
                if root then
                    seen[obj] = true
                    local pp = obj:FindFirstChildOfClass("ProximityPrompt", true)
                    local cd = obj:FindFirstChildOfClass("ClickDetector", true)
                    table.insert(npcs, {
                        model = obj,
                        prompt = pp,
                        click = cd,
                        name = obj.Name,
                        dist = (root.Position - hrp.Position).Magnitude,
                    })
                end
            end
        end
    end

    table.sort(npcs, function(a, b) return a.dist < b.dist end)
    return npcs
end

---------------------------------------------------------------------
-- interact with quest NPC — multi-method
---------------------------------------------------------------------
local function interactWithNPC(npcData)
    local _, hrp = refreshChar()
    if not hrp then return false end

    local root = getRoot(npcData.model)
    if not root then return false end
    hrp.CFrame = root.CFrame * CFrame.new(0, 0, -3)
    task.wait(0.5)

    -- method 1: fireproximityprompt
    if npcData.prompt then
        pcall(function() fireproximityprompt(npcData.prompt) end)
        task.wait(0.3)
    end

    -- method 2: fire ClickDetector
    if npcData.click then
        pcall(function() fireclickdetector(npcData.click) end)
        task.wait(0.3)
    end

    -- method 3: simulate E key
    VIM:SendKeyEvent(true, Enum.KeyCode.E, false, game)
    task.wait(0.15)
    VIM:SendKeyEvent(false, Enum.KeyCode.E, false, game)
    task.wait(0.5)

    -- method 4: click directly on NPC head
    local npcHead = npcData.model:FindFirstChild("Head")
    if npcHead then
        local cam = workspace.CurrentCamera
        if cam then
            local screenPos, onScreen = cam:WorldToScreenPoint(npcHead.Position)
            if onScreen then
                VIM:SendMouseButtonEvent(screenPos.X, screenPos.Y, 0, true, game, 1)
                task.delay(0.05, function()
                    VIM:SendMouseButtonEvent(screenPos.X, screenPos.Y, 0, false, game, 1)
                end)
                task.wait(0.5)
            end
        end
    end

    -- spam click quest dialog buttons
    local accepted = false
    for attempt = 1, 10 do
        local clickedAny = false

        for _, gui in plrGui:GetDescendants() do
            if (gui:IsA("TextButton") or gui:IsA("ImageButton"))
               and gui.Visible and gui.AbsoluteSize.X > 10
               and gui.AbsoluteSize.Y > 10 then

                local txt = ""
                if gui:IsA("TextButton") then txt = gui.Text:lower() end

                -- skip bad buttons
                local isBad = string.find(txt, "nevermind")
                    or string.find(txt, "cancel")
                    or string.find(txt, "close")
                    or string.find(txt, "purchase")
                    or string.find(txt, "buy")
                    or string.find(txt, "menu")
                    or string.find(txt, "setting")
                    or string.find(txt, "equip")
                    or string.find(txt, "use")
                    or string.find(txt, "spin")
                    or string.find(txt, "store")
                    or string.find(txt, "teleport")

                if isBad then continue end

                -- check if inside quest dialog
                local isInQuestDialog = false
                local parent = gui.Parent
                while parent and parent ~= plrGui do
                    if parent:IsA("Frame") or parent:IsA("ScreenGui") then
                        for _, sib in parent:GetChildren() do
                            if sib:IsA("TextLabel") then
                                local sibTxt = sib.Text:lower()
                                if string.find(sibTxt, "quest")
                                   or string.find(sibTxt, "select")
                                   or string.find(sibTxt, "defeat")
                                   or string.find(sibTxt, "reward")
                                   or string.find(sibTxt, "description")
                                   or string.find(sibTxt, "level required") then
                                    isInQuestDialog = true
                                    break
                                end
                            end
                        end
                        if isInQuestDialog then break end
                    end
                    parent = parent.Parent
                end

                -- also count known good text
                if txt == "quest" or string.find(txt, "accept")
                   or string.find(txt, "start") or string.find(txt, "begin")
                   or string.find(txt, "yes") or string.find(txt, "ok")
                   or string.find(txt, "confirm") then
                    isInQuestDialog = true
                end

                if isInQuestDialog then
                    local btnName = gui:IsA("TextButton") and gui.Text or "ImageButton"
                    print("[BF] firing button: " .. btnName .. " (attempt " .. attempt .. ")")

                    pcall(function() gui.MouseButton1Click:Fire() end)
                    pcall(function() gui.Activated:Fire() end)
                    pcall(function() gui.MouseButton1Down:Fire() end)

                    local pos = gui.AbsolutePosition + gui.AbsoluteSize / 2
                    VIM:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 1)
                    task.delay(0.05, function()
                        VIM:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 1)
                    end)

                    clickedAny = true
                    accepted = true
                end
            end
        end

        if not clickedAny and accepted then
            break
        end
        task.wait(0.5)
    end

    return accepted
end

---------------------------------------------------------------------
-- quest completion check
---------------------------------------------------------------------
local function isQuestComplete()
    for _, gui in plrGui:GetDescendants() do
        if gui:IsA("TextLabel") or gui:IsA("TextButton") then
            local txt = gui.Text:lower()
            if string.find(txt, "completed") or string.find(txt, "finished")
               or string.find(txt, "claim") or string.find(txt, "collect reward") then
                if gui.Visible and gui.AbsoluteSize.X > 5 then
                    if gui:IsA("TextButton") then
                        local pos = gui.AbsolutePosition + gui.AbsoluteSize / 2
                        VIM:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 1)
                        task.delay(0.05, function()
                            VIM:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 1)
                        end)
                    end
                    return true
                end
            end
        end
    end
    return false
end

---------------------------------------------------------------------
-- get quest target name from GUI
---------------------------------------------------------------------
local function getQuestTargetName()
    for _, gui in plrGui:GetDescendants() do
        if gui:IsA("TextLabel") and gui.Visible then
            local txt = gui.Text
            local target = string.match(txt, "[Dd]efeat%s+%d+%s+(.+)")
                        or string.match(txt, "[Kk]ill%s+%d+%s+(.+)")
                        or string.match(txt, "[Ee]liminate%s+%d+%s+(.+)")
            if target then
                target = target:gsub("[%.!%?%]%)]+$", ""):gsub("%s+$", "")
                if #target > 1 and #target < 50 then
                    return target
                end
            end
        end
    end
    return nil
end

---------------------------------------------------------------------
-- UI — RoSploit XV-style sidebar tabs
-- Potassium safe: no UICorner, UIListLayout, UIStroke, UIScale
---------------------------------------------------------------------
local COLORS = {
    bg        = Color3.fromRGB(18, 18, 24),     -- main background
    sidebar   = Color3.fromRGB(14, 14, 20),     -- sidebar darker
    accent    = Color3.fromRGB(100, 60, 200),    -- purple accent
    accentDim = Color3.fromRGB(60, 40, 120),     -- dimmed accent
    tabHover  = Color3.fromRGB(30, 28, 42),      -- tab hover
    tabActive = Color3.fromRGB(40, 35, 60),      -- active tab bg
    text      = Color3.fromRGB(220, 220, 235),   -- main text
    textDim   = Color3.fromRGB(140, 140, 165),   -- dimmed text
    textMuted = Color3.fromRGB(90, 90, 110),     -- muted text
    toggleOn  = Color3.fromRGB(80, 200, 100),    -- toggle on
    toggleOff = Color3.fromRGB(180, 50, 60),     -- toggle off
    card      = Color3.fromRGB(25, 24, 35),      -- info card bg
    border    = Color3.fromRGB(45, 42, 65),      -- subtle border
}

local SIDEBAR_W  = 130
local CONTENT_W  = 280
local TOTAL_W    = SIDEBAR_W + CONTENT_W
local TOTAL_H    = 330
local TITLE_H    = 36
local TAB_H      = 32

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "BFAutoFarm"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = plrGui
_G.__BFGui = screenGui

-- main outer frame (draggable)
local mainFrame = Instance.new("Frame")
mainFrame.Name = "Main"
mainFrame.Size = UDim2.new(0, TOTAL_W, 0, TOTAL_H)
mainFrame.Position = UDim2.new(0.5, -(TOTAL_W / 2), 0.5, -(TOTAL_H / 2))
mainFrame.BackgroundColor3 = COLORS.bg
mainFrame.BorderSizePixel = 1
mainFrame.BorderColor3 = COLORS.border
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

---------------------------------------------------------------------
-- TITLE BAR
---------------------------------------------------------------------
local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, TITLE_H)
titleBar.BackgroundColor3 = COLORS.accent
titleBar.BorderSizePixel = 0
titleBar.Parent = mainFrame

local titleText = Instance.new("TextLabel")
titleText.Size = UDim2.new(1, -60, 1, 0)
titleText.Position = UDim2.new(0, 12, 0, 0)
titleText.BackgroundTransparency = 1
titleText.Text = "Blox Fruits Hub"
titleText.TextColor3 = Color3.fromRGB(255, 255, 255)
titleText.TextSize = 15
titleText.Font = Enum.Font.GothamBold
titleText.TextXAlignment = Enum.TextXAlignment.Left
titleText.Parent = titleBar

-- minimize button
local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.new(0, 28, 0, 28)
minBtn.Position = UDim2.new(1, -60, 0, 4)
minBtn.BackgroundTransparency = 1
minBtn.Text = "—"
minBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
minBtn.TextSize = 16
minBtn.Font = Enum.Font.GothamBold
minBtn.Parent = titleBar

-- close button (hides UI, doesn't stop scripts)
local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 28, 0, 28)
closeBtn.Position = UDim2.new(1, -32, 0, 4)
closeBtn.BackgroundTransparency = 1
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.TextSize = 15
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Parent = titleBar

---------------------------------------------------------------------
-- SIDEBAR
---------------------------------------------------------------------
local sidebar = Instance.new("Frame")
sidebar.Size = UDim2.new(0, SIDEBAR_W, 1, -TITLE_H)
sidebar.Position = UDim2.new(0, 0, 0, TITLE_H)
sidebar.BackgroundColor3 = COLORS.sidebar
sidebar.BorderSizePixel = 0
sidebar.Parent = mainFrame

-- sidebar right edge line
local sidebarEdge = Instance.new("Frame")
sidebarEdge.Size = UDim2.new(0, 1, 1, 0)
sidebarEdge.Position = UDim2.new(1, 0, 0, 0)
sidebarEdge.BackgroundColor3 = COLORS.border
sidebarEdge.BorderSizePixel = 0
sidebarEdge.Parent = sidebar

---------------------------------------------------------------------
-- CONTENT AREA
---------------------------------------------------------------------
local contentArea = Instance.new("Frame")
contentArea.Size = UDim2.new(0, CONTENT_W, 1, -TITLE_H)
contentArea.Position = UDim2.new(0, SIDEBAR_W, 0, TITLE_H)
contentArea.BackgroundColor3 = COLORS.bg
contentArea.BorderSizePixel = 0
contentArea.ClipsDescendants = true
contentArea.Parent = mainFrame

---------------------------------------------------------------------
-- TAB SYSTEM
---------------------------------------------------------------------
local pages = {}       -- name -> content frame
local tabButtons = {}  -- name -> tab button frame
local activeTab = nil

local function switchTab(name)
    if activeTab == name then return end
    -- hide all pages, dim all tabs
    for n, page in pages do
        page.Visible = false
    end
    for n, tabBg in tabButtons do
        tabBg.BackgroundColor3 = COLORS.sidebar
        -- find the label child and dim it
        local lbl = tabBg:FindFirstChildOfClass("TextLabel")
        if lbl then lbl.TextColor3 = COLORS.textDim end
        -- find the indicator
        local ind = tabBg:FindFirstChild("Indicator")
        if ind then ind.Visible = false end
    end
    -- show selected page, highlight tab
    if pages[name] then
        pages[name].Visible = true
    end
    if tabButtons[name] then
        tabButtons[name].BackgroundColor3 = COLORS.tabActive
        local lbl = tabButtons[name]:FindFirstChildOfClass("TextLabel")
        if lbl then lbl.TextColor3 = COLORS.text end
        local ind = tabButtons[name]:FindFirstChild("Indicator")
        if ind then ind.Visible = true end
    end
    activeTab = name
end

local function makeTab(name, icon, yIndex)
    local y = 10 + (yIndex * (TAB_H + 4))

    -- tab button background
    local tabBg = Instance.new("Frame")
    tabBg.Name = "Tab_" .. name
    tabBg.Size = UDim2.new(1, -8, 0, TAB_H)
    tabBg.Position = UDim2.new(0, 4, 0, y)
    tabBg.BackgroundColor3 = COLORS.sidebar
    tabBg.BorderSizePixel = 0
    tabBg.Parent = sidebar

    -- accent indicator (left edge)
    local indicator = Instance.new("Frame")
    indicator.Name = "Indicator"
    indicator.Size = UDim2.new(0, 3, 0.6, 0)
    indicator.Position = UDim2.new(0, 0, 0.2, 0)
    indicator.BackgroundColor3 = COLORS.accent
    indicator.BorderSizePixel = 0
    indicator.Visible = false
    indicator.Parent = tabBg

    -- icon text (emoji-style)
    local iconLabel = Instance.new("TextLabel")
    iconLabel.Size = UDim2.new(0, 24, 1, 0)
    iconLabel.Position = UDim2.new(0, 10, 0, 0)
    iconLabel.BackgroundTransparency = 1
    iconLabel.Text = icon
    iconLabel.TextColor3 = COLORS.textDim
    iconLabel.TextSize = 14
    iconLabel.Font = Enum.Font.Gotham
    iconLabel.Parent = tabBg

    -- tab label
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -44, 1, 0)
    label.Position = UDim2.new(0, 38, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = name
    label.TextColor3 = COLORS.textDim
    label.TextSize = 13
    label.Font = Enum.Font.Gotham
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = tabBg

    -- invisible click button on top
    local clickBtn = Instance.new("TextButton")
    clickBtn.Size = UDim2.new(1, 0, 1, 0)
    clickBtn.BackgroundTransparency = 1
    clickBtn.Text = ""
    clickBtn.Parent = tabBg

    clickBtn.MouseButton1Click:Connect(function()
        switchTab(name)
    end)

    -- content page
    local page = Instance.new("Frame")
    page.Name = "Page_" .. name
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.Visible = false
    page.Parent = contentArea

    pages[name] = page
    tabButtons[name] = tabBg
    return page
end

---------------------------------------------------------------------
-- CREATE TABS
---------------------------------------------------------------------
local homePage     = makeTab("Home",     ">", 0)
local farmPage     = makeTab("Farm",     "*", 1)
local questPage    = makeTab("Quest",    "?", 2)
local settingsPage = makeTab("Settings", "#", 3)

---------------------------------------------------------------------
-- HELPER: create UI elements inside pages
---------------------------------------------------------------------
local function makePageTitle(parent, text, y)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -30, 0, 24)
    lbl.Position = UDim2.new(0, 15, 0, y)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = COLORS.text
    lbl.TextSize = 16
    lbl.Font = Enum.Font.GothamBold
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = parent
    return lbl
end

local function makeLabel(parent, text, y)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -30, 0, 18)
    lbl.Position = UDim2.new(0, 15, 0, y)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = COLORS.textDim
    lbl.TextSize = 12
    lbl.Font = Enum.Font.Gotham
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = parent
    return lbl
end

local function makeCard(parent, y, h)
    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, -30, 0, h)
    card.Position = UDim2.new(0, 15, 0, y)
    card.BackgroundColor3 = COLORS.card
    card.BorderSizePixel = 1
    card.BorderColor3 = COLORS.border
    card.Parent = parent
    return card
end

local function makeToggleRow(parent, name, y, default)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -30, 0, 34)
    row.Position = UDim2.new(0, 15, 0, y)
    row.BackgroundColor3 = COLORS.card
    row.BorderSizePixel = 1
    row.BorderColor3 = COLORS.border
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.65, 0, 1, 0)
    label.Position = UDim2.new(0, 10, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = name
    label.TextColor3 = COLORS.text
    label.TextSize = 13
    label.Font = Enum.Font.Gotham
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 55, 0, 22)
    btn.Position = UDim2.new(1, -65, 0.5, -11)
    btn.BackgroundColor3 = default and COLORS.toggleOn or COLORS.toggleOff
    btn.BorderSizePixel = 1
    btn.BorderColor3 = COLORS.border
    btn.Text = default and "ON" or "OFF"
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamBold
    btn.Parent = row

    return btn
end

local function makeSliderRow(parent, name, y, min, max, default, configKey)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -30, 0, 48)
    row.Position = UDim2.new(0, 15, 0, y)
    row.BackgroundColor3 = COLORS.card
    row.BorderSizePixel = 1
    row.BorderColor3 = COLORS.border
    row.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.6, 0, 0, 20)
    label.Position = UDim2.new(0, 10, 0, 2)
    label.BackgroundTransparency = 1
    label.Text = name
    label.TextColor3 = COLORS.text
    label.TextSize = 12
    label.Font = Enum.Font.Gotham
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local valLabel = Instance.new("TextLabel")
    valLabel.Size = UDim2.new(0.35, 0, 0, 20)
    valLabel.Position = UDim2.new(0.6, 0, 0, 2)
    valLabel.BackgroundTransparency = 1
    valLabel.Text = tostring(default)
    valLabel.TextColor3 = COLORS.accent
    valLabel.TextSize = 12
    valLabel.Font = Enum.Font.GothamBold
    valLabel.TextXAlignment = Enum.TextXAlignment.Right
    valLabel.Parent = row

    -- slider track
    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -20, 0, 6)
    track.Position = UDim2.new(0, 10, 0, 28)
    track.BackgroundColor3 = COLORS.border
    track.BorderSizePixel = 0
    track.Parent = row

    -- slider fill
    local pct = (default - min) / (max - min)
    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(pct, 0, 1, 0)
    fill.BackgroundColor3 = COLORS.accent
    fill.BorderSizePixel = 0
    fill.Parent = track

    -- minus / plus buttons
    local minusBtn = Instance.new("TextButton")
    minusBtn.Size = UDim2.new(0, 24, 0, 18)
    minusBtn.Position = UDim2.new(0, 10, 0, 36)
    minusBtn.BackgroundColor3 = COLORS.border
    minusBtn.BorderSizePixel = 0
    minusBtn.Text = "-"
    minusBtn.TextColor3 = COLORS.text
    minusBtn.TextSize = 14
    minusBtn.Font = Enum.Font.GothamBold
    minusBtn.Visible = false -- hidden, track is enough
    minusBtn.Parent = row

    local plusBtn = Instance.new("TextButton")
    plusBtn.Size = UDim2.new(0, 24, 0, 18)
    plusBtn.Position = UDim2.new(1, -34, 0, 36)
    plusBtn.BackgroundColor3 = COLORS.border
    plusBtn.BorderSizePixel = 0
    plusBtn.Text = "+"
    plusBtn.TextColor3 = COLORS.text
    plusBtn.TextSize = 14
    plusBtn.Font = Enum.Font.GothamBold
    plusBtn.Visible = false
    plusBtn.Parent = row

    -- clickable track for slider interaction
    local trackBtn = Instance.new("TextButton")
    trackBtn.Size = UDim2.new(1, 0, 0, 16)
    trackBtn.Position = UDim2.new(0, 0, 0, 22)
    trackBtn.BackgroundTransparency = 1
    trackBtn.Text = ""
    trackBtn.Parent = row

    trackBtn.MouseButton1Click:Connect(function()
        -- cycle through preset steps
        local step = (max - min) / 5
        local current = Config[configKey]
        local next = current + step
        if next > max then next = min end
        Config[configKey] = math.floor(next)
        valLabel.Text = tostring(Config[configKey])
        local newPct = (Config[configKey] - min) / (max - min)
        fill.Size = UDim2.new(math.clamp(newPct, 0, 1), 0, 1, 0)
    end)

    return valLabel
end

---------------------------------------------------------------------
-- HOME PAGE
---------------------------------------------------------------------
makePageTitle(homePage, "WELCOME!", 12)

local welcomeCard = makeCard(homePage, 42, 100)
local welcomeText = Instance.new("TextLabel")
welcomeText.Size = UDim2.new(1, -16, 1, -8)
welcomeText.Position = UDim2.new(0, 8, 0, 4)
welcomeText.BackgroundTransparency = 1
welcomeText.Text = "Blox Fruits Auto Farm + Auto Quest\n\nUse the sidebar tabs to configure\nfarming and quest settings.\n\nF1 = Toggle Farm | F2 = Toggle Quest"
welcomeText.TextColor3 = COLORS.textDim
welcomeText.TextSize = 12
welcomeText.Font = Enum.Font.Gotham
welcomeText.TextXAlignment = Enum.TextXAlignment.Left
welcomeText.TextYAlignment = Enum.TextYAlignment.Top
welcomeText.TextWrapped = true
welcomeText.Parent = welcomeCard

makeLabel(homePage, "Version:", 150)
local versionLabel = Instance.new("TextLabel")
versionLabel.Size = UDim2.new(1, -30, 0, 18)
versionLabel.Position = UDim2.new(0, 15, 0, 150)
versionLabel.BackgroundTransparency = 1
versionLabel.Text = "                    v1.8 (Potassium)"
versionLabel.TextColor3 = COLORS.accent
versionLabel.TextSize = 12
versionLabel.Font = Enum.Font.GothamBold
versionLabel.TextXAlignment = Enum.TextXAlignment.Left
versionLabel.Parent = homePage

---------------------------------------------------------------------
-- FARM PAGE
---------------------------------------------------------------------
makePageTitle(farmPage, "Auto Farm", 12)

local farmToggle = makeToggleRow(farmPage, "Enable Auto Farm", 42, false)

makeLabel(farmPage, "Live Stats", 86)

local farmStatusCard = makeCard(farmPage, 106, 110)

local farmStatusLbl = Instance.new("TextLabel")
farmStatusLbl.Size = UDim2.new(1, -16, 0, 18)
farmStatusLbl.Position = UDim2.new(0, 8, 0, 6)
farmStatusLbl.BackgroundTransparency = 1
farmStatusLbl.Text = "Status: Idle"
farmStatusLbl.TextColor3 = COLORS.text
farmStatusLbl.TextSize = 12
farmStatusLbl.Font = Enum.Font.Gotham
farmStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
farmStatusLbl.Parent = farmStatusCard

local farmTargetLbl = Instance.new("TextLabel")
farmTargetLbl.Size = UDim2.new(1, -16, 0, 18)
farmTargetLbl.Position = UDim2.new(0, 8, 0, 28)
farmTargetLbl.BackgroundTransparency = 1
farmTargetLbl.Text = "Target: None"
farmTargetLbl.TextColor3 = COLORS.textDim
farmTargetLbl.TextSize = 12
farmTargetLbl.Font = Enum.Font.Gotham
farmTargetLbl.TextXAlignment = Enum.TextXAlignment.Left
farmTargetLbl.Parent = farmStatusCard

local farmLevelLbl = Instance.new("TextLabel")
farmLevelLbl.Size = UDim2.new(1, -16, 0, 18)
farmLevelLbl.Position = UDim2.new(0, 8, 0, 50)
farmLevelLbl.BackgroundTransparency = 1
farmLevelLbl.Text = "Level: ?"
farmLevelLbl.TextColor3 = COLORS.textDim
farmLevelLbl.TextSize = 12
farmLevelLbl.Font = Enum.Font.Gotham
farmLevelLbl.TextXAlignment = Enum.TextXAlignment.Left
farmLevelLbl.Parent = farmStatusCard

local farmKillsLbl = Instance.new("TextLabel")
farmKillsLbl.Size = UDim2.new(1, -16, 0, 18)
farmKillsLbl.Position = UDim2.new(0, 8, 0, 72)
farmKillsLbl.BackgroundTransparency = 1
farmKillsLbl.Text = "Kills: 0"
farmKillsLbl.TextColor3 = Color3.fromRGB(100, 220, 130)
farmKillsLbl.TextSize = 13
farmKillsLbl.Font = Enum.Font.GothamBold
farmKillsLbl.TextXAlignment = Enum.TextXAlignment.Left
farmKillsLbl.Parent = farmStatusCard

---------------------------------------------------------------------
-- QUEST PAGE
---------------------------------------------------------------------
makePageTitle(questPage, "Auto Quest", 12)

local questToggle = makeToggleRow(questPage, "Enable Auto Quest", 42, false)

makeLabel(questPage, "Quest Info", 86)

local questInfoCard = makeCard(questPage, 106, 90)

local questNPCLbl = Instance.new("TextLabel")
questNPCLbl.Size = UDim2.new(1, -16, 0, 18)
questNPCLbl.Position = UDim2.new(0, 8, 0, 6)
questNPCLbl.BackgroundTransparency = 1
questNPCLbl.Text = "Quest NPC: None"
questNPCLbl.TextColor3 = COLORS.text
questNPCLbl.TextSize = 12
questNPCLbl.Font = Enum.Font.Gotham
questNPCLbl.TextXAlignment = Enum.TextXAlignment.Left
questNPCLbl.Parent = questInfoCard

local questTargetLbl = Instance.new("TextLabel")
questTargetLbl.Size = UDim2.new(1, -16, 0, 18)
questTargetLbl.Position = UDim2.new(0, 8, 0, 28)
questTargetLbl.BackgroundTransparency = 1
questTargetLbl.Text = "Objective: —"
questTargetLbl.TextColor3 = COLORS.textDim
questTargetLbl.TextSize = 12
questTargetLbl.Font = Enum.Font.Gotham
questTargetLbl.TextXAlignment = Enum.TextXAlignment.Left
questTargetLbl.Parent = questInfoCard

local questsDoneLbl = Instance.new("TextLabel")
questsDoneLbl.Size = UDim2.new(1, -16, 0, 18)
questsDoneLbl.Position = UDim2.new(0, 8, 0, 50)
questsDoneLbl.BackgroundTransparency = 1
questsDoneLbl.Text = "Completed: 0"
questsDoneLbl.TextColor3 = Color3.fromRGB(100, 220, 130)
questsDoneLbl.TextSize = 13
questsDoneLbl.Font = Enum.Font.GothamBold
questsDoneLbl.TextXAlignment = Enum.TextXAlignment.Left
questsDoneLbl.Parent = questInfoCard

---------------------------------------------------------------------
-- SETTINGS PAGE
---------------------------------------------------------------------
makePageTitle(settingsPage, "Settings", 12)

local radiusSlider = makeSliderRow(settingsPage, "Farm Radius", 42, 100, 1000, Config.FarmRadius, "FarmRadius")
local attackSlider = makeSliderRow(settingsPage, "Attack Delay", 98, 0.1, 1.0, Config.AttackDelay, "AttackDelay")
local heightSlider = makeSliderRow(settingsPage, "Float Height", 154, 3, 15, Config.TeleportUp, "TeleportUp")

makeLabel(settingsPage, "Click slider tracks to cycle values", 210).TextColor3 = COLORS.textMuted

---------------------------------------------------------------------
-- TOGGLE LOGIC
---------------------------------------------------------------------
farmToggle.MouseButton1Click:Connect(function()
    Config.AutoFarm = not Config.AutoFarm
    farmToggle.Text = Config.AutoFarm and "ON" or "OFF"
    farmToggle.BackgroundColor3 = Config.AutoFarm and COLORS.toggleOn or COLORS.toggleOff
end)

questToggle.MouseButton1Click:Connect(function()
    Config.AutoQuest = not Config.AutoQuest
    questToggle.Text = Config.AutoQuest and "ON" or "OFF"
    questToggle.BackgroundColor3 = Config.AutoQuest and COLORS.toggleOn or COLORS.toggleOff
end)

---------------------------------------------------------------------
-- MINIMIZE / CLOSE
---------------------------------------------------------------------
local minimized = false
local fullSize = mainFrame.Size

minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    if minimized then
        mainFrame.Size = UDim2.new(0, TOTAL_W, 0, TITLE_H)
        minBtn.Text = "+"
    else
        mainFrame.Size = fullSize
        minBtn.Text = "—"
    end
end)

closeBtn.MouseButton1Click:Connect(function()
    mainFrame.Visible = false
end)

---------------------------------------------------------------------
-- HOTKEYS
---------------------------------------------------------------------
local inputConn = UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.F1 then
        farmToggle.MouseButton1Click:Fire()
    elseif input.KeyCode == Enum.KeyCode.F2 then
        questToggle.MouseButton1Click:Fire()
    elseif input.KeyCode == Enum.KeyCode.F3 then
        -- F3 toggles UI visibility
        mainFrame.Visible = not mainFrame.Visible
    end
end)
table.insert(_G.__BFConn, inputConn)

---------------------------------------------------------------------
-- START ON HOME TAB
---------------------------------------------------------------------
switchTab("Home")

---------------------------------------------------------------------
-- UPDATE UI
---------------------------------------------------------------------
local function updateUI()
    local lvl = getPlayerLevel()

    -- farm page
    farmStatusLbl.Text  = "Status: " .. stats.status
    farmTargetLbl.Text  = "Target: " .. stats.target
    farmLevelLbl.Text   = "Level: " .. (lvl > 0 and tostring(lvl) or "?")
    farmKillsLbl.Text   = "Kills: " .. stats.mobsKilled

    -- quest page
    questNPCLbl.Text    = "Quest NPC: " .. stats.questNPC
    questsDoneLbl.Text  = "Completed: " .. stats.questsDone

    -- quest objective
    local target = getQuestTargetName()
    if target then
        questTargetLbl.Text = "Objective: Kill " .. target
    elseif questActive then
        questTargetLbl.Text = "Objective: Reading..."
    else
        questTargetLbl.Text = "Objective: —"
    end
end

---------------------------------------------------------------------
-- quest loop — runs in its own thread
---------------------------------------------------------------------
local questMobFilter = nil
local questBusy = false

task.spawn(function()
    while _G.__BFLoaded do
        task.wait(1)

        if not Config.AutoQuest then
            questActive = false
            questMobFilter = nil
            stats.questNPC = "Off"
            continue
        end

        local char, hrp, hum = refreshChar()
        if not char or not hrp or not hum then continue end

        -- check if current quest is complete
        if questActive then
            if isQuestComplete() then
                questActive = false
                questMobFilter = nil
                stats.questsDone = stats.questsDone + 1
                stats.questNPC = "Done! Finding next..."
                print("[BF] quest complete! total: " .. stats.questsDone)
                task.wait(1)
            else
                local target = getQuestTargetName()
                if target and target ~= questMobFilter then
                    questMobFilter = target
                    stats.questNPC = "Kill: " .. target
                    print("[BF] quest target: " .. target)
                end
            end
            continue
        end

        -- not busy and no active quest — find and accept one
        if not questBusy then
            questBusy = true
            stats.status = "Finding Quest NPC..."

            local npcs = findQuestNPCs()
            if #npcs > 0 then
                local npc = npcs[1]
                stats.questNPC = npc.name
                stats.status = "Going to " .. npc.name
                print("[BF] going to quest NPC: " .. npc.name)
                updateUI()

                local accepted = interactWithNPC(npc)
                if accepted then
                    questActive = true
                    stats.questNPC = "Accepted! Reading objective..."
                    print("[BF] quest accepted!")
                    task.wait(1)
                    local target = getQuestTargetName()
                    if target then
                        questMobFilter = target
                        stats.questNPC = "Kill: " .. target
                        print("[BF] quest target: " .. target)
                    end
                else
                    stats.questNPC = npc.name .. " (no dialog)"
                    print("[BF] could not accept quest from " .. npc.name)
                end
            else
                stats.questNPC = "No NPC found nearby"
            end
            questBusy = false
        end
    end
end)

---------------------------------------------------------------------
-- main loop — farm only
---------------------------------------------------------------------
local mainConn = RunService.Heartbeat:Connect(function()
    local char, hrp, hum = refreshChar()
    if not char or not hrp or not hum then
        stats.status = "Dead / Loading"
        updateUI()
        return
    end

    if Config.AutoFarm then
        if currentTarget then
            local targetHum = currentTarget:FindFirstChildOfClass("Humanoid")
            if not targetHum or targetHum.Health <= 0 or not currentTarget.Parent then
                stats.mobsKilled = stats.mobsKilled + 1
                currentTarget = nil
                stats.target = "Finding..."
            end
        end

        if not currentTarget then
            local mob, dist = findNearestMob(questMobFilter)
            if mob then
                currentTarget = mob
                stats.target = mob.Name
                stats.status = "Farming"
            else
                stats.target = questMobFilter and ("No " .. questMobFilter .. " found") or "No mobs nearby"
                stats.status = "Searching..."
            end
        end

        if currentTarget then
            local root = getRoot(currentTarget)
            if root then
                floatAbove(currentTarget)
                doAttack()
                stats.status = "Attacking " .. currentTarget.Name
            end
        end
    else
        currentTarget = nil
        stats.target = "Off"
        if not Config.AutoQuest then
            stats.status = "Idle"
        end
    end

    updateUI()
end)

table.insert(_G.__BFConn, mainConn)

---------------------------------------------------------------------
-- character respawn handler
---------------------------------------------------------------------
local respawnConn = LP.CharacterAdded:Connect(function(newChar)
    newChar:WaitForChild("HumanoidRootPart", 10)
    task.wait(1)
    currentTarget = nil
    questMobFilter = nil
    stats.target = "Respawned"
end)
table.insert(_G.__BFConn, respawnConn)

---------------------------------------------------------------------
print("[BF AutoFarm] v1.8 loaded~ F1=Farm F2=Quest F3=Show/Hide uwu")
