-- ==============================================================================
-- ⚡ ZUNO ENGINE - TCS (The Classic Soccer) • PROFESSIONAL EDITION v3.3
-- AutoBall + BF Anti-Leak + Drible/Condução Suave + Painel Interativo
-- ==============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")
local Debris = game:GetService("Debris")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

-- ==============================================================================
-- CONFIGURAÇÕES GLOBAIS E VARIÁVEIS DE ESTADO
-- ==============================================================================
local ZunoConfig = {
    Active = true,
    Theme = {
        Background = Color3.fromRGB(15, 15, 20),
        Secondary = Color3.fromRGB(22, 22, 30),
        Tertiary = Color3.fromRGB(30, 30, 42),
        Accent = Color3.fromRGB(0, 230, 255),
        Text = Color3.fromRGB(255, 255, 255),
        SubText = Color3.fromRGB(155, 155, 175),
        Enabled = Color3.fromRGB(40, 200, 100),
        Disabled = Color3.fromRGB(200, 50, 50),
        Warning = Color3.fromRGB(240, 170, 40)
    },
    Combat = {
        Reach = 95,
        LegReach = 10,          -- Alcance da perna para drible/toque suave[cite: 7]
        MaxDribblePush = 50,    -- Força máxima do drible/condução suave[cite: 7]
        AutoBall = false,       -- Busca e domina a bola
        SmoothDribble = true,   -- Condução/drible suave pelas pernas[cite: 7]
        AntiLeak = true,        -- Evita a bola escapar / vazar
        AutoKickOnRange = false,-- Chuta automático quando fora do AutoBall
        KickDistance = 25,
        PowerShot = false,
        ShotPower = 180,
        HoldDistance = 2.1,
        HoldHeight = -0.6,
        ControlSmoothness = 0.72,
        UpdateInterval = 0.02,
        BallNames = { "TPS", "ESA", "MRS", "PRS", "MPS", "BALL", "BOLA", "MATCHBALL", "SOCCERBALL" } --[cite: 5, 6, 7]
    },
    Movement = {
        AutoFollow = false,
        AutoTeleport = false,
        FollowSpeed = 42
    },
    Visuals = {
        BallESP = true,
        ShowReachSphere = false
    }
}

-- ==============================================================================
-- CACHE DE BOLAS, PERNAS E VISUAIS
-- ==============================================================================
local BALL_NAME_SET = {}
for _, name in ipairs(ZunoConfig.Combat.BallNames) do
    BALL_NAME_SET[name:upper()] = true
end

local ballsCache = {}
local cachedBall = nil
local lastBallSearch = 0
local lastBallControl = 0
local lastKickTime = 0
local legParts = {}
local ballHighlight = nil
local reachSphere = nil

local function IsValidBall(obj)
    return obj and obj:IsA("BasePart") and obj.Parent ~= nil and not obj.Anchored and obj.Size.Magnitude < 12
end

local function RefreshBalls(force)
    local now = os.clock()
    if not force and (now - lastBallSearch) < 0.4 then
        return ballsCache
    end
    lastBallSearch = now

    table.clear(ballsCache)
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("BasePart") and not obj.Anchored and obj.Size.Magnitude < 12 then
            local upperName = obj.Name:upper()
            local lowerName = obj.Name:lower()
            if BALL_NAME_SET[upperName] or lowerName:find("ball") or lowerName:find("bola") then
                table.insert(ballsCache, obj)
            end
        end
    end

    return ballsCache
end

local function FindBall()
    if IsValidBall(cachedBall) then
        return cachedBall
    end

    local list = RefreshBalls(false)
    for _, b in ipairs(list) do
        if IsValidBall(b) then
            cachedBall = b
            return b
        end
    end

    cachedBall = nil
    return nil
end

