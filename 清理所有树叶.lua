--[[
=====================================================================
  LA HUB · 清理所有枫叶 · WindUI 版
---------------------------------------------------------------------
  界面库：WindUI 1.6.53（Footagesus 官方）三级缓存加速
  功能：原功能内核原样保留（自动拾取 / 自动出售 / 自动寻叶 / 只在解锁
        区域拾取 / 一键出售 / 移速 / 飞行 / 穿墙）
  实现：移除原 Obsidian + XJWCompat 桥接，改为真 WindUI + 轻参数适配
  用法：执行本文件 → 等界面出现 → 按 RightShift 开关
=====================================================================
]]

--// ============================================================
--// 加载 WindUI —— 三级缓存加速（内存 → 本地文件 → 网络）
--// 锁定稳定版 1.6.53
--// ============================================================
local WindUI
do
    local CACHE_TAG  = "v2"
    local MEM_KEY    = "__LA_WINDUI_SRC_" .. CACHE_TAG
    local CACHE_FILE = "LAHub_WindUI_" .. CACHE_TAG .. ".lua"
    local urls = {
        "https://cdn.jsdelivr.net/gh/Footagesus/WindUI@1.6.53/dist/main.lua",
        "https://raw.githubusercontent.com/Footagesus/WindUI/1.6.53/dist/main.lua",
        "https://github.com/Footagesus/WindUI/releases/download/1.6.53/main.lua",
    }
    local loader = loadstring or load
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
        local src = getgenv()[MEM_KEY]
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
        pcall(function() if getgenv ~= nil then getgenv()[MEM_KEY] = body end end)
        pcall(function() if type(writefile) == "function" then writefile(CACHE_FILE, body) end end)
    end
    local function fromNet()
        for _, u in ipairs(urls) do
            local okBody, body = pcall(function() return game:HttpGet(u) end)
            if okBody and type(body) == "string" and #body > 1000 then
                local lib = build(body)
                if lib then saveCache(body) return lib end
            end
        end
        return nil
    end
    WindUI = fromMemory() or fromFile() or fromNet()
    if not WindUI then
        warn("[LA HUB] WindUI 加载失败：本地无缓存且联网失败，请检查执行器 readfile/HttpGet 权限")
        pcall(function()
            game:GetService("StarterGui"):SetCore("SendNotification", {
                Title = "LA HUB", Text = "WindUI 加载失败，请检查网络或执行器权限后重新执行", Duration = 8,
            })
        end)
        return
    end
end

--// ============================================================
--// 1. WindUI 轻适配层
--//    功能内核完全不动：它靠 Refs + Callback 闭包运作，不读控件值。
--//    这里把 WindUI 变量包装成代理，拦截 CreateWindow，并把源码用的
--//    Default / Increment 字段规整成 WindUI 1.6.53 标准参数
--//    （Value / Step），确保所有控件创建零异常。
--// ============================================================
local function safeCall(fn, ...)
    local ok, res = pcall(fn, ...)
    if ok then return res end
    return nil
end

local RealWindUI = WindUI

local function wrapSection(sec)
    if type(sec) ~= "table" then return sec end
    local w = setmetatable({}, { __index = sec })
    function w:Toggle(info)
        local t = type(info) == "table" and info or { Title = tostring(info) }
        local c = {}
        for k, v in pairs(t) do c[k] = v end
        if c.Value == nil then c.Value = c.Default end
        c.Default = nil
        return safeCall(function() return sec:Toggle(c) end)
    end
    function w:Slider(info)
        local t = type(info) == "table" and info or {}
        local c = {}
        for k, v in pairs(t) do c[k] = v end
        if c.Step == nil and type(c.Increment) == "number" then c.Step = c.Increment end
        c.Increment = nil
        return safeCall(function() return sec:Slider(c) end)
    end
    function w:Input(info)
        local t = type(info) == "table" and info or {}
        local c = {}
        for k, v in pairs(t) do c[k] = v end
        if c.Value == nil and c.Default ~= nil then c.Value = tostring(c.Default) end
        return safeCall(function() return sec:Input(c) end)
    end
    return w
end

