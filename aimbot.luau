--[[
    Blox Fruits Auto Farm + Auto Quest  v1.7
    Potassium-compatible · PlayerGui only · no UICorner/UIListLayout
    VirtualInputManager combat · CFrame teleport · ProximityPrompt quest interaction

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
local Players        = game:GetService("Players")
local RunService     = game:GetService("RunService")
local VIM            = game:GetService("VirtualInputManager")
local UserInputService = game:GetService("UserInputService")
local TweenService   = game:GetService("TweenService")

local LP   = Players.LocalPlayer
local plrGui = LP:WaitForChild("PlayerGui")

---------------------------------------------------------------------
-- config
---------------------------------------------------------------------
local Config = {
    AutoFarm     = false,
    AutoQuest    = false,
    FarmRadius   = 500,       -- how far to look for mobs (studs)
    AttackDelay  = 0.35,      -- seconds between attacks
    TeleportUp   = 7,         -- studs above mob when teleporting
    TeleportFwd  = 4,         -- studs in front of mob
    QuestScanInterval = 2,    -- seconds between quest NPC scans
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
    -- try common Blox Fruits level sources
    -- 1) leaderstats
    local ls = LP:FindFirstChild("leaderstats")
    if ls then
        local lv = ls:FindFirstChild("Level") or ls:FindFirstChild("Lv")
        if lv then return tonumber(lv.Value) or 0 end
    end
    -- 2) Data folder
    local data = LP:FindFirstChild("Data")
    if data then
        local lv = data:FindFirstChild("Level")
        if lv then return tonumber(lv.Value) or 0 end
    end
    -- 3) scan for any IntValue/NumberValue named Level under player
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
-- check if a model is a friendly NPC (not a combat mob)
-- combat mobs in Blox Fruits: no dialog children, they attack you
-- friendly NPCs: have dialog, billboards, shop UIs, or don't attack
---------------------------------------------------------------------
local function isFriendlyNPC(model)
    -- check all descendants for interaction indicators
    for _, child in model:GetDescendants() do
        if child:IsA("ProximityPrompt") or child:IsA("ClickDetector")
           or child:IsA("Dialog") or child:IsA("DialogChoice")
           or child:IsA("BillboardGui") then
            return true
        end
    end
    -- check name patterns — friendly NPCs, shops, quest givers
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
    -- if the humanoid can't take damage / doesn't walk, probably NPC
    local hum = model:FindFirstChildOfClass("Humanoid")
    if hum then
        -- NPCs often have very high or max health that doesn't decrease
        -- and WalkSpeed of 0 (they stand still)
        if hum.WalkSpeed == 0 and hum.MaxHealth >= 1000000 then
            return true
        end
    end
    return false
end

---------------------------------------------------------------------
-- mob scanner — finds nearest alive COMBAT mob
-- skips players, friendly NPCs, and non-combat entities
---------------------------------------------------------------------
local function findNearestMob(nameFilter)
    local _, hrp = refreshChar()
    if not hrp then return nil end

    local best, bestDist = nil, math.huge

    for _, obj in workspace:GetDescendants() do
        if obj:IsA("Humanoid") and obj.Health > 0 then
            local model = obj.Parent
            if model and model:IsA("Model") and not isPlayer(model) then
                -- SKIP friendly NPCs (quest givers, shops, dealers, etc)
                if isFriendlyNPC(model) then
                    continue
                end
                -- if we have a name filter (from quest), only target those mobs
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
-- teleport / float above target — called EVERY frame while farming
---------------------------------------------------------------------
local function floatAbove(model)
    local _, hrp = refreshChar()
    if not hrp then return end
    local root = getRoot(model)
    if not root then return end
    -- lock position directly above mob every frame
    hrp.CFrame = root.CFrame * CFrame.new(0, Config.TeleportUp, 0)
    -- kill velocity so we don't drift
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
end

---------------------------------------------------------------------
-- attack via VirtualInputManager (mouse click = swing weapon)
---------------------------------------------------------------------
local function doAttack()
    local now = tick()
    if now - lastAttackTime < Config.AttackDelay then return end
    lastAttackTime = now
    -- left mouse click
    VIM:SendMouseButtonEvent(0, 0, 0, true, game, 1)
    task.delay(0.05, function()
        VIM:SendMouseButtonEvent(0, 0, 0, false, game, 1)
    end)
end