local function RefreshLegs()
    table.clear(legParts)
    local char = LocalPlayer.Character
    if not char then return end

    local rightLegs = { "Right Leg", "RightLowerLeg", "RightFoot", "RightUpperLeg" }
    local leftLegs = { "Left Leg", "LeftLowerLeg", "LeftFoot", "LeftUpperLeg" }

    for _, name in ipairs(rightLegs) do
        local part = char:FindFirstChild(name)
        if part and part:IsA("BasePart") then
            table.insert(legParts, part)
            break
        end
    end

    for _, name in ipairs(leftLegs) do
        local part = char:FindFirstChild(name)
        if part and part:IsA("BasePart") then
            table.insert(legParts, part)
            break
        end
    end
end

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.4)
    RefreshLegs()
end)
RefreshLegs()

local function UpdateBallESP(ball)
    if not ZunoConfig.Visuals.BallESP or not ball then
        if ballHighlight then
            ballHighlight.Enabled = false
        end
        return
    end

    if not ballHighlight or ballHighlight.Parent ~= ball then
        if ballHighlight then
            ballHighlight:Destroy()
        end
        ballHighlight = Instance.new("Highlight")
        ballHighlight.Name = "ZunoBallESP"
        ballHighlight.FillColor = ZunoConfig.Theme.Accent
        ballHighlight.OutlineColor = Color3.fromRGB(255, 255, 255)
        ballHighlight.FillTransparency = 0.55
        ballHighlight.OutlineTransparency = 0.15
        ballHighlight.Adornee = ball
        ballHighlight.Parent = ball
    end

    ballHighlight.Enabled = true
end

local function UpdateReachSphere(rootPart)
    if not ZunoConfig.Visuals.ShowReachSphere or not rootPart then
        if reachSphere then
            reachSphere:Destroy()
            reachSphere = nil
        end
        return
    end

    if not reachSphere then
        reachSphere = Instance.new("Part")
        reachSphere.Name = "ZunoReachSphere"
        reachSphere.Shape = Enum.PartType.Ball
        reachSphere.Anchored = true
        reachSphere.CanCollide = false
        reachSphere.Transparency = 0.72
        reachSphere.Material = Enum.Material.ForceField
        reachSphere.Color = ZunoConfig.Theme.Accent
        reachSphere.Parent = Workspace
    end

    local diameter = ZunoConfig.Combat.LegReach * 2
    reachSphere.Size = Vector3.new(diameter, diameter, diameter)
    reachSphere.Position = rootPart.Position
end

-- ==============================================================================
-- LIMPEZA DE INTERFACES ANTERIORES
-- ==============================================================================
pcall(function()
    if CoreGui:FindFirstChild("ZunoProfessionalGui") then
        CoreGui.ZunoProfessionalGui:Destroy()
    end
    if LocalPlayer.PlayerGui:FindFirstChild("ZunoProfessionalGui") then
        LocalPlayer.PlayerGui.ZunoProfessionalGui:Destroy()
    end
end)

-- ==============================================================================
-- INTERFACE GRÁFICA INTERATIVA
-- ==============================================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ZunoProfessionalGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local guiOk = pcall(function()
    ScreenGui.Parent = CoreGui
end)
if not guiOk or not ScreenGui.Parent then
    ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 550, 0, 415)
MainFrame.Position = UDim2.new(0.5, -275, 0.5, -207)
MainFrame.BackgroundColor3 = ZunoConfig.Theme.Background
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 10)
MainCorner.Parent = MainFrame

local TopNeon = Instance.new("Frame")
TopNeon.Size = UDim2.new(1, 0, 0, 3)
TopNeon.BackgroundColor3 = ZunoConfig.Theme.Accent
TopNeon.BorderSizePixel = 0
TopNeon.Parent = MainFrame

