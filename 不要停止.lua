--[[
=====================================================================
  LA HUB · 不要停止 · WindUI 版
---------------------------------------------------------------------
  界面库：WindUI（Footagesus 官方）
          https://github.com/Footagesus/WindUI
  功能：功能内核原样保留，界面只通过 getgenv() 接口驱动
  加速：三级缓存 —— 内存 → 本地文件 → 网络（5 份成品共享，只下载一次）
  用法：执行本文件 → 等界面出现 → 按 RightShift 开关
=====================================================================
]]

--// ============================================================
--// 0. 加载 WindUI —— 三级缓存加速
--//    ① getgenv 内存缓存：同一执行器会话内重复执行，秒开
--//    ② readfile 本地缓存：跨会话秒开（首次联网后自动写入）
--//    ③ 网络下载：仅首次，成功后写入 ①②
--//    想强制刷新缓存：把下面的 CACHE_TAG 改成其它值（如 v3）
--// ============================================================
local WindUI
do
    -- 锁定稳定版 1.6.53（图标走外部 lucide 包；latest 已改内置图标命名，会导致元素创建崩溃）
    local CACHE_TAG  = "v2"
    local MEM_KEY    = "__LA_WINDUI_SRC_" .. CACHE_TAG
    local CACHE_FILE = "LAHub_WindUI_" .. CACHE_TAG .. ".lua"
    local urls = {
        "https://cdn.jsdelivr.net/gh/Footagesus/WindUI@1.6.53/dist/main.lua",
        "https://raw.githubusercontent.com/Footagesus/WindUI/1.6.53/dist/main.lua",
        "https://github.com/Footagesus/WindUI/releases/download/1.6.53/main.lua",
    }
    local loader = loadstring or load

    -- 把库源码编译并运行，成功返回库对象，失败返回 nil
    local function build(body)
        if type(body) ~= "string" or #body < 1000 then return nil end
        local okChunk, chunk = pcall(loader, body)
        if not okChunk or type(chunk) ~= "function" then return nil end
        local okRun, res = pcall(chunk)
        if okRun and type(res) == "table" and type(res.CreateWindow) == "function" then
            return res
        end
        return nil
    end

    local function fromMemory()
        if getgenv == nil then return nil end
        local g = getgenv()
        local src = g[MEM_KEY]
        if type(src) == "string" then return build(src) end
        return nil
    end

    local function fromFile()
        if type(readfile) ~= "function" then return nil end
        local ok, body = pcall(readfile, CACHE_FILE)
        if not ok then return nil end
        return build(body)
    end

    local function saveCache(body)
        pcall(function()
            if getgenv ~= nil then getgenv()[MEM_KEY] = body end
        end)
        pcall(function()
            if type(writefile) == "function" then writefile(CACHE_FILE, body) end
        end)
    end

    local function fromNet()
        for _, u in ipairs(urls) do
            local okBody, body = pcall(function() return game:HttpGet(u) end)
            if okBody and type(body) == "string" and #body > 1000 then
                local lib = build(body)
                if lib then
                    saveCache(body)
                    return lib
                end
            end
        end
        return nil
    end

    -- 按速度从快到慢依次尝试
    WindUI = fromMemory() or fromFile() or fromNet()

    if not WindUI then
        warn("[LA HUB] WindUI 加载失败：本地无缓存且联网失败，请检查执行器 readfile/HttpGet 权限")
        pcall(function()
            game:GetService("StarterGui"):SetCore("SendNotification", {
                Title = "LA HUB · 不要停止",
                Text = "WindUI 加载失败，请检查网络或执行器权限后重新执行",
                Duration = 8,
            })
        end)
        return
    end
end

--// ============================================================
--// 2. 功能内核（旧版赛车自动驾驶，算法原样保留）
--//    模块安全获取+后台重试；状态诊断；RouteTune 调参接口
--// ============================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer

--// ---- 非阻塞模块获取（修复 WaitForChild 无限等待 / 链式索引崩溃）----
local function getChild(parent, name, timeout)
    if not parent then return nil end
    local ok, obj = pcall(function()
        return parent:FindFirstChild(name) or parent:WaitForChild(name, timeout or 2)
    end)
    if ok then return obj end
    return parent:FindFirstChild(name)
end
local function safeRequire(inst, fallback)
    if not inst then return fallback end
    local ok, mod = pcall(require, inst)
    if ok and type(mod) == "table" then return mod end
    return fallback
end
local PS = getChild(LocalPlayer, "PlayerScripts", 5)
local ClientFolder = getChild(PS, "Client", 2)
local ccMod = getChild(ClientFolder, "CarController", 2)
local rpMod = getChild(getChild(getChild(ReplicatedStorage, "Shared", 2), "Rules", 2), "RoadPath", 2)
local wcMod = getChild(getChild(getChild(ReplicatedStorage, "Shared", 2), "Config", 2), "World", 2)

local STUB_BUILD = function() return nil end
local CarController = safeRequire(ccMod, { state = { car = nil }, __stub = true })
local RoadPath      = safeRequire(rpMod, { build = STUB_BUILD, __stub = true })
local WorldConfig   = safeRequire(wcMod, { __stub = true })

local listenerConfig = nil
local listenerModule = getChild(getChild(getChild(ReplicatedStorage, "Shared", 2), "Config", 2), "Listener", 2)
if listenerModule then
    local listenerSuccess, listenerValue = pcall(require, listenerModule)
    if listenerSuccess and type(listenerValue) == "table" then
        listenerConfig = listenerValue
    end
end

local quietSpeed = 46
if listenerConfig and type(listenerConfig.Quiet) == "number" then
    quietSpeed = listenerConfig.Quiet - 2
end
local maximumSpeed = 125
local minimumSpeed = 62
local alertSpeed = quietSpeed
local acceleration = 150
local maximumYawRate = 3.2
local lookAhead = 12
local yawGain = 4.0
local snapDistance = 70
local stallTime = 0.9
local mapWatchInterval = 2
local glowGuardInterval = 0.5

local pathData = nil
local pathSamples = nil
local pathSampleCount = 0
local pathSampleSpacing = 4
local currentSampleIndex = 1
local currentSpeed = 0
local progressPercent = 0
local stallTimer = 0
local stallStage = 0
local offPathTimer = 0
local glowGuardTimer = 0
local promptGuis = {}
local promptRefreshTimer = 0
local holdKeyPressed = false
local holdClickPressed = false
local heldKeyCode = nil
local forcedKeyCode = nil

if not getgenv().__routeNamecallHooked then
    getgenv().__routeNamecallHooked = true
    local rawMetatable = getrawmetatable(game)
    local originalNamecall = rawMetatable.__namecall
    setreadonly(rawMetatable, false)
    rawMetatable.__namecall = newcclosure(function(self, ...)
        if forcedKeyCode ~= nil and getnamecallmethod() == "IsKeyDown" then
            local firstArgument = ...
            if firstArgument == forcedKeyCode then
                return true
            end
        end
        return originalNamecall(self, ...)
    end)
    setreadonly(rawMetatable, true)
end
local isRunning = false
local activeMapSignature = ""
local listenerGui = nil
local listenerLabels = {}
local listenerRefreshTimer = 0
local alertHoldTimer = 0
local caughtScreen = nil
local finishScreen = nil

local function wrapAngle(angle)
    while angle > math.pi do angle = angle - 2 * math.pi end
    while angle < -math.pi do angle = angle + 2 * math.pi end
    return angle
end

local function sampleHeading(sample)
    return math.atan2(sample.fx or 0, -(sample.fz or -1))
end