local function wrapTab(tab)
    if type(tab) ~= "table" then return tab end
    local w = setmetatable({}, { __index = tab })
    function w:Section(info)
        local real = safeCall(function() return tab:Section(info) end)
        return wrapSection(real)
    end
    function w:Toggle(info)
        local t = type(info) == "table" and info or { Title = tostring(info) }
        local c = {}
        for k, v in pairs(t) do c[k] = v end
        if c.Value == nil then c.Value = c.Default end
        c.Default = nil
        return safeCall(function() return tab:Toggle(c) end)
    end
    function w:Slider(info)
        local t = type(info) == "table" and info or {}
        local c = {}
        for k, v in pairs(t) do c[k] = v end
        if c.Step == nil and type(c.Increment) == "number" then c.Step = c.Increment end
        c.Increment = nil
        return safeCall(function() return tab:Slider(c) end)
    end
    function w:Input(info)
        local t = type(info) == "table" and info or {}
        local c = {}
        for k, v in pairs(t) do c[k] = v end
        if c.Value == nil and c.Default ~= nil then c.Value = tostring(c.Default) end
        return safeCall(function() return tab:Input(c) end)
    end
    return w
end

local function wrapWindow(win)
    if type(win) ~= "table" then return win end
    local w = setmetatable({}, { __index = win })
    function w:Tab(info)
        local real = safeCall(function() return win:Tab(info) end)
        return wrapTab(real)
    end
    return w
end

WindUI = setmetatable({}, { __index = RealWindUI })
function WindUI:CreateWindow(cfg)
    cfg = cfg or {}
    local full = {
        Title = tostring(cfg.Title or "清理所有枫叶"),
        Icon = cfg.Icon or "leaf",
        Author = tostring(cfg.Author or "LA HUB"),
        Folder = "LAHub_LeafCleaner",
        Size = UDim2.fromOffset(560, 480),
        ToggleKey = Enum.KeyCode.RightShift,
        Transparent = true,
        AutoScale = true,
        Resizable = false,
        SideBarWidth = 168,
        HideSearchBar = true,
        ScrollBarEnabled = true,
    }
    local real = safeCall(function() return RealWindUI:CreateWindow(full) end)
    return wrapWindow(real)
end

--// ============================================================
--// 2. 功能内核（清理所有枫叶 · 原样保留）
--// ============================================================
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

local Refs = {
    LeafSim = nil,
    LeafFolder = nil,
    CollectMany = nil,
    EmptyBackpack = nil,
    Dumpsters = nil,
    UserIntent = false,
    AutoSell = false,
    AutoFarm = false,
    AntiOutOfBounds = false,
    AccelEnabled = true,
    AccelIntervalSpeed = 0.001,
    AccelDuration = 1,
    AccelRestTime = 0.09,
    AccelCycleStart = tick(),
    PausedByBag = false,
    ScanRadius = 20,
    MaxBatch = 100,
    CollectInterval = 0.02,
    SellDelay = 0.2,
    SellTpCooldown = 0.15,
    TpStayDuration = 4,
    LastTpTime = 0,
    LastSafeCFrame = nil,
    MaxTpDistance = 200,
    WalkEnabled = false,
    WalkValue = 24,
    FlyEnabled = false,
    FlySpeed = 60,
    NoClip = false,
    UiBody = nil,
    UiScreen = nil,
    StatusPara = nil,
    OriginCFrame = nil,
    IsTeleporting = false,
}

local leafQueryParams = OverlapParams.new()
leafQueryParams.FilterType = Enum.RaycastFilterType.Include
leafQueryParams.MaxParts = 200

local function Notify(tt, tx)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {Title = tt, Text = tx, Duration = 5})
    end)
end

local Window = WindUI:CreateWindow({
Title = "LA︱清理树叶",
Author = "LA",
})

Window:EditOpenButton({
    Title = "清理所有枫叶",
    Icon = "leaf",
    CornerRadius = UDim.new(0, 16),
    StrokeThickness = 2,
    Color = ColorSequence.new(Color3.fromHex("FF6B6B")),
    Draggable = true,
})