-- Cabeçalho
local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 44)
Header.Position = UDim2.new(0, 0, 0, 3)
Header.BackgroundColor3 = ZunoConfig.Theme.Secondary
Header.BorderSizePixel = 0
Header.Parent = MainFrame

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(0.52, 0, 1, 0)
TitleLabel.Position = UDim2.new(0.03, 0, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "⚡ ZUNO ENGINE • DRIBLE + AUTOBALL v3.3"
TitleLabel.TextColor3 = ZunoConfig.Theme.Accent
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextSize = 14
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = Header

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.new(0.35, 0, 1, 0)
StatusLabel.Position = UDim2.new(0.55, 0, 0, 0)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "Menu: Visível [INSERT]"
StatusLabel.TextColor3 = ZunoConfig.Theme.Enabled
StatusLabel.Font = Enum.Font.GothamMedium
StatusLabel.TextSize = 12
StatusLabel.TextXAlignment = Enum.TextXAlignment.Right
StatusLabel.Parent = Header

local HideBtn = Instance.new("TextButton")
HideBtn.Size = UDim2.new(0, 26, 0, 26)
HideBtn.Position = UDim2.new(1, -34, 0.5, -13)
HideBtn.BackgroundColor3 = ZunoConfig.Theme.Tertiary
HideBtn.Text = "—"
HideBtn.TextColor3 = ZunoConfig.Theme.Text
HideBtn.Font = Enum.Font.GothamBold
HideBtn.TextSize = 14
HideBtn.Parent = Header

local HideCorner = Instance.new("UICorner")
HideCorner.CornerRadius = UDim.new(0, 6)
HideCorner.Parent = HideBtn

-- Barra de Status ao Vivo
local LiveBar = Instance.new("Frame")
LiveBar.Size = UDim2.new(1, -20, 0, 28)
LiveBar.Position = UDim2.new(0, 10, 0, 52)
LiveBar.BackgroundColor3 = ZunoConfig.Theme.Tertiary
LiveBar.BorderSizePixel = 0
LiveBar.Parent = MainFrame

local LiveCorner = Instance.new("UICorner")
LiveCorner.CornerRadius = UDim.new(0, 6)
LiveCorner.Parent = LiveBar

local LiveInfoLabel = Instance.new("TextLabel")
LiveInfoLabel.Size = UDim2.new(1, -16, 1, 0)
LiveInfoLabel.Position = UDim2.new(0, 8, 0, 0)
LiveInfoLabel.BackgroundTransparency = 1
LiveInfoLabel.Text = "Bola: Buscando... | AutoBall: OFF | Drible: ON | Anti-Leak: ON"
LiveInfoLabel.TextColor3 = ZunoConfig.Theme.SubText
LiveInfoLabel.Font = Enum.Font.GothamMedium
LiveInfoLabel.TextSize = 12
LiveInfoLabel.TextXAlignment = Enum.TextXAlignment.Left
LiveInfoLabel.Parent = LiveBar

-- Barra de Abas
local TabBar = Instance.new("Frame")
TabBar.Size = UDim2.new(1, -20, 0, 32)
TabBar.Position = UDim2.new(0, 10, 0, 86)
TabBar.BackgroundColor3 = ZunoConfig.Theme.Secondary
TabBar.BorderSizePixel = 0
TabBar.Parent = MainFrame

local TabCorner = Instance.new("UICorner")
TabCorner.CornerRadius = UDim.new(0, 6)
TabCorner.Parent = TabBar

local TabContainer = Instance.new("Folder")
TabContainer.Name = "TabContainer"
TabContainer.Parent = MainFrame

local function CreateTabPanel(name)
    local panel = Instance.new("ScrollingFrame")
    panel.Name = name .. "Panel"
    panel.Size = UDim2.new(1, -20, 1, -134)
    panel.Position = UDim2.new(0, 10, 0, 124)
    panel.BackgroundTransparency = 1
    panel.BorderSizePixel = 0
    panel.ScrollBarThickness = 4
    panel.ScrollBarImageColor3 = ZunoConfig.Theme.Accent
    panel.CanvasSize = UDim2.new(0, 0, 0, 0)
    panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
    panel.Visible = false
    panel.Parent = TabContainer

    local list = Instance.new("UIListLayout")
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Padding = UDim.new(0, 7)
    list.Parent = panel

    return panel
end

local CombatTab = CreateTabPanel("Combat")
local MovementTab = CreateTabPanel("Movement")
local VisualsTab = CreateTabPanel("Visuals")
CombatTab.Visible = true

local tabButtons = {}

local function SelectTab(targetTab, activeBtn)
    CombatTab.Visible = (targetTab == CombatTab)
    MovementTab.Visible = (targetTab == MovementTab)
    VisualsTab.Visible = (targetTab == VisualsTab)

    for _, btn in ipairs(tabButtons) do
        local isSelected = (btn == activeBtn)
        btn.BackgroundColor3 = isSelected and ZunoConfig.Theme.Accent or ZunoConfig.Theme.Tertiary
        btn.TextColor3 = isSelected and Color3.fromRGB(10, 10, 15) or ZunoConfig.Theme.Text
    end
end

local function CreateTabButton(text, posScale, widthScale, targetTab)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(widthScale, -4, 1, -6)
    btn.Position = UDim2.new(posScale, 2, 0, 3)
    btn.BackgroundColor3 = ZunoConfig.Theme.Tertiary
    btn.Text = text
    btn.TextColor3 = ZunoConfig.Theme.Text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.Parent = TabBar

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 5)
    corner.Parent = btn

    table.insert(tabButtons, btn)
    btn.MouseButton1Click:Connect(function()
        SelectTab(targetTab, btn)
    end)
    return btn
