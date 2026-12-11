--[[
    ZUNO HUB - V3.3 (BF/Reach Limpos + Auto Seguir Estavel + UI Corrigida)
    Paginas: Hitbox, Bola & Chute, Goleiros, Visual & TPS, Espectar
]]

-- ============================================================================
-- 1. SERVICOS
-- ============================================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")
local StarterGui = game:GetService("StarterGui")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

local function getGuiParent()
    local ok, parentObj = pcall(function()
        return CoreGui
    end)
    if ok and parentObj then
        return parentObj
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function notify(titleText, bodyText, durationSec)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = tostring(titleText or "ZUNO HUB"),
            Text = tostring(bodyText or ""),
            Duration = durationSec or 3
        })
    end)
end

-- ============================================================================
-- 2. CONFIGURACOES
-- ============================================================================
local CFG = {
    -- Hitbox (BF e Reach por proximidade, sem alterar Size e sem mexer em Humanoid)
    reach = 14,
    bfReach = 12,
    headReach = 11,
    bfEnabled = false,
    headEnabled = false,
    touchEnabled = false,
    sphereEnabled = false,

    -- Bola & Chute
    kickEnabled = false,
    kickPower = 5,
    superKickMult = 1.2,
    autoBallEnabled = false,
    magneticStrength = 48,
    autoFollowEnabled = false,
    followStopDist = 3.5,
    tpBallEnabled = false,
    controlBallEnabled = false,
    controlSpeed = 42,
    trainingMode = false,

    -- Goleiros
    autoCatchEnabled = false,
    catchReach = 15,
    catchPower = 5,
    autoDiveEnabled = false,
    diveReach = 18,
    diveSpeed = 42,
    diveUpForce = 14,

    -- Visual & TPS
    espEnabled = false,
    espTrainingOnly = false,
    tpsAlertEnabled = false,
    tpsAlertDistance = 4.5,
    fovEnabled = false,
    fovValue = 70,
    rgbEnabled = false,
    spinEnabled = false,
    spinSpeed = 3,
    skillModeEnabled = false,
    skillSpeed = 4,
    showFloatingBallBtn = true,

    -- Timings & Teclas
    scanCooldown = 0.25,
    kickCooldown = 0.30,
    stepCooldown = 0.08,
    followCooldown = 0.16,
    catchCooldown = 0.18,
    diveCooldown = 0.60,
    keyToggleGui = Enum.KeyCode.RightControl,
    keyToggleFollow = Enum.KeyCode.RightBracket
}

local DEFAULT_CFG = {}
for k, v in pairs(CFG) do
    DEFAULT_CFG[k] = v
end

-- ============================================================================
-- 3. ESTADO
-- ============================================================================
local State = {
    character = nil,
    humanoid = nil,
    hrp = nil,
    balls = {},
    lastScan = 0,
    lastKick = 0,
    lastReachStep = 0,
    lastBfStep = 0,
    lastHeadStep = 0,
    lastFollowMove = 0,
    lastCatch = 0,
    lastDive = 0,
    dt = 0.016,
    spherePart = nil,
    esps = {},
    controlTargetBall = nil,
    followTargetBall = nil,
    spectateEnabled = false,
    spectateTarget = nil,
    savedCameraCFrame = nil,
    defaultFOV = Camera and Camera.FieldOfView or 70,
    rgbHue = 0,
    rgbConn = nil,
    spinAngle = 0,
    skillPhase = 0,
    skillTimer = 0,
    tpsGui = nil,
    tpsActive = false,
    uiReferences = {}
}

local FOOT_PARTS = {
    RightFoot = true,
    LeftFoot = true,
    RightLowerLeg = true,
    LeftLowerLeg = true,
    ["Right Leg"] = true,
    ["Left Leg"] = true
}

local BALL_NAMES = {
    TPS = true, ESA = true, MRS = true, PRS = true, MPS = true, SSS = true, AIFA = true, RBZ = true,
    Ball = true, Football = true, SoccerBall = true, Hitbox = true, BallHitbox = true
}

local BALL_PARENT_NAMES = {
    Ball = true, Football = true, SoccerBall = true, TPS = true, TrainingBall = true
}

-- ============================================================================
-- 4. PERSONAGEM E BOLAS
-- ============================================================================
local function refreshCharacter()
    local char = LocalPlayer.Character
    State.character = char
    if char then
        State.humanoid = char:FindFirstChildOfClass("Humanoid")
        State.hrp = char:FindFirstChild("HumanoidRootPart")
    else
        State.humanoid = nil
        State.hrp = nil
    end
end

local function isValidBallPart(inst)
    if not inst or not inst:IsA("BasePart") then return false end
    if BALL_NAMES[inst.Name] then return true end
    if CFG.trainingMode and inst.Name == "TrainingBall" then return true end
    local parent = inst.Parent
    if parent and BALL_PARENT_NAMES[parent.Name] then
        return true
    end
    return false
end

local function scanBalls(force)
    local now = tick()
    if not force and (now - State.lastScan < CFG.scanCooldown) then
        return State.balls
    end
    State.lastScan = now

    local found = {}
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if isValidBallPart(obj) then
            table.insert(found, obj)
        end
    end
    State.balls = found
    return State.balls
end

