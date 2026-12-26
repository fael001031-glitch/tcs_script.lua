--[[
    ZUNO HUB - V3.9.7 (Anti-Afundar + Fix RTP Tool Sumida + Sliders no Talo)
    Paginas: Hitbox, Bola & Chute, Goleiros, Mira & Barra, Visual & TPS, Espectar
]]

-- ============================================================================
-- 1. SERVICOS
-- ============================================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local StarterGui = game:GetService("StarterGui")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

local function getGuiParent()
    local okCore, coreGui = pcall(function()
        return game:GetService("CoreGui")
    end)
    if okCore and coreGui then
        local canUse = pcall(function()
            local testFrame = Instance.new("Frame")
            testFrame.Parent = coreGui
            testFrame:Destroy()
        end)
        if canUse then
            return coreGui
        end
    end

    if LocalPlayer then
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if pg then return pg end
        local okWait, waited = pcall(function()
            return LocalPlayer:WaitForChild("PlayerGui", 3)
        end)
        if okWait and waited then return waited end
    end

    return nil
end

local function attachGui(guiObj, preferredParent)
    if not guiObj then return false end
    local target = preferredParent or getGuiParent()
    if target then
        local ok = pcall(function()
            guiObj.Parent = target
        end)
        if ok and guiObj.Parent then return true end
    end
    if LocalPlayer then
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if pg then
            local ok2 = pcall(function()
                guiObj.Parent = pg
            end)
            return ok2 and guiObj.Parent ~= nil
        end
    end
    return false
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
local MAX_REACH_TOOLS = 250
local MAX_REACH_ZONES = 200
local MAX_REACH_GK = 250

local CFG = {
    -- Hitbox & Alcance por Zona
    reach = 36,
    touchEnabled = false,
    legEnabled = false,
    legReach = 34,
    torsoEnabled = false,
    torsoReach = 32,
    headEnabled = false,
    headReach = 32,
    sphereEnabled = false,

    -- Bola & Chute
    kickEnabled = false,
    kickPower = 6,
    superKickMult = 1.35,
    autoBallEnabled = false,
    magneticStrength = 20,
    autoFollowEnabled = false,
    followStopDist = 3.5,
    tpBallEnabled = false,
    controlBallEnabled = false,
    controlSpeed = 40,
    trainingMode = false,
    noToolCooldown = false,
    spamToolsEnabled = false,
    spamInterval = 0.22,

    -- Goleiros
    autoCatchEnabled = false,
    catchReach = 40,
    catchPower = 4,
    autoDiveEnabled = false,
    diveReach = 42,
    diveSpeed = 42,
    diveUpForce = 11,

    -- Mira & Barra
    aimbotEnabled = false,
    aimbotSmoothness = 22,
    aimbotMaxDist = 120,
    angleBarEnabled = false,
    angleBarTargetPct = 92,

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

    -- Timings seguros
    scanCooldown = 0.30,
    kickCooldown = 0.14,
    stepCooldown = 0.10,
    followCooldown = 0.12,
    catchCooldown = 0.16,
    diveCooldown = 0.65,
    keyToggleGui = Enum.KeyCode.RightControl,
    keyToggleFollow = Enum.KeyCode.RightBracket
}

local DEFAULT_CFG = {}
for k, v in pairs(CFG) do
    DEFAULT_CFG[k] = v
end

local MOVE_ACTION_KEYS = {
    [Enum.KeyCode.One] = true, [Enum.KeyCode.Two] = true, [Enum.KeyCode.Three] = true,
    [Enum.KeyCode.Four] = true, [Enum.KeyCode.Five] = true, [Enum.KeyCode.Six] = true,
    [Enum.KeyCode.Seven] = true, [Enum.KeyCode.F] = true, [Enum.KeyCode.R] = true,
    [Enum.KeyCode.C] = true, [Enum.KeyCode.X] = true, [Enum.KeyCode.V] = true,
    [Enum.KeyCode.G] = true, [Enum.KeyCode.Z] = true, [Enum.KeyCode.Q] = true,
    [Enum.KeyCode.E] = true
}

-- ============================================================================
-- 3. ESTADO
-- ============================================================================
local State = {
    character = nil,
    hrp = nil,
    humanoid = nil,
    lastSafePos = nil,
    balls = {},
    lastScan = 0,
    lastKick = 0,
    lastReachStep = 0,
    lastFollowMove = 0,
    lastCatch = 0,
    lastDive = 0,
    lastSpam = 0,
    lastActionPulse = 0,
    lastGkActionTime = 0,
    activeGkTool = nil,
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
    angleBarGui = nil,
    uiReferences = {},
    toolConns = {},
    containerConns = {},
    rtpBusy = false
}

local NON_GK_ACTION_TOOLS = {
    Chute = true, Passe = true, Longo = true, Enfrentar = true,
    Carrinho = true, Drible = true, Lateral = true
}

local BALL_NAMES = {
    TPS = true, ESA = true, MRS = true, PRS = true, MPS = true, SSS = true, AIFA = true, RBZ = true,
    Ball = true, Football = true, SoccerBall = true, Hitbox = true, BallHitbox = true
}

local BALL_PARENT_NAMES = {
    Ball = true, Football = true, SoccerBall = true, TPS = true, TrainingBall = true
}

-- ============================================================================
-- 4. REFERENCIAS, LIMPEZA (RTP) E BOLAS
-- ============================================================================
local function refreshCharacter()
    local char = LocalPlayer and LocalPlayer.Character
    State.character = char
    State.hrp = char and char:FindFirstChild("HumanoidRootPart") or nil
    State.humanoid = char and char:FindFirstChildOfClass("Humanoid") or nil
    if State.hrp and State.hrp.Position.Y > -50 then
        State.lastSafePos = State.hrp.Position
    end
end

local function clearToolConns()
    for tool, conn in pairs(State.toolConns) do
        pcall(function() conn:Disconnect() end)
        State.toolConns[tool] = nil
    end
end

local function clearContainerConns()
    for _, conn in ipairs(State.containerConns) do
        pcall(function() conn:Disconnect() end)
    end
    State.containerConns = {}
end