end

local btnCombat = CreateTabButton("DRIBLE & AUTOBALL", 0, 0.34, CombatTab)
CreateTabButton("MOVEMENT", 0.34, 0.33, MovementTab)
CreateTabButton("VISUALS", 0.67, 0.33, VisualsTab)
SelectTab(CombatTab, btnCombat)

-- ==============================================================================
-- COMPONENTES INTERATIVOS
-- ==============================================================================
local function AddToggle(parent, title, defaultState, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 38)
    frame.BackgroundColor3 = ZunoConfig.Theme.Secondary
    frame.BorderSizePixel = 0
    frame.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = frame

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.76, 0, 1, 0)
    label.Position = UDim2.new(0.03, 0, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = title
    label.TextColor3 = ZunoConfig.Theme.Text
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = frame

    local state = defaultState
    local toggleBtn = Instance.new("TextButton")
    toggleBtn.Size = UDim2.new(0, 58, 0, 24)
    toggleBtn.Position = UDim2.new(1, -66, 0.5, -12)
    toggleBtn.BackgroundColor3 = state and ZunoConfig.Theme.Enabled or ZunoConfig.Theme.Disabled
    toggleBtn.Text = state and "ON" or "OFF"
    toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    toggleBtn.Font = Enum.Font.GothamBold
    toggleBtn.TextSize = 11
    toggleBtn.Parent = frame

    local tCorner = Instance.new("UICorner")
    tCorner.CornerRadius = UDim.new(0, 6)
    tCorner.Parent = toggleBtn

    toggleBtn.MouseButton1Click:Connect(function()
        state = not state
        toggleBtn.BackgroundColor3 = state and ZunoConfig.Theme.Enabled or ZunoConfig.Theme.Disabled
        toggleBtn.Text = state and "ON" or "OFF"
        callback(state)
    end)
end

local function AddNumberInput(parent, title, defaultValue, minVal, maxVal, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 38)
    frame.BackgroundColor3 = ZunoConfig.Theme.Secondary
    frame.BorderSizePixel = 0
    frame.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = frame

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.72, 0, 1, 0)
    label.Position = UDim2.new(0.03, 0, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = title
    label.TextColor3 = ZunoConfig.Theme.Text
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = frame

    local box = Instance.new("TextBox")
    box.Size = UDim2.new(0, 74, 0, 26)
    box.Position = UDim2.new(1, -82, 0.5, -13)
    box.BackgroundColor3 = ZunoConfig.Theme.Tertiary
    box.Text = tostring(defaultValue)
    box.TextColor3 = ZunoConfig.Theme.Accent
    box.Font = Enum.Font.GothamBold
    box.TextSize = 12
    box.ClearTextOnFocus = false
    box.Parent = frame

    local bCorner = Instance.new("UICorner")
    bCorner.CornerRadius = UDim.new(0, 5)
    bCorner.Parent = box

    local currentVal = defaultValue
    box.FocusLost:Connect(function()
        local num = tonumber(box.Text)
        if num then
            num = math.clamp(num, minVal, maxVal)
            currentVal = num
            box.Text = tostring(num)
            callback(num)
        else
            box.Text = tostring(currentVal)
        end
    end)
end

local function AddButton(parent, title, btnText, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 38)
    frame.BackgroundColor3 = ZunoConfig.Theme.Secondary
    frame.BorderSizePixel = 0
    frame.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = frame

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.65, 0, 1, 0)
    label.Position = UDim2.new(0.03, 0, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = title
    label.TextColor3 = ZunoConfig.Theme.Text
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = frame

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 96, 0, 26)
    btn.Position = UDim2.new(1, -104, 0.5, -13)
    btn.BackgroundColor3 = ZunoConfig.Theme.Accent
    btn.Text = btnText
    btn.TextColor3 = Color3.fromRGB(10, 10, 15)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.Parent = frame

    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 5)
    btnCorner.Parent = btn

    btn.MouseButton1Click:Connect(callback)