---------------------------------------------------------------------
-- quest NPC finder — looks for NPCs with ProximityPrompts,
-- ClickDetectors, or quest-related naming
---------------------------------------------------------------------
local function findQuestNPCs()
    local npcs = {}
    local seen = {} -- avoid duplicates
    local _, hrp = refreshChar()
    if not hrp then return npcs end

    -- scan for ProximityPrompts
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

    -- also scan for models with quest-related names (fallback)
    for _, obj in workspace:GetDescendants() do
        if obj:IsA("Model") and not seen[obj] and not isPlayer(obj) then
            local n = obj.Name:lower()
            if string.find(n, "quest") or string.find(n, "npc")
               or string.find(n, "giver") or string.find(n, "trainer") then
                local root = getRoot(obj)
                if root then
                    seen[obj] = true
                    -- find any interaction child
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

    -- sort by distance
    table.sort(npcs, function(a, b) return a.dist < b.dist end)
    return npcs
end

---------------------------------------------------------------------
-- interact with quest NPC — multi-method: ProximityPrompt,
-- ClickDetector, E key, and direct click on NPC
---------------------------------------------------------------------
local function interactWithNPC(npcData)
    local _, hrp = refreshChar()
    if not hrp then return false end

    -- teleport right next to NPC (close enough for prompts)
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

    -- method 3: simulate E key (universal interact key)
    VIM:SendKeyEvent(true, Enum.KeyCode.E, false, game)
    task.wait(0.15)
    VIM:SendKeyEvent(false, Enum.KeyCode.E, false, game)
    task.wait(0.5)

    -- method 4: click directly on the NPC model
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

    -- spam click ALL buttons that aren't bad ones
    -- strategy: click everything that isn't nevermind/cancel/close/buy
    -- this handles TextButtons AND ImageButtons regardless of text
    local accepted = false
    for attempt = 1, 10 do
        local clickedAny = false

        for _, gui in plrGui:GetDescendants() do
            if (gui:IsA("TextButton") or gui:IsA("ImageButton"))
               and gui.Visible and gui.AbsoluteSize.X > 10
               and gui.AbsoluteSize.Y > 10 then

                local txt = ""
                if gui:IsA("TextButton") then txt = gui.Text:lower() end

                -- SKIP these bad buttons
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

                -- check if this button is part of the quest dialog
                -- by checking if any ancestor/sibling has quest-related text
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

                -- also count known good text as quest dialog
                if txt == "quest" or string.find(txt, "accept")
                   or string.find(txt, "start") or string.find(txt, "begin")
                   or string.find(txt, "yes") or string.find(txt, "ok")
                   or string.find(txt, "confirm") then
                    isInQuestDialog = true
                end

                if isInQuestDialog then
                    local btnName = gui:IsA("TextButton") and gui.Text or "ImageButton"
                    print("[BF] firing button: " .. btnName .. " (attempt " .. attempt .. ")")

                    -- fire every possible event
                    pcall(function() gui.MouseButton1Click:Fire() end)
                    pcall(function() gui.Activated:Fire() end)
                    pcall(function() gui.MouseButton1Down:Fire() end)

                    -- also VIM click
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
            break -- dialog closed after clicking, we're done
        end
        task.wait(0.5)
    end

    return accepted
end

---------------------------------------------------------------------
-- check if quest is complete (scan GUI for completion indicators)
---------------------------------------------------------------------
local function isQuestComplete()
    for _, gui in plrGui:GetDescendants() do
        if gui:IsA("TextLabel") or gui:IsA("TextButton") then
            local txt = gui.Text:lower()
            if string.find(txt, "completed") or string.find(txt, "finished")
               or string.find(txt, "claim") or string.find(txt, "collect reward") then
                if gui.Visible and gui.AbsoluteSize.X > 5 then
                    -- if it's a button, click it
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
-- get current quest target name from GUI
---------------------------------------------------------------------
local function getQuestTargetName()
    -- scan for quest objective text that mentions a mob name
    -- typically shows like "Defeat 15 Pirates" or "Kill 10 Bandits"
    for _, gui in plrGui:GetDescendants() do
        if gui:IsA("TextLabel") and gui.Visible then
            local txt = gui.Text
            -- look for patterns like "Defeat X <name>" or "Kill X <name>"
            local target = string.match(txt, "[Dd]efeat%s+%d+%s+(.+)")
                        or string.match(txt, "[Kk]ill%s+%d+%s+(.+)")
                        or string.match(txt, "[Ee]liminate%s+%d+%s+(.+)")
            if target then
                -- clean up: remove trailing punctuation, brackets etc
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
-- UI — Potassium safe (PlayerGui, no UICorner/UIListLayout/UIStroke)
---------------------------------------------------------------------
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "BFAutoFarm"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = plrGui
_G.__BFGui = screenGui