local function getClosestBall()
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return nil end

    local list = (#State.balls > 0) and State.balls or scanBalls(true)
    local bestBall = nil
    local bestDist = math.huge

    for _, ball in ipairs(list) do
        if ball and ball.Parent then
            local d = (ball.Position - State.hrp.Position).Magnitude
            if d < bestDist then
                bestDist = d
                bestBall = ball
            end
        end
    end
    return bestBall
end

local function getClosestTPS()
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return nil end

    local bestTps = nil
    local bestDist = math.huge
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("BasePart") and obj.Name == "TPS" then
            local d = (obj.Position - State.hrp.Position).Magnitude
            if d < bestDist then
                bestDist = d
                bestTps = obj
            end
        end
    end
    return bestTps
end

local function getCharacterParts()
    local parts = {}
    if not State.character then return parts end
    for _, child in ipairs(State.character:GetChildren()) do
        if child:IsA("BasePart") then
            table.insert(parts, child)
        end
    end
    if #parts == 0 and State.hrp then
        table.insert(parts, State.hrp)
    end
    return parts
end

local function getFootParts()
    local feet = {}
    if not State.character then return feet end
    for _, child in ipairs(State.character:GetChildren()) do
        if child:IsA("BasePart") and FOOT_PARTS[child.Name] then
            table.insert(feet, child)
        end
    end
    if #feet == 0 and State.hrp then
        table.insert(feet, State.hrp)
    end
    return feet
end

local function getHeadPart()
    if not State.character then return State.hrp end
    local head = State.character:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        return head
    end
    return State.hrp
end

local function getMoveDirection()
    local hum = State.humanoid
    if hum and hum.MoveDirection.Magnitude > 0.05 then
        return hum.MoveDirection.Unit
    end
    if State.hrp then
        return State.hrp.CFrame.LookVector
    end
    return Vector3.new(0, 0, -1)
end

-- ============================================================================
-- 5. REACH, BF, HEAD, CHUTE, AUTOCATCH E AUTODIVE
-- ============================================================================
local function triggerTouchOnPart(ball, part)
    if not firetouchinterest or not ball or not part then return end
    pcall(function()
        firetouchinterest(ball, part, 0)
        firetouchinterest(ball, part, 1)
    end)
end

local function pushBallVelocity(ball, vel, duration)
    if not ball or not ball.Parent or ball.Anchored then return end
    pcall(function()
        local bv = ball:FindFirstChild("ZUNO_Force")
        if not bv then
            bv = Instance.new("BodyVelocity")
            bv.Name = "ZUNO_Force"
            bv.MaxForce = Vector3.new(55000, 55000, 55000)
            bv.P = 950
            bv.Parent = ball
        end
        bv.MaxForce = Vector3.new(55000, 55000, 55000)
        bv.Velocity = vel
        ball.AssemblyLinearVelocity = ball.AssemblyLinearVelocity:Lerp(vel, 0.55)

        task.delay(duration or 0.11, function()
            pcall(function()
                if bv and bv.Parent then
                    bv:Destroy()
                end
            end)
        end)
    end)
end

local function executeSuperKick(ball, maxDist)
    if not CFG.kickEnabled or CFG.kickPower <= 0 then return false end
    local now = tick()
    if now - State.lastKick < CFG.kickCooldown then return false end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp or not ball or not ball.Parent or ball.Anchored then return false end

    local toBall = ball.Position - State.hrp.Position
    local dist = toBall.Magnitude
    if dist > (maxDist or (CFG.reach + 2)) then
        return false
    end

    local aimDir = getMoveDirection()
    local dirNorm = dist > 0.01 and toBall.Unit or aimDir

    State.lastKick = now
    local mult = (CFG.kickPower / 10) * CFG.superKickMult
    local horizSpeed = math.clamp(32 + (CFG.kickPower * 10) * mult, 32, 130)
    local upSpeed = math.clamp(5 + (CFG.kickPower * 2.4) * mult, 5, 32)

    local blend = Vector3.new(
        aimDir.X * 0.7 + dirNorm.X * 0.3,
        0,
        aimDir.Z * 0.7 + dirNorm.Z * 0.3
    )
    if blend.Magnitude < 0.01 then
        blend = Vector3.new(State.hrp.CFrame.LookVector.X, 0, State.hrp.CFrame.LookVector.Z)
    end
    if blend.Magnitude < 0.01 then
        blend = Vector3.new(0, 0, -1)
    end
    blend = blend.Unit

    pushBallVelocity(ball, Vector3.new(blend.X * horizSpeed, upSpeed, blend.Z * horizSpeed), 0.13)
    return true
end

-- Reach puro: detecta bola no alcance e aplica toque/toque leve (sem forcar chute nem mexer em Humanoid)
local function stepReachTouch()
    if not CFG.touchEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    local parts = getCharacterParts()
    local moveDir = getMoveDirection()

    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            local inRange = (ball.Position - State.hrp.Position).Magnitude <= CFG.reach
            if not inRange then
                for _, part in ipairs(parts) do
                    if part and part.Parent and (ball.Position - part.Position).Magnitude <= CFG.reach then
                        inRange = true
                        break
                    end
                end
            end

            if inRange then
                for _, part in ipairs(parts) do
                    if part and part.Parent then
                        triggerTouchOnPart(ball, part)
                    end
                end

                if CFG.kickEnabled then
                    executeSuperKick(ball, CFG.reach + 2)
                elseif (tick() - State.lastReachStep >= CFG.stepCooldown) then
                    State.lastReachStep = tick()
                    local toBall = ball.Position - State.hrp.Position
                    local dir = toBall.Magnitude > 0.01 and toBall.Unit or moveDir
                    local gentleDir = Vector3.new(dir.X * 0.4 + moveDir.X * 0.6, 0.10, dir.Z * 0.4 + moveDir.Z * 0.6)
                    if gentleDir.Magnitude > 0.01 then
                        gentleDir = gentleDir.Unit
                        pushBallVelocity(ball, Vector3.new(gentleDir.X * 22, 3, gentleDir.Z * 22), 0.08)
                    end
                end
            end
        end
    end
end

-- BF limpo: alcance pelos pes sem alterar Size e sem mexer em Humanoid
local function stepBigfoot()
    if not CFG.bfEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    local feet = getFootParts()
    local moveDir = getMoveDirection()
    local radius = CFG.bfReach

    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            local hitFoot = nil
            local minDist = (ball.Position - State.hrp.Position).Magnitude

            for _, foot in ipairs(feet) do
                if foot and foot.Parent then
                    local d = (ball.Position - foot.Position).Magnitude
                    if d < minDist then
                        minDist = d
                    end
                    if d <= radius then
                        hitFoot = foot
                        triggerTouchOnPart(ball, foot)
                    end
                end
            end

            if hitFoot or minDist <= radius then
                if CFG.kickEnabled then
                    executeSuperKick(ball, radius + 2)
                elseif (tick() - State.lastBfStep >= CFG.stepCooldown) then
                    State.lastBfStep = tick()
                    local originPos = hitFoot and hitFoot.Position or State.hrp.Position
                    local toBall = ball.Position - originPos
                    local dir = toBall.Magnitude > 0.01 and toBall.Unit or moveDir
                    local kickDir = Vector3.new(dir.X * 0.35 + moveDir.X * 0.65, 0.14, dir.Z * 0.35 + moveDir.Z * 0.65)
                    if kickDir.Magnitude > 0.01 then
                        kickDir = kickDir.Unit
                        pushBallVelocity(ball, Vector3.new(kickDir.X * 28, 4, kickDir.Z * 28), 0.09)
                    end
                end
            end
        end
    end
end

-- Head limpo: alcance pela cabeca sem alterar Size e sem mexer em Humanoid
local function stepHead()
    if not CFG.headEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return end

    local head = getHeadPart()
    if not head then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    local moveDir = getMoveDirection()
    local radius = CFG.headReach

    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            local distHead = (ball.Position - head.Position).Magnitude
            if distHead <= radius then
                triggerTouchOnPart(ball, head)

                if CFG.kickEnabled then
                    executeSuperKick(ball, radius + 2)
                elseif (tick() - State.lastHeadStep >= CFG.stepCooldown) then
                    State.lastHeadStep = tick()
                    local toBall = ball.Position - head.Position
                    local dir = toBall.Magnitude > 0.01 and toBall.Unit or moveDir
                    local headerDir = Vector3.new(dir.X * 0.4 + moveDir.X * 0.6, 0.24, dir.Z * 0.4 + moveDir.Z * 0.6)
                    if headerDir.Magnitude > 0.01 then
                        headerDir = headerDir.Unit
                        pushBallVelocity(ball, Vector3.new(headerDir.X * 26, 7, headerDir.Z * 26), 0.10)
                    end
                end
            end
        end
    end
end

local function stepAutoBall()
    if not CFG.autoBallEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    local moveDir = getMoveDirection()
    local leadPos = State.hrp.Position + (moveDir * 2.0)
    local maxDist = CFG.reach + 20

    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            local delta = leadPos - ball.Position
            local dist = delta.Magnitude

            if dist <= maxDist and dist > 1.5 then
                local dir = delta.Unit
                local speed = math.clamp(CFG.magneticStrength * 0.8 + (dist * 1.1), 16, 110)
                local yVel = math.clamp(delta.Y * 3.5, -10, 12)

                pcall(function()
                    local bv = ball:FindFirstChild("CLB_Mag")
                    if not bv then
                        bv = Instance.new("BodyVelocity")
                        bv.Name = "CLB_Mag"
                        bv.MaxForce = Vector3.new(50000, 35000, 50000)
                        bv.P = 950
                        bv.Parent = ball
                    end
                    bv.MaxForce = Vector3.new(50000, 35000, 50000)
                    bv.Velocity = Vector3.new(dir.X * speed, yVel, dir.Z * speed)
                end)
            else
                pcall(function()
                    local bv = ball:FindFirstChild("CLB_Mag")
                    if bv then bv:Destroy() end
                end)
            end
        end
    end
end

-- Goleiro: AutoCatch
local function stepAutoCatch()
    if not CFG.autoCatchEnabled then return end
    local now = tick()
    if now - State.lastCatch < CFG.catchCooldown then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    local parts = getCharacterParts()
    local catchAnchor = State.hrp.Position + (State.hrp.CFrame.LookVector * 1.2)

    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            local dist = (ball.Position - State.hrp.Position).Magnitude
            if dist <= CFG.catchReach then
                State.lastCatch = now
                for _, part in ipairs(parts) do
                    if part and part.Parent then
                        triggerTouchOnPart(ball, part)
                    end
                end

                local toAnchor = catchAnchor - ball.Position
                local speed = math.clamp(14 + (CFG.catchPower * 6), 16, 85)
                local pullVel = (toAnchor.Magnitude > 0.05)
                    and (toAnchor.Unit * speed + Vector3.new(0, 1.5, 0))
                    or Vector3.new(0, 1.5, 0)

                pcall(function()
                    local bv = ball:FindFirstChild("ZUNO_Catch")
                    if not bv then
                        bv = Instance.new("BodyVelocity")
                        bv.Name = "ZUNO_Catch"
                        bv.MaxForce = Vector3.new(55000, 55000, 55000)
                        bv.P = 1000
                        bv.Parent = ball
                    end
                    bv.MaxForce = Vector3.new(55000, 55000, 55000)
                    bv.Velocity = pullVel
                    ball.AssemblyLinearVelocity = ball.AssemblyLinearVelocity:Lerp(pullVel, 0.45)

                    task.delay(0.12, function()
                        pcall(function()
                            if bv and bv.Parent then bv:Destroy() end
                        end)
                    end)
                end)
            end
        end
    end
end

-- Goleiro: AutoDive (sem chamar ChangeState(Jumping) para nao acionar anti-cheat de Humanoid)
local function stepAutoDive()
    if not CFG.autoDiveEnabled then return end
    local now = tick()
    if now - State.lastDive < CFG.diveCooldown then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            local toBall = ball.Position - State.hrp.Position
            local dist = toBall.Magnitude
            if dist <= CFG.diveReach and dist > 2.5 then
                local ballVel = ball.AssemblyLinearVelocity
                local incoming = (ballVel.Magnitude > 7) and (ballVel.Unit:Dot((-toBall.Unit)) > 0.15) or (dist <= CFG.diveReach * 0.6)
                if incoming then
                    State.lastDive = now
                    local flatDir = Vector3.new(toBall.X, 0, toBall.Z)
                    if flatDir.Magnitude < 0.05 then
                        flatDir = Vector3.new(State.hrp.CFrame.LookVector.X, 0, State.hrp.CFrame.LookVector.Z)
                    end
                    if flatDir.Magnitude < 0.05 then
                        flatDir = Vector3.new(0, 0, -1)
                    end
                    flatDir = flatDir.Unit

                    local yBoost = math.clamp((ball.Position.Y - State.hrp.Position.Y) * 1.1 + CFG.diveUpForce * 0.35, 4, CFG.diveUpForce)
                    local diveVel = Vector3.new(flatDir.X * CFG.diveSpeed, yBoost, flatDir.Z * CFG.diveSpeed)

                    pcall(function()
                        State.hrp.CFrame = CFrame.lookAt(State.hrp.Position, State.hrp.Position + flatDir)
                        local hrpBv = State.hrp:FindFirstChild("ZUNO_Dive")
                        if not hrpBv then
                            hrpBv = Instance.new("BodyVelocity")
                            hrpBv.Name = "ZUNO_Dive"
                            hrpBv.MaxForce = Vector3.new(50000, 35000, 50000)
                            hrpBv.P = 900
                            hrpBv.Parent = State.hrp
                        end
                        hrpBv.MaxForce = Vector3.new(50000, 35000, 50000)
                        hrpBv.Velocity = diveVel

                        task.delay(0.16, function()
                            pcall(function()
                                if hrpBv and hrpBv.Parent then hrpBv:Destroy() end
                            end)
                        end)
                    end)
                    break
                end
            end
        end
    end
end

local function clearBallForces(nameFilter)
    local list = (#State.balls > 0) and State.balls or scanBalls(true)
    for _, ball in ipairs(list) do
        if ball and ball.Parent then
            pcall(function()
                for _, child in ipairs(ball:GetChildren()) do
                    if child:IsA("BodyVelocity") and (not nameFilter or child.Name == nameFilter) then
                        child:Destroy()
                    end
                end
            end)
        end
    end
end

-- ============================================================================
-- 6. AUTO SEGUIR ESTAVEL + DEMAIS FUNCOES
-- ============================================================================
local function updateFloatFollowButton()
    local btn = State.uiReferences.floatBtn
    local stroke = State.uiReferences.floatStroke
    if not btn then return end
    if CFG.autoFollowEnabled then
        btn.Text = "SEGUIR: ON"
        btn.TextColor3 = Color3.fromRGB(74, 222, 128)
        if stroke then stroke.Color = Color3.fromRGB(74, 222, 128) end
    else
        btn.Text = "SEGUIR: OFF"
        btn.TextColor3 = Color3.fromRGB(248, 113, 113)
        if stroke then stroke.Color = Color3.fromRGB(248, 113, 113) end
    end
end

local function setAutoFollow(enabled)
    CFG.autoFollowEnabled = enabled
    if enabled then
        State.followTargetBall = getClosestBall()
        State.lastFollowMove = 0
    else
        State.followTargetBall = nil
    end
    updateFloatFollowButton()
    if State.uiReferences.followToggle and State.uiReferences.followToggle.Set then
        State.uiReferences.followToggle:Set(enabled, true)
    end
end

-- Auto Seguir sem bug: respeita cooldown e distancia minima para nao tremer
local function stepAutoFollow()
    if not CFG.autoFollowEnabled then return end
    local now = tick()
    if now - State.lastFollowMove < CFG.followCooldown then return end

    if not State.humanoid or not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.humanoid or not State.hrp then return end

    if not State.followTargetBall or not State.followTargetBall.Parent then
        State.followTargetBall = getClosestBall()
    end

    local target = State.followTargetBall
    if target and target.Parent then
        local dist = (target.Position - State.hrp.Position).Magnitude
        if dist > CFG.followStopDist then
            State.lastFollowMove = now
            pcall(function()
                State.humanoid:MoveTo(target.Position)
            end)
        end
    end
end

local function teleportToClosestBall()
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return end
    local closest = getClosestBall()
    if closest then
        State.hrp.CFrame = closest.CFrame * CFrame.new(0, 3, 0)
    end
end

local function stepTPBall()
    if not CFG.tpBallEnabled then return end
    teleportToClosestBall()
end

local function stepControlBall()
    if not CFG.controlBallEnabled then return end
    if not State.controlTargetBall or not State.controlTargetBall.Parent then
        State.controlTargetBall = getClosestBall()
        if not State.controlTargetBall then return end
    end
    if not Camera then
        Camera = Workspace.CurrentCamera
    end
    if not Camera then return end

    local moveDir = Vector3.zero
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir += Camera.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir -= Camera.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir -= Camera.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir += Camera.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.E) then moveDir += Vector3.new(0, 1, 0) end
    if UserInputService:IsKeyDown(Enum.KeyCode.Q) then moveDir -= Vector3.new(0, 1, 0) end

    if moveDir.Magnitude > 0 then
        moveDir = moveDir.Unit
        pcall(function()
            local ball = State.controlTargetBall
            local bv = ball:FindFirstChild("CLB_Ctrl")
            if not bv then
                bv = Instance.new("BodyVelocity")
                bv.Name = "CLB_Ctrl"
                bv.MaxForce = Vector3.new(60000, 60000, 60000)
                bv.Parent = ball
            end
            bv.Velocity = moveDir * CFG.controlSpeed
            ball.AssemblyAngularVelocity = Vector3.zero
        end)
    end
end

local function stepSpin()
    if not CFG.spinEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return end
    State.spinAngle += (State.dt or 0.016) * CFG.spinSpeed * 2.5
    State.hrp.CFrame = CFrame.new(State.hrp.Position) * CFrame.Angles(0, State.spinAngle, 0)
end

local function stepSkillMode()
    if not CFG.skillModeEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return end

    local closest = getClosestBall()
    if closest and not closest.Anchored and (closest.Position - State.hrp.Position).Magnitude < (CFG.reach + 3) then
        State.skillTimer += (State.dt or 0.016) * CFG.skillSpeed
        if State.skillTimer >= 1 then
            State.skillTimer = 0
            State.skillPhase = (State.skillPhase + 1) % 4
        end
        local s = math.sin(State.skillTimer * math.pi) * 2.0
        local offset
        if State.skillPhase == 0 then
            offset = State.hrp.CFrame.LookVector * s
        elseif State.skillPhase == 1 then
            offset = State.hrp.CFrame.RightVector * s
        elseif State.skillPhase == 2 then
            offset = -State.hrp.CFrame.RightVector * s
        else
            offset = -State.hrp.CFrame.LookVector * s
        end
        local goalPos = State.hrp.Position + offset + Vector3.new(0, -1.3, 0)
        closest.CFrame = CFrame.new(closest.Position:Lerp(goalPos, 0.3), closest.Position)
        closest.AssemblyLinearVelocity = Vector3.zero
        closest.AssemblyAngularVelocity = Vector3.zero
    end
end

local function stopRGB()
    if State.rgbConn then
        State.rgbConn:Disconnect()
        State.rgbConn = nil
    end
end

local function startRGB()
    stopRGB()
    if not CFG.rgbEnabled then return end
    State.rgbConn = RunService.RenderStepped:Connect(function()
        if not CFG.rgbEnabled then
            stopRGB()
            return
        end
        State.rgbHue = (State.rgbHue + 0.6) % 360
        local col = Color3.fromHSV(State.rgbHue / 360, 1, 1)
        local char = LocalPlayer.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
                    part.Color = col
                end
            end
        end
    end)
end

local function applyFOV()
    if not Camera then
        Camera = Workspace.CurrentCamera
    end
    if Camera then
        Camera.FieldOfView = CFG.fovEnabled and CFG.fovValue or State.defaultFOV
    end
end

local function updateReachSphere()
    if not CFG.sphereEnabled then
        if State.spherePart and State.spherePart.Parent then
            State.spherePart:Destroy()
        end
        State.spherePart = nil
        return
    end
    if not State.spherePart or not State.spherePart.Parent then
        local p = Instance.new("Part")
        p.Name = "ZUNO_ReachSphere"
        p.Shape = Enum.PartType.Ball
        p.Anchored = true
        p.CanCollide = false
        p.Transparency = 0.82
        p.Material = Enum.Material.ForceField
        p.Color = Color3.fromRGB(56, 189, 248)
        p.Parent = Workspace
        State.spherePart = p
    end
    local diam = CFG.reach * 2
    State.spherePart.Size = Vector3.new(diam, diam, diam)
end

local function ensureTPSAlertGui()
    if State.tpsGui and State.tpsGui.Parent then
        return State.tpsGui
    end
    local frame = Instance.new("Frame")
    frame.Name = "ZUNO_TPSAlert"
    frame.Size = UDim2.new(0, 300, 0, 76)
    frame.Position = UDim2.new(0.5, -150, 0.1, 0)
    frame.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
    frame.BackgroundTransparency = 0.15
    frame.BorderSizePixel = 0
    frame.Visible = false
    frame.Parent = getGuiParent()

    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
    local stroke = Instance.new("UIStroke", frame)
    stroke.Color = Color3.fromRGB(250, 204, 21)
    stroke.Thickness = 2

    local lblTitle = Instance.new("TextLabel")
    lblTitle.Size = UDim2.new(1, -16, 0.5, 0)
    lblTitle.Position = UDim2.new(0, 8, 0, 4)
    lblTitle.BackgroundTransparency = 1
    lblTitle.Text = "TPS PROXIMA!"
    lblTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
    lblTitle.TextSize = 20
    lblTitle.Font = Enum.Font.GothamBold
    lblTitle.Parent = frame

    local lblDist = Instance.new("TextLabel")
    lblDist.Name = "DistLabel"
    lblDist.Size = UDim2.new(1, -16, 0.5, 0)
    lblDist.Position = UDim2.new(0, 8, 0.5, -2)
    lblDist.BackgroundTransparency = 1
    lblDist.Text = "Distancia: 0.0 studs"
    lblDist.TextColor3 = Color3.fromRGB(254, 249, 195)
    lblDist.TextSize = 14
    lblDist.Font = Enum.Font.Gotham
    lblDist.Parent = frame

    State.tpsGui = frame
    return frame
end

local function stepTPSAlert()
    if not CFG.tpsAlertEnabled then
        if State.tpsGui then State.tpsGui.Visible = false end
        State.tpsActive = false
        return
    end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter()
    end
    if not State.hrp then return end

    local tps = getClosestTPS()
    if tps then
        local dist = (tps.Position - State.hrp.Position).Magnitude
        if dist <= CFG.tpsAlertDistance then
            local gui = ensureTPSAlertGui()
            gui.Visible = true
            State.tpsActive = true
            local dLbl = gui:FindFirstChild("DistLabel")
            if dLbl then
                dLbl.Text = string.format("Distancia: %.1f studs", dist)
            end
            gui.BackgroundTransparency = 0.12 + math.sin(tick() * 8) * 0.08
            return
        end
    end
    if State.tpsGui then State.tpsGui.Visible = false end
    State.tpsActive = false
end

local function clearAllESP()
    for ball, obj in pairs(State.esps) do
        pcall(function()
            if obj.bb then obj.bb:Destroy() end
            if obj.hl then obj.hl:Destroy() end
        end)
        State.esps[ball] = nil
    end
end

local function stepESP()
    if not CFG.espEnabled then
        if next(State.esps) then
            clearAllESP()
        end
        return
    end

    local root = State.hrp
    for _, ball in ipairs(State.balls) do
        if CFG.espTrainingOnly and ball.Name ~= "TrainingBall" then
            if State.esps[ball] then
                pcall(function()
                    if State.esps[ball].bb then State.esps[ball].bb:Destroy() end
                    if State.esps[ball].hl then State.esps[ball].hl:Destroy() end
                end)
                State.esps[ball] = nil
            end
        elseif ball and ball.Parent then
            if not State.esps[ball] then
                pcall(function()
                    local bb = Instance.new("BillboardGui")
                    bb.Name = "ZUNO_ESP"
                    bb.Adornee = ball
                    bb.Size = UDim2.new(0, 72, 0, 36)
                    bb.StudsOffset = Vector3.new(0, 2.8, 0)
                    bb.AlwaysOnTop = true
                    bb.Parent = getGuiParent()

                    local nameLbl = Instance.new("TextLabel")
                    nameLbl.Size = UDim2.new(1, 0, 0.5, 0)
                    nameLbl.BackgroundTransparency = 1
                    nameLbl.Text = ball.Name
                    nameLbl.TextColor3 = (ball.Name == "TPS") and Color3.fromRGB(248, 113, 113) or Color3.fromRGB(74, 222, 128)
                    nameLbl.TextStrokeTransparency = 0.3
                    nameLbl.TextScaled = true
                    nameLbl.Font = Enum.Font.GothamBold
                    nameLbl.Parent = bb

                    local distLbl = Instance.new("TextLabel")
                    distLbl.Name = "Dist"
                    distLbl.Size = UDim2.new(1, 0, 0.5, 0)
                    distLbl.Position = UDim2.new(0, 0, 0.5, 0)
                    distLbl.BackgroundTransparency = 1
                    distLbl.Text = "0m"
                    distLbl.TextColor3 = Color3.fromRGB(250, 204, 21)
                    distLbl.TextStrokeTransparency = 0.3
                    distLbl.TextScaled = true
                    distLbl.Font = Enum.Font.Gotham
                    distLbl.Parent = bb

                    local hl = Instance.new("Highlight")
                    hl.Adornee = ball
                    hl.FillColor = (ball.Name == "TPS") and Color3.fromRGB(239, 68, 68) or Color3.fromRGB(34, 197, 94)
                    hl.FillTransparency = 0.55
                    hl.OutlineColor = Color3.fromRGB(250, 204, 21)
                    hl.Parent = getGuiParent()

                    State.esps[ball] = {bb = bb, distLbl = distLbl, hl = hl}
                end)
            end

            if root and State.esps[ball] and State.esps[ball].distLbl then
                pcall(function()
                    local m = math.floor((ball.Position - root.Position).Magnitude)
                    State.esps[ball].distLbl.Text = tostring(m) .. "m"
                end)
            end
        end
    end

    for ball, obj in pairs(State.esps) do
        if not ball or not ball.Parent then
            pcall(function()
                if obj.bb then obj.bb:Destroy() end
                if obj.hl then obj.hl:Destroy() end
            end)
            State.esps[ball] = nil
        end
    end
end

local function spectatePlayer(targetPlr)
    if not targetPlr or targetPlr == LocalPlayer then return end
    local tChar = targetPlr.Character
    local tHum = tChar and tChar:FindFirstChildOfClass("Humanoid")
    local tHead = tChar and tChar:FindFirstChild("Head")
    if not tHum or not tHead then return end

    State.spectateEnabled = true
    State.spectateTarget = targetPlr
    State.savedCameraCFrame = Camera and Camera.CFrame
    if Camera then
        Camera.CameraSubject = tHum
        Camera.CameraType = Enum.CameraType.Custom
    end
end

local function stopSpectate()
    State.spectateEnabled = false
    State.spectateTarget = nil
    if Camera then
        Camera.CameraSubject = State.humanoid
        Camera.CameraType = Enum.CameraType.Custom
        if State.savedCameraCFrame then
            Camera.CFrame = State.savedCameraCFrame
        end
    end
end

-- ============================================================================
-- 7. INTERFACE CORRIGIDA (SEM BUG DE SCROLL, ALTURA FIXA, PAGINA GOLEIROS)
-- ============================================================================
local function buildInterface()
    local parentGui = getGuiParent()
    local existingMain = parentGui:FindFirstChild("ZUNO_HUB_V33_GUI")
    if existingMain then existingMain:Destroy() end
    local existingFloat = parentGui:FindFirstChild("ZUNO_HUB_V33_FLOAT")
    if existingFloat then existingFloat:Destroy() end

    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "ZUNO_HUB_V33_GUI"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    pcall(function() screenGui.Parent = parentGui end)

    local C_BG = Color3.fromRGB(16, 19, 27)
    local C_SIDE = Color3.fromRGB(22, 26, 36)
    local C_CARD = Color3.fromRGB(30, 35, 48)
    local C_ACCENT = Color3.fromRGB(56, 189, 248)
    local C_ON = Color3.fromRGB(34, 197, 94)
    local C_OFF = Color3.fromRGB(71, 85, 105)
    local C_TEXT = Color3.fromRGB(248, 250, 252)
    local C_MUTED = Color3.fromRGB(148, 163, 184)

    local mainFrame = Instance.new("Frame")
    mainFrame.Name = "MainFrame"
    mainFrame.Size = UDim2.new(0, 560, 0, 420)
    mainFrame.Position = UDim2.new(0.5, -280, 0.5, -210)
    mainFrame.BackgroundColor3 = C_BG
    mainFrame.BorderSizePixel = 0
    mainFrame.Active = true
    mainFrame.Draggable = true
    mainFrame.Visible = true
    mainFrame.Parent = screenGui
    Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 10)

    -- Barra superior fixa
    local topBar = Instance.new("Frame")
    topBar.Size = UDim2.new(1, 0, 0, 44)
    topBar.Position = UDim2.new(0, 0, 0, 0)
    topBar.BackgroundColor3 = C_SIDE
    topBar.BorderSizePixel = 0
    topBar.Parent = mainFrame
    Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 10)

    local titleLbl = Instance.new("TextLabel")
    titleLbl.Size = UDim2.new(0.7, 0, 1, 0)
    titleLbl.Position = UDim2.new(0, 14, 0, 0)
    titleLbl.BackgroundTransparency = 1
    titleLbl.Text = "ZUNO HUB V3.3"
    titleLbl.TextColor3 = C_TEXT
    titleLbl.TextSize = 15
    titleLbl.Font = Enum.Font.GothamBold
    titleLbl.TextXAlignment = Enum.TextXAlignment.Left
    titleLbl.Parent = topBar

    local minBtn = Instance.new("TextButton")
    minBtn.Size = UDim2.new(0, 28, 0, 28)
    minBtn.Position = UDim2.new(1, -68, 0.5, -14)
    minBtn.BackgroundColor3 = C_CARD
    minBtn.Text = "-"
    minBtn.TextColor3 = C_TEXT
    minBtn.Font = Enum.Font.GothamBold
    minBtn.TextSize = 14
    minBtn.Parent = topBar
    Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 28, 0, 28)
    closeBtn.Position = UDim2.new(1, -34, 0.5, -14)
    closeBtn.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
    closeBtn.Text = "X"
    closeBtn.TextColor3 = C_TEXT
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.TextSize = 13
    closeBtn.Parent = topBar
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

    minBtn.MouseButton1Click:Connect(function() mainFrame.Visible = false end)
    closeBtn.MouseButton1Click:Connect(function() mainFrame.Visible = false end)

    -- Menu lateral fixo
    local sidebar = Instance.new("Frame")
    sidebar.Size = UDim2.new(0, 145, 1, -44)
    sidebar.Position = UDim2.new(0, 0, 0, 44)
    sidebar.BackgroundColor3 = C_SIDE
    sidebar.BorderSizePixel = 0
    sidebar.Parent = mainFrame

    local contentHost = Instance.new("Frame")
    contentHost.Size = UDim2.new(1, -145, 1, -44)
    contentHost.Position = UDim2.new(0, 145, 0, 44)
    contentHost.BackgroundTransparency = 1
    contentHost.Parent = mainFrame

    local pages = {}
    local function createPage(pageName)
        local idx = #pages
        local navBtn = Instance.new("TextButton")
        navBtn.Size = UDim2.new(1, -12, 0, 34)
        navBtn.Position = UDim2.new(0, 6, 0, 8 + idx * 40)
        navBtn.BackgroundColor3 = C_CARD
        navBtn.Text = pageName
        navBtn.TextColor3 = C_MUTED
        navBtn.Font = Enum.Font.GothamBold
        navBtn.TextSize = 12
        navBtn.Parent = sidebar
        Instance.new("UICorner", navBtn).CornerRadius = UDim.new(0, 6)

        local scroll = Instance.new("ScrollingFrame")
        scroll.Name = "Page_" .. pageName
        scroll.Size = UDim2.new(1, -12, 1, -12)
        scroll.Position = UDim2.new(0, 6, 0, 6)
        scroll.BackgroundTransparency = 1
        scroll.BorderSizePixel = 0
        scroll.ScrollBarThickness = 5
        scroll.CanvasSize = UDim2.new(0, 0, 0, 600)
        scroll.Visible = false
        scroll.Parent = contentHost

        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 7)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = scroll

        layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
            scroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 14)
        end)

        navBtn.MouseButton1Click:Connect(function()
            for _, p in ipairs(pages) do
                p.scroll.Visible = false
                p.btn.BackgroundColor3 = C_CARD
                p.btn.TextColor3 = C_MUTED
            end
            scroll.Visible = true
            navBtn.BackgroundColor3 = C_ACCENT
            navBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
        end)

        local item = {btn = navBtn, scroll = scroll}
        table.insert(pages, item)

        if idx == 0 then
            scroll.Visible = true
            navBtn.BackgroundColor3 = C_ACCENT
            navBtn.TextColor3 = Color3.fromRGB(15, 23, 42)
        end

        return scroll
    end

    local function addToggle(parent, labelText, initialVal, onChanged)
        local current = initialVal and true or false
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -8, 0, 34)
        row.BackgroundColor3 = C_CARD
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -84, 1, 0)
        lbl.Position = UDim2.new(0, 10, 0, 0)
        lbl.BackgroundTransparency = 1
        lbl.Text = labelText
        lbl.TextColor3 = C_TEXT
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 12
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Parent = row

        local sw = Instance.new("TextButton")
        sw.Size = UDim2.new(0, 66, 0, 22)
        sw.Position = UDim2.new(1, -74, 0.5, -11)
        sw.BackgroundColor3 = current and C_ON or C_OFF
        sw.Text = current and "ON" or "OFF"
        sw.TextColor3 = C_TEXT
        sw.Font = Enum.Font.GothamBold
        sw.TextSize = 11
        sw.Parent = row
        Instance.new("UICorner", sw).CornerRadius = UDim.new(0, 5)

        local function paint()
            sw.BackgroundColor3 = current and C_ON or C_OFF
            sw.Text = current and "ON" or "OFF"
        end

        local function setVal(newVal, silent)
            current = newVal and true or false
            paint()
            if not silent and onChanged then
                onChanged(current)
            end
        end

        sw.MouseButton1Click:Connect(function()
            setVal(not current, false)
        end)

        return {Set = setVal, Get = function() return current end}
    end

    local function addSlider(parent, labelText, minV, maxV, startV, suffix, onChanged)
        local val = math.clamp(startV, minV, maxV)
        local box = Instance.new("Frame")
        box.Size = UDim2.new(1, -8, 0, 42)
        box.BackgroundColor3 = C_CARD
        box.BorderSizePixel = 0
        box.Parent = parent
        Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)

        local title = Instance.new("TextLabel")
        title.Size = UDim2.new(1, -16, 0, 17)
        title.Position = UDim2.new(0, 10, 0, 3)
        title.BackgroundTransparency = 1
        title.TextColor3 = C_TEXT
        title.Font = Enum.Font.Gotham
        title.TextSize = 12
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.Parent = box

        local track = Instance.new("Frame")
        track.Size = UDim2.new(1, -20, 0, 7)
        track.Position = UDim2.new(0, 10, 0, 26)
        track.BackgroundColor3 = C_OFF
        track.BorderSizePixel = 0
        track.Parent = box
        Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

        local fill = Instance.new("Frame")
        fill.Size = UDim2.new(math.clamp((val - minV) / math.max(maxV - minV, 1e-5), 0, 1), 0, 1, 0)
        fill.BackgroundColor3 = C_ACCENT
        fill.BorderSizePixel = 0
        fill.Parent = track
        Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

        local function renderTxt()
            title.Text = string.format("%s: %.0f %s", labelText, val, suffix or "")
        end
        renderTxt()

        local dragging = false
        local function applyDrag(inp)
            local ratio = math.clamp((inp.Position.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
            val = math.floor(minV + (maxV - minV) * ratio + 0.5)
            fill.Size = UDim2.new((val - minV) / math.max(maxV - minV, 1e-5), 0, 1, 0)
            renderTxt()
            if onChanged then onChanged(val) end
        end

        track.InputBegan:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                applyDrag(inp)
            end
        end)
        UserInputService.InputEnded:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        UserInputService.InputChanged:Connect(function(inp)
            if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
                applyDrag(inp)
            end
        end)

        return {
            Set = function(newVal, silent)
                val = math.clamp(newVal, minV, maxV)
                fill.Size = UDim2.new((val - minV) / math.max(maxV - minV, 1e-5), 0, 1, 0)
                renderTxt()
                if not silent and onChanged then onChanged(val) end
            end
        }
    end

    local function addButton(parent, btnText, onClick)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(1, -8, 0, 34)
        b.BackgroundColor3 = Color3.fromRGB(37, 45, 62)
        b.Text = btnText
        b.TextColor3 = C_TEXT
        b.Font = Enum.Font.GothamBold
        b.TextSize = 12
        b.Parent = parent
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
        b.MouseButton1Click:Connect(onClick)
        return b
    end

    local pageHitbox = createPage("Hitbox")
    local pageBall = createPage("Bola & Chute")
    local pageGK = createPage("Goleiros")
    local pageVisual = createPage("Visual & TPS")
    local pageSpec = createPage("Espectar")

    -- Pagina 1: Hitbox (BF e Reach limpos, sem alterar Size e sem mexer em Humanoid)
    local tBf = addToggle(pageHitbox, "BF Alcance (Pes)", CFG.bfEnabled, function(v)
        CFG.bfEnabled = v
        if v then scanBalls(true) end
    end)
    local tHead = addToggle(pageHitbox, "Head Alcance (Cabeca)", CFG.headEnabled, function(v)
        CFG.headEnabled = v
        if v then scanBalls(true) end
    end)
    local tTouch = addToggle(pageHitbox, "Reach (Alcance Limpo)", CFG.touchEnabled, function(v)
        CFG.touchEnabled = v
        if v then scanBalls(true) end
    end)
    local sBfReach = addSlider(pageHitbox, "Alcance BF", 2, 40, CFG.bfReach, "studs", function(v)
        CFG.bfReach = v
    end)
    local sHeadReach = addSlider(pageHitbox, "Alcance Head", 2, 40, CFG.headReach, "studs", function(v)
        CFG.headReach = v
    end)
    local sReach = addSlider(pageHitbox, "Alcance Reach", 1, 40, CFG.reach, "studs", function(v)
        CFG.reach = v
        updateReachSphere()
    end)

    -- Pagina 2: Bola & Chute (Auto Seguir estavel)
    local tAutoBall = addToggle(pageBall, "AutoBall (Magnetismo)", CFG.autoBallEnabled, function(v)
        CFG.autoBallEnabled = v
        if v then scanBalls(true) else clearBallForces("CLB_Mag") end
    end)
    local sMag = addSlider(pageBall, "Forca AutoBall", 10, 160, CFG.magneticStrength, "pwr", function(v)
        CFG.magneticStrength = v
    end)
    local tKick = addToggle(pageBall, "Super Chute", CFG.kickEnabled, function(v)
        CFG.kickEnabled = v
    end)
    local sKick = addSlider(pageBall, "Forca do Chute", 1, 10, CFG.kickPower, "lvl", function(v)
        CFG.kickPower = v
    end)
    local tFollow = addToggle(pageBall, "Auto Seguir Bola", CFG.autoFollowEnabled, function(v)
        setAutoFollow(v)
    end)
    State.uiReferences.followToggle = tFollow

    local sFollowStop = addSlider(pageBall, "Distancia Parada Seguir", 2, 12, CFG.followStopDist, "studs", function(v)
        CFG.followStopDist = v
    end)

    local tTpBall = addToggle(pageBall, "TP Bola Automatico", CFG.tpBallEnabled, function(v)
        CFG.tpBallEnabled = v
    end)
    local tCtrlBall = addToggle(pageBall, "Controlar Bola (WASD/E/Q)", CFG.controlBallEnabled, function(v)
        CFG.controlBallEnabled = v
        if v then
            State.controlTargetBall = getClosestBall()
        else
            clearBallForces("CLB_Ctrl")
            State.controlTargetBall = nil
        end
    end)
    addButton(pageBall, "Teleportar para Bola Agora", function()
        teleportToClosestBall()
    end)

    -- Pagina 3: Goleiros
    local tAutoCatch = addToggle(pageGK, "AutoCatch", CFG.autoCatchEnabled, function(v)
        CFG.autoCatchEnabled = v
        if v then scanBalls(true) else clearBallForces("ZUNO_Catch") end
    end)
    local sCatchReach = addSlider(pageGK, "Alcance AutoCatch", 4, 50, CFG.catchReach, "studs", function(v)
        CFG.catchReach = v
    end)
    local sCatchPower = addSlider(pageGK, "Forca AutoCatch", 1, 10, CFG.catchPower, "lvl", function(v)
        CFG.catchPower = v
    end)
    local tAutoDive = addToggle(pageGK, "AutoDive", CFG.autoDiveEnabled, function(v)
        CFG.autoDiveEnabled = v
        if v then scanBalls(true) end
    end)
    local sDiveReach = addSlider(pageGK, "Alcance AutoDive", 6, 55, CFG.diveReach, "studs", function(v)
        CFG.diveReach = v
    end)
    local sDiveSpeed = addSlider(pageGK, "Velocidade AutoDive", 20, 95, CFG.diveSpeed, "spd", function(v)
        CFG.diveSpeed = v
    end)
    local sDiveUp = addSlider(pageGK, "Impulso Vertical Dive", 4, 35, CFG.diveUpForce, "up", function(v)
        CFG.diveUpForce = v
    end)

    -- Pagina 4: Visual & TPS
    addToggle(pageVisual, "Mostrar Esfera Reach", CFG.sphereEnabled, function(v)
        CFG.sphereEnabled = v
        updateReachSphere()
    end)
    addToggle(pageVisual, "ESP de Bolas", CFG.espEnabled, function(v)
        CFG.espEnabled = v
        if v then scanBalls(true) else clearAllESP() end
    end)
    addToggle(pageVisual, "ESP Apenas Treino", CFG.espTrainingOnly, function(v)
        CFG.espTrainingOnly = v
    end)
    addToggle(pageVisual, "Alerta TPS", CFG.tpsAlertEnabled, function(v)
        CFG.tpsAlertEnabled = v
        if not v and State.tpsGui then State.tpsGui.Visible = false end
    end)
    addToggle(pageVisual, "Spin Mode", CFG.spinEnabled, function(v)
        CFG.spinEnabled = v
        State.spinAngle = 0
    end)
    addSlider(pageVisual, "Velocidade Spin", 1, 10, CFG.spinSpeed, "x", function(v)
        CFG.spinSpeed = v
    end)
    addToggle(pageVisual, "Skill Mode", CFG.skillModeEnabled, function(v)
        CFG.skillModeEnabled = v
        State.skillPhase = 0
        State.skillTimer = 0
    end)
    addSlider(pageVisual, "Velocidade Skill", 1, 10, CFG.skillSpeed, "x", function(v)
        CFG.skillSpeed = v
    end)
    addToggle(pageVisual, "RGB Player", CFG.rgbEnabled, function(v)
        CFG.rgbEnabled = v
        if v then startRGB() else stopRGB() end
    end)
    addToggle(pageVisual, "FOV Customizado", CFG.fovEnabled, function(v)
        CFG.fovEnabled = v
        applyFOV()
    end)
    addSlider(pageVisual, "Valor FOV", 40, 120, CFG.fovValue, "deg", function(v)
        CFG.fovValue = v
        if CFG.fovEnabled then applyFOV() end
    end)
    addToggle(pageVisual, "Botao Flutuante Seguir", CFG.showFloatingBallBtn, function(v)
        CFG.showFloatingBallBtn = v
        if State.uiReferences.floatBtn then
            State.uiReferences.floatBtn.Visible = v
        end
    end)
    addButton(pageVisual, "Resetar Configuracoes", function()
        for k, v in pairs(DEFAULT_CFG) do
            CFG[k] = v
        end
        clearBallForces(nil)
        stopRGB()
        applyFOV()
        updateReachSphere()
        updateFloatFollowButton()
        tBf:Set(CFG.bfEnabled, true)
        tHead:Set(CFG.headEnabled, true)
        tTouch:Set(CFG.touchEnabled, true)
        sBfReach:Set(CFG.bfReach, true)
        sHeadReach:Set(CFG.headReach, true)
        sReach:Set(CFG.reach, true)
        tAutoBall:Set(CFG.autoBallEnabled, true)
        sMag:Set(CFG.magneticStrength, true)
        tKick:Set(CFG.kickEnabled, true)
        sKick:Set(CFG.kickPower, true)
        tFollow:Set(CFG.autoFollowEnabled, true)
        sFollowStop:Set(CFG.followStopDist, true)
        tTpBall:Set(CFG.tpBallEnabled, true)
        tCtrlBall:Set(CFG.controlBallEnabled, true)
        tAutoCatch:Set(CFG.autoCatchEnabled, true)
        sCatchReach:Set(CFG.catchReach, true)
        sCatchPower:Set(CFG.catchPower, true)
        tAutoDive:Set(CFG.autoDiveEnabled, true)
        sDiveReach:Set(CFG.diveReach, true)
        sDiveSpeed:Set(CFG.diveSpeed, true)
        sDiveUp:Set(CFG.diveUpForce, true)
        notify("ZUNO HUB", "Configuracoes resetadas.", 2)
    end)

    -- Pagina 5: Espectar
    local specBox = Instance.new("Frame")
    specBox.Size = UDim2.new(1, -8, 0, 180)
    specBox.BackgroundColor3 = C_CARD
    specBox.BorderSizePixel = 0
    specBox.Parent = pageSpec
    Instance.new("UICorner", specBox).CornerRadius = UDim.new(0, 6)

    local specScroll = Instance.new("ScrollingFrame")
    specScroll.Size = UDim2.new(1, -8, 1, -8)
    specScroll.Position = UDim2.new(0, 4, 0, 4)
    specScroll.BackgroundTransparency = 1
    specScroll.ScrollBarThickness = 4
    specScroll.CanvasSize = UDim2.new(0, 0, 0, 300)
    specScroll.Parent = specBox

    local specLayout = Instance.new("UIListLayout")
    specLayout.Padding = UDim.new(0, 4)
    specLayout.Parent = specScroll

    specLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        specScroll.CanvasSize = UDim2.new(0, 0, 0, specLayout.AbsoluteContentSize.Y + 8)
    end)

    local function rebuildPlayerList()
        for _, ch in ipairs(specScroll:GetChildren()) do
            if ch:IsA("TextButton") then ch:Destroy() end
        end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                local pBtn = Instance.new("TextButton")
                pBtn.Size = UDim2.new(1, -6, 0, 28)
                pBtn.BackgroundColor3 = C_SIDE
                pBtn.Text = plr.Name
                pBtn.TextColor3 = C_TEXT
                pBtn.Font = Enum.Font.Gotham
                pBtn.TextSize = 12
                pBtn.Parent = specScroll
                Instance.new("UICorner", pBtn).CornerRadius = UDim.new(0, 5)
                pBtn.MouseButton1Click:Connect(function()
                    spectatePlayer(plr)
                end)
            end
        end
    end

    addButton(pageSpec, "Atualizar Jogadores", rebuildPlayerList)
    addButton(pageSpec, "Parar de Espectar", stopSpectate)
    rebuildPlayerList()

    -- Bolha de abrir/fechar
    local bubble = Instance.new("TextButton")
    bubble.Name = "ZUNO_Bubble"
    bubble.Size = UDim2.new(0, 48, 0, 48)
    bubble.Position = UDim2.new(0.04, 0, 0.22, 0)
    bubble.BackgroundColor3 = C_SIDE
    bubble.Text = "ZUNO\nV3.3"
    bubble.TextColor3 = C_TEXT
    bubble.Font = Enum.Font.GothamBold
    bubble.TextSize = 11
    bubble.Parent = screenGui
    Instance.new("UICorner", bubble).CornerRadius = UDim.new(1, 0)

    local draggingB, dragStartB, startPosB, downTimeB = false, nil, nil, 0
    bubble.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            draggingB = true
            dragStartB = inp.Position
            startPosB = bubble.Position
            downTimeB = tick()
        end
    end)
    bubble.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            if draggingB and (tick() - downTimeB < 0.25) then
                mainFrame.Visible = not mainFrame.Visible
            end
            draggingB = false
        end
    end)
    UserInputService.InputChanged:Connect(function(inp)
        if draggingB and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
            local delta = inp.Position - dragStartB
            bubble.Position = UDim2.new(startPosB.X.Scale, startPosB.X.Offset + delta.X, startPosB.Y.Scale, startPosB.Y.Offset + delta.Y)
        end
    end)

    -- Botao flutuante SEGUIR
    local floatGui = Instance.new("ScreenGui")
    floatGui.Name = "ZUNO_HUB_V33_FLOAT"
    floatGui.ResetOnSpawn = false
    pcall(function() floatGui.Parent = parentGui end)

    local floatBtn = Instance.new("TextButton")
    floatBtn.Name = "FollowFloat"
    floatBtn.Size = UDim2.new(0, 144, 0, 38)
    floatBtn.Position = UDim2.new(0.84, 0, 0.22, 0)
    floatBtn.BackgroundColor3 = C_SIDE
    floatBtn.Text = "SEGUIR: OFF"
    floatBtn.TextColor3 = Color3.fromRGB(248, 113, 113)
    floatBtn.TextScaled = true
    floatBtn.Font = Enum.Font.GothamBold
    floatBtn.Visible = CFG.showFloatingBallBtn
    floatBtn.Parent = floatGui
    Instance.new("UICorner", floatBtn).CornerRadius = UDim.new(0, 8)
    local fStroke = Instance.new("UIStroke", floatBtn)
    fStroke.Color = Color3.fromRGB(248, 113, 113)
    fStroke.Thickness = 1.5

    State.uiReferences.floatBtn = floatBtn
    State.uiReferences.floatStroke = fStroke
    updateFloatFollowButton()

    local draggingF, dragStartF, startPosF, movedF = false, nil, nil, false
    floatBtn.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            draggingF = true
            movedF = false
            dragStartF = inp.Position
            startPosF = floatBtn.Position
        end
    end)
    floatBtn.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            if draggingF and not movedF then
                setAutoFollow(not CFG.autoFollowEnabled)
            end
            draggingF = false
        end
    end)
    UserInputService.InputChanged:Connect(function(inp)
        if draggingF and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
            local delta = inp.Position - dragStartF
            if delta.Magnitude > 5 then movedF = true end
            floatBtn.Position = UDim2.new(startPosF.X.Scale, startPosF.X.Offset + delta.X, startPosF.Y.Scale, startPosF.Y.Offset + delta.Y)
        end
    end)

    UserInputService.InputBegan:Connect(function(inp, gpe)
        if gpe then return end
        if inp.KeyCode == CFG.keyToggleGui then
            mainFrame.Visible = not mainFrame.Visible
        elseif inp.KeyCode == CFG.keyToggleFollow then
            setAutoFollow(not CFG.autoFollowEnabled)
        end
    end)
