-- ==============================================================================
-- ⚡ ZUNO ENGINE - TCS (The Classic Soccer) • PROFESSIONAL EDITION v3.0
-- Desenvolvido para máxima performance, segurança e estabilidade no Xeno
-- ==============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")
local TweenService = game:GetService("TweenService")
local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

-- ==============================================================================
-- CONFIGURAÇÕES GLOBAIS E VARIÁVEIS DE ESTADO DO SCRIPT
-- ==============================================================================
local ZunoConfig = {
    Active = true,
    Theme = {
        Background = Color3.fromRGB(15, 15, 20),
        Secondary = Color3.fromRGB(22, 22, 30),
        Accent = Color3.fromRGB(0, 230, 255),
        Text = Color3.fromRGB(255, 255, 255),
        SubText = Color3.fromRGB(150, 150, 170),
        Enabled = Color3.fromRGB(40, 200, 100),
        Disabled = Color3.fromRGB(200, 50, 50)
    },
    Combat = {
        Reach = 95,
        AutoBall = false,
        PowerShot = false,
        CurveAssist = false,
        HitboxExpander = false
    },
    Movement = {
        AutoFollow = false,
        AutoTeleport = false,
        FollowSpeed = 40,
        WalkSpeedEnabled = false,
        CustomWalkSpeed = 24,
        CFrameSpeed = false
    },
    Visuals = {
        BallESP = true,
        PlayerESP = false,
        Tracers = false,
        FOV = 90
    }
}

-- ==============================================================================
-- SISTEMA DE BUSCA AVANÇADA DA BOLA NO TCS
-- ==============================================================================
local function FindBall()
    -- Varredura profunda otimizada para identificar a bola do jogo
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("BasePart") then
            local name = obj.Name:lower()
            if name:find("ball") or name:find("bola") or name == "matchball" then
                if obj.Size.Magnitude < 12 and not obj.Anchored then
                    return obj
                end
            end
        end
    end
    return nil
end

-- ==============================================================================
-- LIMPEZA DE INTERFACES ANTERIORES PARA EVITAR DUPLICAÇÃO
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
-- CONSTRUÇÃO DA INTERFACE GRÁFICA (UI PROFISSIONAL)
-- ==============================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ZunoProfessionalGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local guiSuccess = pcall(function()
    ScreenGui.Parent = CoreGui
end)
if not guiSuccess or not ScreenGui.Parent then
    ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

-- Janela Principal do Menu
local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 520, 0, 360)
MainFrame.Position = UDim2.new(0.5, -260, 0.5, -180)
MainFrame.BackgroundColor3 = ZunoConfig.Theme.Background
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 10)
MainCorner.Parent = MainFrame

-- Efeito de Borda Neon Superior
local TopNeon = Instance.new("Frame")
TopNeon.Size = UDim2.new(1, 0, 0, 3)
TopNeon.BackgroundColor3 = ZunoConfig.Theme.Accent
TopNeon.BorderSizePixel = 0
TopNeon.Parent = MainFrame

-- Cabeçalho / Título
local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 45)
Header.BackgroundColor3 = ZunoConfig.Theme.Secondary
Header.BorderSizePixel = 0
Header.Parent = MainFrame

local HeaderCorner = Instance.new("UICorner")
HeaderCorner.CornerRadius = UDim.new(0, 10)
HeaderCorner.Parent = Header