-- main frame
local mainFrame = Instance.new("Frame")
mainFrame.Name = "Main"
mainFrame.Size = UDim2.new(0, 220, 0, 310)
mainFrame.Position = UDim2.new(0, 20, 0.5, -155)
mainFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
mainFrame.BackgroundTransparency = 0.1
mainFrame.BorderSizePixel = 2
mainFrame.BorderColor3 = Color3.fromRGB(100, 60, 180)
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.Visible = true
mainFrame.Parent = screenGui

-- title bar
local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 30)
titleBar.Position = UDim2.new(0, 0, 0, 0)
titleBar.BackgroundColor3 = Color3.fromRGB(100, 60, 180)
titleBar.BorderSizePixel = 0
titleBar.Visible = true
titleBar.Parent = mainFrame

local titleText = Instance.new("TextLabel")
titleText.Size = UDim2.new(1, 0, 1, 0)
titleText.BackgroundTransparency = 1
titleText.Text = "Blox Fruits Auto Farm"
titleText.TextColor3 = Color3.fromRGB(255, 255, 255)
titleText.TextSize = 14
titleText.Font = Enum.Font.GothamBold
titleText.Visible = true
titleText.Parent = titleBar

-- helper: create a toggle button
local function makeToggle(name, yPos, default)
    local bg = Instance.new("Frame")
    bg.Size = UDim2.new(1, -20, 0, 30)
    bg.Position = UDim2.new(0, 10, 0, yPos)
    bg.BackgroundColor3 = Color3.fromRGB(30, 30, 45)
    bg.BorderSizePixel = 1
    bg.BorderColor3 = Color3.fromRGB(60, 60, 80)
    bg.Visible = true
    bg.Parent = mainFrame

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.6, 0, 1, 0)
    label.Position = UDim2.new(0, 8, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = name
    label.TextColor3 = Color3.fromRGB(200, 200, 220)
    label.TextSize = 13
    label.Font = Enum.Font.Gotham
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Visible = true
    label.Parent = bg

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 55, 0, 22)
    btn.Position = UDim2.new(1, -63, 0.5, -11)
    btn.BackgroundColor3 = default and Color3.fromRGB(80, 200, 80) or Color3.fromRGB(180, 50, 50)
    btn.BorderSizePixel = 1
    btn.BorderColor3 = Color3.fromRGB(60, 60, 80)
    btn.Text = default and "ON" or "OFF"
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 13
    btn.Font = Enum.Font.GothamBold
    btn.Visible = true
    btn.Parent = bg

    return btn
end

-- helper: create an info label
local function makeInfoLabel(text, yPos)
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -20, 0, 20)
    label.Position = UDim2.new(0, 10, 0, yPos)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Color3.fromRGB(160, 160, 190)
    label.TextSize = 12
    label.Font = Enum.Font.Gotham
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Visible = true
    label.Parent = mainFrame
    return label
end

-- toggles
local farmBtn  = makeToggle("Auto Farm", 40, false)
local questBtn = makeToggle("Auto Quest", 80, false)

-- info labels
local statusLabel   = makeInfoLabel("Status: Idle", 120)
local targetLabel   = makeInfoLabel("Target: None", 142)
local questLabel    = makeInfoLabel("Quest: None", 164)
local levelLabel    = makeInfoLabel("Level: ...", 186)
local killsLabel    = makeInfoLabel("Kills: 0", 208)
local questsDoneLabel = makeInfoLabel("Quests: 0", 230)

-- separator
local sep = Instance.new("Frame")
sep.Size = UDim2.new(1, -20, 0, 1)
sep.Position = UDim2.new(0, 10, 0, 255)
sep.BackgroundColor3 = Color3.fromRGB(80, 60, 140)
sep.BorderSizePixel = 0
sep.Visible = true
sep.Parent = mainFrame