end

-- ============================================================================
-- 8. INICIALIZACAO E LOOPS
-- ============================================================================
refreshCharacter()
buildInterface()
updateReachSphere()
scanBalls(true)

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.4)
    refreshCharacter()
    if CFG.rgbEnabled then
        startRGB()
    end
end)

RunService.RenderStepped:Connect(function(delta)
    State.dt = delta or 0.016

    pcall(function()
        if State.spectateEnabled and State.spectateTarget then
            local tHead = State.spectateTarget.Character and State.spectateTarget.Character:FindFirstChild("Head")
            if not tHead then
                stopSpectate()
            elseif Camera then
                local goalCF = CFrame.new(tHead.Position + Vector3.new(0, 3, 5), tHead.Position)
                Camera.CFrame = Camera.CFrame:Lerp(goalCF, 0.12)
            end
        end

        stepAutoFollow()
        stepAutoDive()
        stepAutoCatch()
        stepAutoBall()
        stepControlBall()
        stepTPBall()
        stepReachTouch()
        stepBigfoot()
        stepHead()
        stepSpin()
        stepSkillMode()
        stepTPSAlert()
        stepESP()

        if State.spherePart and State.spherePart.Parent and State.hrp then
            State.spherePart.Position = State.hrp.Position
        end
    end)
end)

task.spawn(function()
    while true do
        task.wait(CFG.scanCooldown)
        pcall(function()
            scanBalls(false)
            if not CFG.autoBallEnabled then
                clearBallForces("CLB_Mag")
            end
            if not CFG.autoCatchEnabled then
                clearBallForces("ZUNO_Catch")
            end
        end)
    end
end)

notify("ZUNO HUB V3.3", "UI corrigida, BF/Reach limpos e Auto Seguir estavel.", 3)