local TimeTag = Window:Tag({
    Title = "00:00",
    Color = Color3.fromRGB(255, 255, 255),
})

task.spawn(function()
    local hue = 0
    while true do
        local now = os.date("*t")
        hue = (hue + 0.01) % 1
        TimeTag:SetTitle(string.format("%02d:%02d", now.hour, now.min))
        TimeTag:SetColor(Color3.fromHSV(hue, 1, 1))
        task.wait(1)
    end
end)

Window:Tag({
    Title = "清理所有枫叶🍁",
    Color = Color3.fromHex("#7FDBFF"),
})

local Tab = Window:Tab({
    Title = "主功能",
    Icon = "leaf",
})

Tab:Section({ Title = "状态", TextXAlignment = "Left", TextSize = 17 })
local StatusPara = Tab:Paragraph({
    Title = "运行状态",
    Desc = "状态：加载中...",
})
Refs.StatusPara = StatusPara

local function getRoot()
    local char = LocalPlayer.Character
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart")
end

local function findNearestUnlockedLeaf(pos, radius)
    if not Refs.LeafSim or not Refs.LeafFolder then return nil end
    leafQueryParams.FilterDescendantsInstances = { Refs.LeafFolder }
    local parts = workspace:GetPartBoundsInRadius(pos, radius, leafQueryParams)
    local canUseLeaf = Refs.LeafSim.canUseLeaf
    local nearest, minDist = nil, math.huge
    for _, part in ipairs(parts) do
        if part.Parent == Refs.LeafFolder and part:IsA("BasePart") then
            local d = (part.Position - pos).Magnitude
            if d < minDist then
                local ok, usable = pcall(canUseLeaf, part)
                if ok and usable then
                    minDist = d
                    nearest = part
                end
            end
        end
    end
    return nearest
end

local function isPositionSafe(pos)
    return findNearestUnlockedLeaf(pos, 30) ~= nil
end

local function countUnlockedLeavesNear(pos, radius)
    if not Refs.LeafSim or not Refs.LeafFolder then return 0 end
    leafQueryParams.FilterDescendantsInstances = { Refs.LeafFolder }
    local parts = workspace:GetPartBoundsInRadius(pos, radius, leafQueryParams)
    local count = 0
    local canUseLeaf = Refs.LeafSim.canUseLeaf
    for _, part in ipairs(parts) do
        if part.Parent == Refs.LeafFolder then
            local ok, usable = pcall(canUseLeaf, part)
            if ok and usable then
                count = count + 1
            end
        end
    end
    return count
end

local function isDumpsterUnlocked(dumpster)
    local LeafSim = Refs.LeafSim
    if not LeafSim then return false end
    if not LeafSim.ranked or not LeafSim.ranked.canUse then return false end
    local ok, result = pcall(function() return LeafSim.ranked.canUse(LocalPlayer, dumpster) end)
    if ok then return result end
    return false
end

local function getDumpsterPos(dumpster)
    local leaves = dumpster:FindFirstChild("Leaves")
    if leaves and leaves:IsA("BasePart") then
        return leaves.Position
    end
    local ok, bb = pcall(function() return dumpster:GetBoundingBox() end)
    if ok then return bb.Position end
    return nil
end

local function strictIsDumpsterUnlocked(dumpster)
    if not isDumpsterUnlocked(dumpster) then return false end
    local pos = getDumpsterPos(dumpster)
    if not pos then return false end
    return findNearestUnlockedLeaf(pos, 30) ~= nil
end

local function safeTeleport(targetPos)
    local hrp = getRoot()
    if not hrp then return false end
    local originalCFrame = hrp.CFrame
    local targetCFrame = CFrame.new(targetPos + Vector3.new(0, 3, 0))
    pcall(function() hrp.CFrame = targetCFrame end)
    task.wait(0.15)
    local hrp2 = getRoot()
    if not hrp2 then return false end
    local actualPos = hrp2.Position
    local deviation = (actualPos - targetPos).Magnitude
    if deviation > 6 then
        pcall(function() hrp2.CFrame = originalCFrame end)
        task.wait(0.05)
        return false
    end
    return true
end