local function isGkTool(tool)
    if not tool or not tool:IsA("Tool") then return false end
    if NON_GK_ACTION_TOOLS[tool.Name] then return false end
    local n = string.lower(tool.Name)
    return string.find(n, "gk", 1, true) ~= nil
        or string.find(n, "gol", 1, true) ~= nil
        or string.find(n, "catch", 1, true) ~= nil
        or string.find(n, "dive", 1, true) ~= nil
        or string.find(n, "defes", 1, true) ~= nil
        or string.find(n, "luva", 1, true) ~= nil
        or string.find(n, "agar", 1, true) ~= nil
end

local function isKickTool(tool)
    if not tool or not tool:IsA("Tool") then return true end
    if tool.Name == "Chute" then return true end
    local n = string.lower(tool.Name)
    return string.find(n, "chut", 1, true) ~= nil or string.find(n, "shoot", 1, true) ~= nil
end

local function getEquippedTool()
    if not State.character or not State.character.Parent then refreshCharacter() end
    if not State.character then return nil end
    for _, child in ipairs(State.character:GetChildren()) do
        if child:IsA("Tool") then return child end
    end
    return nil
end

local function getEquippedGkTool()
    local tool = getEquippedTool()
    return (tool and isGkTool(tool)) and tool or nil
end

local function getToolParts(tool)
    local parts = {}
    if not tool then return parts end
    for _, desc in ipairs(tool:GetDescendants()) do
        if desc:IsA("BasePart") then table.insert(parts, desc) end
    end
    return parts
end

local function safeClearToolDebounce(tool)
    if not CFG.noToolCooldown or not tool or not tool:IsA("Tool") then return end
    pcall(function()
        if tool.Enabled == false then tool.Enabled = true end
        if tool:GetAttribute("Debounce") == true then tool:SetAttribute("Debounce", false) end
        if tool:GetAttribute("OnCooldown") == true then tool:SetAttribute("OnCooldown", false) end
    end)
end

local function isValidBallPart(inst)
    if not inst or not inst:IsA("BasePart") then return false end
    if BALL_NAMES[inst.Name] then return true end
    if CFG.trainingMode and inst.Name == "TrainingBall" then return true end
    local parent = inst.Parent
    return parent and BALL_PARENT_NAMES[parent.Name] or false
end

local function scanBalls(force)
    local now = tick()
    if not force and (now - State.lastScan < CFG.scanCooldown) then return State.balls end
    State.lastScan = now
    local found = {}
    pcall(function()
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if isValidBallPart(obj) then table.insert(found, obj) end
        end
    end)
    State.balls = found
    return found
end

local function getAnchorPos()
    if not State.hrp or not State.hrp.Parent then refreshCharacter() end
    if State.hrp then return State.hrp.Position end
    if not Camera then Camera = Workspace.CurrentCamera end
    return Camera and Camera.CFrame.Position or nil
end