local HeaderCover = Instance.new("Frame")
HeaderCover.Size = UDim2.new(1, 0, 0, 10)
HeaderCover.Position = UDim2.new(0, 0, 1, -10)
HeaderCover.BackgroundColor3 = ZunoConfig.Theme.Secondary
HeaderCover.BorderSizePixel = 0
HeaderCover.Parent = Header

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(0.6, 0, 1, 0)
TitleLabel.Position = UDim2.new(0.03, 0, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "⚡ ZUNO ENGINE • PROFESSIONAL"
TitleLabel.TextColor3 = ZunoConfig.Theme.Accent
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextSize = 15
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = Header

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.new(0.35, 0, 1, 0)
StatusLabel.Position = UDim2.new(0.62, 0, 0, 0)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "Status: Ativo [INSERT]"
StatusLabel.TextColor3 = ZunoConfig.Theme.Disabled
StatusLabel.Font = Enum.Font.GothamMedium
StatusLabel.TextSize = 12
StatusLabel.TextXAlignment = Enum.TextXAlignment.Right
StatusLabel.Parent = Header

-- ==============================================================================
-- SISTEMA DE ABAS (TABS) E NAVEGAÇÃO
-- ==============================================================================
local TabBar = Instance.new("Frame")
TabBar.Size = UDim2.new(1, 0, 0, 35)
TabBar.Position = UDim2.new(0, 0, 0, 45)
TabBar.BackgroundColor3 = ZunoConfig.Theme.Secondary
TabBar.BorderSizePixel = 0
TabBar.Parent = MainFrame

local TabContainer = Instance.new("Folder")
TabContainer.Name = "TabContainer"
TabContainer.Parent = MainFrame

local function CreateTabPanel(name)
    local panel = Instance.new("ScrollingFrame")
    panel.Name = name .. "Panel"
    panel.Size = UDim2.new(1, -20, 1, -95)
    panel.Position = UDim2.new(0, 10, 0, 85)
    panel.BackgroundTransparency = 1
    panel.BorderSizePixel = 0
    panel.ScrollBarThickness = 4
    panel.ScrollBarImageColor3 = ZunoConfig.Theme.Accent
    panel.Visible = false
    panel.Parent = TabContainer

    local UIList = Instance.new("UIListLayout")
    UIList.SortOrder = Enum.SortOrder.LayoutOrder
    UIList.Padding = UDim.new(0, 8)
    UIList.Parent = panel

    return panel
end

local CombatTab = CreateTabPanel("Combat")
local MovementTab = CreateTabPanel("Movement")
local VisualsTab = CreateTabPanel("Visuals")

CombatTab.Visible = true -- Aba padrão inicial

-- Botões da Barra de Abas
local function CreateTabButton(text, posX, targetTab)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0.3, 0, 1, 0)
    btn.Position = UDim2.new(posX, 0, 0, 0)
    btn.BackgroundTransparency = 1
    btn.Text = text
    btn.TextColor3 = ZunoConfig.Theme.SubText
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.Parent = TabBar

    btn.MouseButton1Click:Connect(function()
        CombatTab.Visible = false
        MovementTab.Visible = false
        VisualsTab.Visible = false
        targetTab.Visible = true
    end)
    return btn
end

CreateTabButton("COMBAT / REACH", 0.03, CombatTab)
CreateTabButton("MOVEMENT", 0.35, MovementTab)
CreateTabButton("VISUALS / ESP", 0.67, VisualsTab)