local function getDumpsterValue(dumpster)
    local attrNames = {"Price", "Value", "Multiplier", "Tier", "Level", "SellPrice", "CashPerLeaf", "Rate", "Bonus", "SellMult", "SellMultiplier", "Payout", "PayRate", "CashMult"}
    local best = 0
    for _, name in ipairs(attrNames) do
        local ok, val = pcall(function() return dumpster:GetAttribute(name) end)
        if ok and type(val) == "number" and val > best then
            best = val
        end
    end
    local ok2, descendants = pcall(function() return dumpster:GetDescendants() end)
    if ok2 and descendants then
        for _, child in ipairs(descendants) do
            if child:IsA("NumberValue") or child:IsA("IntValue") then
                local lower = child.Name:lower()
                if lower:find("price") or lower:find("value") or lower:find("mult") or lower:find("tier") or lower:find("level") or lower:find("rate") or lower:find("payout") then
                    if child.Value > best then
                        best = child.Value
                    end
                end
            end
        end
    end
    return best
end

local function getBestDumpsterPos()
    if not Refs.Dumpsters then return nil end
    local hrp = getRoot()
    if not hrp then return nil end
    local origin = hrp.Position
    local bestPos, bestValue, bestDist = nil, -1, math.huge
    for _, obj in ipairs(Refs.Dumpsters:GetChildren()) do
        if obj:IsA("Model") and strictIsDumpsterUnlocked(obj) then
            local pos = getDumpsterPos(obj)
            if pos and countUnlockedLeavesNear(pos, 30) >= 3 then
                local value = getDumpsterValue(obj)
                local dist = (pos - origin).Magnitude
                if value > bestValue or (value == bestValue and dist < bestDist) then
                    bestValue = value
                    bestDist = dist
                    bestPos = pos
                end
            end
        end
    end
    if not bestPos then
        for _, obj in ipairs(Refs.Dumpsters:GetChildren()) do
            if obj:IsA("Model") and strictIsDumpsterUnlocked(obj) then
                local pos = getDumpsterPos(obj)
                if pos and countUnlockedLeavesNear(pos, 40) >= 1 then
                    local dist = (pos - origin).Magnitude
                    if dist < bestDist then
                        bestDist = dist
                        bestPos = pos
                    end
                end
            end
        end
    end
    return bestPos
end

local FixedDumpsterPath = { "Map", "Dumpsters", "Dumpster" }

local function resolveFixedDumpster()
    local node = workspace:FindFirstChild(FixedDumpsterPath[1])
    if not node then return nil end
    node = node:FindFirstChild(FixedDumpsterPath[2])
    if not node then return nil end
    local target = node:FindFirstChild(FixedDumpsterPath[3])
    if target and target:IsA("Model") then return target end
    for _, obj in ipairs(node:GetChildren()) do
        if obj:IsA("Model") and obj.Name:lower():find("dumpster", 1, true) then return obj end
    end
    return nil
end

local function getFixedDumpsterPos()
    local target = resolveFixedDumpster()
    if not target then
        return nil
    end
    local pos = getDumpsterPos(target)
    if not pos then
        return nil
    end
    return pos
end

local function canTpNow()
    return tick() - (Refs.LastTpTime or 0) >= Refs.TpStayDuration
end

local function getSafeLeafPos()
    if not canTpNow() then return nil end
    if not Refs.LeafFolder or not Refs.LeafSim then return nil end
    local hrp = getRoot()
    if not hrp then return nil end
    local origin = hrp.Position
    local canUseLeaf = Refs.LeafSim.canUseLeaf
    local candidates = {}
    for _, leaf in ipairs(Refs.LeafFolder:GetChildren()) do
        if leaf:IsA("BasePart") then
            local pos = leaf.Position
            local d = (pos - origin).Magnitude
            if d <= Refs.MaxTpDistance and d >= 5 then
                local ok, usable = pcall(canUseLeaf, leaf)
                if ok and usable then
                    table.insert(candidates, {pos = pos, dist = d})
                end
            end
        end
    end
    table.sort(candidates, function(a, b) return a.dist < b.dist end)
    for _, c in ipairs(candidates) do
        if countUnlockedLeavesNear(c.pos, 6) >= 2 then
            return c.pos
        end
    end
    return nil
