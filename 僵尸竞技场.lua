--[[
=====================================================================
  LA HUB · 僵尸竞技场 · WindUI 版
---------------------------------------------------------------------
  界面库：WindUI（Footagesus 官方）
          https://github.com/Footagesus/WindUI
  功能：原「僵尸竞技场」内核原样保留，界面只通过 getgenv().FH_* 驱动
  用法：执行本文件 → 等界面出现 → 按 RightShift 开关
=====================================================================
]]

--// ============================================================
--// 0. 加载 WindUI（官方 latest 发布，失败自动换备用地址）
--// ============================================================
local WindUI
do
    local urls = {
        "https://github.com/Footagesus/WindUI/releases/latest/download/main.lua",
        "https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua",
    }

    local function fetch(url)
        local okBody, body = pcall(function() return game:HttpGet(url) end)
        if not okBody or type(body) ~= "string" or #body < 1000 then return nil end
        local loader = loadstring or load
        local okChunk, chunk = pcall(loader, body)
        if not okChunk or type(chunk) ~= "function" then return nil end
        local okRun, res = pcall(chunk)
        if okRun and type(res) == "table" and type(res.CreateWindow) == "function" then
            return res
        end
        return nil
    end

    for _, u in ipairs(urls) do
        WindUI = fetch(u)
        if WindUI then break end
    end

    if not WindUI then
        warn("[LA HUB] WindUI 加载失败：请确认执行器支持 HttpGet / loadstring，且能访问 GitHub")
        pcall(function()
            game:GetService("StarterGui"):SetCore("SendNotification", {
                Title = "LA HUB · 僵尸竞技场",
                Text = "WindUI 界面库加载失败，请检查网络后重新执行",
                Duration = 8,
            })
        end)
        return
    end
end

--// ============================================================
--// 2. 功能内核（原样保留 · 仅通过 getgenv() 接口与界面通信）
--//    唯一改动：末尾 return 改为 getgenv() 赋值，避免提前结束整个脚本
--// ============================================================
--// LA HUB · 僵尸竞技场 —— 功能内核原样 + WindUI 界面\--
--// -- 内核通过 getgenv().KA_* / SHARD_* 接口与界面通信\--

do
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local WS = workspace
local me = Players.LocalPlayer

local CFG = {
  range      = 9999,
  freq       = 15,
  maxTargets = 60,
  burst      = 2,
  budget     = 240,
}

local function remotes()
  local r = RS:FindFirstChild("Remotes") or RS
  local gr = r:FindFirstChild("GunRemotes")
  return gr and gr:FindFirstChild("GunHit")
end

local function zfolder()
  return WS:FindFirstChild("Zombies_Local")
end

local function charParts()
  local ch = me.Character
  if not ch then return nil end
  local hum = ch:FindFirstChildOfClass("Humanoid")
  local hrp = ch:FindFirstChild("HumanoidRootPart")
  if not hum or not hrp then return nil end
  return ch, hum, hrp
end

local function ensureTool()
  local ch, hum = charParts()
  if not ch then return nil end
  local t = ch:FindFirstChildOfClass("Tool")
  if t then return t end
  local bp = me:FindFirstChild("Backpack")
  if not bp then return nil end
  local prefer = { "Pistol", "BloodPistol", "Rifle", "ShotGun" }
  local pick = nil
  for _, name in ipairs(prefer) do
    local x = bp:FindFirstChild(name)
    if x and x:IsA("Tool") then pick = x break end
  end
  if not pick then
    for _, x in ipairs(bp:GetChildren()) do
      if x:IsA("Tool") and x:FindFirstChild("Handle") then pick = x break end
    end
  end
  if not pick then return nil end
  pcall(function() hum:EquipTool(pick) end)
  task.wait(0.25)
  return ch:FindFirstChildOfClass("Tool")
end

local KA = { on = false, kills = 0, status = "待机", targets = 0, weapon = "-" }