local function getClosestBall()
    local origin = getAnchorPos()
    if not origin then return nil end
    local list = (#State.balls > 0) and State.balls or scanBalls(true)
    local bestBall, bestDist = nil, math.huge
    for _, ball in ipairs(list) do
        if ball and ball.Parent then
            local d = (ball.Position - origin).Magnitude
            if d < bestDist then
                bestDist = d
                bestBall = ball
            end
        end
    end
    return bestBall
end

local function getClosestTPS()
    local origin = getAnchorPos()
    if not origin then return nil end
    local bestTps, bestDist = nil, math.huge
    pcall(function()
        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("BasePart") and obj.Name == "TPS" then
                local d = (obj.Position - origin).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestTps = obj
                end
            end
        end
    end)
    return bestTps
end

local function getAimDirection()
    if not Camera then Camera = Workspace.CurrentCamera end
    if Camera then
        local lv = Camera.CFrame.LookVector
        local flat = Vector3.new(lv.X, 0, lv.Z)
        if flat.Magnitude > 0.05 then return flat.Unit end
    end
    if State.hrp then
        local lv = State.hrp.CFrame.LookVector
        local flat = Vector3.new(lv.X, 0, lv.Z)
        if flat.Magnitude > 0.05 then return flat.Unit end
    end
    return Vector3.new(0, 0, -1)
end

-- ============================================================================
-- 5. ALCANCE POR ZONA, SUPER CHUTE, GK, AIMBOT E ANGLE BAR
-- ============================================================================
local function triggerTouchOnPart(ball, part)
    if type(firetouchinterest) ~= "function" or not ball or not part then return end
    pcall(function()
        firetouchinterest(ball, part, 0)
        firetouchinterest(ball, part, 1)
    end)
end

local function gentleBallImpulse(ball, vel, alpha)
    if not ball or not ball.Parent or ball.Anchored then return end
    pcall(function()
        ball.AssemblyLinearVelocity = ball.AssemblyLinearVelocity:Lerp(vel, alpha or 0.45)
    end)
end

local function getZonePart(zone)
    if not State.character then return nil end
    if zone == "head" then return State.character:FindFirstChild("Head") end
    if zone == "torso" then
        return State.character:FindFirstChild("UpperTorso")
            or State.character:FindFirstChild("Torso")
            or State.hrp
    end
    if zone == "leg" then
        return State.character:FindFirstChild("Right Leg")
            or State.character:FindFirstChild("RightLowerLeg")
            or State.character:FindFirstChild("Left Leg")
            or State.hrp
    end
    return State.hrp
end

local function fireStrongKickOnBalls(maxDist)
    if not CFG.kickEnabled or CFG.kickPower <= 0 then return false end
    local now = tick()
    if now - State.lastKick < CFG.kickCooldown then return false end
    local origin = getAnchorPos()
    if not origin then return false end
    local tool = getEquippedTool()
    if tool and not isKickTool(tool) then return false end

    local list = (#State.balls > 0) and State.balls or scanBalls(true)
    local aimDir = getAimDirection()
    local mult = (CFG.kickPower / 10) * CFG.superKickMult
    local horizSpeed = math.clamp(75 + (CFG.kickPower * 16) * mult, 75, 260)
    local upSpeed = math.clamp(11 + (CFG.kickPower * 4.0) * mult, 11, 60)
    local kickRange = math.max(maxDist or CFG.reach, 2)
    local hitAny = false

    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            if (ball.Position - origin).Magnitude <= kickRange then
                hitAny = true
                local toolParts = getToolParts(tool)
                if #toolParts > 0 then
                    for _, tp in ipairs(toolParts) do
                        if tp and tp.Parent then triggerTouchOnPart(ball, tp) end
                    end
                elseif State.hrp and State.hrp.Parent then
                    triggerTouchOnPart(ball, State.hrp)
                end
                pcall(function()
                    ball.AssemblyLinearVelocity = Vector3.new(aimDir.X * horizSpeed, upSpeed, aimDir.Z * horizSpeed)
                end)
            end
        end
    end

    if hitAny then State.lastKick = now end
    return hitAny
end

local function applyReachZoneToBalls(reachRange, zoneName)
    local zonePart = getZonePart(zoneName)
    local refPos = (zonePart and zonePart:IsA("BasePart")) and zonePart.Position or getAnchorPos()
    if not refPos then return false end

    local tool = getEquippedTool()
    local maxR = math.max(tonumber(reachRange) or CFG.reach, 1)
    local list = (#State.balls > 0) and State.balls or scanBalls(true)
    local toolParts = getToolParts(tool)
    local hitAny = false

    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            if (ball.Position - refPos).Magnitude <= maxR then
                hitAny = true
                if zonePart and zonePart:IsA("BasePart") then
                    triggerTouchOnPart(ball, zonePart)
                end
                if #toolParts > 0 then
                    for _, tp in ipairs(toolParts) do
                        if tp and tp.Parent then triggerTouchOnPart(ball, tp) end
                    end
                elseif State.hrp and State.hrp.Parent then
                    triggerTouchOnPart(ball, State.hrp)
                end
            end
        end
    end
    return hitAny
end

local function triggerGkActionForTool(tool)
    if not isGkTool(tool) then return end
    State.activeGkTool = tool
    State.lastGkActionTime = tick()
    safeClearToolDebounce(tool)

    local origin = getAnchorPos()
    if not origin then return end
    local list = (#State.balls > 0) and State.balls or scanBalls(true)
    local aimDir = getAimDirection()

    if CFG.autoCatchEnabled and (tick() - State.lastCatch >= CFG.catchCooldown) then
        local catchPos = origin + (aimDir * 1.4)
        local rCatch = math.max(CFG.catchReach, CFG.reach)
        for _, ball in ipairs(list) do
            if ball and ball.Parent and not ball.Anchored then
                if (ball.Position - origin).Magnitude <= rCatch then
                    State.lastCatch = tick()
                    applyReachZoneToBalls(rCatch, "tool")
                    local toCatch = catchPos - ball.Position
                    local speed = math.clamp(18 + (CFG.catchPower * 6), 18, 120)
                    local vel = (toCatch.Magnitude > 0.1) and (toCatch.Unit * speed) or Vector3.zero
                    gentleBallImpulse(ball, vel, 0.55)
                end
            end
        end
    end

    if CFG.autoDiveEnabled and State.hrp and State.hrp.Parent and (tick() - State.lastDive >= CFG.diveCooldown) then
        local rDive = math.max(CFG.diveReach, CFG.reach)
        for _, ball in ipairs(list) do
            if ball and ball.Parent and not ball.Anchored then
                local toBall = ball.Position - origin
                local dist = toBall.Magnitude
                if dist <= rDive then
                    applyReachZoneToBalls(rDive, "tool")
                    if dist > 2.5 then
                        State.lastDive = tick()
                        local flatDir = Vector3.new(toBall.X, 0, toBall.Z)
                        if flatDir.Magnitude < 0.05 then flatDir = aimDir end
                        flatDir = flatDir.Unit
                        local diveVel = Vector3.new(flatDir.X * math.min(CFG.diveSpeed, 75), math.clamp(CFG.diveUpForce * 0.35, 3, 18), flatDir.Z * math.min(CFG.diveSpeed, 75))
                        pcall(function()
                            State.hrp.AssemblyLinearVelocity = State.hrp.AssemblyLinearVelocity:Lerp(diveVel, 0.35)
                        end)
                        break
                    end
                end
            end
        end
    end
end

local function onPlayerActionTriggered()
    local now = tick()
    if now - State.lastActionPulse < 0.09 then return end
    State.lastActionPulse = now

    local tool = getEquippedTool()
    if tool then safeClearToolDebounce(tool) end

    if tool and isGkTool(tool) then
        triggerGkActionForTool(tool)
    end

    if CFG.touchEnabled then
        local rLim = (tool and isGkTool(tool)) and math.max(CFG.reach, CFG.catchReach, CFG.diveReach) or CFG.reach
        applyReachZoneToBalls(rLim, "tool")
    end
    if CFG.legEnabled then applyReachZoneToBalls(CFG.legReach, "leg") end
    if CFG.torsoEnabled then applyReachZoneToBalls(CFG.torsoReach, "torso") end
    if CFG.headEnabled then applyReachZoneToBalls(CFG.headReach, "head") end

    if CFG.kickEnabled then
        fireStrongKickOnBalls(CFG.reach)
    end
end

local function hookToolActions(tool)
    if not tool or not tool:IsA("Tool") or State.toolConns[tool] then return end
    pcall(function()
        tool.Enabled = true
        State.toolConns[tool] = tool.Activated:Connect(onPlayerActionTriggered)
    end)
end

local function bindPlayerTools()
    clearContainerConns()
    clearToolConns()
    pcall(function()
        local backpack = LocalPlayer and LocalPlayer:FindFirstChildOfClass("Backpack")
        if backpack then
            for _, item in ipairs(backpack:GetChildren()) do hookToolActions(item) end
            table.insert(State.containerConns, backpack.ChildAdded:Connect(hookToolActions))
        end
        if State.character then
            for _, item in ipairs(State.character:GetChildren()) do hookToolActions(item) end
            table.insert(State.containerConns, State.character.ChildAdded:Connect(hookToolActions))
        end
    end)
end

local function fixToolsAfterRTP(showNotif)
    if State.rtpBusy then return end
    State.rtpBusy = true
    task.spawn(function()
        for attempt = 1, 3 do
            pcall(function()
                refreshCharacter()
                State.activeGkTool = nil
                State.controlTargetBall = nil
                State.followTargetBall = nil
                State.lastActionPulse = 0
                State.lastGkActionTime = 0
                State.lastReachStep = 0
                State.lastKick = 0
                State.lastCatch = 0
                State.lastDive = 0
                State.lastSpam = 0
                State.spinAngle = 0
                State.skillPhase = 0
                State.skillTimer = 0

                if State.humanoid then
                    State.humanoid.PlatformStand = false
                    State.humanoid.Sit = false
                    pcall(function()
                        State.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
                    end)
                end

                bindPlayerTools()

                local backpack = LocalPlayer and LocalPlayer:FindFirstChildOfClass("Backpack")
                if backpack then
                    for _, item in ipairs(backpack:GetChildren()) do
                        if item:IsA("Tool") then
                            item.Enabled = true
                            pcall(function()
                                if item:GetAttribute("Debounce") == true then item:SetAttribute("Debounce", false) end
                                if item:GetAttribute("OnCooldown") == true then item:SetAttribute("OnCooldown", false) end
                            end)
                        end
                    end
                end
                local eq = getEquippedTool()
                if eq then
                    eq.Enabled = true
                    pcall(function()
                        if eq:GetAttribute("Debounce") == true then eq:SetAttribute("Debounce", false) end
                        if eq:GetAttribute("OnCooldown") == true then eq:SetAttribute("OnCooldown", false) end
                    end)
                end

                scanBalls(true)
            end)
            task.wait(0.35)
        end
        State.rtpBusy = false
        if showNotif then
            notify("ZUNO HUB V3.9.7", "Tools religadas e personagem recuperado!", 2.5)
        end
    end)
end

local function guardAgainstFloorSink()
    if not State.hrp or not State.hrp.Parent or not State.humanoid then return end
    local state = State.humanoid:GetState()
    local badState = (state == Enum.HumanoidStateType.FallingDown or state == Enum.HumanoidStateType.Ragdoll)
    if badState then
        pcall(function()
            State.humanoid.PlatformStand = false
            State.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
        end)
    end
    if State.lastSafePos and State.hrp.Position.Y < (State.lastSafePos.Y - 6) then
        pcall(function()
            State.hrp.CFrame = CFrame.new(State.lastSafePos + Vector3.new(0, 2.5, 0))
            State.hrp.AssemblyLinearVelocity = Vector3.zero
            State.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
        end)
    elseif State.hrp.Position.Y > -40 then
        State.lastSafePos = State.hrp.Position
    end
end

local function stepSpamTools()
    if not CFG.spamToolsEnabled then return end
    local now = tick()
    if now - State.lastSpam < math.max(CFG.spamInterval, 0.20) then return end
    local tool = getEquippedTool()
    if not tool or tool.Enabled == false then return end
    State.lastSpam = now
    safeClearToolDebounce(tool)
    pcall(function()
        if type(tool.Activate) == "function" then
            tool:Activate()
        end
    end)
end

local function stepZonesReach()
    local now = tick()
    if now - State.lastReachStep < CFG.stepCooldown then return end
    if not CFG.spamToolsEnabled and (now - State.lastActionPulse) > 0.55 then return end

    local tool = getEquippedTool()
    local didHit = false

    if CFG.touchEnabled then
        local rLim = (tool and isGkTool(tool)) and math.max(CFG.reach, CFG.catchReach, CFG.diveReach) or (tonumber(CFG.reach) or 36)
        if applyReachZoneToBalls(rLim, "tool") then didHit = true end
    end
    if CFG.legEnabled and applyReachZoneToBalls(CFG.legReach, "leg") then didHit = true end
    if CFG.torsoEnabled and applyReachZoneToBalls(CFG.torsoReach, "torso") then didHit = true end
    if CFG.headEnabled and applyReachZoneToBalls(CFG.headReach, "head") then didHit = true end

    if didHit then
        State.lastReachStep = now
        if CFG.kickEnabled then fireStrongKickOnBalls(CFG.reach) end
    end
end

local function stepAimbot()
    if not CFG.aimbotEnabled or State.spectateEnabled then return end
    if not Camera then Camera = Workspace.CurrentCamera end
    local origin = getAnchorPos()
    if not Camera or not origin then return end

    local bestBall, bestDist = nil, CFG.aimbotMaxDist
    for _, ball in ipairs(State.balls) do
        if ball and ball.Parent and not ball.Anchored then
            local d = (ball.Position - origin).Magnitude
            if d < bestDist then
                bestDist = d
                bestBall = ball
            end
        end
    end

    if bestBall then
        local goalPos = bestBall.Position + Vector3.new(0, 1.35, 0)
        local goalCF = CFrame.lookAt(Camera.CFrame.Position, goalPos)
        local alpha = math.clamp(CFG.aimbotSmoothness / 100, 0.03, 1)
        pcall(function()
            Camera.CFrame = Camera.CFrame:Lerp(goalCF, alpha)
        end)
    end
end

local function ensureAngleBarGui()
    if State.angleBarGui and State.angleBarGui.Parent then return State.angleBarGui end
    local frame = Instance.new("Frame")
    frame.Name = "ZUNO_AngleBar"
    frame.Size = UDim2.new(0, 230, 0, 28)
    frame.Position = UDim2.new(0.5, -115, 0.85, 0)
    frame.BackgroundColor3 = Color3.fromRGB(22, 26, 36)
    frame.BorderSizePixel = 0
    frame.Visible = false
    attachGui(frame, getGuiParent())
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 6)

    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.Size = UDim2.new(CFG.angleBarTargetPct / 100, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
    fill.BorderSizePixel = 0
    fill.Parent = frame
    Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 6)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 12
    lbl.Parent = frame
    State.uiReferences.angleBarLabel = lbl

    State.angleBarGui = frame
    return frame
end

local function stepAngleBar()
    local gui = ensureAngleBarGui()
    if not CFG.angleBarEnabled then
        gui.Visible = false
        return
    end
    gui.Visible = true
    local target = CFG.angleBarTargetPct / 100
    local pulse = 0.5 + 0.5 * math.sin(tick() * 7)
    local pct = math.clamp(target * 0.86 + pulse * 0.14, 0.08, 1)
    local fill = gui:FindFirstChild("Fill")
    if fill then fill.Size = UDim2.new(pct, 0, 1, 0) end
    if State.uiReferences.angleBarLabel then
        State.uiReferences.angleBarLabel.Text = string.format("ANGLE PERFECT: %d%%", CFG.angleBarTargetPct)
    end
end

local function stepAutoBall()
    if not CFG.autoBallEnabled then return end
    local origin = getAnchorPos()
    if not origin then return end

    local list = (#State.balls > 0) and State.balls or scanBalls(false)
    local aimDir = getAimDirection()
    local softSpot = origin + (aimDir * 2.6)

    for _, ball in ipairs(list) do
        if ball and ball.Parent and not ball.Anchored then
            local flatDelta = Vector3.new(softSpot.X - ball.Position.X, 0, softSpot.Z - ball.Position.Z)
            local flatDist = flatDelta.Magnitude
            local heightDiff = math.abs(ball.Position.Y - origin.Y)
            if flatDist <= 4.2 and flatDist > 2.4 and heightDiff <= 2.5 then
                local strengthScale = math.clamp(CFG.magneticStrength / 240, 0.015, 0.20)
                local curVel = ball.AssemblyLinearVelocity
                local desiredSpeed = math.clamp(flatDist * 0.85, 1.2, 6.0)
                local desiredVel = flatDelta.Unit * desiredSpeed
                pcall(function()
                    ball.AssemblyLinearVelocity = Vector3.new(
                        curVel.X + (desiredVel.X - curVel.X) * strengthScale,
                        curVel.Y,
                        curVel.Z + (desiredVel.Z - curVel.Z) * strengthScale
                    )
                end)
            end
        end
    end
end

local function stepGkWindow()
    if not CFG.autoCatchEnabled and not CFG.autoDiveEnabled then return end
    local gkTool = getEquippedGkTool()
    if gkTool and (tick() - State.lastGkActionTime) <= 0.35 then
        triggerGkActionForTool(gkTool)
    end
end

-- ============================================================================
-- 6. AUTO SEGUIR E DEMAIS FUNCOES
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
    State.followTargetBall = enabled and getClosestBall() or nil
    State.lastFollowMove = 0
    updateFloatFollowButton()
    if State.uiReferences.followToggle and State.uiReferences.followToggle.Set then
        State.uiReferences.followToggle:Set(enabled, true)
    end
end

local function stepAutoFollow()
    if not CFG.autoFollowEnabled then return end
    local now = tick()
    if now - State.lastFollowMove < CFG.followCooldown then return end
    if not State.hrp or not State.hrp.Parent or not State.humanoid then refreshCharacter() end
    if not State.hrp or not State.humanoid then return end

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
    if not State.hrp or not State.hrp.Parent then refreshCharacter() end
    if not State.hrp then return end
    local closest = getClosestBall()
    if closest then
        pcall(function()
            State.hrp.CFrame = closest.CFrame * CFrame.new(0, 3.5, 0)
            State.hrp.AssemblyLinearVelocity = Vector3.zero
        end)
    end
end

local function stepTPBall()
    if CFG.tpBallEnabled then teleportToClosestBall() end
end

local function stepControlBall()
    if not CFG.controlBallEnabled then return end
    if not State.controlTargetBall or not State.controlTargetBall.Parent then
        State.controlTargetBall = getClosestBall()
        if not State.controlTargetBall then return end
    end
    if not Camera then Camera = Workspace.CurrentCamera end
    if not Camera then return end

    local moveDir = Vector3.zero
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir += Camera.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir -= Camera.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir -= Camera.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir += Camera.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.E) then moveDir += Vector3.new(0, 1, 0) end
    if UserInputService:IsKeyDown(Enum.KeyCode.Q) then moveDir -= Vector3.new(0, 1, 0) end

    if moveDir.Magnitude > 0 then
        gentleBallImpulse(State.controlTargetBall, moveDir.Unit * CFG.controlSpeed, 0.55)
    end
end

local function stepSpin()
    if not CFG.spinEnabled or not State.hrp or not State.hrp.Parent then return end
    State.spinAngle += (State.dt or 0.016) * CFG.spinSpeed * 2.0
    pcall(function()
        local pos = State.hrp.Position
        State.hrp.CFrame = CFrame.new(pos) * CFrame.Angles(0, State.spinAngle, 0)
    end)
end

local function stepSkillMode()
    if not CFG.skillModeEnabled or not State.hrp or not State.hrp.Parent then return end
    local closest = getClosestBall()
    if closest and not closest.Anchored and (closest.Position - State.hrp.Position).Magnitude < (CFG.reach + 2) then
        State.skillTimer += (State.dt or 0.016) * CFG.skillSpeed
        if State.skillTimer >= 1 then
            State.skillTimer = 0
            State.skillPhase = (State.skillPhase + 1) % 4
        end
        local s = math.sin(State.skillTimer * math.pi) * 1.4
        local offset
        if State.skillPhase == 0 then offset = State.hrp.CFrame.LookVector * s
        elseif State.skillPhase == 1 then offset = State.hrp.CFrame.RightVector * s
        elseif State.skillPhase == 2 then offset = -State.hrp.CFrame.RightVector * s
        else offset = -State.hrp.CFrame.LookVector * s end
        gentleBallImpulse(closest, offset * 8, 0.25)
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
        if not CFG.rgbEnabled then stopRGB() return end
        State.rgbHue = (State.rgbHue + 0.6) % 360
        local col = Color3.fromHSV(State.rgbHue / 360, 1, 1)
        local char = LocalPlayer and LocalPlayer.Character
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
    if not Camera then Camera = Workspace.CurrentCamera end
    if Camera then
        Camera.FieldOfView = CFG.fovEnabled and CFG.fovValue or State.defaultFOV
    end
end

local function updateReachSphere()
    if not CFG.sphereEnabled then
        if State.spherePart and State.spherePart.Parent then State.spherePart:Destroy() end
        State.spherePart = nil
        return
    end
    if not State.spherePart or not State.spherePart.Parent then
        local p = Instance.new("Part")
        p.Name = "ZUNO_ReachSphere"
        p.Shape = Enum.PartType.Ball
        p.Anchored = true
        p.CanCollide = false
        p.Transparency = 0.85
        p.Material = Enum.Material.ForceField
        p.Color = Color3.fromRGB(56, 189, 248)
        p.Parent = Workspace
        State.spherePart = p
    end
    local diam = CFG.reach * 2
    State.spherePart.Size = Vector3.new(diam, diam, diam)
end

local function ensureTPSAlertGui()
    if State.tpsGui and State.tpsGui.Parent then return State.tpsGui end
    local frame = Instance.new("Frame")
    frame.Name = "ZUNO_TPSAlert"
    frame.Size = UDim2.new(0, 300, 0, 76)
    frame.Position = UDim2.new(0.5, -150, 0.1, 0)
    frame.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
    frame.BackgroundTransparency = 0.15
    frame.BorderSizePixel = 0
    frame.Visible = false
    attachGui(frame, getGuiParent())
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
        return
    end
    local origin = getAnchorPos()
    if not origin then return end
    local tps = getClosestTPS()
    if tps then
        local dist = (tps.Position - origin).Magnitude
        if dist <= CFG.tpsAlertDistance then
            local gui = ensureTPSAlertGui()
            gui.Visible = true
            local dLbl = gui:FindFirstChild("DistLabel")
            if dLbl then dLbl.Text = string.format("Distancia: %.1f studs", dist) end
            gui.BackgroundTransparency = 0.12 + math.sin(tick() * 8) * 0.08
            return
        end
    end
    if State.tpsGui then State.tpsGui.Visible = false end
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
        if next(State.esps) then clearAllESP() end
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
                    attachGui(bb, getGuiParent())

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
                    attachGui(hl, getGuiParent())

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
    local tHead = targetPlr.Character and targetPlr.Character:FindFirstChild("Head")
    if not tHead then return end
    State.spectateEnabled = true
    State.spectateTarget = targetPlr
    State.savedCameraCFrame = Camera and Camera.CFrame
    if Camera then
        Camera.CameraSubject = tHead
        Camera.CameraType = Enum.CameraType.Custom
    end
end

local function stopSpectate()
    State.spectateEnabled = false
    State.spectateTarget = nil
    if Camera and State.hrp then
        Camera.CameraSubject = State.hrp
        Camera.CameraType = Enum.CameraType.Custom
        if State.savedCameraCFrame then Camera.CFrame = State.savedCameraCFrame end
    end
end

-- ============================================================================
-- 7. INTERFACE
-- ============================================================================
local function buildInterface()
    local parentGui = getGuiParent()
    if not parentGui then return false end

    pcall(function()
        local existingMain = parentGui:FindFirstChild("ZUNO_HUB_V39_GUI")
        if existingMain then existingMain:Destroy() end
        local existingFloat = parentGui:FindFirstChild("ZUNO_HUB_V39_FLOAT")
        if existingFloat then existingFloat:Destroy() end
    end)

    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "ZUNO_HUB_V39_GUI"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    if not attachGui(screenGui, parentGui) then return false end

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

    local topBar = Instance.new("Frame")
    topBar.Size = UDim2.new(1, 0, 0, 44)
    topBar.BackgroundColor3 = C_SIDE
    topBar.BorderSizePixel = 0
    topBar.Parent = mainFrame
    Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 10)

    local titleLbl = Instance.new("TextLabel")
    titleLbl.Size = UDim2.new(0.7, 0, 1, 0)
    titleLbl.Position = UDim2.new(0, 14, 0, 0)
    titleLbl.BackgroundTransparency = 1
    titleLbl.Text = "ZUNO HUB V3.9.7 (ANTI-AFUNDAR)"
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

        table.insert(pages, {btn = navBtn, scroll = scroll})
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

        local function setVal(newVal, silent)
            current = newVal and true or false
            sw.BackgroundColor3 = current and C_ON or C_OFF
            sw.Text = current and "ON" or "OFF"
            if not silent and onChanged then onChanged(current) end
        end

        sw.MouseButton1Click:Connect(function() setVal(not current, false) end)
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
                dragging = true applyDrag(inp)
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
    local pageAim = createPage("Mira & Barra")
    local pageVisual = createPage("Visual & TPS")
    local pageSpec = createPage("Espectar")

    -- Hitbox
    local tTouch = addToggle(pageHitbox, "Alcance Tools (Incl. GK)", CFG.touchEnabled, function(v) CFG.touchEnabled = v end)
    local sReach = addSlider(pageHitbox, "Alcance Tools", 2, MAX_REACH_TOOLS, CFG.reach, "studs", function(v) CFG.reach = v updateReachSphere() end)
    local tLeg = addToggle(pageHitbox, "Alcance Perna (Leg)", CFG.legEnabled, function(v) CFG.legEnabled = v end)
    local sLegReach = addSlider(pageHitbox, "Alcance Perna", 2, MAX_REACH_ZONES, CFG.legReach, "studs", function(v) CFG.legReach = v end)
    local tTorso = addToggle(pageHitbox, "Alcance Torso", CFG.torsoEnabled, function(v) CFG.torsoEnabled = v end)
    local sTorsoReach = addSlider(pageHitbox, "Alcance Torso", 2, MAX_REACH_ZONES, CFG.torsoReach, "studs", function(v) CFG.torsoReach = v end)
    local tHead = addToggle(pageHitbox, "Alcance Head", CFG.headEnabled, function(v) CFG.headEnabled = v end)
    local sHeadReach = addSlider(pageHitbox, "Alcance Head", 2, MAX_REACH_ZONES, CFG.headReach, "studs", function(v) CFG.headReach = v end)

    -- Bola & Chute
    addButton(pageBall, "Fix Tools / Desbugar (Pos-RTP)", function() fixToolsAfterRTP(true) end)
    local tNoCd = addToggle(pageBall, "Limpar Debounce Local (Tools)", CFG.noToolCooldown, function(v) CFG.noToolCooldown = v end)
    local tSpamTools = addToggle(pageBall, "Spam Tools Seguro (0.22s)", CFG.spamToolsEnabled, function(v) CFG.spamToolsEnabled = v end)
    local tAutoBall = addToggle(pageBall, "AutoBall (Suave)", CFG.autoBallEnabled, function(v) CFG.autoBallEnabled = v end)
    local sMag = addSlider(pageBall, "Forca AutoBall", 10, 300, CFG.magneticStrength, "pwr", function(v) CFG.magneticStrength = v end)
    local tKick = addToggle(pageBall, "Super Chute", CFG.kickEnabled, function(v) CFG.kickEnabled = v end)
    local sKick = addSlider(pageBall, "Forca do Chute", 1, 30, CFG.kickPower, "lvl", function(v) CFG.kickPower = v end)
    local tFollow = addToggle(pageBall, "Auto Seguir Bola", CFG.autoFollowEnabled, function(v) setAutoFollow(v) end)
    State.uiReferences.followToggle = tFollow
    local sFollowStop = addSlider(pageBall, "Distancia Parada Seguir", 2, 30, CFG.followStopDist, "studs", function(v) CFG.followStopDist = v end)
    local tTpBall = addToggle(pageBall, "TP Bola Automatico", CFG.tpBallEnabled, function(v) CFG.tpBallEnabled = v end)
    local tCtrlBall = addToggle(pageBall, "Controlar Bola (WASD/E/Q)", CFG.controlBallEnabled, function(v)
        CFG.controlBallEnabled = v
        State.controlTargetBall = v and getClosestBall() or nil
    end)
    addButton(pageBall, "Teleportar para Bola Agora", teleportToClosestBall)

    -- Goleiros
    local tAutoCatch = addToggle(pageGK, "AutoCatch (GK)", CFG.autoCatchEnabled, function(v) CFG.autoCatchEnabled = v end)
    local sCatchReach = addSlider(pageGK, "Alcance Catch", 4, MAX_REACH_GK, CFG.catchReach, "studs", function(v) CFG.catchReach = v end)
    local sCatchPower = addSlider(pageGK, "Forca AutoCatch", 1, 30, CFG.catchPower, "lvl", function(v) CFG.catchPower = v end)
    local tAutoDive = addToggle(pageGK, "AutoDive (GK)", CFG.autoDiveEnabled, function(v) CFG.autoDiveEnabled = v end)
    local sDiveReach = addSlider(pageGK, "Alcance Dive", 5, MAX_REACH_GK, CFG.diveReach, "studs", function(v) CFG.diveReach = v end)
    local sDiveSpeed = addSlider(pageGK, "Velocidade AutoDive", 20, 150, CFG.diveSpeed, "spd", function(v) CFG.diveSpeed = v end)
    local sDiveUp = addSlider(pageGK, "Impulso Vertical Dive", 4, 60, CFG.diveUpForce, "up", function(v) CFG.diveUpForce = v end)

    -- Mira & Barra
    local tAimbot = addToggle(pageAim, "Aimbot Suave (Bola)", CFG.aimbotEnabled, function(v) CFG.aimbotEnabled = v end)
    local sAimSmooth = addSlider(pageAim, "Suavidade Aimbot", 5, 100, CFG.aimbotSmoothness, "%", function(v) CFG.aimbotSmoothness = v end)
    local sAimDist = addSlider(pageAim, "Distancia Maxima Aimbot", 15, 300, CFG.aimbotMaxDist, "studs", function(v) CFG.aimbotMaxDist = v end)
    local tAngleBar = addToggle(pageAim, "Angle Bar Perfect (HUD)", CFG.angleBarEnabled, function(v) CFG.angleBarEnabled = v end)
    local sAngleTarget = addSlider(pageAim, "Alvo da Barra", 1, 100, CFG.angleBarTargetPct, "%", function(v) CFG.angleBarTargetPct = v end)

    -- Visual & TPS
    addToggle(pageVisual, "Mostrar Esfera Reach", CFG.sphereEnabled, function(v) CFG.sphereEnabled = v updateReachSphere() end)
    addToggle(pageVisual, "ESP de Bolas", CFG.espEnabled, function(v) CFG.espEnabled = v if v then scanBalls(true) else clearAllESP() end end)
    addToggle(pageVisual, "ESP Apenas Treino", CFG.espTrainingOnly, function(v) CFG.espTrainingOnly = v end)
    addToggle(pageVisual, "Alerta TPS", CFG.tpsAlertEnabled, function(v) CFG.tpsAlertEnabled = v if not v and State.tpsGui then State.tpsGui.Visible = false end end)
    addToggle(pageVisual, "Spin Mode", CFG.spinEnabled, function(v) CFG.spinEnabled = v State.spinAngle = 0 end)
    addSlider(pageVisual, "Velocidade Spin", 1, 25, CFG.spinSpeed, "x", function(v) CFG.spinSpeed = v end)
    addToggle(pageVisual, "Skill Mode", CFG.skillModeEnabled, function(v) CFG.skillModeEnabled = v State.skillPhase = 0 State.skillTimer = 0 end)
    addSlider(pageVisual, "Velocidade Skill", 1, 25, CFG.skillSpeed, "x", function(v) CFG.skillSpeed = v end)
    addToggle(pageVisual, "RGB Player", CFG.rgbEnabled, function(v) CFG.rgbEnabled = v if v then startRGB() else stopRGB() end end)
    addToggle(pageVisual, "FOV Customizado", CFG.fovEnabled, function(v) CFG.fovEnabled = v applyFOV() end)
    addSlider(pageVisual, "Valor FOV", 40, 140, CFG.fovValue, "deg", function(v) CFG.fovValue = v if CFG.fovEnabled then applyFOV() end end)
    addToggle(pageVisual, "Botao Flutuante Seguir", CFG.showFloatingBallBtn, function(v)
        CFG.showFloatingBallBtn = v
        if State.uiReferences.floatBtn then State.uiReferences.floatBtn.Visible = v end
    end)
    addButton(pageVisual, "Resetar Configuracoes", function()
        for k, v in pairs(DEFAULT_CFG) do CFG[k] = v end
        stopRGB() applyFOV() updateReachSphere() updateFloatFollowButton()
        tTouch:Set(CFG.touchEnabled, true) sReach:Set(CFG.reach, true)
        tLeg:Set(CFG.legEnabled, true) sLegReach:Set(CFG.legReach, true)
        tTorso:Set(CFG.torsoEnabled, true) sTorsoReach:Set(CFG.torsoReach, true)
        tHead:Set(CFG.headEnabled, true) sHeadReach:Set(CFG.headReach, true)
        tNoCd:Set(CFG.noToolCooldown, true) tSpamTools:Set(CFG.spamToolsEnabled, true)
        tAutoBall:Set(CFG.autoBallEnabled, true) sMag:Set(CFG.magneticStrength, true)
        tKick:Set(CFG.kickEnabled, true) sKick:Set(CFG.kickPower, true)
        tFollow:Set(CFG.autoFollowEnabled, true) sFollowStop:Set(CFG.followStopDist, true)
        tTpBall:Set(CFG.tpBallEnabled, true) tCtrlBall:Set(CFG.controlBallEnabled, true)
        tAutoCatch:Set(CFG.autoCatchEnabled, true) sCatchReach:Set(CFG.catchReach, true) sCatchPower:Set(CFG.catchPower, true)
        tAutoDive:Set(CFG.autoDiveEnabled, true) sDiveReach:Set(CFG.diveReach, true) sDiveSpeed:Set(CFG.diveSpeed, true) sDiveUp:Set(CFG.diveUpForce, true)
        tAimbot:Set(CFG.aimbotEnabled, true) sAimSmooth:Set(CFG.aimbotSmoothness, true) sAimDist:Set(CFG.aimbotMaxDist, true)
        tAngleBar:Set(CFG.angleBarEnabled, true) sAngleTarget:Set(CFG.angleBarTargetPct, true)
        notify("ZUNO HUB V3.9.7", "Configuracoes resetadas.", 2)
    end)

    -- Espectar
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
                pBtn.MouseButton1Click:Connect(function() spectatePlayer(plr) end)
            end
        end
    end

    addButton(pageSpec, "Atualizar Jogadores", rebuildPlayerList)
    addButton(pageSpec, "Parar de Espectar", stopSpectate)
    rebuildPlayerList()

    -- Bolha
    local bubble = Instance.new("TextButton")
    bubble.Name = "ZUNO_Bubble"
    bubble.Size = UDim2.new(0, 48, 0, 48)
    bubble.Position = UDim2.new(0.04, 0, 0.22, 0)
    bubble.BackgroundColor3 = C_SIDE
    bubble.Text = "ZUNO\nV3.9"
    bubble.TextColor3 = C_TEXT
    bubble.Font = Enum.Font.GothamBold
    bubble.TextSize = 11
    bubble.Parent = screenGui
    Instance.new("UICorner", bubble).CornerRadius = UDim.new(1, 0)

    local draggingB, dragStartB, startPosB, downTimeB = false, nil, nil, 0
    bubble.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            draggingB = true dragStartB = inp.Position startPosB = bubble.Position downTimeB = tick()
        end
    end)
    bubble.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            if draggingB and (tick() - downTimeB < 0.25) then mainFrame.Visible = not mainFrame.Visible end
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
    floatGui.Name = "ZUNO_HUB_V39_FLOAT"
    floatGui.ResetOnSpawn = false
    attachGui(floatGui, parentGui)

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
            draggingF = true movedF = false dragStartF = inp.Position startPosF = floatBtn.Position
        end
    end)
    floatBtn.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            if draggingF and not movedF then setAutoFollow(not CFG.autoFollowEnabled) end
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
        if inp.UserInputType == Enum.UserInputType.MouseButton2 then return end
        if inp.KeyCode == CFG.keyToggleGui then
            mainFrame.Visible = not mainFrame.Visible
        elseif inp.KeyCode == CFG.keyToggleFollow then
            setAutoFollow(not CFG.autoFollowEnabled)
        end
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            onPlayerActionTriggered()
        elseif MOVE_ACTION_KEYS[inp.KeyCode] then
            if not CFG.controlBallEnabled or (inp.KeyCode ~= Enum.KeyCode.Q and inp.KeyCode ~= Enum.KeyCode.E) then
                onPlayerActionTriggered()
            end
        end
    end)

    return true