end

local function GetCurrentInterval()
    if not Refs.AccelEnabled then
        return Refs.CollectInterval
    end
    local cycle = Refs.AccelDuration + Refs.AccelRestTime
    if cycle <= 0 then return Refs.CollectInterval end
    local pos = (tick() - Refs.AccelCycleStart) % cycle
    if pos < Refs.AccelDuration then
        return Refs.AccelIntervalSpeed
    end
    return Refs.CollectInterval
end

local function RefreshStatus()
    local function setStatus(txt, col)
        Refs.StatusText = txt
        local para = Refs.StatusPara
        if para and para.SetDesc then
            pcall(function() para:SetDesc(txt) end)
        end
    end
    if not Refs.LeafSim then
        setStatus("状态：模块加载失败，请重新执行", Color3.fromRGB(255, 100, 100))
        return
    end
    local leaves = LocalPlayer:GetAttribute("Leaves") or 0
    local capacity = LocalPlayer:GetAttribute("LeafCapacity") or 25
    if Refs.UserIntent then
        if Refs.PausedByBag then
            if Refs.AutoSell then
                setStatus("状态：自动出售中...", Color3.fromRGB(255, 200, 100))
            else
                setStatus("状态：背包已满，请出售", Color3.fromRGB(255, 100, 100))
            end
        else
            local accelTag = ""
            if Refs.AccelEnabled then
                local cycle = Refs.AccelDuration + Refs.AccelRestTime
                if cycle > 0 then
                    local pos = (tick() - Refs.AccelCycleStart) % cycle
                    if pos < Refs.AccelDuration then
                        accelTag = " [加速中]"
                    end
                end
            end
            setStatus("状态：自动收集中 (" .. leaves .. "/" .. capacity .. ")" .. accelTag, Color3.fromRGB(100, 255, 100))
        end
    else
        setStatus("状态：准备就绪 (" .. leaves .. "/" .. capacity .. ")", Color3.fromRGB(200, 200, 200))
    end
end

local function OnLeavesChanged()
    local leaves = LocalPlayer:GetAttribute("Leaves") or 0
    local capacity = LocalPlayer:GetAttribute("LeafCapacity") or 25
    if leaves >= capacity then
        if Refs.UserIntent and not Refs.PausedByBag then
            Refs.PausedByBag = true
            if not Refs.AutoSell then
                Notify("自动捡树叶", "背包已满，自动暂停。请出售。")
            end
        end
    else
        if Refs.PausedByBag then
            Refs.PausedByBag = false
        end
    end
    RefreshStatus()
end
LocalPlayer:GetAttributeChangedSignal("Leaves"):Connect(OnLeavesChanged)

Tab:Section({ Title = "拾取设置" })

Tab:Toggle({
    Title = "自动拾取",
    Default = false,
    Callback = function(state)
        if not Refs.LeafSim then
            Notify("自动捡树叶", "模块未加载")
            return
        end
        Refs.UserIntent = state == true
        if Refs.UserIntent then
            local hrp = getRoot()
            if hrp then Refs.OriginCFrame = hrp.CFrame end
        else
            Refs.PausedByBag = false
        end
        RefreshStatus()
    end,
})

Tab:Toggle({
    Title = "自动出售",
    Default = false,
    Callback = function(state) Refs.AutoSell = state == true end,
})

Tab:Toggle({
    Title = "自动寻叶",
    Default = false,
    Callback = function(state) Refs.AutoFarm = state == true end,
})

Tab:Toggle({
    Title = "只在解锁区域拾取",
    Default = false,
    Callback = function(state) Refs.AntiOutOfBounds = state == true end,
})

Tab:Button({
    Title = "一键出售（需靠近垃圾桶）",
    Callback = function()
        if not Refs.EmptyBackpack then
            Notify("自动捡树叶", "未找到出售事件")
            return
        end
        local leaves = LocalPlayer:GetAttribute("Leaves") or 0
        if leaves <= 0 then
            Notify("自动捡树叶", "背包已经是空的了")
            return
        end
        pcall(function() Refs.EmptyBackpack:FireServer() end)
    end,
})