local function scan()
  local list = {}
  local _, _, hrp = charParts()
  if not hrp then return list end
  local zf = zfolder()
  if not zf then return list end
  local range = CFG.range
  for _, o in ipairs(zf:GetChildren()) do
    if o:IsA("Model") and o.Parent then
      local id = tonumber(o.Name:match("%d+"))
      if id then
        local ok, p = pcall(function() return o:GetPivot().Position end)
        if ok and p then
          local d = (p - hrp.Position).Magnitude
          if range <= 0 or range >= 9999 or d <= range then
            list[#list + 1] = { model = o, id = id, pos = p, dist = d }
          end
        end
      end
    end
  end
  table.sort(list, function(a, b) return a.dist < b.dist end)
  return list
end

local kaRunning = false

local function KA_START(freq)
  if freq then CFG.freq = math.clamp(tonumber(freq) or CFG.freq, 1, 100) end
  if kaRunning then return "already running" end
  local GH = remotes()
  if not GH then KA.status = "找不到 GunHit 远程" return "no remote" end
  kaRunning = true
  KA.on = true
  KA.status = "已开启"

  task.spawn(function()
    local watched = {}
    while KA.on do
      local ch = charParts()
      if not ch then
        KA.status = "角色未就绪"
        task.wait(0.6)
      else
        local targets = scan()
        KA.targets = #targets
        if #targets == 0 then
          KA.status = "附近没有僵尸"
          task.wait(0.5)
        else
          local tool = ensureTool()
          if not tool then
            KA.status = "背包里没有枪"
            task.wait(0.8)
          else
            KA.weapon = tool.Name

            local n = math.min(#targets, CFG.maxTargets)
            local per = math.max(1, math.floor(CFG.budget / math.max(1, n)))
            if per > CFG.burst then per = CFG.burst end
            local t0 = os.clock()
            for _ = 1, per do
              for i = 1, n do
                local t = targets[i]
                if t.model.Parent then
                  local ok, p2 = pcall(function() return t.model:GetPivot().Position end)
                  if ok and p2 then
                    pcall(function() GH:FireServer(tool.Name, t.id, p2) end)
                  end
                  watched[t.model] = true
                end
              end
              task.wait(0.015)
            end

            for m in pairs(watched) do
              if not m.Parent then
                watched[m] = nil
                KA.kills = KA.kills + 1
              end
            end
            KA.status = string.format("锁定 %d 只 · 击杀 %d", #targets, KA.kills)

            local spent = os.clock() - t0
            local gap = (1 / math.max(1, CFG.freq)) - spent
            if gap > 0 then task.wait(gap) end
          end
        end
      end
    end
    kaRunning = false
    KA.status = "已关闭"
  end)
  return "started"
end

local function KA_STOP()
  KA.on = false
  KA.status = "正在停止..."
  return "stopping"
end

local function KA_SET(range, freq)
  if range then CFG.range = math.max(1, tonumber(range) or CFG.range) end
  if freq then CFG.freq = math.clamp(tonumber(freq) or CFG.freq, 1, 100) end
  return CFG.range, CFG.freq
end

local function KA_STATE()
  return string.format("on=%s range=%d targets=%d kills=%d weapon=%s freq=%d/s status=%s",
    tostring(KA.on), CFG.range, KA.targets, KA.kills, tostring(KA.weapon), CFG.freq, KA.status)
end

local SHARD = { on = false, status = "待机", got = 0, tries = {} }

local function shardFolders()
  local t = {}
  for _, nm in ipairs({ "SpookyShards", "HalloweenShards" }) do
    local f = WS:FindFirstChild(nm)
    if f then t[#t + 1] = f end
  end
  return t
end

local function shardRemote()
  local r = RS:FindFirstChild("Remotes")
  local er = r and r:FindFirstChild("EventRemotes")
  return er and er:FindFirstChild("SpookyShardCollect")
end

local function absorbShard(o, COLLECT)
  if not o or not o.Parent then return false end
  local _, _, hrp = charParts()
  if not hrp then return false end
  local spot = hrp.CFrame * CFrame.new(0, 0.5, -2.2)
  pcall(function()
    if o:IsA("BasePart") then
      o.CFrame = spot
    elseif o:IsA("Model") then
      o:PivotTo(spot)
    end
  end)
  task.wait(0.05)
  pcall(function() COLLECT:FireServer(o) end)
  task.wait(0.06)
  if o.Parent == nil then return true end
  pcall(function() COLLECT:FireServer(o.Position) end)
  task.wait(0.06)
  if o.Parent == nil then return true end
  pcall(function() COLLECT:FireServer(o, o.Position) end)
  task.wait(0.06)
  return o.Parent == nil
end

local function shardLoop()
  local COLLECT = shardRemote()
  if not COLLECT then SHARD.status = "找不到收集远程" SHARD.on = false return end
  while SHARD.on do
    local list = {}
    for _, f in ipairs(shardFolders()) do
      for _, o in ipairs(f:GetChildren()) do
        list[#list + 1] = o
      end
    end
    if #list == 0 then
      SHARD.status = string.format("扫描中 · 已吸 %d", SHARD.got)
    else
      for _, o in ipairs(list) do
        if not SHARD.on then break end
        if o.Parent then
          local n = SHARD.tries[o] or 0
          if n < 3 then
            SHARD.tries[o] = n + 1
            if absorbShard(o, COLLECT) then
              SHARD.got = SHARD.got + 1
              SHARD.status = string.format("吸到碎片 · 共 %d", SHARD.got)
            else
              SHARD.status = string.format("碎片吸不动(%d/3)", n + 1)
            end
          else
            SHARD.tries[o] = nil
          end
        end
      end
    end
    task.wait(0.35)
  end
  SHARD.status = "已关闭"
end

local function SHARD_START()
  if SHARD.on then return "already running" end
  SHARD.on = true
  SHARD.status = "已开启"
  task.spawn(shardLoop)
  return "started"
end

local function SHARD_STOP()
  SHARD.on = false
  SHARD.status = "已关闭"
  return "stopping"
end

local function SHARD_STATE()
  return string.format("on=%s got=%d status=%s", tostring(SHARD.on), SHARD.got, SHARD.status)
end

getgenv().KA_START = KA_START
getgenv().KA_STOP = KA_STOP
getgenv().KA_SET = KA_SET
getgenv().KA_STATE = KA_STATE

getgenv().SHARD_START = SHARD_START
getgenv().SHARD_STOP = SHARD_STOP
getgenv().SHARD_STATE = SHARD_STATE

getgenv().ARENA_KA_START = KA_START
getgenv().ARENA_KA_STOP = KA_STOP
getgenv().ARENA_KA_STATE = KA_STATE
getgenv().ARENA_KA_SET = KA_SET

getgenv().KA_LOADED = "ARENA_CORE_LOADED"
end

--// ============================================================
--// 3. 界面：WindUI —— 僵尸竞技场
--// ============================================================
local KA = getgenv()
local alive = true
local init = true   -- 初始化同步开关期间跳过内核回调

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
    Title = "LA HUB · 僵尸竞技场",
    Icon = "skull",
    Author = "LA HUB",
    Folder = "LA_HUB_ZombieArena",
    Size = UDim2.fromOffset(560, 420),
    Transparent = true,
    AutoScale = true,
    Resizable = false,
    SideBarWidth = 168,
    HideSearchBar = true,
    ScrollBarEnabled = true,
    ToggleKey = Enum.KeyCode.RightShift,
    OpenButton = {
        Title = "LA HUB",
        Icon = "skull",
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
            Title = WindowCfg.Title,
            Icon = WindowCfg.Icon,
            Author = WindowCfg.Author,
            Folder = WindowCfg.Folder,
            Size = WindowCfg.Size,
            Transparent = true,
            AutoScale = true,
            ToggleKey = WindowCfg.ToggleKey,
            HideSearchBar = true,
            ScrollBarEnabled = true,
        }
        local ok2, w2 = pcall(function() return WindUI:CreateWindow(fallback) end)
        if ok2 and type(w2) == "table" then Window = w2 end
    end
end

if not Window then
    warn("[LA HUB] WindUI 窗口创建失败，已停止功能内核")
    pcall(function() if KA.KA_STOP then KA.KA_STOP() end end)
    pcall(function() if KA.SHARD_STOP then KA.SHARD_STOP() end end)
    return
end

local TabFight = Window:Tab({ Title = "战斗控制", Icon = "swords", Desc = "秒杀光环 · 碎片" })
local TabInfo  = Window:Tab({ Title = "运行状态", Icon = "activity", Desc = "实时状态与总开关" })

--// ---------- 战斗控制 ----------
local SecKill = TabFight:Section({ Title = "秒杀光环", Icon = "crosshair", Opened = true })

local tgKa
tgKa = SecKill:Toggle({
    Title = "秒杀光环",
    Desc = "范围内僵尸自动命中扣血，站着不动即可清图",
    Icon = "swords",
    Value = false,
    Callback = safe(function(on)
        if init then return end
        if on then
            if KA.KA_START then KA.KA_START() end
            toast("秒杀光环", "已开启", "swords")
        else
            if KA.KA_STOP then KA.KA_STOP() end
        end
    end),
})

SecKill:Slider({
    Title = "击杀范围",
    Desc = "搜索僵尸的半径（1 = 仅身边，9999 = 全图）",
    Value = { Min = 1, Max = 9999, Default = 9999 },
    Step = 1,
    Callback = safe(function(v) if KA.KA_SET then KA.KA_SET(v, nil) end end),
})

SecKill:Slider({
    Title = "触发频率",
    Desc = "每秒命中次数（次/秒）",
    Value = { Min = 1, Max = 100, Default = 15 },
    Step = 1,
    Callback = safe(function(v) if KA.KA_SET then KA.KA_SET(nil, v) end end),
})

local SecShard = TabFight:Section({ Title = "碎片收集", Icon = "gem", Opened = true })

local tgShard
tgShard = SecShard:Toggle({
    Title = "自动吸碎片",
    Desc = "自动收集地图上的掉落碎片",
    Icon = "gem",
    Value = false,
    Callback = safe(function(on)
        if init then return end
        if on then
            if KA.SHARD_START then KA.SHARD_START() end
            toast("自动吸碎片", "已开启", "gem")
        else
            if KA.SHARD_STOP then KA.SHARD_STOP() end
        end
    end),
})

--// ---------- 运行状态 ----------
local paraState = TabInfo:Paragraph({ Title = "运行状态", Desc = "读取中…" })

local SecOps = TabInfo:Section({ Title = "总控", Icon = "power", Opened = true })

SecOps:Button({
    Title = "刷新状态",
    Desc = "立即读取一次光环与碎片状态",
    Icon = "refresh-cw",
    Callback = safe(function()
        local t = ""
        pcall(function()
            t = (KA.KA_STATE and KA.KA_STATE() or "") ..
                ((KA.SHARD_STATE and ("\n" .. KA.SHARD_STATE())) or "")
        end)
        pcall(function() paraState:SetDesc(t ~= "" and t or "读取中…") end)
        toast("状态", "已刷新", "bar-chart-3")
    end),
})

SecOps:Button({
    Title = "停止全部",
    Desc = "关闭秒杀光环与自动吸碎片",
    Icon = "octagon-x",
    Color = Color3.fromHex("#EF4F1D"),
    Callback = safe(function()
        if KA.KA_STOP then KA.KA_STOP() end
        if KA.SHARD_STOP then KA.SHARD_STOP() end
        pcall(function() tgKa:Set(false) end)
        pcall(function() tgShard:Set(false) end)
        toast("停止全部", "所有功能已关闭", "octagon-x")
    end),
})

SecOps:Button({
    Title = "关闭界面",
    Desc = "退出界面并断开后台循环",
    Icon = "x",
    Color = Color3.fromHex("#83889E"),
    Callback = safe(function()
        alive = false
        if KA.KA_STOP then pcall(KA.KA_STOP) end
        if KA.SHARD_STOP then pcall(KA.SHARD_STOP) end
        pcall(function() Window:Destroy() end)
    end),
})

TabInfo:Paragraph({
    Title = "使用提示",
    Desc = "· 秒杀光环需要手里或背包里有枪\n· 击杀范围 9999 = 全图\n· 碎片收集需要地图上有 SpookyShards\n· RightShift 可随时开关界面",
})

task.spawn(function()
    while alive do
        task.wait(1)
        if not alive then break end
        local ok, t = pcall(function()
            return ((KA.KA_STATE and KA.KA_STATE() or "") ..
                    ((KA.SHARD_STATE and ("\n" .. KA.SHARD_STATE())) or ""))
        end)
        if ok and t and t ~= "" then pcall(function() paraState:SetDesc(t) end) end
    end
end)

-- WindUI 会记忆上次的开关状态，这里统一归零（init 期间不改内核）
pcall(function() tgKa:Set(false) end)
pcall(function() tgShard:Set(false) end)
init = false

local kaCleanup, shardCleanup = KA.KA_STOP, KA.SHARD_STOP
KA.KA_STOP = function()
    alive = false
    if kaCleanup then pcall(kaCleanup) end
    if shardCleanup then pcall(shardCleanup) end
    pcall(function() Window:Destroy() end)
end

task.spawn(function()
    task.wait(1.2)
    toast("LA HUB · 僵尸竞技场", "已加载 · RightShift 开关界面", "check")
end)
