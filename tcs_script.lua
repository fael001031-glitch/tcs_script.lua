--[[
    ZUNO HUB - V3.1 PRO (Com AutoCatch e AutoDive)
    Inclui: BF (Bigfoot), Head, Reach, AutoBall, Super Chute, AutoCatch, AutoDive, ESP, TPS Alert e GUI
]]

-- ============================================================================
-- 1. SERVIÇOS E REFERÊNCIAS GLOBAIS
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

local function safeNotify(titleText, bodyText, durationSec)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = tostring(titleText or "ZUNO HUB"),
            Text = tostring(bodyText or ""),
            Duration = durationSec or 3
        })
    end)
end

-- ============================================================================
-- 2. CONFIGURAÇÕES CENTRAIS (CFG)
-- ============================================================================
local CFG = {
    -- Alcances e Hitboxes
    reach = 16,
    bfReach = 14,
    headReach = 13,
    bfScale = 6.5,
    headScale = 6.0,
    bfHeight = 2.2,
    bfEnabled = false,
    headEnabled = false,
    touchEnabled = false,
    sphereEnabled = false,

    -- Chute, Física, AutoCatch e AutoDive
    kickEnabled = false,
    kickPower = 6,
    superKickMult = 1.45,
    autoBallEnabled = false,
    magneticStrength = 75,
    autoCatchEnabled = false,
    catchReach = 18,
    catchPower = 7,
    autoDiveEnabled = false,
    diveReach = 22,
    diveSpeed = 62,
    diveUpForce = 24,
    autoFollowEnabled = false,
    tpBallEnabled = false,
    controlBallEnabled = false,
    controlSpeed = 55,
    trainingMode = false,

    -- Visuais e Alertas
    espEnabled = false,
    espTrainingOnly = false,
    tpsAlertEnabled = false,
    tpsAlertDistance = 4.5,
    fovEnabled = false,
    fovValue = 70,
    rgbEnabled = false,
    spinEnabled = false,
    spinSpeed = 4,
    skillModeEnabled = false,
    skillSpeed = 5,
    showFloatingBallBtn = true,

    -- Performance e Varredura
    scanCooldown = 0.20,
    kickCooldown = 0.22,
    stepCooldown = 0.045,
    catchCooldown = 0.14,
    diveCooldown = 0.45,
    keyToggleGui = Enum.KeyCode.RightControl,
    keyToggleFollow = Enum.KeyCode.RightBracket
}

local DEFAULT_CFG = {}
for k, v in pairs(CFG) do
    DEFAULT_CFG[k] = v
end

-- ============================================================================
-- 3. ESTADO INTERNO E TABELAS DE CONTROLE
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
    lastCatch = 0,
    lastDive = 0,
    dt = 0.016,
    spherePart = nil,
    esps = {},
    originalPartData = {}, -- [BasePart] = {Size, CanCollide, Massless, Transparency}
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
    TPS = true,
    ESA = true,
    MRS = true,
    PRS = true,
    MPS = true,
    SSS = true,
    AIFA = true,
    RBZ = true,
    Ball = true,
    Football = true,
    SoccerBall = true,
    Hitbox = true,
    BallHitbox = true
}

local BALL_PARENT_NAMES = {
    Ball = true,
    Football = true,
    SoccerBall = true,
    TPS = true,
    TrainingBall = true
}

-- ============================================================================
-- 4. GERENCIAMENTO DE PERSONAGEM E RESTAURAÇÃO DE PARTES
-- ============================================================================
local function capturePartSnapshot(part)
    if not part or not part:IsA("BasePart") then return end
    if not State.originalPartData[part] then
        State.originalPartData[part] = {
            Size = part.Size,
            CanCollide = part.CanCollide,
            Massless = part.Massless,
            Transparency = part.Transparency
        }
    end
end

local function restorePartsMatching(filterFn)
    for part, snap in pairs(State.originalPartData) do
        local shouldRestore = (filterFn == nil) or filterFn(part)
        if shouldRestore then
            pcall(function()
                if part and part.Parent and snap then
                    part.Size = snap.Size
                    part.CanCollide = snap.CanCollide
                    part.Massless = snap.Massless
                    part.Transparency = snap.Transparency
                end
            end)
            State.originalPartData[part] = nil
        end
    end
end

local function applyBigfootHitbox()
    local char = State.character
    if not char or not char.Parent then return end

    if not CFG.bfEnabled then
        restorePartsMatching(function(part)
            return FOOT_PARTS[part.Name] == true
        end)
        return
    end

    local widthScale = math.clamp(CFG.bfScale, 2, 16)
    local heightScale = math.clamp(CFG.bfHeight, 1.2, 8)

    for _, child in ipairs(char:GetChildren()) do
        if child:IsA("BasePart") and FOOT_PARTS[child.Name] then
            capturePartSnapshot(child)
            local baseSnap = State.originalPartData[child]
            local ySize = baseSnap and math.max(baseSnap.Size.Y, heightScale * 0.65) or heightScale
            pcall(function()
                child.Massless = true
                child.CanCollide = false
                child.Size = Vector3.new(widthScale, ySize, widthScale)
            end)
        end
    end
end

local function applyHeadHitbox()
    local char = State.character
    if not char or not char.Parent then return end

    if not CFG.headEnabled then
        restorePartsMatching(function(part)
            return part.Name == "Head"
        end)
        return
    end

    local head = char:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        capturePartSnapshot(head)
        local scale = math.clamp(CFG.headScale, 2, 16)
        pcall(function()
            head.Massless = true
            head.CanCollide = false
            head.Size = Vector3.new(scale, scale, scale)
        end)
    end
end