local function SetNoClip(on)
    local char = LocalPlayer.Character
    if not char then return end
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then
            pcall(function() d.CanCollide = not on end)
        end
    end
end

local Tab2 = Window:Tab({
    Title = "人物修改",
    Icon = "user",
})

Tab2:Section({ Title = "移动", TextXAlignment = "Left", TextSize = 17 })

Tab2:Toggle({
    Title = "移速修改",
    Default = false,
    Callback = function(state)
        Refs.WalkEnabled = state == true
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.WalkSpeed = Refs.WalkEnabled and Refs.WalkValue or 16
        end
    end,
})

Tab2:Slider({
    Title = "移速数值",
    Value = { Min = 16, Max = 300, Default = 24 },
    Increment = 1,
    Callback = function(val)
        if type(val) == "number" and val > 0 then
            Refs.WalkValue = val
            if Refs.WalkEnabled then
                local char = LocalPlayer.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if hum then hum.WalkSpeed = val end
            end
        end
    end,
})

Tab2:Toggle({
    Title = "飞行",
    Default = false,
    Callback = function(state)
        Refs.FlyEnabled = state == true
        local hrp = getRoot()
        if hrp and not Refs.FlyEnabled then
            pcall(function() hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0) end)
        end
    end,
})

Tab2:Input({
    Title = "飞行速度",
    Placeholder = "60",
    Callback = function(text)
        local v = tonumber(text)
        if v and v > 0 then Refs.FlySpeed = v end
    end,
})

Tab2:Toggle({
    Title = "穿墙",
    Default = false,
    Callback = function(state)
        Refs.NoClip = state == true
        SetNoClip(Refs.NoClip)
    end,
})

local UISMove = game:GetService("UserInputService")
local RSChar = game:GetService("RunService")

RSChar.Heartbeat:Connect(function()
    local char = LocalPlayer.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if Refs.WalkEnabled and hum and hum.WalkSpeed ~= Refs.WalkValue then
        hum.WalkSpeed = Refs.WalkValue
    end
    if Refs.NoClip then
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if hrp then
            local v = hrp.AssemblyLinearVelocity
            if v.Y < 0 then
                pcall(function() hrp.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z) end)
            end
        end
    end
end)

RSChar.RenderStepped:Connect(function()
    if not Refs.FlyEnabled then return end
    local hrp = getRoot()
    if not hrp then return end
    local move = UISMove:GetMoveVector()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local dir = cam.CFrame.LookVector * (-move.Z) + cam.CFrame.RightVector * move.X
    if dir.Magnitude > 0 then dir = dir.Unit end
    pcall(function() hrp.AssemblyLinearVelocity = dir * Refs.FlySpeed end)
end)

LocalPlayer.CharacterAdded:Connect(function(char)
    task.wait(0.6)
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and Refs.WalkEnabled then hum.WalkSpeed = Refs.WalkValue end
    if Refs.NoClip then SetNoClip(true) end
end)

task.spawn(function()
    local ps = LocalPlayer:FindFirstChild("PlayerScripts")
    if ps then
        local ok, res = pcall(function()
            return require(ps:WaitForChild("LeafSim", 10))
        end)
        if ok and res then
            Refs.LeafSim = res
            Refs.LeafFolder = res.folder
            Refs.CollectMany = res.collectMany
        end
    end
    if not Refs.LeafSim then
        local rs = ReplicatedStorage:FindFirstChild("LeafSim")
        if rs then
            local ok, res = pcall(require, rs)
            if ok and res then
                Refs.LeafSim = res
                Refs.LeafFolder = res.folder
                Refs.CollectMany = res.collectMany
            end
        end
    end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if remotes then
        Refs.EmptyBackpack = remotes:FindFirstChild("EmptyBackpack")
    end
    local mapRegistry = ReplicatedStorage:FindFirstChild("MapRegistry")
    if mapRegistry then
        local ok, mr = pcall(require, mapRegistry)
        if ok and mr and mr.get then
            local ok2, dumpsters = pcall(function() return mr.get("Dumpsters") end)
            if ok2 then Refs.Dumpsters = dumpsters end
        end
    end
    if not Refs.Dumpsters then
        Refs.Dumpsters = workspace:FindFirstChild("Dumpsters")
    end
    RefreshStatus()
end)