-- hotkey hint
local hotkeyLabel = makeInfoLabel("F1 = Farm | F2 = Quest", 262)
hotkeyLabel.TextColor3 = Color3.fromRGB(120, 100, 160)
hotkeyLabel.TextSize = 11

-- minimize button
local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.new(0, 24, 0, 24)
minBtn.Position = UDim2.new(1, -27, 0, 3)
minBtn.BackgroundTransparency = 1
minBtn.Text = "—"
minBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
minBtn.TextSize = 16
minBtn.Font = Enum.Font.GothamBold
minBtn.Visible = true
minBtn.Parent = titleBar

local minimized = false
local contentSize = mainFrame.Size

minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    if minimized then
        mainFrame.Size = UDim2.new(0, 220, 0, 30)
        minBtn.Text = "+"
    else
        mainFrame.Size = contentSize
        minBtn.Text = "—"
    end
end)

---------------------------------------------------------------------
-- toggle logic
---------------------------------------------------------------------
farmBtn.MouseButton1Click:Connect(function()
    Config.AutoFarm = not Config.AutoFarm
    farmBtn.Text = Config.AutoFarm and "ON" or "OFF"
    farmBtn.BackgroundColor3 = Config.AutoFarm
        and Color3.fromRGB(80, 200, 80)
        or  Color3.fromRGB(180, 50, 50)
end)

questBtn.MouseButton1Click:Connect(function()
    Config.AutoQuest = not Config.AutoQuest
    questBtn.Text = Config.AutoQuest and "ON" or "OFF"
    questBtn.BackgroundColor3 = Config.AutoQuest
        and Color3.fromRGB(80, 200, 80)
        or  Color3.fromRGB(180, 50, 50)
end)

---------------------------------------------------------------------
-- hotkeys
---------------------------------------------------------------------
local inputConn = UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.F1 then
        farmBtn.MouseButton1Click:Fire()
    elseif input.KeyCode == Enum.KeyCode.F2 then
        questBtn.MouseButton1Click:Fire()
    end
end)
table.insert(_G.__BFConn, inputConn)

---------------------------------------------------------------------
-- update UI
---------------------------------------------------------------------
local function updateUI()
    local lvl = getPlayerLevel()
    statusLabel.Text  = "Status: " .. stats.status
    targetLabel.Text  = "Target: " .. stats.target
    questLabel.Text   = "Quest: " .. stats.questNPC
    levelLabel.Text   = "Level: " .. (lvl > 0 and tostring(lvl) or "?")
    killsLabel.Text   = "Kills: " .. stats.mobsKilled
    questsDoneLabel.Text = "Quests: " .. stats.questsDone
end

---------------------------------------------------------------------
-- quest loop — runs in its own thread so it can yield properly
---------------------------------------------------------------------
local questMobFilter = nil
local questBusy = false  -- prevents overlapping quest attempts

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

                -- pause farming while we interact with NPC
                local wasFarming = Config.AutoFarm
                -- don't disable farm, just let it run — we teleport to NPC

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
-- main loop — farm only (quest runs in separate thread above)
---------------------------------------------------------------------
local mainConn = RunService.Heartbeat:Connect(function()
    local char, hrp, hum = refreshChar()
    if not char or not hrp or not hum then
        stats.status = "Dead / Loading"
        updateUI()
        return
    end

    ---------------------------------------------------------------
    -- AUTO FARM: find mob, teleport, attack
    ---------------------------------------------------------------
    if Config.AutoFarm then
        -- validate current target still alive
        if currentTarget then
            local targetHum = currentTarget:FindFirstChildOfClass("Humanoid")
            if not targetHum or targetHum.Health <= 0 or not currentTarget.Parent then
                -- target died
                stats.mobsKilled = stats.mobsKilled + 1
                currentTarget = nil
                stats.target = "Finding..."
            end
        end

        -- find new target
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

        -- float above target and attack EVERY FRAME
        if currentTarget then
            local root = getRoot(currentTarget)
            if root then
                -- lock position above mob continuously
                floatAbove(currentTarget)
                -- attack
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
    -- wait for character to load
    newChar:WaitForChild("HumanoidRootPart", 10)
    task.wait(1)
    currentTarget = nil
    questMobFilter = nil
    stats.target = "Respawned"
end)
table.insert(_G.__BFConn, respawnConn)

---------------------------------------------------------------------
print("[BF AutoFarm] loaded~ press F1 for farm, F2 for quest uwu 🌸")