end

-- ==============================================================================
-- POPULANDO AS ABAS
-- ==============================================================================
AddToggle(CombatTab, "AutoBall (Busca e Domina a Bola)", false, function(state)
    ZunoConfig.Combat.AutoBall = state
end)

AddToggle(CombatTab, "Drible / Condução Suave (Pernas)", ZunoConfig.Combat.SmoothDribble, function(state)
    ZunoConfig.Combat.SmoothDribble = state
end)

AddToggle(CombatTab, "Anti-Leak (Trava Vazamento da Bola)", ZunoConfig.Combat.AntiLeak, function(state)
    ZunoConfig.Combat.AntiLeak = state
end)

AddToggle(CombatTab, "Power Shot (Clique Esquerdo Chuta)", false, function(state)
    ZunoConfig.Combat.PowerShot = state
end)

AddNumberInput(CombatTab, "Reach Geral / Busca (Studs)", ZunoConfig.Combat.Reach, 5, 250, function(val)
    ZunoConfig.Combat.Reach = val
end)

AddNumberInput(CombatTab, "Alcance do Drible / Perna (Studs)", ZunoConfig.Combat.LegReach, 2, 50, function(val)
    ZunoConfig.Combat.LegReach = val
end)

AddNumberInput(CombatTab, "Força Máxima do Drible (MaxPush)", ZunoConfig.Combat.MaxDribblePush, 5, 140, function(val)
    ZunoConfig.Combat.MaxDribblePush = val
end)

AddNumberInput(CombatTab, "Distância na Frente (Studs)", ZunoConfig.Combat.HoldDistance, 1.0, 6.0, function(val)
    ZunoConfig.Combat.HoldDistance = val
end)

AddNumberInput(CombatTab, "Suavidade BF (0.1 leve / 1.0 firme)", ZunoConfig.Combat.ControlSmoothness, 0.1, 1.0, function(val)
    ZunoConfig.Combat.ControlSmoothness = val
end)

AddNumberInput(CombatTab, "Força do Power Shot", ZunoConfig.Combat.ShotPower, 40, 350, function(val)
    ZunoConfig.Combat.ShotPower = val
end)

AddButton(CombatTab, "Atualizar Bolas / Pernas", "REFRESH", function()
    cachedBall = nil
    RefreshBalls(true)
    RefreshLegs()
end)

AddToggle(MovementTab, "AutoFollow (Seguir Bola)", false, function(state)
    ZunoConfig.Movement.AutoFollow = state
end)

AddToggle(MovementTab, "Teleport na Bola (TP)", false, function(state)
    ZunoConfig.Movement.AutoTeleport = state
end)

AddNumberInput(MovementTab, "Velocidade AutoFollow", ZunoConfig.Movement.FollowSpeed, 10, 120, function(val)
    ZunoConfig.Movement.FollowSpeed = val
end)

AddToggle(VisualsTab, "Ball ESP (Destacar Bola)", ZunoConfig.Visuals.BallESP, function(state)
    ZunoConfig.Visuals.BallESP = state
    local b = FindBall()
    if b then UpdateBallESP(b) end
end)

AddToggle(VisualsTab, "Esfera de Alcance do Drible", ZunoConfig.Visuals.ShowReachSphere, function(state)
    ZunoConfig.Visuals.ShowReachSphere = state
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    UpdateReachSphere(hrp)
end)