local function refreshCharacter(clearOldSnapshots)
    if clearOldSnapshots then
        restorePartsMatching(nil)
    end
    local char = LocalPlayer.Character
    State.character = char
    if char then
        State.humanoid = char:FindFirstChildOfClass("Humanoid")
        State.hrp = char:FindFirstChild("HumanoidRootPart")
        if CFG.bfEnabled then
            applyBigfootHitbox()
        end
        if CFG.headEnabled then
            applyHeadHitbox()
        end
    else
        State.humanoid = nil
        State.hrp = nil
    end
end

-- ============================================================================
-- 5. DETECÇÃO DE BOLAS, TPS E PARTES DO CORPO
-- ============================================================================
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
        refreshCharacter(false)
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
        refreshCharacter(false)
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
-- 6. FÍSICA DA BOLA, SUPER CHUTE, BF, HEAD, AUTOCATCH E AUTODIVE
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
        if sethiddenproperty then
            pcall(function()
                sethiddenproperty(ball, "NetworkOwnershipRule", Enum.NetworkOwnership.Manual)
            end)
        end
        if setnetworkowner then
            pcall(function()
                setnetworkowner(ball, LocalPlayer)
            end)
        end

        local oldMag = ball:FindFirstChild("CLB_Mag")
        if oldMag then
            oldMag:Destroy()
        end

        local bv = ball:FindFirstChild("ZUNO_Force")
        if not bv then
            bv = Instance.new("BodyVelocity")
            bv.Name = "ZUNO_Force"
            bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
            bv.P = 1500
            bv.Parent = ball
        end
        bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        bv.Velocity = vel
        ball.AssemblyLinearVelocity = vel

        task.delay(duration or 0.14, function()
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
        refreshCharacter(false)
    end
    if not State.hrp or not ball or not ball.Parent or ball.Anchored then return false end

    local toBall = ball.Position - State.hrp.Position
    local dist = toBall.Magnitude
    if dist > (maxDist or (CFG.reach + 4)) then
        return false
    end

    local aimDir = getMoveDirection()
    local dirNorm = dist > 0.01 and toBall.Unit or aimDir

    if dirNorm:Dot(aimDir) > -0.35 or (State.humanoid and State.humanoid.MoveDirection.Magnitude <= 0.05) then
        State.lastKick = now
        local mult = (CFG.kickPower / 10) * CFG.superKickMult
        local horizSpeed = math.clamp(42 + (CFG.kickPower * 16) * mult, 40, 210)
        local upSpeed = math.clamp(7 + (CFG.kickPower * 3.8) * mult, 7, 58)

        local blend = Vector3.new(
            aimDir.X * 0.72 + dirNorm.X * 0.28,
            0,
            aimDir.Z * 0.72 + dirNorm.Z * 0.28
        )
        if blend.Magnitude < 0.01 then
            blend = Vector3.new(State.hrp.CFrame.LookVector.X, 0, State.hrp.CFrame.LookVector.Z)
        end
        if blend.Magnitude < 0.01 then
            blend = Vector3.new(0, 0, -1)
        end
        blend = blend.Unit

        local kickVel = Vector3.new(blend.X * horizSpeed, upSpeed, blend.Z * horizSpeed)
        pushBallVelocity(ball, kickVel, 0.18)
        return true
    end
    return false
end

local function stepAutoCatch()
    if not CFG.autoCatchEnabled then return end
    local now = tick()
    if now - State.lastCatch < CFG.catchCooldown then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter(false)
    end
    if not State.hrp then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    local parts = getCharacterParts()
    local catchCenter = State.hrp.Position + (State.hrp.CFrame.LookVector * 1.4)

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

                local toAnchor = catchCenter - ball.Position
                local pullSpeed = math.clamp(18 + (CFG.catchPower * 7.5), 20, 120)
                local pullVel = (toAnchor.Magnitude > 0.05)
                    and (toAnchor.Unit * pullSpeed + Vector3.new(0, 2.5, 0))
                    or Vector3.new(0, 2, 0)

                pcall(function()
                    local bv = ball:FindFirstChild("ZUNO_Catch")
                    if not bv then
                        bv = Instance.new("BodyVelocity")
                        bv.Name = "ZUNO_Catch"
                        bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
                        bv.P = 1600
                        bv.Parent = ball
                    end
                    bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
                    bv.Velocity = pullVel
                    ball.AssemblyLinearVelocity = ball.AssemblyLinearVelocity:Lerp(pullVel, 0.55)
                    ball.AssemblyAngularVelocity = Vector3.zero

                    task.delay(0.14, function()
                        pcall(function()
                            if bv and bv.Parent then bv:Destroy() end
                        end)
                    end)
                end)
            end
        end
    end
end

local function stepAutoDive()
    if not CFG.autoDiveEnabled then return end
    local now = tick()
    if now - State.lastDive < CFG.diveCooldown then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter(false)
    end
    if not State.hrp then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            local toBall = ball.Position - State.hrp.Position
            local dist = toBall.Magnitude
            if dist <= CFG.diveReach and dist > 2.0 then
                -- Verifica se a bola está vindo na direção do jogador ou próxima
                local ballVel = ball.AssemblyLinearVelocity
                local incoming = (ballVel.Magnitude > 8) and (ballVel.Unit:Dot((-toBall.Unit)) > 0.15) or (dist <= CFG.diveReach * 0.65)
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

                    local yBoost = math.clamp((ball.Position.Y - State.hrp.Position.Y) * 1.6 + CFG.diveUpForce * 0.45, 6, CFG.diveUpForce)
                    local diveVel = Vector3.new(flatDir.X * CFG.diveSpeed, yBoost, flatDir.Z * CFG.diveSpeed)

                    pcall(function()
                        if State.humanoid then
                            State.humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
                        end
                        State.hrp.CFrame = CFrame.lookAt(State.hrp.Position, State.hrp.Position + flatDir)
                        local hrpBv = State.hrp:FindFirstChild("ZUNO_Dive")
                        if not hrpBv then
                            hrpBv = Instance.new("BodyVelocity")
                            hrpBv.Name = "ZUNO_Dive"
                            hrpBv.MaxForce = Vector3.new(1e5, 8e4, 1e5)
                            hrpBv.P = 1500
                            hrpBv.Parent = State.hrp
                        end
                        hrpBv.MaxForce = Vector3.new(1e5, 8e4, 1e5)
                        hrpBv.Velocity = diveVel
                        State.hrp.AssemblyLinearVelocity = diveVel

                        task.delay(0.22, function()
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

local function stepReachTouch()
    if not CFG.touchEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter(false)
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

                if not executeSuperKick(ball, CFG.reach + 2) and (tick() - State.lastReachStep >= CFG.stepCooldown) then
                    State.lastReachStep = tick()
                    local toBall = ball.Position - State.hrp.Position
                    local dir = toBall.Magnitude > 0.01 and toBall.Unit or moveDir
                    local kickDir = Vector3.new(dir.X * 0.45 + moveDir.X * 0.55, 0.14, dir.Z * 0.45 + moveDir.Z * 0.55)
                    if kickDir.Magnitude > 0.01 then
                        kickDir = kickDir.Unit
                        pushBallVelocity(ball, Vector3.new(kickDir.X * 32, 4, kickDir.Z * 32), 0.10)
                    end
                end
            end
        end
    end
end

local function stepBigfoot()
    if not CFG.bfEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter(false)
    end
    if not State.hrp then return end

    applyBigfootHitbox()
    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    local feet = getFootParts()
    local moveDir = getMoveDirection()
    local radius = math.max(CFG.bfReach, CFG.reach)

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
                if not executeSuperKick(ball, radius + 3) and (tick() - State.lastBfStep >= CFG.stepCooldown) then
                    State.lastBfStep = tick()
                    local originPos = hitFoot and hitFoot.Position or State.hrp.Position
                    local toBall = ball.Position - originPos
                    local dir = toBall.Magnitude > 0.01 and toBall.Unit or moveDir
                    local kickDir = Vector3.new(dir.X * 0.35 + moveDir.X * 0.65, 0.18, dir.Z * 0.35 + moveDir.Z * 0.65)
                    if kickDir.Magnitude > 0.01 then
                        kickDir = kickDir.Unit
                        pushBallVelocity(ball, Vector3.new(kickDir.X * 44, 7, kickDir.Z * 44), 0.12)
                    end
                end
            end
        end
    end
end

local function stepHead()
    if not CFG.headEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter(false)
    end
    if not State.hrp then return end

    applyHeadHitbox()
    local head = getHeadPart()
    if not head then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    local moveDir = getMoveDirection()
    local radius = math.max(CFG.headReach, CFG.reach)

    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            local distHead = (ball.Position - head.Position).Magnitude
            local distRoot = (ball.Position - State.hrp.Position).Magnitude

            if distHead <= radius or distRoot <= radius then
                triggerTouchOnPart(ball, head)

                if not executeSuperKick(ball, radius + 3) and (tick() - State.lastHeadStep >= CFG.stepCooldown) then
                    State.lastHeadStep = tick()
                    local toBall = ball.Position - head.Position
                    local dir = toBall.Magnitude > 0.01 and toBall.Unit or moveDir
                    local headerDir = Vector3.new(dir.X * 0.45 + moveDir.X * 0.55, 0.32, dir.Z * 0.45 + moveDir.Z * 0.55)
                    if headerDir.Magnitude > 0.01 then
                        headerDir = headerDir.Unit
                        pushBallVelocity(ball, Vector3.new(headerDir.X * 36, 12, headerDir.Z * 36), 0.13)
                    end
                end
            end
        end
    end
end

local function stepAutoBall()
    if not CFG.autoBallEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter(false)
    end
    if not State.hrp then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    local moveDir = getMoveDirection()
    local leadPos = State.hrp.Position + (moveDir * 2.4)
    local maxDist = CFG.reach + 28

    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            local delta = leadPos - ball.Position
            local dist = delta.Magnitude

            if dist <= maxDist and dist > 1.2 then
                local dir = delta.Unit
                local speed = math.clamp(CFG.magneticStrength * 0.9 + (dist * 1.6), 20, 165)
                local yVel = math.clamp(delta.Y * 4.5, -14, 16)

                pcall(function()
                    local bv = ball:FindFirstChild("CLB_Mag")
                    if not bv then
                        bv = Instance.new("BodyVelocity")
                        bv.Name = "CLB_Mag"
                        bv.MaxForce = Vector3.new(1e5, 8e4, 1e5)
                        bv.P = 1400
                        bv.Parent = ball
                    end
                    bv.MaxForce = Vector3.new(1e5, 8e4, 1e5)
                    bv.Velocity = Vector3.new(dir.X * speed, yVel, dir.Z * speed)

                    local curVel = ball.AssemblyLinearVelocity
                    if curVel.Magnitude > speed + 16 then
                        ball.AssemblyLinearVelocity = curVel:Lerp(bv.Velocity, 0.4)
                    end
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
-- 7. OUTRAS FUNÇÕES (FOLLOW, TP, CONTROL, SPIN, SKILL, RGB, FOV, ESP, TPS)
-- ============================================================================
local function updateFloatFollowButton()
    local btn = State.uiReferences.floatBtn
    local stroke = State.uiReferences.floatStroke
    if not btn then return end
    if CFG.autoFollowEnabled then
        btn.Text = "SEGUIR: ON"
        btn.TextColor3 = Color3.fromRGB(70, 255, 110)
        if stroke then stroke.Color = Color3.fromRGB(70, 255, 110) end
    else
        btn.Text = "SEGUIR: OFF"
        btn.TextColor3 = Color3.fromRGB(255, 75, 75)
        if stroke then stroke.Color = Color3.fromRGB(255, 60, 60) end
    end
end

local function setAutoFollow(enabled)
    CFG.autoFollowEnabled = enabled
    if enabled then
        State.followTargetBall = getClosestBall()
    else
        State.followTargetBall = nil
    end
    updateFloatFollowButton()
    if State.uiReferences.followToggle and State.uiReferences.followToggle.Set then
        State.uiReferences.followToggle:Set(enabled, true)
    end
end

local function stepAutoFollow()
    if not CFG.autoFollowEnabled then return end
    if not State.humanoid or not State.hrp then
        refreshCharacter(false)
    end
    if not State.humanoid or not State.hrp then return end

    if not State.followTargetBall or not State.followTargetBall.Parent then
        State.followTargetBall = getClosestBall()
    end
    if State.followTargetBall and State.followTargetBall.Parent then
        State.humanoid:MoveTo(State.followTargetBall.Position)
    end
end

local function teleportToClosestBall()
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter(false)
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
                bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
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
        refreshCharacter(false)
    end
    if not State.hrp then return end
    State.spinAngle += (State.dt or 0.016) * CFG.spinSpeed * 2.5
    State.hrp.CFrame = CFrame.new(State.hrp.Position) * CFrame.Angles(0, State.spinAngle, 0)
end

local function stepSkillMode()
    if not CFG.skillModeEnabled then return end
    if not State.hrp or not State.hrp.Parent then
        refreshCharacter(false)
    end
    if not State.hrp then return end

    local closest = getClosestBall()
    if closest and not closest.Anchored and (closest.Position - State.hrp.Position).Magnitude < (CFG.reach + 3) then
        State.skillTimer += (State.dt or 0.016) * CFG.skillSpeed
        if State.skillTimer >= 1 then
            State.skillTimer = 0
            State.skillPhase = (State.skillPhase + 1) % 4
        end
        local s = math.sin(State.skillTimer * math.pi) * 2.2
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
        local goalPos = State.hrp.Position + offset + Vector3.new(0, -1.4, 0)
        closest.CFrame = CFrame.new(closest.Position:Lerp(goalPos, 0.35), closest.Position)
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
        p.Transparency = 0.78
        p.Material = Enum.Material.ForceField
        p.Color = Color3.fromRGB(255, 65, 65)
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
    frame.Size = UDim2.new(0, 310, 0, 82)
    frame.Position = UDim2.new(0.5, -155, 0.1, 0)
    frame.BackgroundColor3 = Color3.fromRGB(235, 45, 45)
    frame.BackgroundTransparency = 0.15
    frame.BorderSizePixel = 0
    frame.Visible = false
    frame.Parent = getGuiParent()

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = frame

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(255, 220, 120)
    stroke.Thickness = 2
    stroke.Parent = frame

    local lblTitle = Instance.new("TextLabel")
    lblTitle.Size = UDim2.new(1, -20, 0.5, 0)
    lblTitle.Position = UDim2.new(0, 10, 0, 4)
    lblTitle.BackgroundTransparency = 1
    lblTitle.Text = "TPS PROXIMA!"
    lblTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
    lblTitle.TextSize = 22
    lblTitle.Font = Enum.Font.GothamBold
    lblTitle.Parent = frame

    local lblDist = Instance.new("TextLabel")
    lblDist.Name = "DistLabel"
    lblDist.Size = UDim2.new(1, -20, 0.5, 0)
    lblDist.Position = UDim2.new(0, 10, 0.5, -2)
    lblDist.BackgroundTransparency = 1
    lblDist.Text = "Distancia: 0.0 studs"
    lblDist.TextColor3 = Color3.fromRGB(255, 245, 190)
    lblDist.TextSize = 16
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
        refreshCharacter(false)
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
                    bb.Size = UDim2.new(0, 70, 0, 36)
                    bb.StudsOffset = Vector3.new(0, 2.8, 0)
                    bb.AlwaysOnTop = true
                    bb.Parent = getGuiParent()

                    local nameLbl = Instance.new("TextLabel")
                    nameLbl.Size = UDim2.new(1, 0, 0.5, 0)
                    nameLbl.BackgroundTransparency = 1
                    nameLbl.Text = ball.Name
                    nameLbl.TextColor3 = (ball.Name == "TPS") and Color3.fromRGB(255, 70, 70) or Color3.fromRGB(80, 255, 120)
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
                    distLbl.TextColor3 = Color3.fromRGB(255, 240, 120)
                    distLbl.TextStrokeTransparency = 0.3
                    distLbl.TextScaled = true
                    distLbl.Font = Enum.Font.Gotham
                    distLbl.Parent = bb

                    local hl = Instance.new("Highlight")
                    hl.Adornee = ball
                    hl.FillColor = (ball.Name == "TPS") and Color3.fromRGB(255, 50, 50) or Color3.fromRGB(60, 255, 110)
                    hl.FillTransparency = 0.55
                    hl.OutlineColor = Color3.fromRGB(255, 220, 120)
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
-- 8. INTERFACE GRÁFICA (GUI MODULAR E DRAGGABLE)
-- ============================================================================
local function buildInterface()
    local parentGui = getGuiParent()
    local existingMain = parentGui:FindFirstChild("ZUNO_HUB_V3_GUI")
    if existingMain then existingMain:Destroy() end
    local existingFloat = parentGui:FindFirstChild("ZUNO_HUB_V3_FLOAT")
    if existingFloat then existingFloat:Destroy() end

    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "ZUNO_HUB_V3_GUI"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    pcall(function() screenGui.Parent = parentGui end)

    local mainFrame = Instance.new("Frame")
    mainFrame.Name = "MainFrame"
    mainFrame.Size = UDim2.new(0, 540, 0, 420)
    mainFrame.Position = UDim2.new(0.5, -270, 0.5, -210)
    mainFrame.BackgroundColor3 = Color3.fromRGB(18, 19, 25)
    mainFrame.BorderSizePixel = 0
    mainFrame.Active = true
    mainFrame.Draggable = true
    mainFrame.Visible = true
    mainFrame.Parent = screenGui

    local mainCorner = Instance.new("UICorner")
    mainCorner.CornerRadius = UDim.new(0, 10)
    mainCorner.Parent = mainFrame

    local mainStroke = Instance.new("UIStroke")
    mainStroke.Color = Color3.fromRGB(255, 60, 60)
    mainStroke.Thickness = 2
    mainStroke.Parent = mainFrame

    local topBar = Instance.new("Frame")
    topBar.Size = UDim2.new(1, 0, 0, 42)
    topBar.BackgroundColor3 = Color3.fromRGB(13, 14, 19)
    topBar.BorderSizePixel = 0
    topBar.Parent = mainFrame

    local topCorner = Instance.new("UICorner")
    topCorner.CornerRadius = UDim.new(0, 10)
    topCorner.Parent = topBar

    local titleLabel = Instance.new("TextLabel")
    titleLabel.Size = UDim2.new(1, -100, 1, 0)
    titleLabel.Position = UDim2.new(0, 14, 0, 0)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Text = "ZUNO HUB V3.1 - CATCH & DIVE"
    titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    titleLabel.TextSize = 16
    titleLabel.Font = Enum.Font.GothamBold
    titleLabel.TextXAlignment = Enum.TextXAlignment.Left
    titleLabel.Parent = topBar

    local minBtn = Instance.new("TextButton")
    minBtn.Size = UDim2.new(0, 30, 0, 28)
    minBtn.Position = UDim2.new(1, -72, 0.5, -14)
    minBtn.BackgroundColor3 = Color3.fromRGB(55, 58, 72)
    minBtn.Text = "-"
    minBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    minBtn.Font = Enum.Font.GothamBold
    minBtn.TextSize = 16
    minBtn.Parent = topBar
    Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 30, 0, 28)
    closeBtn.Position = UDim2.new(1, -36, 0.5, -14)
    closeBtn.BackgroundColor3 = Color3.fromRGB(210, 45, 45)
    closeBtn.Text = "X"
    closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.TextSize = 14
    closeBtn.Parent = topBar
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

    minBtn.MouseButton1Click:Connect(function()
        mainFrame.Visible = false
    end)
    closeBtn.MouseButton1Click:Connect(function()
        mainFrame.Visible = false
    end)

    local sidebar = Instance.new("Frame")
    sidebar.Size = UDim2.new(0, 135, 1, -42)
    sidebar.Position = UDim2.new(0, 0, 0, 42)
    sidebar.BackgroundColor3 = Color3.fromRGB(23, 24, 31)
    sidebar.BorderSizePixel = 0
    sidebar.Parent = mainFrame

    local contentArea = Instance.new("Frame")
    contentArea.Size = UDim2.new(1, -135, 1, -42)
    contentArea.Position = UDim2.new(0, 135, 0, 42)
    contentArea.BackgroundTransparency = 1
    contentArea.Parent = mainFrame

    local tabList = {}
    local function addTab(tabName)
        local idx = #tabList
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -12, 0, 34)
        btn.Position = UDim2.new(0, 6, 0, 8 + idx * 40)
        btn.BackgroundColor3 = Color3.fromRGB(34, 36, 46)
        btn.Text = tabName
        btn.TextColor3 = Color3.fromRGB(210, 210, 220)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 13
        btn.Parent = sidebar
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

        local scroll = Instance.new("ScrollingFrame")
        scroll.Size = UDim2.new(1, -12, 1, -12)
        scroll.Position = UDim2.new(0, 6, 0, 6)
        scroll.BackgroundTransparency = 1
        scroll.BorderSizePixel = 0
        scroll.ScrollBarThickness = 4
        scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
        scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
        scroll.Visible = false
        scroll.Parent = contentArea

        local listLayout = Instance.new("UIListLayout")
        listLayout.Padding = UDim.new(0, 7)
        listLayout.SortOrder = Enum.SortOrder.LayoutOrder
        listLayout.Parent = scroll

        btn.MouseButton1Click:Connect(function()
            for _, t in ipairs(tabList) do
                t.scroll.Visible = false
                t.btn.BackgroundColor3 = Color3.fromRGB(34, 36, 46)
                t.btn.TextColor3 = Color3.fromRGB(210, 210, 220)
            end
            scroll.Visible = true
            btn.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
            btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        end)

        local entry = {btn = btn, scroll = scroll}
        table.insert(tabList, entry)

        if idx == 0 then
            scroll.Visible = true
            btn.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
            btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        end

        return scroll
    end

    local function makeToggle(parent, labelText, initialVal, onChanged)
        local current = initialVal and true or false
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -8, 0, 34)
        row.BackgroundColor3 = Color3.fromRGB(29, 31, 40)
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -84, 1, 0)
        lbl.Position = UDim2.new(0, 10, 0, 0)
        lbl.BackgroundTransparency = 1
        lbl.Text = labelText
        lbl.TextColor3 = Color3.fromRGB(230, 232, 240)
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 13
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Parent = row

        local pill = Instance.new("TextButton")
        pill.Size = UDim2.new(0, 68, 0, 22)
        pill.Position = UDim2.new(1, -74, 0.5, -11)
        pill.BackgroundColor3 = current and Color3.fromRGB(45, 195, 85) or Color3.fromRGB(75, 78, 92)
        pill.Text = current and "LIGADO" or "OFF"
        pill.TextColor3 = Color3.fromRGB(255, 255, 255)
        pill.Font = Enum.Font.GothamBold
        pill.TextSize = 11
        pill.Parent = row
        Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 5)

        local function paint()
            pill.BackgroundColor3 = current and Color3.fromRGB(45, 195, 85) or Color3.fromRGB(75, 78, 92)
            pill.Text = current and "LIGADO" or "OFF"
        end

        local function setVal(newVal, silent)
            current = newVal and true or false
            paint()
            if not silent and onChanged then
                onChanged(current)
            end
        end

        pill.MouseButton1Click:Connect(function()
            setVal(not current, false)
        end)

        return {Set = setVal, Get = function() return current end}
    end

    local function makeSlider(parent, labelText, minV, maxV, startV, suffix, decimals, onChanged)
        local mult = decimals and (10 ^ decimals) or 1
        local val = math.clamp(startV, minV, maxV)

        local box = Instance.new("Frame")
        box.Size = UDim2.new(1, -8, 0, 44)
        box.BackgroundColor3 = Color3.fromRGB(29, 31, 40)
        box.BorderSizePixel = 0
        box.Parent = parent
        Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)

        local title = Instance.new("TextLabel")
        title.Size = UDim2.new(1, -16, 0, 18)
        title.Position = UDim2.new(0, 10, 0, 3)
        title.BackgroundTransparency = 1
        title.TextColor3 = Color3.fromRGB(230, 232, 240)
        title.Font = Enum.Font.Gotham
        title.TextSize = 12
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.Parent = box

        local track = Instance.new("Frame")
        track.Size = UDim2.new(1, -20, 0, 8)
        track.Position = UDim2.new(0, 10, 0, 27)
        track.BackgroundColor3 = Color3.fromRGB(52, 56, 72)
        track.BorderSizePixel = 0
        track.Parent = box
        Instance.new("UICorner", track).CornerRadius = UDim.new(0, 4)

        local fill = Instance.new("Frame")
        fill.Size = UDim2.new(math.clamp((val - minV) / math.max(maxV - minV, 1e-5), 0, 1), 0, 1, 0)
        fill.BackgroundColor3 = Color3.fromRGB(255, 65, 65)
        fill.BorderSizePixel = 0
        fill.Parent = track
        Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

        local function renderText()
            local fmt = decimals and ("%." .. tostring(decimals) .. "f") or "%.0f"
            title.Text = string.format("%s: " .. fmt .. " %s", labelText, val, suffix or "")
        end
        renderText()

        local dragging = false
        local function applyInput(inp)
            local ratio = math.clamp((inp.Position.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
            local raw = minV + (maxV - minV) * ratio
            val = math.clamp(math.floor(raw * mult + 0.5) / mult, minV, maxV)
            fill.Size = UDim2.new((val - minV) / math.max(maxV - minV, 1e-5), 0, 1, 0)
            renderText()
            if onChanged then onChanged(val) end
        end

        track.InputBegan:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                applyInput(inp)
            end
        end)

        UserInputService.InputEnded:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)

        UserInputService.InputChanged:Connect(function(inp)
            if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
                applyInput(inp)
            end
        end)

        return {
            Set = function(newVal, silent)
                val = math.clamp(newVal, minV, maxV)
                fill.Size = UDim2.new((val - minV) / math.max(maxV - minV, 1e-5), 0, 1, 0)
                renderText()
                if not silent and onChanged then onChanged(val) end
            end
        }
    end

    local function makeActionBtn(parent, btnText, onClick)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(1, -8, 0, 34)
        b.BackgroundColor3 = Color3.fromRGB(44, 48, 62)
        b.Text = btnText
        b.TextColor3 = Color3.fromRGB(255, 255, 255)
        b.Font = Enum.Font.GothamBold
        b.TextSize = 13
        b.Parent = parent
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
        b.MouseButton1Click:Connect(onClick)
        return b
    end

    -- Abas
    local tabHitbox = addTab("BF & Head")
    local tabBall = addTab("Bola & Chute")
    local tabVisual = addTab("Visual & TPS")
    local tabSpec = addTab("Espectar")

    -- Aba 1: BF & Head
    local tBf = makeToggle(tabHitbox, "BF (Bigfoot) Hitbox", CFG.bfEnabled, function(v)
        CFG.bfEnabled = v
        refreshCharacter(false)
        applyBigfootHitbox()
        scanBalls(true)
    end)

    local tHead = makeToggle(tabHitbox, "Head Hitbox", CFG.headEnabled, function(v)
        CFG.headEnabled = v
        refreshCharacter(false)
        applyHeadHitbox()
        scanBalls(true)
    end)

    local tTouch = makeToggle(tabHitbox, "Reach Touch (Auto Toque)", CFG.touchEnabled, function(v)
        CFG.touchEnabled = v
        if v then scanBalls(true) end
    end)

    local sBfScale = makeSlider(tabHitbox, "Tamanho BF", 2, 16, CFG.bfScale, "studs", 1, function(v)
        CFG.bfScale = v
        if CFG.bfEnabled then applyBigfootHitbox() end
    end)

    local sHeadScale = makeSlider(tabHitbox, "Tamanho Head", 2, 16, CFG.headScale, "studs", 1, function(v)
        CFG.headScale = v
        if CFG.headEnabled then applyHeadHitbox() end
    end)

    local sBfReach = makeSlider(tabHitbox, "Alcance BF", 2, 50, CFG.bfReach, "studs", 0, function(v)
        CFG.bfReach = v
    end)

    local sHeadReach = makeSlider(tabHitbox, "Alcance Head", 2, 50, CFG.headReach, "studs", 0, function(v)
        CFG.headReach = v
    end)

    local sReach = makeSlider(tabHitbox, "Reach Geral", 1, 50, CFG.reach, "studs", 0, function(v)
        CFG.reach = v
        updateReachSphere()
    end)

    -- Aba 2: Bola & Chute (Inclui AutoCatch e AutoDive)
    local tAutoCatch = makeToggle(tabBall, "AutoCatch", CFG.autoCatchEnabled, function(v)
        CFG.autoCatchEnabled = v
        if v then scanBalls(true) else clearBallForces("ZUNO_Catch") end
    end)

    local sCatchReach = makeSlider(tabBall, "Alcance AutoCatch", 4, 60, CFG.catchReach, "studs", 0, function(v)
        CFG.catchReach = v
    end)

    local sCatchPower = makeSlider(tabBall, "Forca AutoCatch", 1, 10, CFG.catchPower, "lvl", 0, function(v)
        CFG.catchPower = v
    end)

    local tAutoDive = makeToggle(tabBall, "AutoDive", CFG.autoDiveEnabled, function(v)
        CFG.autoDiveEnabled = v
        if v then scanBalls(true) end
    end)

    local sDiveReach = makeSlider(tabBall, "Alcance AutoDive", 6, 65, CFG.diveReach, "studs", 0, function(v)
        CFG.diveReach = v
    end)

    local sDiveSpeed = makeSlider(tabBall, "Velocidade AutoDive", 20, 130, CFG.diveSpeed, "spd", 0, function(v)
        CFG.diveSpeed = v
    end)

    local tAutoBall = makeToggle(tabBall, "AutoBall (Magnetismo)", CFG.autoBallEnabled, function(v)
        CFG.autoBallEnabled = v
        if v then
            scanBalls(true)
        else
            clearBallForces("CLB_Mag")
        end
    end)

    local sMag = makeSlider(tabBall, "Forca AutoBall", 10, 200, CFG.magneticStrength, "pwr", 0, function(v)
        CFG.magneticStrength = v
    end)

    local tKick = makeToggle(tabBall, "Super Chute", CFG.kickEnabled, function(v)
        CFG.kickEnabled = v
    end)

    local sKick = makeSlider(tabBall, "Forca do Chute", 1, 10, CFG.kickPower, "lvl", 0, function(v)
        CFG.kickPower = v
    end)

    local tFollow = makeToggle(tabBall, "Auto Seguir Bola", CFG.autoFollowEnabled, function(v)
        setAutoFollow(v)
    end)
    State.uiReferences.followToggle = tFollow

    local tTpBall = makeToggle(tabBall, "TP Bola Automatico", CFG.tpBallEnabled, function(v)
        CFG.tpBallEnabled = v
    end)

    local tCtrlBall = makeToggle(tabBall, "Controlar Bola (WASD/E/Q)", CFG.controlBallEnabled, function(v)
        CFG.controlBallEnabled = v
        if v then
            State.controlTargetBall = getClosestBall()
        else
            clearBallForces("CLB_Ctrl")
            State.controlTargetBall = nil
        end
    end)

    makeActionBtn(tabBall, "Teleportar para Bola Agora", function()
        teleportToClosestBall()
    end)

    makeActionBtn(tabBall, "Resetar Tudo", function()
        for k, v in pairs(DEFAULT_CFG) do
            CFG[k] = v
        end
        restorePartsMatching(nil)
        clearBallForces(nil)
        stopRGB()
        applyFOV()
        updateReachSphere()
        updateFloatFollowButton()
        tBf:Set(CFG.bfEnabled, true)
        tHead:Set(CFG.headEnabled, true)
        tTouch:Set(CFG.touchEnabled, true)
        sBfScale:Set(CFG.bfScale, true)
        sHeadScale:Set(CFG.headScale, true)
        sBfReach:Set(CFG.bfReach, true)
        sHeadReach:Set(CFG.headReach, true)
        sReach:Set(CFG.reach, true)
        tAutoCatch:Set(CFG.autoCatchEnabled, true)
        sCatchReach:Set(CFG.catchReach, true)
        sCatchPower:Set(CFG.catchPower, true)
        tAutoDive:Set(CFG.autoDiveEnabled, true)
        sDiveReach:Set(CFG.diveReach, true)
        sDiveSpeed:Set(CFG.diveSpeed, true)
        tAutoBall:Set(CFG.autoBallEnabled, true)
        sMag:Set(CFG.magneticStrength, true)
        tKick:Set(CFG.kickEnabled, true)
        sKick:Set(CFG.kickPower, true)
        tFollow:Set(CFG.autoFollowEnabled, true)
        tTpBall:Set(CFG.tpBallEnabled, true)
        tCtrlBall:Set(CFG.controlBallEnabled, true)
        safeNotify("ZUNO HUB", "Configuracoes resetadas.", 2)
    end)

    -- Aba 3: Visual & TPS
    makeToggle(tabVisual, "Mostrar Esfera Reach", CFG.sphereEnabled, function(v)
        CFG.sphereEnabled = v
        updateReachSphere()
    end)

    makeToggle(tabVisual, "ESP de Bolas", CFG.espEnabled, function(v)
        CFG.espEnabled = v
        if v then scanBalls(true) else clearAllESP() end
    end)

    makeToggle(tabVisual, "ESP Apenas Treino", CFG.espTrainingOnly, function(v)
        CFG.espTrainingOnly = v
    end)

    makeToggle(tabVisual, "Alerta TPS", CFG.tpsAlertEnabled, function(v)
        CFG.tpsAlertEnabled = v
        if not v and State.tpsGui then
            State.tpsGui.Visible = false
        end
    end)

    makeToggle(tabVisual, "Spin Mode", CFG.spinEnabled, function(v)
        CFG.spinEnabled = v
        State.spinAngle = 0
    end)

    makeSlider(tabVisual, "Velocidade Spin", 1, 10, CFG.spinSpeed, "x", 0, function(v)
        CFG.spinSpeed = v
    end)

    makeToggle(tabVisual, "Skill Mode", CFG.skillModeEnabled, function(v)
        CFG.skillModeEnabled = v
        State.skillPhase = 0
        State.skillTimer = 0
    end)

    makeSlider(tabVisual, "Velocidade Skill", 1, 10, CFG.skillSpeed, "x", 0, function(v)
        CFG.skillSpeed = v
    end)

    makeToggle(tabVisual, "RGB Player", CFG.rgbEnabled, function(v)
        CFG.rgbEnabled = v
        if v then startRGB() else stopRGB() end
    end)

    makeToggle(tabVisual, "FOV Customizado", CFG.fovEnabled, function(v)
        CFG.fovEnabled = v
        applyFOV()
    end)

    makeSlider(tabVisual, "Valor FOV", 40, 120, CFG.fovValue, "deg", 0, function(v)
        CFG.fovValue = v
        if CFG.fovEnabled then applyFOV() end
    end)

    makeToggle(tabVisual, "Botao Flutuante Seguir", CFG.showFloatingBallBtn, function(v)
        CFG.showFloatingBallBtn = v
        if State.uiReferences.floatBtn then
            State.uiReferences.floatBtn.Visible = v
        end
    end)

    -- Aba 4: Espectar
    local specBox = Instance.new("Frame")
    specBox.Size = UDim2.new(1, -8, 0, 190)
    specBox.BackgroundColor3 = Color3.fromRGB(26, 28, 36)
    specBox.Parent = tabSpec
    Instance.new("UICorner", specBox).CornerRadius = UDim.new(0, 6)

    local specScroll = Instance.new("ScrollingFrame")
    specScroll.Size = UDim2.new(1, -8, 1, -8)
    specScroll.Position = UDim2.new(0, 4, 0, 4)
    specScroll.BackgroundTransparency = 1
    specScroll.ScrollBarThickness = 4
    specScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    specScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    specScroll.Parent = specBox

    local specLayout = Instance.new("UIListLayout")
    specLayout.Padding = UDim.new(0, 4)
    specLayout.Parent = specScroll

    local function rebuildPlayerList()
        for _, ch in ipairs(specScroll:GetChildren()) do
            if ch:IsA("TextButton") then ch:Destroy() end
        end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                local pBtn = Instance.new("TextButton")
                pBtn.Size = UDim2.new(1, -6, 0, 28)
                pBtn.BackgroundColor3 = Color3.fromRGB(40, 43, 56)
                pBtn.Text = plr.Name
                pBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
                pBtn.Font = Enum.Font.Gotham
                pBtn.TextSize = 12
                pBtn.Parent = specScroll
                Instance.new("UICorner", pBtn).CornerRadius = UDim.new(0, 4)
                pBtn.MouseButton1Click:Connect(function()
                    spectatePlayer(plr)
                end)
            end
        end
    end

    makeActionBtn(tabSpec, "Atualizar Jogadores", rebuildPlayerList)
    makeActionBtn(tabSpec, "Parar de Espectar", stopSpectate)
    rebuildPlayerList()

    -- Bolha de abrir/fechar GUI
    local bubble = Instance.new("TextButton")
    bubble.Name = "ZUNO_Bubble"
    bubble.Size = UDim2.new(0, 50, 0, 50)
    bubble.Position = UDim2.new(0.04, 0, 0.22, 0)
    bubble.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
    bubble.Text = "ZUNO\nV3.1"
    bubble.TextColor3 = Color3.fromRGB(255, 255, 255)
    bubble.Font = Enum.Font.GothamBold
    bubble.TextSize = 11
    bubble.Parent = screenGui
    Instance.new("UICorner", bubble).CornerRadius = UDim.new(1, 0)
    local bStroke = Instance.new("UIStroke", bubble)
    bStroke.Color = Color3.fromRGB(255, 60, 60)
    bStroke.Thickness = 2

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

    -- Botão flutuante SEGUIR
    local floatGui = Instance.new("ScreenGui")
    floatGui.Name = "ZUNO_HUB_V3_FLOAT"
    floatGui.ResetOnSpawn = false
    pcall(function() floatGui.Parent = parentGui end)

    local floatBtn = Instance.new("TextButton")
    floatBtn.Name = "FollowFloat"
    floatBtn.Size = UDim2.new(0, 148, 0, 40)
    floatBtn.Position = UDim2.new(0.84, 0, 0.22, 0)
    floatBtn.BackgroundColor3 = Color3.fromRGB(12, 13, 18)
    floatBtn.Text = "SEGUIR: OFF"
    floatBtn.TextColor3 = Color3.fromRGB(255, 75, 75)
    floatBtn.TextScaled = true
    floatBtn.Font = Enum.Font.GothamBold
    floatBtn.Visible = CFG.showFloatingBallBtn
    floatBtn.Parent = floatGui
    Instance.new("UICorner", floatBtn).CornerRadius = UDim.new(0, 8)
    local fStroke = Instance.new("UIStroke", floatBtn)
    fStroke.Color = Color3.fromRGB(255, 60, 60)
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

    -- Atalhos de teclado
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
-- 9. INICIALIZAÇÃO E LOOPS PRINCIPAIS
-- ============================================================================
refreshCharacter(false)
buildInterface()
updateReachSphere()
scanBalls(true)

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.4)
    refreshCharacter(true)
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
            if CFG.bfEnabled then
                applyBigfootHitbox()
            end
            if CFG.headEnabled then
                applyHeadHitbox()
            end
            if not CFG.autoBallEnabled then
                clearBallForces("CLB_Mag")
            end
            if not CFG.autoCatchEnabled then
                clearBallForces("ZUNO_Catch")
            end
        end)
    end
end)

safeNotify("ZUNO HUB V3.1", "AutoCatch e AutoDive ativos na aba Bola & Chute.", 3)
