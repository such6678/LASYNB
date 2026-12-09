--[[
=====================================================================
  LA HUB · 捕捉10亿只鸭子 · WindUI 版
---------------------------------------------------------------------
  界面库：WindUI 1.6.53（Footagesus 官方）三级缓存加速
  功能：原功能内核原样保留（自动攻击 / 移速 / 飞行 / 无限跳 /
        防挂机 / 鸭子Boss ESP）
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
        Title = "捕捉10亿只鸭子",
        Icon = "duck",
        Author = tostring(cfg.Author or "LA HUB"),
        Folder = "LAHub_DuckCatcher",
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
--// 2. 功能内核（捕捉10亿只鸭子 · 原样保留）
--// ============================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local LocalPlayer = Players.LocalPlayer
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")


_G.AutoAttack = false
_G.AutoGrab = false
_G.AutoSell = false
_G.AutoUpgrade = false
_G.AutoFly = false
_G.AntiAfk = false
_G.InfJump = false
_G.DuckESP = false
local AttackInterval = 0.2
local MaxDistance = 1000
local SellMode = 1
local UpgradeInterval = 10
local WalkSpeedValue = 16
local FlySpeedValue = 50
local UUID = "ca49cb12-5ea1-4df3-b30f-56f08d22feac"

local Cap = { shoot = nil, seq = nil, interact = nil, sell = nil, upgrade = nil, crate = nil }
local Recording = false
local RecLog = {}
local CurrentSequence = 1

local function Notify(msg)
    pcall(function()
        StarterGui:SetCore("SendNotification", { Title = "鸭子脚本", Text = msg, Duration = 3 })
    end)
end

local rawNamecall
rawNamecall = hookmetamethod(game, "__namecall", function(self, ...)
    local method = getnamecallmethod()
    local args = { ... }

    if method == "FireServer" or method == "fireServer" then

        if #args == 1 and type(args[1]) == "number" then
            Cap.seq = self
        end

        if #args == 5 and args[5] == "Shoot" then
            Cap.shoot = self
        end
    elseif method == "InvokeServer" or method == "invokeServer" then

        if #args == 1 and type(args[1]) == "userdata" and not Cap.interact then
            Cap.interact = self
        end

        if #args == 0 and not Cap.sell then
            Cap.sell = self
        end

        if #args == 3 and type(args[1]) == "string" and type(args[2]) == "string" then
            Cap.upgrade = self
        end

        for i = 1, #args do
            if type(args[i]) == "string" and string.find(args[i], "Crate") then
                Cap.crate = self
                break
            end
        end
    end
    return rawNamecall(self, ...)
end)

local function GetClosestTarget()
    local myChar = LocalPlayer.Character
    if not myChar or not myChar:FindFirstChild("HumanoidRootPart") then return nil, nil end
    local myPos = myChar.HumanoidRootPart.Position
    local closestPos, targetName, shortestDist = nil, "", MaxDistance
    for _, obj in ipairs(workspace:GetDescendants()) do
        if string.find(obj.Name, "DuckController_Client") or string.find(obj.Name, "BossController_Client") then
            local targetPos = nil
            if obj:IsA("BasePart") then
                targetPos = obj.Position
            elseif obj:IsA("Model") then
                targetPos = obj.PrimaryPart and obj.PrimaryPart.Position or nil
                if not targetPos then
                    local cp = obj:FindFirstChildWhichIsA("BasePart", true)
                    if cp then targetPos = cp.Position end
                end
            end
            if targetPos then
                local dist = (targetPos - myPos).Magnitude
                if dist < shortestDist then
                    shortestDist = dist
                    closestPos = targetPos
                    targetName = obj.Name
                end
            end
        end
    end
    return closestPos, targetName
end

local function ExecuteAttack()
    if not Cap.seq or not Cap.shoot then return end
    local myChar = LocalPlayer.Character
    if not myChar or not myChar:FindFirstChild("HumanoidRootPart") then return end
    local targetPos, targetName = GetClosestTarget()
    if not targetPos then return end
    local myPos = myChar.HumanoidRootPart.Position
    local direction = (targetPos - myPos).Unit
    local timestamp = workspace:GetServerTimeNow()
    CurrentSequence = CurrentSequence + 1
    pcall(function()
        Cap.seq:FireServer(CurrentSequence)
        Cap.shoot:FireServer(myPos, direction, CurrentSequence, timestamp, "Shoot")
    end)
end

task.spawn(function()
    while true do
        if _G.AutoAttack and not _G.PickingUp then
            ExecuteAttack()
        end
        task.wait(AttackInterval)
    end
end)

local function GetHRP()
    local c = LocalPlayer.Character
    return c and c:FindFirstChild("HumanoidRootPart") or nil
end
local function GetHum()
    local c = LocalPlayer.Character
    return c and c:FindFirstChildOfClass("Humanoid") or nil
end

task.spawn(function()
    while true do
        if _G.AutoAttack or true then
            local hum = GetHum()
            if hum then
                hum.WalkSpeed = WalkSpeedValue
            end
        end
        task.wait(1)
    end
end)

local FlyConn = nil
task.spawn(function()
    while true do
        if _G.AutoFly then
            local hrp = GetHRP()
            if hrp then
                local vel = Instance.new("Vector3Velocity")
                vel.MaxForce = Vector3.new(1e5, 1e5, 1e5)
                vel.Velocity = Vector3.new(0, FlySpeedValue, 0)
                vel.Parent = hrp
                task.wait(1)
                vel:Destroy()
            end
        end
        task.wait(0.5)
    end
end)

local Jumping = false
task.spawn(function()
    while true do
        if _G.InfJump then
            local hum = GetHum()
            if hum and not Jumping then
                Jumping = true
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
                task.wait(0.05)
                Jumping = false
            end
        end
        task.wait(0.05)
    end
end)

local LastPos = nil
task.spawn(function()
    while true do
        if _G.AntiAfk then
            local hrp = GetHRP()
            if hrp then
                if LastPos and (hrp.Position - LastPos).Magnitude < 1 then
                    hrp.CFrame = hrp.CFrame * CFrame.new(0, 0.5, 0)
                end
                LastPos = hrp.Position
            end
        end
        task.wait(120)
    end
end)

local ESPObjs = {}
local function ClearESP()
    for _, obj in ipairs(ESPObjs) do
        pcall(function() obj:Destroy() end)
    end
    ESPObjs = {}
end

task.spawn(function()
    while true do
        if _G.DuckESP then
            for _, obj in ipairs(workspace:GetDescendants()) do
                if (string.find(obj.Name, "DuckController_Client") or string.find(obj.Name, "BossController_Client"))
                    and not obj:FindFirstChild("DuckESP_Tag") then
                    local tag = Instance.new("BillboardGui")
                    tag.Name = "DuckESP_Tag"
                    tag.Size = UDim2.new(0, 120, 0, 24)
                    tag.AlwaysOnTop = true
                    tag.Adornee = obj
                    local lbl = Instance.new("TextLabel")
                    lbl.Size = UDim2.new(1, 0, 1, 0)
                    lbl.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
                    lbl.BackgroundTransparency = 0.3
                    lbl.TextColor3 = Color3.fromRGB(255, 60, 60)
                    lbl.Text = "鸭子"
                    lbl.Parent = tag
                    tag.Parent = obj
                    table.insert(ESPObjs, tag)
                end
            end
            task.wait(1)
        else
            ClearESP()
            task.wait(1)
        end
    end
end)

local function CopyText(text)
    if setclipboard then
        local ok2 = pcall(function() setclipboard(text) end)
        if ok2 then return true end
    end
    if toclipboard then
        local ok2 = pcall(function() toclipboard(text) end)
        if ok2 then return true end
    end
    if writefile then
        local ok2 = pcall(writefile, "CatchDucks_rec.txt", text)
        if ok2 then Notify("已存 CatchDucks_rec.txt"); return true end
    end
    return false
end

local Window = WindUI:CreateWindow({
Title = "LA︱抓10亿只鸭子",
Author = "LA",
})

Window:EditOpenButton({
    Title = "LA",
    Icon = "duck",
    CornerRadius = UDim.new(0, 16),
    StrokeThickness = 2,
    Color = ColorSequence.new(Color3.fromHex("FF6B6B")),
    Draggable = true,
})

if Window then
    pcall(function() Window.IsPC = false end)
end

local TabAtk = Window:Tab({ Title = "攻击", Icon = "sword", Locked = false })
TabAtk:Section({ Title = "自动射击", TextXAlignment = "Left", TextSize = 17 })
TabAtk:Toggle({
    Title = "自动攻击",
    Default = false,
    Callback = function(v)
        _G.AutoAttack = v
        Notify(v and "自动攻击已开启" or "自动攻击已关闭")
    end,
})

local TabMove = Window:Tab({ Title = "移动", Icon = "run", Locked = false })
TabMove:Section({ Title = "移动辅助", TextXAlignment = "Left", TextSize = 17 })
TabMove:Slider({
    Title = "移速",
    Value = { Min = 16, Max = 120, Default = 16 },
    Increment = 1,
    Callback = function(v) WalkSpeedValue = v end,
})
TabMove:Toggle({
    Title = "飞行",
    Default = false,
    Callback = function(v)
        _G.AutoFly = v
        Notify(v and "飞行已开启(上升)" or "飞行已关闭")
    end,
})
TabMove:Slider({
    Title = "飞行上升速度",
    Value = { Min = 20, Max = 300, Default = 50 },
    Increment = 10,
    Callback = function(v) FlySpeedValue = v end,
})
TabMove:Toggle({
    Title = "无限跳",
    Default = false,
    Callback = function(v)
        _G.InfJump = v
        Notify(v and "无限跳已开启" or "无限跳已关闭")
    end,
})
TabMove:Toggle({
    Title = "防挂机",
    Default = false,
    Callback = function(v)
        _G.AntiAfk = v
        Notify(v and "防挂机已开启" or "防挂机已关闭")
    end,
})
TabMove:Section({ Title = "移动辅助", TextXAlignment = "Left", TextSize = 17 })
local TabAdv = Window:Tab({ Title = "进阶", Icon = "star", Locked = false })
TabAdv:Toggle({
    Title = "鸭子/Boss ESP",
    Default = false,
    Callback = function(v)
        _G.DuckESP = v
        Notify(v and "ESP已开启" or "ESP已关闭")
    end,
})

WindUI:Notify({
    Title = "捕捉10亿只鸭子加载成功",
    Content = "脚本已就绪",
    Duration = 3,
})