-- ==============================================================================
-- VISIBILIDADE DO MENU
-- ==============================================================================
local function ToggleMenuVisibility()
    MainFrame.Visible = not MainFrame.Visible
    StatusLabel.Text = MainFrame.Visible and "Menu: Visível [INSERT]" or "Menu: Oculto [INSERT]"
    StatusLabel.TextColor3 = MainFrame.Visible and ZunoConfig.Theme.Enabled or ZunoConfig.Theme.Disabled
end

HideBtn.MouseButton1Click:Connect(ToggleMenuVisibility)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if not gameProcessed and input.KeyCode == Enum.KeyCode.Insert then
        ToggleMenuVisibility()
    end
end)

-- ==============================================================================
-- DRIBLE SUAVE PELAS PERNAS + AUTOBALL + BF ANTI-LEAK
-- ==============================================================================
local function ApplySmoothLegDribble()
    if #legParts == 0 then
        RefreshLegs()
    end
    if #legParts == 0 then return end

    local list = RefreshBalls(false)
    for _, ball in ipairs(list) do
        if IsValidBall(ball) then
            for _, leg in ipairs(legParts) do
                if leg and leg.Parent then
                    local dist = (ball.Position - leg.Position).Magnitude
                    if dist <= ZunoConfig.Combat.LegReach then
                        pcall(function()
                            local dir = (ball.Position - leg.Position).Unit
                            local push = math.clamp(
                                ZunoConfig.Combat.MaxDribblePush * (1 - (dist / ZunoConfig.Combat.LegReach)),
                                0,
                                ZunoConfig.Combat.MaxDribblePush
                            )
                            ball.AssemblyLinearVelocity = dir * push
                            if ZunoConfig.Combat.AntiLeak then
                                ball.AssemblyAngularVelocity = ball.AssemblyAngularVelocity * 0.25
                            end
                        end)
                        break
                    end
                end
            end
        end
    end
end

local function MovePlayerTowardBall(ball, rootPart, dt)
    local flatBallPos = Vector3.new(ball.Position.X, rootPart.Position.Y, ball.Position.Z)
    local toBall = flatBallPos - rootPart.Position
    local distFlat = toBall.Magnitude

    if distFlat > (ZunoConfig.Combat.HoldDistance + 1.0) then
        local dir = toBall.Unit
        local moveSpeed = math.max(ZunoConfig.Movement.FollowSpeed, 38)
        local step = dir * math.min(distFlat - ZunoConfig.Combat.HoldDistance, moveSpeed * dt)
        local newPos = rootPart.Position + step
        rootPart.CFrame = CFrame.lookAt(newPos, Vector3.new(flatBallPos.X, rootPart.Position.Y, flatBallPos.Z))
        return false
    end

    return true
end