-- ==============================================================================
-- COMPONENTES DA UI (ELEMENTOS INTERATIVOS: TOGGLES E SLIDERS)
-- ==============================================================================
local function AddToggle(parent, title, defaultState, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 40)
    frame.BackgroundColor3 = ZunoConfig.Theme.Secondary
    frame.BorderSizePixel = 0
    frame.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = frame

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.7, 0, 1, 0)
    label.Position = UDim2.new(0.05, 0, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = title
    label.TextColor3 = ZunoConfig.Theme.Text
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = frame

    local toggleBtn = Instance.new("TextButton")
    toggleBtn.Size = UDim2.new(0, 45, 0, 22)
    toggleBtn.Position = UDim2.new(0.85, 0, 0.5, -11)
    toggleBtn.BackgroundColor3 = defaultState and ZunoConfig.Theme.Enabled or ZunoConfig.Theme.Disabled
    toggleBtn.Text = ""
    toggleBtn.Parent = frame

    local tCorner = Instance.new("UICorner")
    tCorner.CornerRadius = UDim.new(1, 0)
    tCorner.Parent = toggleBtn

    local state = defaultState
    toggleBtn.MouseButton1Click:Connect(function()
        state = not state
        toggleBtn.BackgroundColor3 = state and ZunoConfig.Theme.Enabled or ZunoConfig.Theme.Disabled
        callback(state)
    end)
end

local function AddTextBox(parent, title, defaultValue, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, 45)
    frame.BackgroundColor3 = ZunoConfig.Theme.Secondary
    frame.BorderSizePixel = 0
    frame.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = frame

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.6, 0, 1, 0)
    label.Position = UDim2.new(0.05, 0, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = title
    label.TextColor3 = ZunoConfig.Theme.Text
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = frame

    local box = Instance.new("TextBox")
    box.Size = UDim2.new(0, 80, 0, 28)
    box.Position = UDim2.new(0.75, 0, 0.5, -14)
    box.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
    box.Text = tostring(defaultValue)
    box.TextColor3 = ZunoConfig.Theme.Accent
    box.Font = Enum.Font.GothamBold
    box.TextSize = 13
    box.Parent = frame

    local bCorner = Instance.new("UICorner")
    bCorner.CornerRadius = UDim.new(0, 4)
    bCorner.Parent = box

    box.FocusLost:Connect(function()
        local val = tonumber(box.Text)
        if val then
            callback(val)
        else
            box.Text = tostring(defaultValue)
        end
    end)
end

-- ==============================================================================
-- POPULANDO AS ABAS DO MENU PROFISSIONAL
-- ==============================================================================

-- Aba Combat
AddToggle(CombatTab, "AutoBall / Ball Control (bf)", false, function(state)
    ZunoConfig.Combat.AutoBall = state
end)

AddToggle(CombatTab, "Power Shot (Chute Potente)", false, function(state)
    ZunoConfig.Combat.PowerShot = state
end)

AddTextBox(CombatTab, "Reach / Alcance (Studs)", ZunoConfig.Combat.Reach, function(val)
    ZunoConfig.Combat.Reach = val
end)

-- Aba Movement
AddToggle(MovementTab, "AutoFollow (Seguir Bola)", false, function(state)
    ZunoConfig.Movement.AutoFollow = state
end)

AddToggle(MovementTab, "Teleport Ball (tp)", false, function(state)
    ZunoConfig.Movement.AutoTeleport = state
end)

AddTextBox(MovementTab, "Follow Speed (Velocidade)", ZunoConfig.Movement.FollowSpeed, function(val)
    ZunoConfig.Movement.FollowSpeed = val
end)

-- Aba Visuals
AddToggle(VisualsTab, "Ball ESP (Destacar Bola)", ZunoConfig.Visuals.BallESP, function(state)
    ZunoConfig.Visuals.BallESP = state
end)

-- ==============================================================================
-- TECLA DE ATALHO (INSERT) PARA ABRIR E FECHAR O MENU
-- ==============================================================================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if not gameProcessed and input.KeyCode == Enum.KeyCode.Insert then
        MainFrame.Visible = not MainFrame.Visible
        StatusLabel.Text = MainFrame.Visible and "Status: Ativo [INSERT]" : "Status: Oculto [INSERT]"
        StatusLabel.TextColor3 = MainFrame.Visible and ZunoConfig.Theme.Enabled or ZunoConfig.Theme.Disabled
    end
end)

-- ==============================================================================
-- LOOP PRINCIPAL DE PROCESSAMENTO (RENDERSTEPPED)
-- ==============================================================================
RunService.RenderStepped:Connect(function(dt)
    if not ZunoConfig.Active then return end

    local character = LocalPlayer.Character
    if not character then return end
    local rootPart = character:FindFirstChild("HumanoidRootPart")
    if not rootPart then return end

    local ball = FindBall()
    if ball then
        local distance = (ball.Position - rootPart.Position).Magnitude

        -- Sistema de Reach e Ações Dinâmicas
        if distance <= ZunoConfig.Combat.Reach then
            
            -- AutoFollow Suave e Preciso
            if ZunoConfig.Movement.AutoFollow and not ZunoConfig.Movement.AutoTeleport then
                local targetPos = Vector3.new(ball.Position.X, rootPart.Position.Y, ball.Position.Z)
                rootPart.CFrame = rootPart.CFrame:Lerp(CFrame.new(rootPart.Position, targetPos) + (ball.Position - rootPart.Position).Unit * math.min(distance, ZunoConfig.Movement.FollowSpeed * dt), 0.4)
            end

            -- Teleport Rápido para a Bola (tp)
            if ZunoConfig.Movement.AutoTeleport then
                rootPart.CFrame = ball.CFrame + Vector3.new(0, 2.5, 0)
            end

            -- Ball Control / AutoBall (bf aprimorado)
            if ZunoConfig.Combat.AutoBall and ball:IsA("BasePart") then
                pcall(function()
                    ball.CFrame = rootPart.CFrame * CFrame.new(0, 0, -1.8)
                    ball.AssemblyLinearVelocity = Vector3.new(0, 20, 0)
                    ball.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
                end)
            end

            -- Power Shot Assistido
            if ZunoConfig.Combat.PowerShot and ball:IsA("BasePart") then
                pcall(function()
                    if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
                        ball.AssemblyLinearVelocity = (Camera.CFrame.LookVector * 180) + Vector3.new(0, 25, 0)
                    end
                end)
            end
        end
    end
end)

print("🚀 [ZUNO ENGINE] Painel Profissional Carregado com Sucesso! Pressione INSERT.")