local function buildRoadPath()
    local success, built = pcall(function()
        return RoadPath.build(WorldConfig)
    end)
    if not success or type(built) ~= "table" or type(built.samples) ~= "table" then
        pathData = nil
        pathSamples = nil
        pathSampleCount = 0
        return false
    end
    if #built.samples <= 50 or (built.length or 0) <= 500 then
        pathData = nil
        pathSamples = nil
        pathSampleCount = 0
        return false
    end
    pathData = built
    pathSamples = built.samples
    pathSampleCount = #pathSamples
    local spacing = pathSampleCount > 1 and (pathSamples[2].s - pathSamples[1].s) or 4
    if spacing <= 0 then spacing = 4 end
    pathSampleSpacing = spacing
    currentSampleIndex = 1
    stallTimer = 0
    offPathTimer = 0
    return true
end

local function computeMapSignature()
    local pieces = { tostring(game.PlaceId) }
    local mapFolder = Workspace:FindFirstChild("Map")
    if mapFolder then
        for _, child in ipairs(mapFolder:GetChildren()) do
            pieces[#pieces + 1] = child.Name
        end
    end
    local roadFloor = Workspace:FindFirstChild("RoadFloor")
    if roadFloor then
        local parts = roadFloor:GetChildren()
        pieces[#pieces + 1] = tostring(#parts)
        local firstPart = parts[1]
        if firstPart and firstPart:IsA("BasePart") then
            pieces[#pieces + 1] = string.format("%.0f,%.0f", firstPart.Position.X, firstPart.Position.Z)
        end
    end
    return table.concat(pieces, "|")
end

local function findNearestSampleIndex(position)
    local bestIndex = currentSampleIndex
    local bestDistance = math.huge
    local lowestIndex = math.max(1, currentSampleIndex - 80)
    local highestIndex = math.min(pathSampleCount, currentSampleIndex + 80)
    for index = lowestIndex, highestIndex do
        local sample = pathSamples[index]
        local offsetX = sample.x - position.X
        local offsetZ = sample.z - position.Z
        local distance = offsetX * offsetX + offsetZ * offsetZ
        if distance < bestDistance then
            bestDistance = distance
            bestIndex = index
        end
    end
    if bestDistance > 6400 then
        for index = 1, pathSampleCount do
            local sample = pathSamples[index]
            local offsetX = sample.x - position.X
            local offsetZ = sample.z - position.Z
            local distance = offsetX * offsetX + offsetZ * offsetZ
            if distance < bestDistance then
                bestDistance = distance
                bestIndex = index
            end
        end
    end
    currentSampleIndex = bestIndex
    return bestIndex, math.sqrt(bestDistance)
end

local function refreshListenerLabels()
    listenerRefreshTimer = 0.4
    listenerLabels = {}
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not listenerGui or not listenerGui.Parent then
        listenerGui = playerGui and playerGui:FindFirstChild("Listener")
    end
    if listenerGui then
        for _, descendant in ipairs(listenerGui:GetDescendants()) do
            if descendant:IsA("TextLabel") then
                listenerLabels[#listenerLabels + 1] = descendant
            end
        end
    end
end

local function listenerIsAlerting(deltaTime)
    listenerRefreshTimer = listenerRefreshTimer - deltaTime
    if listenerRefreshTimer <= 0 then
        refreshListenerLabels()
    end
    if not listenerGui or not listenerGui.Enabled then
        alertHoldTimer = 0
        return false
    end
    local alerting = false
    for index = 1, #listenerLabels do
        local label = listenerLabels[index]
        if label.Parent and label.Visible then
            local text = label.Text or ""
            if string.find(text, "HEAR") ~= nil or string.find(text, "LISTEN") ~= nil then
                alerting = true
                break
            end
        end
    end
    if alerting then
        alertHoldTimer = 1.2
    elseif alertHoldTimer > 0 then
        alertHoldTimer = alertHoldTimer - deltaTime
        alerting = alertHoldTimer > 0
    end
    return alerting
end

local function runHasEnded()
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not playerGui then return false end
    if not caughtScreen or not caughtScreen.Parent then
        caughtScreen = playerGui:FindFirstChild("Caught")
    end
    if not finishScreen or not finishScreen.Parent then
        finishScreen = playerGui:FindFirstChild("Finish")
    end
    if caughtScreen then
        if caughtScreen:IsA("ScreenGui") then
            if caughtScreen.Enabled then return true end
        elseif caughtScreen.Visible then
            return true
        end
    end
    if finishScreen then
        if finishScreen:IsA("ScreenGui") then
            return finishScreen.Enabled
        end
        return finishScreen.Visible == true
    end
    return false
end

local function guardScreenGlow(deltaTime)
    glowGuardTimer = glowGuardTimer - deltaTime
    if glowGuardTimer > 0 then return end
    glowGuardTimer = glowGuardInterval
    for _, effect in ipairs(Lighting:GetChildren()) do
        if effect:IsA("ColorCorrectionEffect") and effect.Brightness > 0.15 then
            effect.Brightness = 0.15
            effect.Contrast = 0
            effect.Saturation = 0
            effect.TintColor = Color3.fromRGB(255, 255, 255)
        end
    end
end

local function refreshPromptGuis()
    promptRefreshTimer = 0.5
    promptGuis = {}
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not playerGui then return end
    for _, name in ipairs({ "WindowCrank", "CrawlerDoor", "Flashlight", "MusicBoxPrompt" }) do
        local gui = playerGui:FindFirstChild(name)
        if gui then
            promptGuis[#promptGuis + 1] = gui
        end
    end
end

local function setHeldKey(keyCode)
    if heldKeyCode == keyCode then
        forcedKeyCode = keyCode
        return
    end
    if heldKeyCode then
        local previousKey = heldKeyCode
        pcall(function()
            VirtualInputManager:SendKeyEvent(false, previousKey, false, game)
        end)
    end
    heldKeyCode = keyCode
    forcedKeyCode = keyCode
    if keyCode then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
        end)
    end
end

local function setHeldClick(pressed)
    if holdClickPressed == pressed then return end
    holdClickPressed = pressed
    pcall(function()
        VirtualInputManager:SendMouseButtonEvent(0, 0, 0, pressed, game, 0)
    end)
end

local function findPromptKey(gui)
    for _, descendant in ipairs(gui:GetDescendants()) do
        if descendant:IsA("TextLabel") then
            local text = descendant.Text or ""
            if descendant.Name == "Letter" then
                local singleLetter = string.match(text, "^%s*([A-Z])%s*$")
                if singleLetter and Enum.KeyCode[singleLetter] then
                    return Enum.KeyCode[singleLetter]
                end
            end
            local letter = string.match(text, "HOLD%s*([A-Z])")
            if letter and Enum.KeyCode[letter] then
                return Enum.KeyCode[letter]
            end
        end
    end
    return Enum.KeyCode.G
end

local function updateHoldPrompts(deltaTime)
    promptRefreshTimer = promptRefreshTimer - deltaTime
    if promptRefreshTimer <= 0 then
        refreshPromptGuis()
    end
    local pressedKey = nil
    local needClick = false
    for index = 1, #promptGuis do
        local gui = promptGuis[index]
        local visible = false
        if gui:IsA("ScreenGui") then
            visible = gui.Enabled
        else
            local ok, value = pcall(function() return gui.Visible end)
            visible = ok and value == true
        end
        if visible then
            if gui.Name == "MusicBoxPrompt" then
                needClick = true
            else
                local promptKey = findPromptKey(gui)
                if promptKey then
                    pressedKey = promptKey
                elseif not pressedKey then
                    pressedKey = Enum.KeyCode.G
                end
            end
        end
    end
    setHeldKey(pressedKey)
    setHeldClick(needClick)
end

local function driveFrame(deltaTime)
    local car = CarController.state.car
    if not car then return end
    local chassis = car:FindFirstChild("Chassis") or car.PrimaryPart
    if not chassis then return end

    guardScreenGlow(deltaTime)
    updateHoldPrompts(deltaTime)

    if not pathSamples then return end

    if runHasEnded() then
        chassis.AssemblyLinearVelocity = Vector3.new(0, chassis.AssemblyLinearVelocity.Y, 0)
        chassis.AssemblyAngularVelocity = Vector3.zero
        return
    end

    local position = chassis.Position
    local velocity = chassis.AssemblyLinearVelocity
    local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude

    local nearestIndex, lateralDistance = findNearestSampleIndex(position)
    progressPercent = (pathSamples[nearestIndex].s or 0) / pathData.length * 100

    if nearestIndex >= pathSampleCount - 2 then
        local lastSample = pathSamples[pathSampleCount]
        local finalDirection = Vector3.new(lastSample.fx or 0, 0, lastSample.fz or -1)
        finalDirection = finalDirection.Unit
        chassis.AssemblyLinearVelocity = Vector3.new(finalDirection.X * 110, velocity.Y, finalDirection.Z * 110)
        chassis.AssemblyAngularVelocity = Vector3.zero
        return
    end

    if lateralDistance > snapDistance then
        if lateralDistance > 200 then
            offPathTimer = offPathTimer + deltaTime
            if offPathTimer > 4 then
                offPathTimer = 0
                buildRoadPath()
            end
            return
        end
        local nearestSample = pathSamples[nearestIndex]
        chassis.CFrame = CFrame.new(nearestSample.x, nearestSample.y + 3, nearestSample.z)
        return
    end
    offPathTimer = 0

    local aheadIndex = math.min(pathSampleCount, nearestIndex + lookAhead)
    local headingDelta = math.abs(wrapAngle(sampleHeading(pathSamples[aheadIndex]) - sampleHeading(pathSamples[nearestIndex])))
    local arcLength = math.max(pathSampleSpacing * (aheadIndex - nearestIndex), 1)
    local curvature = headingDelta / arcLength

    local speedLimit = maximumSpeed
    if curvature > 0.0001 then
        speedLimit = math.clamp(maximumYawRate / curvature, minimumSpeed, maximumSpeed)
    end
    if listenerIsAlerting(deltaTime) then
        speedLimit = math.min(speedLimit, alertSpeed)
    end

    local speedDelta = math.clamp(speedLimit - horizontalSpeed, -acceleration * deltaTime * 2.5, acceleration * deltaTime)
    currentSpeed = math.max(0, horizontalSpeed + speedDelta)

    local targetSample = pathSamples[aheadIndex]
    local direction = Vector3.new(targetSample.x - position.X, 0, targetSample.z - position.Z)
    if direction.Magnitude < 0.001 then
        direction = Vector3.new(targetSample.fx or 0, 0, targetSample.fz or -1)
    end
    direction = direction.Unit

    chassis.AssemblyLinearVelocity = Vector3.new(direction.X * currentSpeed, velocity.Y, direction.Z * currentSpeed)

    local lookVector = chassis.CFrame.LookVector
    local flatLook = Vector3.new(lookVector.X, 0, lookVector.Z)
    if flatLook.Magnitude > 0.001 then
        flatLook = flatLook.Unit
        local yawError = math.atan2(flatLook:Cross(direction).Y, flatLook:Dot(direction))
        chassis.AssemblyAngularVelocity = Vector3.new(0, yawError * yawGain, 0)
    end

    if horizontalSpeed < 3 then
        stallTimer = stallTimer + deltaTime
        if stallTimer > stallTime then
            stallTimer = 0
            stallStage = math.min(stallStage + 1, 5)
            local skipSamples = 4 + stallStage * 9
            local liftHeight = 4 + stallStage * 3
            local skipIndex = math.min(pathSampleCount, nearestIndex + skipSamples)
            local skipSample = pathSamples[skipIndex]
            chassis.CanCollide = false
            chassis.CFrame = CFrame.new(skipSample.x, skipSample.y + liftHeight, skipSample.z)
            local skipDirection = Vector3.new(skipSample.fx or 0, 0, skipSample.fz or -1)
            chassis.AssemblyLinearVelocity = Vector3.new(skipDirection.X * 110, 0, skipDirection.Z * 110)
            chassis.AssemblyAngularVelocity = Vector3.zero
            task.delay(0.5 + stallStage * 0.25, function()
                if chassis and chassis.Parent then
                    chassis.CanCollide = true
                end
            end)
        end
    else
        stallTimer = 0
        if horizontalSpeed > 25 then
            stallStage = 0
        end
    end
end

local function startDriving()
    isRunning = true
    stallTimer = 0
end

local function stopDriving()
    isRunning = false
    setHeldKey(false)
    setHeldClick(false)
    local car = CarController.state.car
    local chassis = car and car:FindFirstChild("Chassis")
    if chassis then
        chassis.AssemblyLinearVelocity = Vector3.new(0, chassis.AssemblyLinearVelocity.Y, 0)
        chassis.AssemblyAngularVelocity = Vector3.zero
    end
end

RunService.Heartbeat:Connect(function(deltaTime)
    if not isRunning then return end
    local success, message = pcall(driveFrame, deltaTime)
    if not success then
        warn(tostring(message))
    end
end)

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.F2 then
        if isRunning then
            stopDriving()
        else
            startDriving()
        end
    end
end)

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(1)
    currentSampleIndex = 1
    stallTimer = 0
    offPathTimer = 0
end)

task.spawn(function()
    local pendingSignature = nil
    while true do
        task.wait(mapWatchInterval)
        local signature = computeMapSignature()
        if signature == activeMapSignature then
            pendingSignature = nil
        elseif pendingSignature == signature then
            pendingSignature = nil
            activeMapSignature = signature
            buildRoadPath()
        else
            pendingSignature = signature
        end
    end
end)

activeMapSignature = computeMapSignature()
buildRoadPath()
refreshListenerLabels()

--// ---- 后台模块重试：模块晚到时自动重建赛道路径 ----
getgenv().__RouteOldRetryGen = (getgenv().__RouteOldRetryGen or 0) + 1
local RETRY_GEN = getgenv().__RouteOldRetryGen
task.spawn(function()
    local tries = 0
    while getgenv().__RouteOldRetryGen == RETRY_GEN do
        task.wait(1)
        tries = tries + 1
        if tries > 300 then break end
        if CarController.__stub or RoadPath.__stub or WorldConfig.__stub then
            local newCC = safeRequire(getChild(getChild(getChild(LocalPlayer, "PlayerScripts", 1), "Client", 1), "CarController", 1), nil)
            local newRP = safeRequire(getChild(getChild(getChild(ReplicatedStorage, "Shared", 1), "Rules", 1), "RoadPath", 1), nil)
            local newWC = safeRequire(getChild(getChild(getChild(ReplicatedStorage, "Shared", 1), "Config", 1), "World", 1), nil)
            local changed = false
            if CarController.__stub and newCC and type(newCC.state) == "table" then CarController = newCC; changed = true end
            if RoadPath.__stub and newRP and type(newRP.build) == "function" then RoadPath = newRP; changed = true end
            if WorldConfig.__stub and newWC and type(newWC) == "table" then WorldConfig = newWC; changed = true end
            if changed then
                pcall(buildRoadPath)
                if not RoadPath.__stub and pathSamples then
                    warn("[RouteAuto] 游戏模块已就绪，赛道路径已构建，样本数=" .. tostring(pathSampleCount))
                end
            end
        else
            break
        end
    end
end)

--// ---- 供 UI 调用的调参接口（不改内核算法）----
getgenv().RouteTune = {
    setSpeed = function(max, min)
        if max ~= nil then maximumSpeed = math.max(20, math.floor(tonumber(max) or maximumSpeed)) end
        if min ~= nil then minimumSpeed = math.max(10, math.min(maximumSpeed, math.floor(tonumber(min) or minimumSpeed))) end
        return maximumSpeed, minimumSpeed
    end,
    setYaw = function(v) if v ~= nil then maximumYawRate = math.max(0.5, tonumber(v) or maximumYawRate) end return maximumYawRate end,
    setLookAhead = function(v) if v ~= nil then lookAhead = math.max(2, math.floor(tonumber(v) or lookAhead)) end return lookAhead end,
    setYawGain = function(v) if v ~= nil then yawGain = math.max(0.1, tonumber(v) or yawGain) end return yawGain end,
    get = function()
        return { max = maximumSpeed, min = minimumSpeed, yaw = maximumYawRate,
                 look = lookAhead, gain = yawGain }
    end,
}

getgenv().RouteAutoRun = {
    start = startDriving,
    stop = stopDriving,
    status = function()
        local car = CarController.state.car
        local chassis = car and car:FindFirstChild("Chassis")
        local speed = 0
        if chassis then
            local velocity = chassis.AssemblyLinearVelocity
            speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
        end
        local modState = (CarController.__stub or RoadPath.__stub or WorldConfig.__stub) and "模块未就绪(等待游戏加载)" or "模块已就绪"
        local carState = car and "已检测到车辆" or "未检测到车辆(请坐进车)"
        local pathState = pathSamples and "路径OK" or "无路径"
        return string.format("running=%s speed=%.0f target=%.0f progress=%.1f%% samples=%d | %s | %s | %s",
            tostring(isRunning), speed, currentSpeed, progressPercent, pathSampleCount, modState, carState, pathState)
    end
}

startDriving()

--// ============================================================
--// 3. 界面：WindUI —— 不要停止 · 赛车自动驾驶（旧版内核）
--//    功能内核原样保留；这里通过 RouteAutoRun / RouteTune 接口驱动
--// ============================================================
local RT = getgenv()
local alive = true
local init = true

local function toast(title, content, icon)
    pcall(function()
        WindUI:Notify({
            Title = tostring(title or "LA HUB"),
            Content = tostring(content or ""),
            Icon = icon or "info",
            Duration = 4,
        })
    end)
end

local function safe(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then warn("[LA HUB] 界面回调异常：" .. tostring(err)) end
    end
end

local WindowCfg = {
    Title = "LA HUB · 不要停止",
    Icon = "car-front",
    Author = "LA HUB",
    Folder = "LA_HUB_RaceOld",
    Size = UDim2.fromOffset(560, 430),
    Transparent = true,
    AutoScale = true,
    Resizable = false,
    SideBarWidth = 168,
    HideSearchBar = true,
    ScrollBarEnabled = true,
    ToggleKey = Enum.KeyCode.RightShift,
    OpenButton = {
        Title = "LA HUB",
        Icon = "gauge",
        CornerRadius = UDim.new(0, 10),
        StrokeThickness = 3,
        Color = ColorSequence.new(Color3.fromHex("FF0F7B"), Color3.fromHex("F89B29")),
        Enabled = true,
        Draggable = true,
    },
}

local Window
do
    local ok, w = pcall(function() return WindUI:CreateWindow(WindowCfg) end)
    if ok and type(w) == "table" then Window = w end
    if not Window then
        local fallback = {
            Title = WindowCfg.Title, Icon = WindowCfg.Icon, Author = WindowCfg.Author,
            Folder = WindowCfg.Folder, Size = WindowCfg.Size, Transparent = true,
            AutoScale = true, ToggleKey = WindowCfg.ToggleKey,
            HideSearchBar = true, ScrollBarEnabled = true,
        }
        local ok2, w2 = pcall(function() return WindUI:CreateWindow(fallback) end)
        if ok2 and type(w2) == "table" then Window = w2 end
    end
end

if not Window then
    warn("[LA HUB] WindUI 窗口创建失败")
    return
end

local TabDrive = Window:Tab({ Title = "驾驶控制", Icon = "ship-wheel", Desc = "开关 · 速度 · 寻路" })
local TabInfo  = Window:Tab({ Title = "运行状态", Icon = "activity", Desc = "实时遥测与总开关" })

local function tune()
    return type(RT.RouteTune) == "table" and RT.RouteTune or nil
end
local cfg = tune() and tune().get() or {}

--// ---------- 驾驶控制 ----------
local SecRun = TabDrive:Section({ Title = "自动驾驶", Icon = "power", Opened = true })

SecRun:Toggle({
    Title = "自动驾驶",
    Desc = "加载即启动；关掉后停止接管车辆",
    Icon = "ship-wheel",
    Value = true,
    Callback = safe(function(on)
        if init then return end
        if RT.RouteAutoRun then
            if on then RT.RouteAutoRun.start() else RT.RouteAutoRun.stop() end
        end
        toast("自动驾驶", on and "已开启" or "已关闭", on and "check" or "octagon-x")
    end),
})

local SecSpeed = TabDrive:Section({ Title = "速度调节", Icon = "gauge", Opened = true })

SecSpeed:Slider({
    Title = "最高车速",
    Desc = "巡航速度上限（studs/s）",
    Value = { Min = 40, Max = 400, Default = cfg.max or 125 },
    Step = 5,
    Callback = safe(function(v)
        local t = tune()
        if t and t.setSpeed then t.setSpeed(v, nil) end
    end),
})

SecSpeed:Slider({
    Title = "最低车速",
    Desc = "转弯时减速下限",
    Value = { Min = 20, Max = 200, Default = cfg.min or 62 },
    Step = 2,
    Callback = safe(function(v)
        local t = tune()
        if t and t.setSpeed then t.setSpeed(nil, v) end
    end),
})

local SecPath = TabDrive:Section({ Title = "寻路调参", Icon = "route", Opened = false })

SecPath:Slider({
    Title = "最大转向速率",
    Desc = "越大转弯越急",
    Value = { Min = 0.5, Max = 8, Default = cfg.yaw or 3.2 },
    Step = 0.1,
    Callback = safe(function(v) local t=tune() if t and t.setYaw then t.setYaw(v) end end),
})

SecPath:Slider({
    Title = "前瞻采样数",
    Desc = "预判前方路径点的数量",
    Value = { Min = 2, Max = 40, Default = cfg.look or 12 },
    Step = 1,
    Callback = safe(function(v) local t=tune() if t and t.setLookAhead then t.setLookAhead(v) end end),
})

SecPath:Slider({
    Title = "转向增益",
    Desc = "转向响应强度",
    Value = { Min = 0.5, Max = 10, Default = cfg.gain or 4.0 },
    Step = 0.1,
    Callback = safe(function(v) local t=tune() if t and t.setYawGain then t.setYawGain(v) end end),
})

--// ---------- 运行状态 ----------
local paraState = TabInfo:Paragraph({ Title = "内核状态", Desc = "读取中…" })

local SecOps = TabInfo:Section({ Title = "总控", Icon = "power", Opened = true })

SecOps:Button({
    Title = "刷新遥测",
    Desc = "立即读取一次状态与统计",
    Icon = "refresh-cw",
    Callback = safe(function()
        local t = ""
        pcall(function() t = RT.RouteAutoRun and RT.RouteAutoRun.status() or "" end)
        pcall(function() paraState:SetDesc(t ~= "" and t or "读取中…") end)
        toast("遥测", "已刷新", "bar-chart-3")
    end),
})

SecOps:Button({
    Title = "停止全部",
    Desc = "停止自动驾驶循环",
    Icon = "octagon-x",
    Color = Color3.fromHex("#EF4F1D"),
    Callback = safe(function()
        if RT.RouteAutoRun then RT.RouteAutoRun.stop() end
        toast("停止", "已停止自动驾驶", "octagon-x")
    end),
})

SecOps:Button({
    Title = "关闭界面",
    Desc = "销毁窗口（功能不受影响）",
    Icon = "x",
    Callback = safe(function()
        alive = false
        pcall(function() Window:Destroy() end)
    end),
})

task.spawn(function()
    while alive do
        task.wait(1)
        local t = ""
        pcall(function() t = RT.RouteAutoRun and RT.RouteAutoRun.status() or "" end)
        if t ~= "" then pcall(function() paraState:SetDesc(t) end) end
    end
end)

init = false