local function ApplyAutoBallControl(ball, rootPart, dt)
    local isShooting = ZunoConfig.Combat.PowerShot and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
    if isShooting then
        pcall(function()
            local bv = ball:FindFirstChildOfClass("BodyVelocity")
            if bv then
                bv.Velocity = (Camera.CFrame.LookVector * ZunoConfig.Combat.ShotPower) + Vector3.new(0, 22, 0)
            else
                local newBv = Instance.new("BodyVelocity")
                newBv.Velocity = (Camera.CFrame.LookVector * ZunoConfig.Combat.ShotPower) + Vector3.new(0, 22, 0)
                newBv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
                newBv.Parent = ball
                Debris:AddItem(newBv, 0.1)
            end
            ball.AssemblyLinearVelocity = (Camera.CFrame.LookVector * ZunoConfig.Combat.ShotPower) + Vector3.new(0, 22, 0)
        end)
        return
    end

    local readyToHold = MovePlayerTowardBall(ball, rootPart, dt)
    if not readyToHold then
        return
    end

    local now = os.clock()
    if now - lastBallControl < ZunoConfig.Combat.UpdateInterval then
        return
    end
    lastBallControl = now

    local lookDir = Vector3.new(rootPart.CFrame.LookVector.X, 0, rootPart.CFrame.LookVector.Z)
    if lookDir.Magnitude < 0.01 then
        lookDir = Vector3.new(0, 0, -1)
    else
        lookDir = lookDir.Unit
    end

    local desiredPos = rootPart.Position
        + (lookDir * ZunoConfig.Combat.HoldDistance)
        + Vector3.new(0, ZunoConfig.Combat.HoldHeight, 0)

    local currentPos = ball.Position
    local leakDist = (desiredPos - currentPos).Magnitude

    local alpha = ZunoConfig.Combat.ControlSmoothness
    if ZunoConfig.Combat.AntiLeak and leakDist > 3.5 then
        alpha = math.clamp(alpha + 0.25, 0.1, 1.0)
    end

    local nextPos = currentPos:Lerp(desiredPos, alpha)

    pcall(function()
        ball.CFrame = CFrame.new(nextPos)
        if ZunoConfig.Combat.AntiLeak then
            ball.AssemblyLinearVelocity = Vector3.zero
            ball.AssemblyAngularVelocity = Vector3.zero
        else
            ball.AssemblyLinearVelocity = ball.AssemblyLinearVelocity * 0.25
            ball.AssemblyAngularVelocity = ball.AssemblyAngularVelocity * 0.25
        end
    end)
end

RunService.RenderStepped:Connect(function(dt)
    if not ZunoConfig.Active then return end

    local character = LocalPlayer.Character
    local rootPart = character and character:FindFirstChild("HumanoidRootPart")
    local ball = FindBall()

    UpdateBallESP(ball)
    UpdateReachSphere(rootPart)

    if not rootPart then
        LiveInfoLabel.Text = "Aguardando personagem..."
        return
    end

    if ZunoConfig.Combat.SmoothDribble and not ZunoConfig.Combat.AutoBall then
        ApplySmoothLegDribble()
    end

    if not ball then
        LiveInfoLabel.Text = string.format(
            "Bola: Não encontrada | AutoBall: %s | Drible: %s | Anti-Leak: %s",
            ZunoConfig.Combat.AutoBall and "ON" or "OFF",
            ZunoConfig.Combat.SmoothDribble and "ON" or "OFF",
            ZunoConfig.Combat.AntiLeak and "ON" or "OFF"
        )
        return
    end

    local distance = (ball.Position - rootPart.Position).Magnitude
    local inReach = distance <= ZunoConfig.Combat.Reach

    LiveInfoLabel.Text = string.format(
        "Dist: %.1f st | %s | AutoBall: %s | Drible: %s | Anti-Leak: %s",
        distance,
        inReach and "IN REACH" or "OUT",
        ZunoConfig.Combat.AutoBall and "ON" or "OFF",
        ZunoConfig.Combat.SmoothDribble and "ON" or "OFF",
        ZunoConfig.Combat.AntiLeak and "ON" or "OFF"
    )
    LiveInfoLabel.TextColor3 = inReach and ZunoConfig.Theme.Text or ZunoConfig.Theme.Warning

    if not inReach then return end

    if ZunoConfig.Movement.AutoTeleport then
        rootPart.CFrame = ball.CFrame + Vector3.new(0, 2.5, 0)
    elseif ZunoConfig.Movement.AutoFollow and not ZunoConfig.Combat.AutoBall then
        local flatTarget = Vector3.new(ball.Position.X, rootPart.Position.Y, ball.Position.Z)
        local delta = flatTarget - rootPart.Position
        if delta.Magnitude > 1.5 then
            local step = delta.Unit * math.min(delta.Magnitude, ZunoConfig.Movement.FollowSpeed * dt)
            rootPart.CFrame = CFrame.lookAt(rootPart.Position + step, Vector3.new(flatTarget.X, rootPart.Position.Y, flatTarget.Z))
        end
    end

    if ZunoConfig.Combat.AutoBall then
        ApplyAutoBallControl(ball, rootPart, dt)
    end
end)

print("🚀 [ZUNO ENGINE] v3.3 carregado! AutoBall + BF Anti-Leak + Drible Suave ativo.")