end

-- ============================================================================
-- 8. INICIALIZACAO, AUTO-FIX RTP E LOOPS
-- ============================================================================
pcall(refreshCharacter)
pcall(bindPlayerTools)
local uiOk = false
pcall(function() uiOk = buildInterface() end)
pcall(updateReachSphere)
pcall(function() scanBalls(true) end)

if LocalPlayer then
    LocalPlayer.CharacterAdded:Connect(function()
        task.wait(0.35)
        fixToolsAfterRTP(false)
        if CFG.rgbEnabled then pcall(startRGB) end
    end)
end

RunService.RenderStepped:Connect(function(delta)
    State.dt = delta or 0.016
    pcall(function()
        guardAgainstFloorSink()

        if State.spectateEnabled and State.spectateTarget then
            local tHead = State.spectateTarget.Character and State.spectateTarget.Character:FindFirstChild("Head")
            if not tHead then
                stopSpectate()
            elseif Camera then
                local goalCF = CFrame.new(tHead.Position + Vector3.new(0, 3, 5), tHead.Position)
                Camera.CFrame = Camera.CFrame:Lerp(goalCF, 0.12)
            end
        else
            stepAimbot()
        end

        stepSpamTools()
        stepAngleBar()
        stepAutoFollow()
        stepGkWindow()
        stepAutoBall()
        stepControlBall()
        stepTPBall()
        stepZonesReach()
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
        pcall(function() scanBalls(false) end)
    end
end)

notify("ZUNO HUB V3.9.7", uiOk and "Anti-afundar + Fix RTP ativo!" or "Hub carregado (verifique PlayerGui/CoreGui).", 3)