local sharedOverlapParams = OverlapParams.new()
sharedOverlapParams.FilterType = Enum.RaycastFilterType.Include
local overlapFilterSet = false

task.spawn(function()
    while true do
        task.wait(GetCurrentInterval())

        if Refs.UserIntent and Refs.LeafSim then
            if Refs.PausedByBag and Refs.AutoSell and not Refs.IsTeleporting then
                Refs.IsTeleporting = true

                local dumpPos = getFixedDumpsterPos() or getBestDumpsterPos()
                local hrp = getRoot()
                if dumpPos and hrp then
                    local savedCFrame = hrp.CFrame
                    local ok = safeTeleport(dumpPos)
                    if ok then
                        task.wait(Refs.SellDelay)
                        pcall(function() Refs.EmptyBackpack:FireServer() end)
                        task.wait(Refs.SellDelay)
                        pcall(function()
                            local hrp2 = getRoot()
                            if hrp2 then hrp2.CFrame = savedCFrame end
                        end)
                    end
                end
                task.wait(Refs.SellTpCooldown)
                Refs.IsTeleporting = false
            elseif not Refs.PausedByBag then
                local hrp = getRoot()
                if hrp then
                    if not Refs.IsTeleporting then
                        Refs.OriginCFrame = hrp.CFrame
                        if isPositionSafe(hrp.Position) then
                            Refs.LastSafeCFrame = hrp.CFrame
                        end
                    end

                    if not overlapFilterSet and Refs.LeafFolder then
                        sharedOverlapParams.FilterDescendantsInstances = { Refs.LeafFolder }
                        overlapFilterSet = true
                    end

                    local current = LocalPlayer:GetAttribute("Leaves") or 0
                    local capacity = LocalPlayer:GetAttribute("LeafCapacity") or 25
                    local space = capacity - current
                    if space > 0 then
                        local parts = workspace:GetPartBoundsInRadius(hrp.Position, Refs.ScanRadius, sharedOverlapParams)
                        local batch = {}
                        local maxCount = math.min(space, Refs.MaxBatch)
                        local canUseLeaf = Refs.LeafSim.canUseLeaf

                        for _, part in ipairs(parts) do
                            if #batch >= maxCount then break end
                            if part:IsA("BasePart") then
                                local ok, usable = pcall(canUseLeaf, part)
                                if ok and usable then
                                    table.insert(batch, part)
                                end
                            end
                        end

                        if #batch > 0 then
                            pcall(function() Refs.CollectMany(batch) end)
                        elseif Refs.AutoFarm then
                            local leafPos = getSafeLeafPos()
                            if leafPos then
                                Refs.IsTeleporting = true
                                local ok = safeTeleport(leafPos)
                                if ok then
                                    Refs.LastTpTime = tick()
                                end
                                task.wait(0.15)
                                Refs.IsTeleporting = false
                            end
                        end
                    end
                end
            end
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(0.5)
        if Refs.AntiOutOfBounds and Refs.UserIntent and not Refs.IsTeleporting and not Refs.PausedByBag then
            local hrp = getRoot()
            if hrp then
                if isPositionSafe(hrp.Position) then
                    Refs.LastSafeCFrame = hrp.CFrame
                else
                    Refs.IsTeleporting = true
                    local dumpPos = getBestDumpsterPos()
                    if dumpPos then
                        local ok = safeTeleport(dumpPos)
                        if ok then
                            Refs.LastTpTime = tick()
                        end
                    elseif Refs.LastSafeCFrame then
                        local ok = safeTeleport(Refs.LastSafeCFrame.Position)
                        if ok then
                            Refs.LastTpTime = tick()
                        end
                    end
                    task.wait(0.15)
                    Refs.IsTeleporting = false
                end
            end
        end
    end
end)

OnLeavesChanged()
RefreshStatus()
