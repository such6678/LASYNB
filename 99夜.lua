--[[
=====================================================================
  LA HUB · 森林99夜 · WindUI 版
---------------------------------------------------------------------
  界面库：WindUI（Footagesus 官方）
          https://github.com/Footagesus/WindUI
  功能：树光环（可传送/多目标）/ 击杀光环 / 上帝模式（碰撞箱上天）
        自动开箱 / 自动救小孩 / 自动收集金币·花·钻石
        空心种植（开关式）/ 自动进食（按饱食度）/ 食物上篝火
        绷带治疗箱到面前
  用法：执行本文件 → 等界面出现 → 按 RightShift 开关
=====================================================================
]]

--// ============================================================
--// 0. 清理上一次运行的残留（WindUI 只允许存在一个窗口）
--// ============================================================
do
  local okOld, oldCleanup = pcall(function() return getgenv().FOREST_HUB_CLEANUP end)
  if okOld and type(oldCleanup) == "function" then pcall(oldCleanup) end

  local W = getgenv().__LA_WINDUI
  if type(W) == "table" and W.Window then
    pcall(function()
      if type(W.Window.Destroy) == "function" then W.Window:Destroy() end
    end)
    pcall(function() W.Window = nil end)
  end

  local function sweep(container)
    if not container then return end
    pcall(function()
      for _, g in ipairs(container:GetChildren()) do
        if g:IsA("ScreenGui") then
          local n = tostring(g.Name)
          if n == "WindUI" or n == "WindUI/Notifications" or n == "WindUI/Dropdowns"
            or n == "WindUI/Tooltips" or n == "ForestHubFlyPad" then
            pcall(function() g:Destroy() end)
          end
        end
      end
    end)
  end
  pcall(function() sweep(gethui and gethui() or nil) end)
  pcall(function() sweep(game:GetService("CoreGui")) end)
  pcall(function() sweep(game.Players.LocalPlayer:FindFirstChild("PlayerGui")) end)
  pcall(function() getgenv().FOREST_HUB_LOADED = nil end)
  -- 丢掉旧的 WindUI 实例表：多次运行后内部状态会残留，重新加载内置源码最干净
  pcall(function() getgenv().__LA_WINDUI = nil end)
end

--// ============================================================
--// 0. 加载 WindUI（内置版本，离线可用；内置失败才尝试联网）
--// ============================================================
local WindUI = getgenv().__LA_WINDUI
if not (type(WindUI) == "table" and type(WindUI.CreateWindow) == "function") then
    WindUI = nil
do
    local urls = {
        "https://raw.githubusercontent.com/Footagesus/WindUI/refs/heads/main/dist/main.lua",
        "https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua",
        "https://github.com/Footagesus/WindUI/raw/main/dist/main.lua",
        "https://cdn.jsdelivr.net/gh/Footagesus/WindUI@main/dist/main.lua",
    }
    local loader = loadstring or load
    local function fetch(url)
        local okBody, body = pcall(function() return game:HttpGet(url) end)
        if not okBody or type(body) ~= "string" or #body < 1000 then return nil end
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
end
    if WindUI then getgenv().__LA_WINDUI = WindUI end
end

if not WindUI then
    warn("[LA HUB] WindUI 加载失败：执行器不支持 loadstring，或内置库被拦截")
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "LA HUB · 森林99夜",
            Text = "界面库加载失败，请确认执行器已开启 loadstring",
            Duration = 8,
        })
    end)
    return
end

--// ============================================================
--// 2. 功能内核（原样保留 · 仅通过 FH_* 接口与界面通信）
--//    与原始内核的两处差异：
--//      1) 末尾 return "FOREST_HUB_LOADED" 改为写入 getgenv，
--//         否则会提前结束整个脚本，后面的界面永远不执行；
--//      2) 追加 FH_TREE_CFG / FH_KILL_CFG / FH_PICK_CFG 三个参数接口。
--// ============================================================
local FH = (function()
local me  = game.Players.LocalPlayer
local RS  = game:GetService("ReplicatedStorage")
local WS  = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")
local RUN = game:GetService("RunService")

local RE = RS:FindFirstChild("RemoteEvents")
local FN_DAMAGE     = RE and RE:FindFirstChild("ToolDamageObject")
local FN_DRAG_START = RE and RE:FindFirstChild("RequestStartDraggingItem")
local FN_DRAG_STOP  = RE and RE:FindFirstChild("StopDraggingItem")
local FN_BURN       = RE and RE:FindFirstChild("RequestBurnItem")
local FN_PLANT      = RE and RE:FindFirstChild("RequestPlantItem")

local UI = { last = 0 }

getgenv()._FH_BLOCKED = getgenv()._FH_BLOCKED or 0

local GOD = {
  on = false, status = "关", height = 300,
  saved = nil, lastHp = nil, lastTick = 0, bumps = 0,
}

local function godLift(pos)
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not ch or not hrp then return false end
  local x = pos and pos.X or hrp.Position.X
  local z = pos and pos.Z or hrp.Position.Z
  local target = Vector3.new(x, tonumber(GOD.height) or 300, z)
  local ok = pcall(function() ch:PivotTo(CFrame.new(target)) end)
  if not ok then
    ok = pcall(function() hrp.CFrame = CFrame.new(target) end)
  end
  if ok then
    pcall(function()
      hrp.AssemblyLinearVelocity = Vector3.zero
      hrp.AssemblyAngularVelocity = Vector3.zero
    end)
  end
  return ok
end

local function godTick(now)
  if not GOD.on then return end
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not ch or not hrp then return end

  local targetY = tonumber(GOD.height) or 300
  if now - (GOD.lastLift or 0) > 0.12 then
    GOD.lastLift = now
    if math.abs(hrp.Position.Y - targetY) > 6 then
      godLift(nil)
    end
  end
  if hrp.AssemblyLinearVelocity.Y < -1 then
    pcall(function()
      local v = hrp.AssemblyLinearVelocity
      hrp.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
    end)
  end

  if now - (GOD.lastTick or 0) < 0.5 then return end
  GOD.lastTick = now
  local hum = ch:FindFirstChildOfClass("Humanoid")
  if not hum then return end
  if GOD.lastHp == nil then GOD.lastHp = hum.Health return end
  if hum.Health < GOD.lastHp - 0.05 then
    GOD.bumps = GOD.bumps + 1
    GOD.height = math.min(2000, (tonumber(GOD.height) or 300) + 200)
    godLift(nil)
    GOD.status = string.format("还有伤害 → 碰撞箱再抬到 %d 格", math.floor(GOD.height))
    pcall(UI.refresh)
  end
  GOD.lastHp = hum.Health
end

local function godStart()
  if GOD.on then return true end
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not ch or not hrp then GOD.status = "没有角色" return false end
  GOD.saved = ch:GetPivot()
  GOD.on = true
  GOD.lastHp = nil
  GOD.bumps = 0
  godLift(nil)
  GOD.status = string.format("碰撞箱已抬到 %d 格高空 · 关掉回到地面", math.floor(tonumber(GOD.height) or 300))
  pcall(UI.refresh)
  return true
end

local function godStop()
  GOD.on = false
  local ch = me.Character
  if GOD.saved and ch then
    pcall(function() ch:PivotTo(GOD.saved) end)
  end
  GOD.saved = nil
  GOD.status = "已关闭 · 已回到地面"
  pcall(UI.refresh)
  return true
end

local AXE = { on = false, busy = false, status = "待机", found = 0, got = 0, onlyGround = true }

local function axeNameHit(n)
  n = string.lower(tostring(n))
  return string.find(n, "axe", 1, true) or string.find(n, "hatchet", 1, true)
    or string.find(n, "tomahawk", 1, true) or string.find(n, "斧", 1, true)
end

local function toolCount()
  local n = 0
  local bp = me:FindFirstChild("Backpack")
  if bp then for _, t in ipairs(bp:GetChildren()) do if t:IsA("Tool") then n = n + 1 end end end
  local ch = me.Character
  if ch then for _, t in ipairs(ch:GetChildren()) do if t:IsA("Tool") then n = n + 1 end end end
  return n
end

local function scanAxes()
  local list = {}
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not hrp then return list end
  pcall(function()
    for _, d in ipairs(WS:GetDescendants()) do
      if (d:IsA("Model") or d:IsA("Tool")) and axeNameHit(d.Name) then
        if not (d:IsDescendantOf(ch)) then
          local p = (d:IsA("BasePart") and d) or d:FindFirstChild("Handle")
            or d.PrimaryPart or d:FindFirstChild("Main")
          if p and p:IsA("BasePart") then
            local holder = d.Parent
            local holderHum = holder and holder:IsA("Model") and holder:FindFirstChildOfClass("Humanoid")
            list[#list + 1] = {
              obj = d, pos = p.Position,
              dist = (p.Position - hrp.Position).Magnitude,
              owner = (holder and holder.Name) or "?",
              holder = holderHum and holder or nil,
              fake = d:GetAttribute("FakeWeaponModel") == true,
            }
          end
        end
      end
    end
  end)
  table.sort(list, function(a, b) return a.dist < b.dist end)
  return list
end

local function axeCollectOne(it)
  local ch = me.Character
  if not ch then return false end
  local hrp = ch:FindFirstChild("HumanoidRootPart")
  if not hrp then return false end
  local before = toolCount()
  local dir = Vector3.new(hrp.Position.X - it.pos.X, 0, hrp.Position.Z - it.pos.Z)
  if dir.Magnitude < 0.1 then dir = Vector3.new(1, 0, 0) end
  dir = dir.Unit
  local target = it.pos + dir * 3 + Vector3.new(0, 1.5, 0)
  pcall(function() ch:PivotTo(CFrame.new(target)) end)
  task.wait(0.55)
  pcall(function()
    for _, d in ipairs(it.obj:GetDescendants()) do
      if d:IsA("ProximityPrompt") and type(fireproximityprompt) == "function" then
        pcall(fireproximityprompt, d)
      end
      if d:IsA("ClickDetector") and type(fireclickdetector) == "function" then
        pcall(fireclickdetector, d)
      end
    end
  end)
  task.wait(0.4)
  return toolCount() > before
end

local function pickWeapon()
  local function scan(c)
    if not c then return nil end
    for _, o in ipairs(c:GetChildren()) do
      local n = tostring(o.Name):lower()
      if n:find("axe") or n:find("chain") or n:find("sword") or n:find("spear")
        or n:find("knife") or n:find("club") or n:find("machete")
        or n:find("镐") or n:find("刀") or n:find("剑") or n:find("棒") or n:find("锯") then
        return o
      end
    end
    return nil
  end
  return scan(me.Character) or scan(me:FindFirstChild("Inventory")) or scan(me.Backpack)
end

local function axeKillHolder(it)
  local wpn = pickWeapon()
  if not wpn or not FN_DAMAGE or not it.holder then return false end
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not hrp then return false end
  local hit = false
  for k = 1, 10 do
    local hh = it.holder:FindFirstChildOfClass("Humanoid")
    if not hh or hh.Health <= 0 then hit = true break end
    pcall(function()
      FN_DAMAGE:InvokeServer(it.holder, wpn, "axehunt_" .. k .. "_" .. me.UserId, CFrame.new(hrp.Position), false)
    end)
    task.wait(0.12)
  end
  task.wait(0.35)
  local hh = it.holder and it.holder:FindFirstChildOfClass("Humanoid")
  return hit or (hh ~= nil and hh.Health <= 0)
end

local function axeRun()
  if AXE.busy then return false end
  AXE.busy = true
  AXE.on = true
  local ch = me.Character
  if not ch then
    AXE.busy = false
    AXE.on = false
    AXE.status = "没有角色"
    return false
  end
  local origin = ch:GetPivot()
  AXE.status = "扫描全图中..."
  pcall(UI.refresh)
  local list = scanAxes()
  AXE.found = #list
  if #list == 0 then
    AXE.status = "全图没有找到斧子"
    AXE.busy = false
    AXE.on = false
    pcall(UI.refresh)
    return false
  end
  local got, skip = 0, 0
  for i, it in ipairs(list) do
    if not AXE.on then break end
    if it.holder and AXE.onlyGround ~= false then
      skip = skip + 1
      AXE.status = string.format("%d/%d 跳过 NPC 手上的斧子(%s)", i, #list, it.owner)
    elseif it.holder then

      AXE.status = string.format("%d/%d 击杀 %s 抢斧子", i, #list, it.owner)
      pcall(UI.refresh)
      axeKillHolder(it)
      task.wait(0.3)
      if axeCollectOne(it) then got = got + 1 else skip = skip + 1 end
    else
      if axeCollectOne(it) then got = got + 1 else skip = skip + 1 end
    end
    AXE.status = string.format("%d/%d (%s) 拿到 %d 把", i, #list, it.owner, got)
    pcall(UI.refresh)
  end
  pcall(function() ch:PivotTo(origin) end)
  AXE.got = got
  AXE.status = string.format("扫到 %d 把 · 拿到 %d 把 · 没拿到 %d 把 · 已回原点", #list, got, skip)
  AXE.busy = false
  AXE.on = false
  pcall(UI.refresh)
  return got > 0
end

if type(getgenv().FOREST_HUB_CLEANUP) == "function" then
  pcall(getgenv().FOREST_HUB_CLEANUP)
  getgenv().FOREST_HUB_CLEANUP = nil
end
pcall(function()
  local pg = me:FindFirstChildOfClass("PlayerGui")
  if pg then
    for _, g in ipairs(pg:GetChildren()) do
      if g:IsA("ScreenGui") and (g.Name == "ForestHubGUI" or g.Name == "TreeAuraGUI"
        or g.Name == "KillAuraGUI" or g.Name == "KillAuraGUI2" or g.Name == "FireFeedGUI2") then
        g:Destroy()
      end
    end
  end
  for _, o in ipairs(WS:GetChildren()) do
    if o.Name == "TreeAuraRing" then pcall(function() o:Destroy() end) end
  end
end)

local function rootPart()
  return me.Character and me.Character:FindFirstChild("HumanoidRootPart")
end

local function findTool(wide)
  local function scan(c)
    if not c then return nil end
    for _, o in ipairs(c:GetChildren()) do
      local n = tostring(o.Name):lower()
      if n:find("axe") or n:find("chain") or n:find("锯") then return o end
      if wide and (n:find("sword") or n:find("spear") or n:find("knife")
        or n:find("club") or n:find("machete") or n:find("刀") or n:find("剑") or n:find("棒")) then
        return o
      end
    end
    return nil
  end
  return scan(me.Character) or scan(me:FindFirstChild("Inventory")) or scan(me.Backpack)
end

local function makeHPGui(target, partName, color, title)
  local bg = Instance.new("BillboardGui")
  bg.Name = "ForestHubHP"
  bg.Size = UDim2.new(0, 132, 0, 32)
  bg.StudsOffset = Vector3.new(0, 3.4, 0)
  bg.AlwaysOnTop = true
  bg.MaxDistance = 300
  local lbl = Instance.new("TextLabel")
  lbl.Size = UDim2.fromScale(1, 1)
  lbl.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
  lbl.BackgroundTransparency = 0.38
  lbl.TextColor3 = color
  lbl.Font = Enum.Font.GothamBold
  lbl.TextScaled = true
  lbl.Text = title or "HP …"
  lbl.Parent = bg
  local p = target:FindFirstChild(partName or "Trunk") or target.PrimaryPart
    or target:FindFirstChild("HumanoidRootPart")
  if p then bg.Parent = p else bg.Parent = nil end
  return { gui = bg, lbl = lbl }
end

local TREE = {
  on = false, range = 25, limit = 3, interval = 0.35,
  cutLimit = 0, tp = false, tpRange = 240, lastTp = 0, tpCount = 0,
  cuts = 0, seq = 0, targets = {}, last = 0, status = "待机", ring = nil,
}

local function treeAlive(t)
  if not t or not t.Parent then return false end
  local hp = t:GetAttribute("Health")
  return hp ~= nil and hp > 0
end

local function findTrees(exclude)
  local root = rootPart()
  if not root then return {} end
  local map = WS:FindFirstChild("Map")
  local fol = map and map:FindFirstChild("Foliage")
  if not fol then return {} end
  local set = {}
  for _, e in ipairs(exclude or {}) do set[e] = true end
  local list = {}
  pcall(function()
    for _, o in ipairs(fol:GetChildren()) do
      if o:IsA("Model") and not set[o] then
        local hp = o:GetAttribute("Health")
        local okAxe = o:GetAttribute("AllowTool_GenericAxe") == true
        local okChain = o:GetAttribute("AllowTool_Chainsaw") == true
        if hp and hp > 0 and (okAxe or okChain) then
          local tr = o:FindFirstChild("Trunk")
          local p = tr and tr.Position or (o.PrimaryPart and o.PrimaryPart.Position)
          if p then
            local d = (p - root.Position).Magnitude
            if d <= TREE.range then list[#list+1] = { m = o, d = d } end
          end
        end
      end
    end
  end)
  table.sort(list, function(a, b) return a.d < b.d end)
  local out = {}
  for i = 1, #list do out[i] = list[i].m end
  return out
end

local function refreshTreeTargets()
  local kept = {}
  for _, e in ipairs(TREE.targets) do
    if treeAlive(e.tree) then
      kept[#kept+1] = e
    else
      pcall(function() if e.hp and e.hp.gui then e.hp.gui:Destroy() end end)
    end
  end
  TREE.targets = kept
  if #TREE.targets < TREE.limit then
    local exclude = {}
    for _, e in ipairs(TREE.targets) do exclude[#exclude+1] = e.tree end
    for _, t in ipairs(findTrees(exclude)) do
      if #TREE.targets >= TREE.limit then break end
      TREE.targets[#TREE.targets+1] = {
        tree = t, hp = makeHPGui(t, "Trunk", Color3.fromRGB(255, 220, 80), "HP …"),
      }
    end
  end
  while #TREE.targets > TREE.limit do
    local e = table.remove(TREE.targets)
    pcall(function() if e.hp and e.hp.gui then e.hp.gui:Destroy() end end)
  end
end

local function cutTree(t)
  if (TREE.cutLimit or 0) > 0 and TREE.cuts >= TREE.cutLimit then return false end
  local axe = findTool(false)
  if not axe then TREE.status = "没有斧头"; return false end
  local root = rootPart()
  if not root then return false end
  TREE.seq = TREE.seq + 1
  local ok = pcall(function()
    FN_DAMAGE:InvokeServer(t, axe, TREE.seq .. "_" .. me.UserId, CFrame.new(root.Position), false)
  end)
  if ok then TREE.cuts = TREE.cuts + 1 end
  return ok
end

local function updateTreeHP()
  local best, bh = nil, 1e9
  for _, e in ipairs(TREE.targets) do
    if treeAlive(e.tree) then
      local hp = e.tree:GetAttribute("Health") or 0
      if e.hp and e.hp.lbl then
        local maxhp = tonumber(e.tree:GetAttribute("MaxHealth")) or 50
        e.hp.lbl.Text = "HP " .. math.floor(hp) .. "/" .. math.floor(maxhp)
        if hp < bh then bh = hp best = e.tree end
      end
    end
  end
  return best, bh
end

local function findFarTree()
  local root = rootPart()
  if not root then return nil, 0 end
  local map = WS:FindFirstChild("Map")
  local fol = map and map:FindFirstChild("Foliage")
  if not fol then return nil, 0 end
  local best, bd = nil, 1e9
  pcall(function()
    for _, o in ipairs(fol:GetChildren()) do
      if o:IsA("Model") and treeAlive(o) then
        local tr = o:FindFirstChild("Trunk")
        local p = tr and tr.Position or (o.PrimaryPart and o.PrimaryPart.Position)
        if p then
          local d = (p - root.Position).Magnitude
          if d > TREE.range and d <= (TREE.tpRange or 240) and d < bd then
            bd = d best = o
          end
        end
      end
    end
  end)
  return best, bd
end

local function treeTpTick(now)
  if not TREE.tp then return end
  if now - (TREE.lastTp or 0) < 1.1 then return end
  local tree, d = findFarTree()
  if not tree then return end
  local root = rootPart()
  local tr = tree:FindFirstChild("Trunk") or tree.PrimaryPart
  if not root or not tr then return end
  local dir = root.Position - tr.Position
  if dir.Magnitude < 0.5 then dir = Vector3.new(1, 0, 0) end
  local to = tr.Position + dir.Unit * 7 + Vector3.new(0, 3, 0)
  local ok = pcall(function() me.Character:PivotTo(CFrame.new(to)) end)
  if ok then
    TREE.lastTp = now
    TREE.tpCount = (TREE.tpCount or 0) + 1
    TREE.status = string.format("传送到树旁 %.0f 格", d)
    pcall(UI.refresh)
  end
end

local function tickTree(now)
  if not TREE.on then return end
  if (TREE.cutLimit or 0) > 0 and TREE.cuts >= TREE.cutLimit then
    treeStop()
    TREE.status = "已达砍伐上限 " .. TREE.cutLimit .. " 次，自动停止"
    return
  end
  if not FN_DAMAGE then TREE.status = "找不到伤害远端"; return end
  if now - TREE.last < TREE.interval then return end
  TREE.last = now
  treeTpTick(now)
  refreshTreeTargets()
  if #TREE.targets == 0 then
    TREE.status = "附近无树 (" .. TREE.range .. "m)"
    return
  end
  for _, e in ipairs(TREE.targets) do
    if (TREE.cutLimit or 0) > 0 and TREE.cuts >= TREE.cutLimit then break end
    if treeAlive(e.tree) then cutTree(e.tree) end
  end
  TREE.status = "砍伐 " .. TREE.cuts .. "次 · 锁定" .. #TREE.targets .. "棵"
end

local function treeRingUpdate()
  local root = rootPart()
  if not TREE.ring or not TREE.ring.Parent then return end
  if not TREE.on or not root then TREE.ring.Transparency = 1 return end
  TREE.ring.Transparency = 0.85
  TREE.ring.Size = Vector3.new(0.4, TREE.range * 2, TREE.range * 2)
  TREE.ring.CFrame = CFrame.new(root.Position.X, root.Position.Y - 2.6, root.Position.Z)
    * CFrame.Angles(0, 0, math.pi / 2)
end

local function treeStart()
  if not FN_DAMAGE then TREE.status = "找不到砍伐远端"; return false end
  TREE.on = true
  TREE.cuts = 0
  if not TREE.ring or not TREE.ring.Parent then
    local p = Instance.new("Part")
    p.Name = "TreeAuraRing"
    p.Shape = Enum.PartType.Cylinder
    p.Size = Vector3.new(0.4, 0.4, 0.4)
    p.Material = Enum.Material.Neon
    p.BrickColor = BrickColor.new("Bright green")
    p.CanCollide = false
    p.Anchored = true
    p.Transparency = 0.85
    p.Parent = WS
    TREE.ring = p
  end
  TREE.status = "砍树光环已开 " .. TREE.range .. "m"
  return true
end

local function treeStop()
  TREE.on = false
  if TREE.ring then pcall(function() TREE.ring:Destroy() end) TREE.ring = nil end
  for _, e in ipairs(TREE.targets) do
    pcall(function() if e.hp and e.hp.gui then e.hp.gui:Destroy() end end)
  end
  TREE.targets = {}
  TREE.status = "已关闭"
end

local KILL = {
  on = false, range = 40, interval = 0.3, scanInterval = 2.5,
  maxTargets = 6,
  killLimit = 0,
  autoApproach = true,
  silent = true,
  hits = 0, kills = 0, seq = 0, targets = {}, cache = {},
  last = 0, lastScan = 0, status = "待机",
  origin = nil, away = false, lastTp = 0,
}

local function npcAlive(n)
  if not n or not n.Parent or not n:IsA("Model") then return false end
  if game.Players:FindFirstChild(n.Name) then return false end
  local h = n:FindFirstChildOfClass("Humanoid")
  if not h or h.Health <= 0 then return false end
  return n:FindFirstChild("HumanoidRootPart") ~= nil
end

local function scanNPCs()
  local list = {}
  local root = rootPart()
  if not root then return list end
  local seen = {}
  for _, cname in ipairs({ "Characters", "Bats" }) do
    local c = WS:FindFirstChild(cname)
    if c then
      pcall(function()
        for _, o in ipairs(c:GetChildren()) do
          if o:IsA("Model") and not seen[o] and npcAlive(o) then
            seen[o] = true
            local hr = o:FindFirstChild("HumanoidRootPart")
            local d = (hr.Position - root.Position).Magnitude
            if d <= KILL.range then list[#list+1] = { m = o, d = d } end
          end
        end
      end)
    end
  end
  pcall(function()
    for _, o in ipairs(WS:GetChildren()) do
      if o:IsA("Model") and not seen[o] and npcAlive(o) then
        local hr = o:FindFirstChild("HumanoidRootPart")
        local d = (hr.Position - root.Position).Magnitude
        if d <= KILL.range then seen[o] = true list[#list+1] = { m = o, d = d } end
      end
    end
  end)
  table.sort(list, function(a, b) return a.d < b.d end)
  return list
end

local function refreshKillTargets()
  local kept = {}
  for _, e in ipairs(KILL.targets) do
    if npcAlive(e.npc) then
      local root = rootPart()
      local hr = e.npc:FindFirstChild("HumanoidRootPart")
      if root and hr and (hr.Position - root.Position).Magnitude <= KILL.range then
        kept[#kept+1] = e
      else
        pcall(function() if e.hp and e.hp.gui then e.hp.gui:Destroy() end end)
      end
    else
      if not e.counted then
        e.counted = true
        KILL.kills = KILL.kills + 1
      end
      pcall(function() if e.hp and e.hp.gui then e.hp.gui:Destroy() end end)
    end
  end
  KILL.targets = kept
  if #KILL.targets >= KILL.maxTargets then return end
  local set = {}
  for _, e in ipairs(KILL.targets) do set[e.npc] = true end
  for _, x in ipairs(KILL.cache) do
    if #KILL.targets >= KILL.maxTargets then break end
    if not set[x.m] and npcAlive(x.m) then
      KILL.targets[#KILL.targets+1] = {
        npc = x.m, hp = makeHPGui(x.m, nil, Color3.fromRGB(255, 90, 90), "HP …"),
      }
      set[x.m] = true
    end
  end
end

local function approachNPC(n)
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  local tr = n and n:FindFirstChild("HumanoidRootPart")
  if not hrp or not tr then return false end
  if not KILL.origin then
    KILL.origin = ch:GetPivot()
    KILL.away = true
  end
  local dir = Vector3.new(hrp.Position.X - tr.Position.X, 0, hrp.Position.Z - tr.Position.Z)
  if dir.Magnitude < 0.5 then dir = Vector3.new(1, 0, 0) end
  dir = dir.Unit
  local spot = tr.Position + dir * 3.6
  local rp = RaycastParams.new()
  rp.FilterDescendantsInstances = { ch }
  rp.FilterType = Enum.RaycastFilterType.Exclude
  local hit = nil
  pcall(function() hit = WS:Raycast(spot + Vector3.new(0, 16, 0), Vector3.new(0, -60, 0), rp) end)
  local y = hit and (hit.Position.Y + 2.6) or (tr.Position.Y + 2.2)
  pcall(function() ch:PivotTo(CFrame.new(Vector3.new(spot.X, y, spot.Z))) end)
  KILL.lastTp = os.clock()
  return true
end

local function attackNPC(n)
  local wpn = findTool(true)
  if not wpn then KILL.status = "没有武器"; return false end
  if not FN_DAMAGE then return false end
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  local tr = n and n:FindFirstChild("HumanoidRootPart")
  if not hrp or not tr then return false end
  local dist = (tr.Position - hrp.Position).Magnitude

  if not KILL.silent and KILL.autoApproach and dist > 10 then
    approachNPC(n)
    return false
  end

  KILL.seq = KILL.seq + 1
  local seq = KILL.seq .. "_" .. me.UserId

  if KILL.silent then

    local wp = nil
    pcall(function() wp = wpn:GetPivot() end)
    pcall(function() wpn:PivotTo(CFrame.new(tr.Position + Vector3.new(0, 2, 0))) end)
    local ok = pcall(function()
      FN_DAMAGE:InvokeServer(n, wpn, seq, CFrame.new(tr.Position), false)
    end)
    if wp then pcall(function() wpn:PivotTo(wp) end) end
    if ok then KILL.hits = KILL.hits + 1 end
    return ok
  end

  local ok = pcall(function()
    FN_DAMAGE:InvokeServer(n, wpn, seq, CFrame.new(tr.Position), false)
  end)
  if ok then KILL.hits = KILL.hits + 1 end
  return ok
end

local function updateKillHP()
  for _, e in ipairs(KILL.targets) do
    if npcAlive(e.npc) and e.hp and e.hp.lbl then
      local h = e.npc:FindFirstChildOfClass("Humanoid")
      e.hp.lbl.Text = e.npc.Name .. " " .. math.floor(h.Health) .. "/" .. math.floor(h.MaxHealth)
    end
  end
end

local function tickKill(now)
  if not KILL.on then return end
  if not FN_DAMAGE then KILL.status = "找不到伤害远端"; return end
  if (KILL.killLimit or 0) > 0 and KILL.kills >= KILL.killLimit then
    killStop()
    KILL.status = "已达击杀上限 " .. KILL.killLimit .. " 只，自动停止"
    return
  end
  if now - KILL.lastScan >= KILL.scanInterval or #KILL.cache == 0 then
    KILL.cache = scanNPCs()
    KILL.lastScan = now
  end
  if now - KILL.last < KILL.interval then return end
  KILL.last = now
  refreshKillTargets()
  if #KILL.targets == 0 then
    KILL.status = "范围内无怪 (" .. KILL.range .. "m)"
    if not KILL.silent and KILL.away and now - (KILL.lastTp or 0) > 2.5 then
      local ch = me.Character
      if ch and KILL.origin then pcall(function() ch:PivotTo(KILL.origin) end) end
      KILL.origin = nil
      KILL.away = false
    end
    return
  end
  for _, e in ipairs(KILL.targets) do
    if npcAlive(e.npc) then attackNPC(e.npc) end
  end
  KILL.status = "击杀 " .. KILL.kills .. " / 攻击 " .. KILL.hits .. " · " .. #KILL.targets .. "只"
    .. (KILL.silent and " · 静默站桩(武器远程)" or "")
end

local function killStart()
  if not FN_DAMAGE then KILL.status = "找不到伤害远端"; return false end
  KILL.on = true
  KILL.kills = 0
  KILL.hits = 0
  KILL.lastScan = 0
  KILL.origin = nil
  KILL.away = false
  KILL.status = "杀戮光环已开 " .. KILL.range .. "m" .. (KILL.silent and " · 静默" or "")
  return true
end

local function killStop()
  KILL.on = false
  for _, e in ipairs(KILL.targets) do
    pcall(function() if e.hp and e.hp.gui then e.hp.gui:Destroy() end end)
  end
  KILL.targets = {}
  local ch = me.Character
  if KILL.away and ch and KILL.origin then
    pcall(function() ch:PivotTo(KILL.origin) end)
  end
  KILL.origin = nil
  KILL.away = false
  KILL.status = "已关闭"
end

local FIRE = { busy = false, fed = 0, status = "待机" }

local function mainFire()
  local m = WS:FindFirstChild("Map")
  local c = m and m:FindFirstChild("Campground")
  return c and c:FindFirstChild("MainFire")
end

local function collectBurnable()
  local items = WS:FindFirstChild("Items")
  local list = {}
  if not items then return list end
  for _, o in ipairs(items:GetChildren()) do
    if o:IsA("Model") and o:GetAttribute("BurnFuel") then list[#list+1] = o end
  end
  return list
end

local function stackPos(base, y)
  local j = 0.06
  return Vector3.new(
    base.X + (math.random() - 0.5) * j,
    y or base.Y,
    base.Z + (math.random() - 0.5) * j
  )
end

local function pinVel(o)
  pcall(function()
    if o:IsA("Model") then
      local p = o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
      if p then
        p.AssemblyLinearVelocity = Vector3.zero
        p.AssemblyAngularVelocity = Vector3.zero
      end
    elseif o:IsA("BasePart") then
      o.AssemblyLinearVelocity = Vector3.zero
      o.AssemblyAngularVelocity = Vector3.zero
    end
  end)
end

local function fireStack(holdY)
  holdY = tonumber(holdY) or 10
  if FIRE.busy then FIRE.status = "正在传送中..."; return 0 end
  local mf = mainFire()
  if not mf then FIRE.status = "找不到篝火"; return 0 end
  local center = mf:FindFirstChild("Center")
  local base
  if center and center:IsA("BasePart") then
    base = center.Position
  else
    local p = mf:FindFirstChildWhichIsA("BasePart")
    base = p and p.Position
  end
  if not base then FIRE.status = "找不到篝火中心"; return 0 end
  local list = collectBurnable()
  local total = #list
  if total == 0 then FIRE.status = "没有可燃物"; return 0 end

  FIRE.busy = true
  task.spawn(function()
    local moved = 0
    for i, o in ipairs(list) do
      if o.Parent then
        local pos = stackPos(base, base.Y + holdY)
        local ok = pcall(function()
          if FN_DRAG_START then FN_DRAG_START:FireServer(o) end
          task.wait(0.02)
          o:PivotTo(CFrame.new(pos))
          pinVel(o)
          task.wait(0.02)
          if FN_DRAG_STOP then FN_DRAG_STOP:FireServer(o) end
        end)
        if ok then moved = moved + 1 end
      end
      if i % 6 == 0 then FIRE.status = "传送 " .. i .. "/" .. total end
      task.wait(0.012)
    end
    FIRE.fed = FIRE.fed + moved
    FIRE.status = "已传 " .. moved .. "/" .. total .. " 件到篝火上方" .. holdY .. "格"
    FIRE.busy = false
    pcall(UI.refresh)
  end)
  return total
end

local feedFire = fireStack

--// ---------------- 一键把全部食物搬到篝火 ----------------
local FOODFIRE = { busy = false, status = "待机", moved = 0, total = 0, radius = 9 }

local function collectAllFood()
  local items = WS:FindFirstChild("Items")
  local list = {}
  if not items then return list end
  local inv = me:FindFirstChild("Backpack")
  for _, o in ipairs(items:GetChildren()) do
    if o:IsA("Model") then
      local r = tonumber(o:GetAttribute("RestoreHunger"))
      if r and r > 0 then
        local skip = false
        if me.Character and o:IsDescendantOf(me.Character) then skip = true end
        if inv and o:IsDescendantOf(inv) then skip = true end
        if not skip then
          local holder = o.Parent
          if holder and holder:IsA("Model") and holder:FindFirstChildOfClass("Humanoid") then
            skip = true
          end
        end
        if not skip then
          local p = o.PrimaryPart or o:FindFirstChild("Handle") or o:FindFirstChildWhichIsA("BasePart")
          if p then
            list[#list + 1] = { m = o, pos = p.Position }
          end
        end
      end
    end
  end
  table.sort(list, function(a, b)
    local hrp = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return a.m.Name < b.m.Name end
    return (a.pos - hrp.Position).Magnitude < (b.pos - hrp.Position).Magnitude
  end)
  local out = {}
  for _, e in ipairs(list) do out[#out + 1] = e.m end
  return out
end

local function foodToFire()
  if FOODFIRE.busy then FOODFIRE.status = "正在传送中..." return 0 end
  local mf = mainFire()
  if not mf then FOODFIRE.status = "找不到篝火" return 0 end
  local center = mf:FindFirstChild("Center")
  local base = center and center.Position
  if not base then
    local bp = mf:FindFirstChildWhichIsA("BasePart")
    base = bp and bp.Position
  end
  if not base then FOODFIRE.status = "找不到篝火中心" return 0 end
  local list = collectAllFood()
  local total = #list
  if total == 0 then FOODFIRE.status = "地图上没有可搬的食物" return 0 end

  FOODFIRE.busy = true
  FOODFIRE.total = total
  FOODFIRE.moved = 0
  FOODFIRE.status = "开始搬运 " .. total .. " 份食物"
  pcall(UI.refresh)

  task.spawn(function()
    local R = math.clamp(tonumber(FOODFIRE.radius) or 9, 2.5, 30)
    local phi = 2.399963229728653
    local plan = {}
    for i = 1, total do
      local k = (i - 1) / math.max(1, total)
      local rr = R * math.sqrt(k + 0.5 / total)
      local ang = (i - 1) * phi
      plan[i] = Vector3.new(
        base.X + math.cos(ang) * rr,
        base.Y + 1.35 + 1.15 * (1 - rr / R),
        base.Z + math.sin(ang) * rr
      )
    end

    local function partOf(o)
      return o.PrimaryPart or o:FindFirstChild("Handle") or o:FindFirstChildWhichIsA("BasePart")
    end

    local function dragTo(o, pos)
      local ok = pcall(function()
        if FN_DRAG_START then FN_DRAG_START:FireServer(o) end
        task.wait(0.03)
        o:PivotTo(CFrame.new(pos))
        pinVel(o)
        task.wait(0.03)
        if FN_DRAG_STOP then FN_DRAG_STOP:FireServer(o) end
      end)
      return ok
    end

    local movedCount = 0
    for i, o in ipairs(list) do
      if o and o.Parent then
        if dragTo(o, plan[i]) then movedCount = movedCount + 1 end
      end
      if i % 8 == 0 or i == total then
        FOODFIRE.moved = movedCount
        FOODFIRE.status = string.format("第一遍 %d/%d", i, total)
        pcall(UI.refresh)
      end
      task.wait(0.055)
    end

    -- 校验 + 重试被服务器拉回的
    task.wait(0.7)
    local retry = {}
    for i, o in ipairs(list) do
      if o and o.Parent and plan[i] then
        local p = partOf(o)
        if p and (p.Position - plan[i]).Magnitude > 12 then
          retry[#retry + 1] = { o = o, pos = plan[i] }
        end
      end
    end

    if #retry > 0 then
      FOODFIRE.status = string.format("重试 %d 件未到位的食物", #retry)
      pcall(UI.refresh)
      for n, e in ipairs(retry) do
        if e.o.Parent then
          dragTo(e.o, e.pos)
          task.wait(0.12)
        end
        if n % 5 == 0 then
          FOODFIRE.status = string.format("重试 %d/%d", n, #retry)
          pcall(UI.refresh)
        end
      end
      task.wait(0.6)
    end

    local landed = 0
    for i, o in ipairs(list) do
      if o and o.Parent and plan[i] then
        local p = partOf(o)
        if p and (p.Position - plan[i]).Magnitude < 16 then landed = landed + 1 end
      end
    end

    FOODFIRE.moved = landed
    FOODFIRE.busy = false
    local fail = total - landed
    if fail <= 0 then
      FOODFIRE.status = string.format("完成：%d/%d 份食物已堆到篝火", landed, total)
    else
      FOODFIRE.status = string.format("完成：%d/%d 到位，%d 份被系统拉回（可再点一次）", landed, total, fail)
    end
    pcall(UI.refresh)
  end)
  return total
end

local function foodFireCfg(radius)
  if radius ~= nil then
    FOODFIRE.radius = math.clamp(tonumber(radius) or FOODFIRE.radius, 2.5, 30)
  end
  return "radius=" .. tostring(FOODFIRE.radius)
end

local function clearAir()
  if FIRE.busy then FIRE.status = "正在投喂中..."; return 0 end
  local list = {}
  for _, o in ipairs(collectBurnable()) do
    local p = o:FindFirstChildWhichIsA("BasePart")
    if p and p.Position.Y > 3.5 then list[#list+1] = o end
  end
  if #list == 0 then FIRE.status = "没有卡在空中的物品"; return 0 end
  FIRE.busy = true
  task.spawn(function()
    local mf = mainFire()
    local done = 0
    for i, o in ipairs(list) do
      if o.Parent and mf then
        pcall(function()
          FN_DRAG_START:FireServer(o)
          task.wait(0.06)
          o:PivotTo(CFrame.new(0, 2, 0))
          task.wait(0.06)
          FN_BURN:FireServer(mf, o)
          task.wait(0.08)
          FN_DRAG_STOP:FireServer(o)
        end)
        if not o.Parent then done = done + 1 end
      end
      FIRE.status = "清理 " .. i .. "/" .. #list
      task.wait(0.12)
    end
    FIRE.status = "空中清理完成 " .. done .. "/" .. #list
    FIRE.busy = false
  end)
  return #list
end

local SCRAP = { busy = false, sent = 0, status = "待机", includeParts = true,
  cats = { junk = true, log = true } }
local SCRAP_MIN = 2

-- 原木类关键字（其余可粉碎物一律算废品）
local LOG_KEY = { "log", "logs", "wood", "timber", "trunk", "branch", "stick", "plank",
  "原木", "木头", "木材", "树干", "树枝", "木板" }

local function scrapCatOf(o)
  local nm = string.lower(tostring(o.Name or ""))
  for _, k in ipairs(LOG_KEY) do
    if string.find(nm, k, 1, true) then return "log" end
  end
  return "junk"
end

local function scrapper()
  local m = WS:FindFirstChild("Map")
  local c = m and m:FindFirstChild("Campground")
  return c and c:FindFirstChild("Scrapper")
end

local function collectScrappable(includeParts, ignoreCats)
  local items = WS:FindFirstChild("Items")
  local list = {}
  if not items then return list end
  for _, o in ipairs(items:GetChildren()) do
    if o:IsA("Model") then
      local cat = scrapCatOf(o)
      local v = tonumber(o:GetAttribute("Scrappable"))
      local want = ignoreCats or SCRAP.cats[cat]
      if want then
        if v and v > 0 and (includeParts or v >= SCRAP_MIN) then
          list[#list+1] = o
        elseif not ignoreCats and cat == "log" then
          -- 原木没有 Scrappable 属性，勾选「原木」时按名字收集
          list[#list+1] = o
        end
      end
    end
  end
  return list
end

local function scrapTeleport(holdY)
  if SCRAP.busy then SCRAP.status = "正在传送中..."; return 0 end
  local sc = scrapper()
  if not sc then SCRAP.status = "找不到粉碎机"; return 0 end
  local holes = sc:FindFirstChild("Holes") or sc:FindFirstChild("Chute")
  if not holes or not holes:IsA("BasePart") then SCRAP.status = "找不到投料口"; return 0 end
  local list = collectScrappable(SCRAP.includeParts)
  local total = #list
  if total == 0 then SCRAP.status = "没有可粉碎物品"; return 0 end

  local base = holes.Position
  local ny = tonumber(holdY) or 5
  local DROP_Y = base.Y + ny
  SCRAP.busy = true
  task.spawn(function()
    local moved = 0
    for i, o in ipairs(list) do
      if o.Parent then
        local p = o:FindFirstChildWhichIsA("BasePart")

        if not p or (p.Position - base).Magnitude > 4 then
          local pos = stackPos(base, DROP_Y)
          local ok = pcall(function()
            if FN_DRAG_START then FN_DRAG_START:FireServer(o) end
            o:PivotTo(CFrame.new(pos))
            pinVel(o)
            if FN_DRAG_STOP then FN_DRAG_STOP:FireServer(o) end
          end)
          if ok then moved = moved + 1 end
        end
      end
      if i % 8 == 0 then SCRAP.status = "传送 " .. i .. "/" .. total end
      task.wait(0.012)
    end
    SCRAP.sent = SCRAP.sent + moved
    SCRAP.status = "已传 " .. moved .. " 件到粉碎机上方" .. ny .. "格 (共" .. total .. "件)"
    SCRAP.busy = false
  end)
  return total
end

local function scrapDrop()
  if SCRAP.busy then SCRAP.status = "正在传送中..."; return 0 end
  local sc = scrapper()
  if not sc then SCRAP.status = "找不到粉碎机"; return 0 end
  local holes = sc:FindFirstChild("Holes") or sc:FindFirstChild("Chute")
  if not holes or not holes:IsA("BasePart") then SCRAP.status = "找不到投料口"; return 0 end
  local list = collectScrappable(SCRAP.includeParts)
  local total = #list
  if total == 0 then SCRAP.status = "没有可粉碎物品"; return 0 end

  local base = holes.Position
  SCRAP.busy = true
  task.spawn(function()
    local xs, ys, zs = {}, {}, {}
    for i, o in ipairs(list) do
      if o.Parent then
        local sp = stackPos(base)
        xs[i], zs[i] = sp.X, sp.Z
        ys[i] = base.Y + 10
        pcall(function()
          if FN_DRAG_START then FN_DRAG_START:FireServer(o) end
          task.wait(0.02)
          o:PivotTo(CFrame.new(xs[i], ys[i], zs[i]))
        end)
      end
    end
    SCRAP.status = "已抬到上方5格，开始下落"
    task.wait(0.25)
    for step = 1, 14 do
      local moving = false
      for i, o in ipairs(list) do
        if o.Parent and ys[i] and ys[i] > base.Y + 0.5 then
          ys[i] = ys[i] - (0.35 + step * 0.06)
          if ys[i] < base.Y + 0.5 then ys[i] = base.Y + 0.5 end
          pcall(function() o:PivotTo(CFrame.new(xs[i], ys[i], zs[i])) end)
          moving = true
        end
      end
      if not moving then break end
      task.wait(0.02)
    end
    task.wait(0.1)
    for _, o in ipairs(list) do
      if o.Parent and FN_DRAG_STOP then
        pcall(function() FN_DRAG_STOP:FireServer(o) end)
      end
    end
    SCRAP.status = "已投入 " .. total .. " 件"
    SCRAP.busy = false
  end)
  return total
end

local AXET = { busy = false, status = "待机", moved = 0, found = 0, onlyGround = true }

local function axeTeleportAll()
  if AXET.busy then AXET.status = "正在传送..."; return 0 end
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not hrp then AXET.status = "没有角色"; return 0 end

  local inv = me:FindFirstChild("Inventory")
  local list = {}
  pcall(function()
    for _, d in ipairs(WS:GetDescendants()) do
      if (d:IsA("Model") or d:IsA("Tool")) and axeNameHit(d.Name) then
        local skip = (ch and d:IsDescendantOf(ch)) or (inv and d:IsDescendantOf(inv))
        local holder = d.Parent
        if not skip and AXET.onlyGround ~= false and holder
          and holder:IsA("Model") and holder:FindFirstChildOfClass("Humanoid")
          and not game.Players:FindFirstChild(holder.Name) then
          skip = true
        end
        if not skip then list[#list + 1] = d end
      end
    end
  end)
  AXET.found = #list
  local total = #list
  if total == 0 then
    AXET.status = "全图没有斧头"
    pcall(UI.refresh)
    return 0
  end

  local front = hrp.CFrame * CFrame.new(0, 2.5, -3)
  AXET.busy = true
  task.spawn(function()
    local moved = 0
    for i, d in ipairs(list) do
      if d.Parent then

        local off = front * CFrame.new((math.random() - 0.5) * 0.1, 0, (math.random() - 0.5) * 0.1)
        local ok = pcall(function()
          if FN_DRAG_START then FN_DRAG_START:FireServer(d) end
          task.wait(0.03)
          if d:IsA("Model") and (d.PrimaryPart or d:FindFirstChild("Main") or d:FindFirstChild("Handle")) then
            d:PivotTo(off)
          elseif d:IsA("BasePart") then
            d.CFrame = off
          end
          task.wait(0.03)
          if FN_DRAG_STOP then FN_DRAG_STOP:FireServer(d) end
        end)
        if ok then moved = moved + 1 end
      end
      AXET.status = "传送 " .. i .. "/" .. total
      if i % 3 == 0 then pcall(UI.refresh) end
      task.wait(0.06)
    end
    AXET.moved = moved
    AXET.status = "已传 " .. moved .. "/" .. total .. " 把到面前"
    AXET.busy = false
    pcall(UI.refresh)
  end)
  return total
end

local CS = game:GetService("CollectionService")
local FOOD = { busy = false, eaten = 0, status = "待机", target = 180 }
local _IH = nil

local function getInteraction()
  if _IH then return _IH end
  local m
  for _, x in ipairs(getloadedmodules()) do
    if x.Name == "InteractionHandler" then m = x break end
  end
  if not m then return nil end
  local ok, res = pcall(require, m)
  if ok and type(res) == "table" then _IH = res end
  return _IH
end

local FOOD_OK = { "steak", "cooked", "cake", "carrot", "berry", "berries", "apple",
  "bread", "pumpkin", "corn", "potato", "coconut", "meat", "fish", "egg", "honey" }
local FOOD_BAD = { "morsel", "raw", "rotten", "spoiled", "corpse", "bone", "pelt", "hide", "poison" }

local function foodAllowed(name)
  local n = string.lower(tostring(name or ""))
  for _, b in ipairs(FOOD_BAD) do
    if string.find(n, b, 1, true) then return false end
  end
  for _, g in ipairs(FOOD_OK) do
    if string.find(n, g, 1, true) then return true end
  end
  return false
end

local FOOD_SKIP = { n = 0 }

local function findFoods()
  local items = WS:FindFirstChild("Items")
  local list = {}
  local skipped = 0
  if not items then return list end
  pcall(function()
    for _, d in ipairs(items:GetChildren()) do
      local r = tonumber(d:GetAttribute("RestoreHunger"))
      if r and r > 0 then
        if foodAllowed(d.Name) then
          local p = d:FindFirstChild("Handle") or d:FindFirstChildWhichIsA("BasePart")
          if p then list[#list + 1] = { m = d, pos = p.Position, restore = r } end
        else
          skipped = skipped + 1
        end
      end
    end
  end)
  FOOD_SKIP.n = skipped

  table.sort(list, function(a, b)
    if a.restore ~= b.restore then return a.restore < b.restore end
    return a.pos.Magnitude < b.pos.Magnitude
  end)
  return list
end

local function eatRun(goalHunger)
  if FOOD.busy then FOOD.status = "正在吃..."; return 0 end
  local IH = getInteraction()
  if not IH then FOOD.status = "找不到交互模块"; return 0 end
  local ch = me.Character
  if not ch then FOOD.status = "没有角色"; return 0 end
  local origin = ch:GetPivot()
  local h0 = tonumber(me:GetAttribute("Hunger")) or 0
  local goal = math.clamp(tonumber(goalHunger) or FOOD.target or 180, 10, 200)
  FOOD.busy = true
  task.spawn(function()
    local eaten = 0
    for _ = 1, 120 do
      local hunger = tonumber(me:GetAttribute("Hunger")) or 0
      if hunger >= goal then break end
      local list = findFoods()
      if #list == 0 then
        FOOD.status = "附近没有可吃的（只吃熟食/胡萝卜/浆果，跳过 " .. FOOD_SKIP.n .. " 个其它）"
        break
      end
      local hrp = ch:FindFirstChild("HumanoidRootPart")
      if not hrp then break end
      table.sort(list, function(a, b)
        return (a.pos - hrp.Position).Magnitude < (b.pos - hrp.Position).Magnitude
      end)
      local pick = list[1]
      if (pick.pos - hrp.Position).Magnitude > 6 then
        pcall(function() ch:PivotTo(CFrame.new(pick.pos + Vector3.new(1.2, 3, 1.2))) end)
        task.wait(0.4)
      end
      local ok = false
      pcall(function() ok = IH.AttemptConsumeItem(pick.m) end)
      task.wait(0.45)
      if ok or pick.m.Parent == nil then eaten = eaten + 1 end
      FOOD.status = "吃了 " .. eaten .. " 份 · 饱食 "
        .. string.format("%.0f", tonumber(me:GetAttribute("Hunger")) or 0)
        .. " · 下一份 " .. pick.m.Name
      pcall(UI.refresh)
    end
    local h1 = tonumber(me:GetAttribute("Hunger")) or 0
    FOOD.eaten = FOOD.eaten + eaten
    FOOD.status = string.format("吃到 %.0f · 吃了 %d 份 · 饱食 %.0f→%.0f", goal, eaten, h0, h1)
    if origin then pcall(function() ch:PivotTo(origin) end) end
    FOOD.busy = false
    pcall(UI.refresh)
  end)
  return -1
end

local PICK = { names = {}, idx = 1, cur = "", curCn = "", count = 1, busy = false, status = "待机" }

local CN_FULL = {
  ["log"] = "原木", ["logs"] = "原木", ["wood log"] = "原木", ["tree log"] = "原木",
  ["stick"] = "木棍", ["sticks"] = "木棍", ["branch"] = "树枝", ["branches"] = "树枝",
  ["plank"] = "木板", ["planks"] = "木板", ["wood"] = "木头", ["timber"] = "木材",
  ["stone"] = "石头", ["stones"] = "石头", ["rock"] = "岩石", ["rocks"] = "岩石",
  ["small stone"] = "小石头", ["flint"] = "燧石", ["gravel"] = "碎石",
  ["berry"] = "浆果", ["berries"] = "浆果", ["blueberry"] = "蓝莓", ["blueberries"] = "蓝莓",
  ["mushroom"] = "蘑菇", ["mushrooms"] = "蘑菇", ["apple"] = "苹果", ["coconut"] = "椰子",
  ["raw meat"] = "生肉", ["cooked meat"] = "熟肉", ["meat"] = "肉", ["fish"] = "鱼",
  ["raw fish"] = "生鱼", ["cooked fish"] = "熟鱼", ["egg"] = "蛋", ["honey"] = "蜂蜜",
  ["hide"] = "兽皮", ["leather"] = "皮革", ["fur"] = "毛皮", ["pelt"] = "毛皮",
  ["bone"] = "骨头", ["bones"] = "骨头", ["feather"] = "羽毛", ["feathers"] = "羽毛",
  ["fiber"] = "纤维", ["fibre"] = "纤维", ["rope"] = "绳子", ["cloth"] = "布",
  ["fabric"] = "布料", ["string"] = "细绳", ["thread"] = "线",
  ["sapling"] = "树苗", ["saplings"] = "树苗", ["seed"] = "种子", ["seeds"] = "种子",
  ["coal"] = "煤炭", ["charcoal"] = "木炭", ["iron"] = "铁", ["iron ore"] = "铁矿石",
  ["copper"] = "铜", ["copper ore"] = "铜矿石", ["sulfur"] = "硫磺", ["gunpowder"] = "火药",
  ["nail"] = "钉子", ["nails"] = "钉子", ["screw"] = "螺丝", ["screws"] = "螺丝",
  ["bolt"] = "螺栓", ["gear"] = "齿轮", ["metal"] = "金属", ["scrap"] = "废料",
  ["battery"] = "电池", ["batteries"] = "电池", ["fuel"] = "燃料", ["gas"] = "汽油",
  ["oil"] = "油", ["water"] = "水", ["bucket"] = "水桶",
  ["axe"] = "斧头", ["axes"] = "斧头", ["chainsaw"] = "电锯", ["pickaxe"] = "镐",
  ["shovel"] = "铲子", ["spear"] = "长矛", ["bow"] = "弓", ["arrow"] = "箭",
  ["arrows"] = "箭", ["knife"] = "小刀", ["machete"] = "砍刀", ["club"] = "棍棒",
  ["torch"] = "火把", ["lantern"] = "提灯", ["flare"] = "信号弹",
  ["bandage"] = "绷带", ["medicine"] = "药品", ["medkit"] = "医疗包", ["herb"] = "草药",
  ["explosive"] = "炸药", ["bomb"] = "炸弹", ["dynamite"] = "炸药", ["gun"] = "枪",
  ["helmet"] = "头盔", ["armor"] = "护甲", ["armour"] = "护甲", ["boots"] = "靴子",
  ["pouch"] = "小袋", ["bag"] = "袋子", ["backpack"] = "背包",
  ["salt"] = "盐", ["sugar"] = "糖", ["pumpkin"] = "南瓜", ["corn"] = "玉米",
  ["potato"] = "土豆", ["carrot"] = "胡萝卜", ["wheat"] = "小麦", ["rice"] = "大米",
  ["crate"] = "木箱", ["box"] = "箱子", ["chest"] = "箱子", ["barrel"] = "木桶",
  ["tent"] = "帐篷", ["map"] = "地图", ["compass"] = "指南针", ["radio"] = "电台",
}

local CN_WORD = {
  ["raw"] = "生", ["cooked"] = "熟", ["small"] = "小", ["big"] = "大", ["large"] = "大",
  ["old"] = "旧", ["broken"] = "破损", ["dirty"] = "脏", ["clean"] = "干净",
  ["gold"] = "金", ["silver"] = "银", ["stone"] = "石头", ["wooden"] = "木制",
  ["iron"] = "铁", ["steel"] = "钢", ["leather"] = "皮革", ["fur"] = "毛皮",
}

local function cnName(name)
  local low = string.lower(tostring(name or ""))
  low = string.gsub(low, "_", " ")
  low = string.gsub(low, "^%s*(.-)%s*$", "%1")
  if CN_FULL[low] then return CN_FULL[low] end
  local parts, any = {}, false
  for w in string.gmatch(low, "%S+") do
    local t = CN_FULL[w] or CN_WORD[w]
    if not t and string.sub(w, -1) == "s" then
      local sw = string.sub(w, 1, -2)
      t = CN_FULL[sw] or CN_WORD[sw]
    end
    if t then parts[#parts + 1] = t any = true else parts[#parts + 1] = w end
  end
  if any and #parts > 1 then return table.concat(parts, "") end
  if any then return parts[1] end
  return tostring(name or "")
end

local function refreshItemNames()
  local items = WS:FindFirstChild("Items")
  local seen, list = {}, {}
  if items then
    pcall(function()
      for _, d in ipairs(items:GetChildren()) do
        if d:IsA("Model") and d:GetAttribute("Interaction") ~= nil then
          local n = d.Name
          if not seen[n] then
            seen[n] = true
            list[#list + 1] = { en = n, cn = cnName(n) }
          end
        end
      end
    end)
  end
  table.sort(list, function(a, b) return a.en < b.en end)
  local keep = PICK.cur
  PICK.names = list
  PICK.idx = 1
  if keep ~= "" then
    for i, v in ipairs(list) do
      if v.en == keep then PICK.idx = i break end
    end
  end
  if PICK.idx > #list then PICK.idx = #list end
  if PICK.idx < 1 then PICK.idx = 1 end
  local it = list[PICK.idx]
  PICK.cur = it and it.en or ""
  PICK.curCn = it and it.cn or ""
  return list
end

local function pickStep(d)
  if #PICK.names == 0 then refreshItemNames() end
  if #PICK.names == 0 then PICK.cur = "" PICK.curCn = "" PICK.status = "地图上没有可选物品" return end
  PICK.idx = ((PICK.idx - 1 + d) % #PICK.names) + 1
  local it = PICK.names[PICK.idx]
  PICK.cur = it.en
  PICK.curCn = it.cn
  PICK.status = "已选 " .. it.cn .. (it.cn ~= it.en and ("（" .. it.en .. "）") or "")
  pcall(UI.refresh)
end

local function pickAnchor(where)
  if where == "me" then
    local ch = me.Character
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    return hrp.CFrame * CFrame.new(0, 2.5, -3)
  elseif where == "fire" then
    local mf = mainFire()
    local c = mf and mf:FindFirstChild("Center")
    if not c then return nil end
    return CFrame.new(c.Position + Vector3.new(0, 10, 0))
  else
    local sc = scrapper()
    local h = sc and (sc:FindFirstChild("Holes") or sc:FindFirstChild("Chute"))
    if not h then return nil end
    return CFrame.new(h.Position + Vector3.new(0, 10, 0))
  end
end

local function pickItemPos(d)
  if d:IsA("Model") then
    local p = d.PrimaryPart or d:FindFirstChild("Handle") or d:FindFirstChildWhichIsA("BasePart")
    return p and p.Position or d:GetPivot().Position
  end
  return d.Position
end

local function pickSend(where)
  if PICK.busy then PICK.status = "正在传送..."; return 0 end
  local name = PICK.cur
  if name == "" then PICK.status = "请先选择物品"; return 0 end
  local items = WS:FindFirstChild("Items")
  if not items then return 0 end
  local list = {}
  for _, d in ipairs(items:GetChildren()) do
    if d.Name == name then list[#list + 1] = d end
  end
  if #list == 0 then PICK.status = "地图上没有 " .. (PICK.curCn ~= "" and PICK.curCn or name); return 0 end

  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if hrp then
    table.sort(list, function(a, b)
      return (pickItemPos(a) - hrp.Position).Magnitude < (pickItemPos(b) - hrp.Position).Magnitude
    end)
  end
  local want = tonumber(PICK.count) or 1
  if want > 0 and #list > want then
    local sub = {}
    for i = 1, want do sub[i] = list[i] end
    list = sub
  end
  local base = pickAnchor(where)
  if not base then PICK.status = "找不到目标点"; return 0 end
  PICK.busy = true
  task.spawn(function()
    local moved = 0
    for i, d in ipairs(list) do
      if d.Parent then

        local off = base * CFrame.new((math.random() - 0.5) * 0.1, 0, (math.random() - 0.5) * 0.1)
        local ok = pcall(function()
          if FN_DRAG_START then FN_DRAG_START:FireServer(d) end
          task.wait(0.02)
          if d:IsA("Model") then
            if d.PrimaryPart or d:FindFirstChild("Handle") then d:PivotTo(off) end
          else
            d.CFrame = off
          end
          task.wait(0.02)
          if FN_DRAG_STOP then FN_DRAG_STOP:FireServer(d) end
        end)
        if ok then moved = moved + 1 end
      end
      PICK.status = "传送 " .. i .. "/" .. #list
      if i % 4 == 0 then pcall(UI.refresh) end
      task.wait(0.05)
    end
    PICK.status = "已传 " .. moved .. "/" .. #list .. " 件 → " ..
      (where == "me" and "面前" or (where == "fire" and "篝火" or "粉碎机"))
    PICK.busy = false
    pcall(UI.refresh)
  end)
  return #list
end

--// ---------------- 分类一键传送 ----------------
-- 判定顺序从具体到宽泛：蓝图 → 武器 → 装备 → 食物 → 原木 → 废品
local CAT_KEY = {
  blueprint = { "blueprint", "schematic", "recipe", "construction", "buildkit",
    "蓝图", "图纸", "设计图", "配方", "建造" },
  weapon = { "axe", "chainsaw", "pickaxe", "spear", "bow", "arrow", "knife", "machete",
    "club", "sword", "gun", "revolver", "rifle", "pistol", "shotgun", "ammo",
    "斧", "锯", "镐", "矛", "弓", "箭", "刀", "棍", "剑", "枪" },
  equip = { "helmet", "armor", "armour", "boot", "glove", "vest", "jacket", "shirt",
    "pants", "body", "头盔", "护甲", "靴", "手套", "背心", "衣服", "护具" },
  food = { "berry", "mushroom", "apple", "coconut", "meat", "fish", "egg", "honey",
    "pumpkin", "corn", "potato", "carrot", "wheat", "rice", "bread", "soup",
    "morsel", "steak", "turkey", "stuffing", "cake", "cooked", "corpse",
    "浆果", "蘑菇", "苹果", "椰子", "肉", "鱼", "蛋", "蜂蜜", "南瓜", "玉米",
    "土豆", "胡萝卜", "小麦", "大米", "面包", "汤" },
  log = { "log", "wood", "timber", "trunk", "branch", "stick", "plank",
    "原木", "木头", "木材", "树干", "树枝", "木板" },
}
local CAT_ORDER = { "blueprint", "weapon", "equip", "food", "log" }
--// 分类传送落点：front=面前 / fire=篝火上 / shred=粉碎机上
local CAT = { target = "front" }
local CAT_TARGET_CN = { front = "面前", fire = "篝火上", shred = "粉碎机上" }

local function catAnchor(target)
  target = target or CAT.target or "front"
  if target == "fire" then
    local mf = mainFire()
    local c = mf and mf:FindFirstChild("Center")
    local p = (c and c:IsA("BasePart")) and c.Position or nil
    if not p and mf then
      local bp = mf:FindFirstChildWhichIsA("BasePart")
      p = bp and bp.Position or nil
    end
    if not p then return nil end
    return CFrame.new(p + Vector3.new(0, 10, 0))
  elseif target == "shred" then
    local sc = scrapper()
    local holes = sc and (sc:FindFirstChild("Holes") or sc:FindFirstChild("Chute"))
    if not holes or not holes:IsA("BasePart") then return nil end
    return CFrame.new(holes.Position + Vector3.new(0, 5, 0))
  end
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not hrp then return nil end
  return hrp.CFrame * CFrame.new(0, 2.5, -3.2)
end

local function catPos(anchor, i, target)
  if target == "front" then
    local col = (i - 1) % 4
    local row = math.floor((i - 1) / 4)
    return (anchor * CFrame.new((col - 1.5) * 1.6, 0, row * 1.6)).Position
  end
  -- 篝火/粉碎机：螺旋小范围堆叠，避免铺开一大片
  local ang = (i - 1) * 2.399963229728653
  local rr = 0.55 * math.sqrt(i)
  return anchor.Position + Vector3.new(math.cos(ang) * rr, 0, math.sin(ang) * rr)
end

local function itemCat(o)
  local nm = string.lower(tostring(o.Name or ""))
  for _, key in ipairs(CAT_ORDER) do
    for _, k in ipairs(CAT_KEY[key]) do
      if string.find(nm, k, 1, true) then return key end
    end
  end
  local v = tonumber(o:GetAttribute("Scrappable"))
  if v and v > 0 then return "junk" end
  return nil
end

local function sendByCat(catKey, maxN, target)
  local items = WS:FindFirstChild("Items")
  if not items then return 0 end
  local tgt = target or CAT.target or "front"
  local anchor = catAnchor(tgt)
  if not anchor then
    SCRAP.status = tgt == "fire" and "分类传送失败 · 找不到篝火"
      or (tgt == "shred" and "分类传送失败 · 找不到粉碎机投料口" or "分类传送失败 · 没有角色")
    return -1, SCRAP.status
  end
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not hrp then return 0 end
  local list = {}
  for _, o in ipairs(items:GetChildren()) do
    if o:IsA("Model") and not o:IsDescendantOf(ch) and itemCat(o) == catKey then
      list[#list + 1] = o
    end
  end
  if #list == 0 then return 0 end
  table.sort(list, function(a, b)
    return (pickItemPos(a) - hrp.Position).Magnitude < (pickItemPos(b) - hrp.Position).Magnitude
  end)
  local cap = tonumber(maxN) or 0
  if cap > 0 and #list > cap then
    local sub = {}
    for i = 1, cap do sub[i] = list[i] end
    list = sub
  end
  task.spawn(function()
    local moved = 0
    for i, o in ipairs(list) do
      if o.Parent then
        local pos = catPos(anchor, i, tgt)
        local ok = pcall(function()
          if FN_DRAG_START then FN_DRAG_START:FireServer(o) end
          task.wait(0.02)
          o:PivotTo(CFrame.new(pos))
          local h = o:FindFirstChild("Handle")
          if h and h:IsA("BasePart") then h.CFrame = CFrame.new(pos) end
          pinVel(o)
          task.wait(0.02)
          if FN_DRAG_STOP then FN_DRAG_STOP:FireServer(o) end
        end)
        if ok then moved = moved + 1 end
      end
      if i % 6 == 0 then pcall(UI.refresh) end
      task.wait(0.045)
    end
    SCRAP.status = string.format("分类传送 %s → %s · %d/%d 件", tostring(catKey),
      CAT_TARGET_CN[tgt] or tgt, moved, #list)
  end)
  return #list
end

local PLANT = {
  busy = false, radius = 40, spacing = 8, shape = "circle", gate = 60,
  status = "待机", planted = 0, total = 0, minFire = 25, spots = 0,
  preview = true, marks = {}, markFolder = nil, stopFlag = false, canPlant = 0,
  hollow = true, hollowRings = 1, dirty = false, dirtyAt = 0,
  needGround = false, on = false, doneSpots = {}, _occ = nil, _occAt = 0,
  teleport = false,
  -- 全图取苗 / 无苗等待
  saps = 0, hold = nil, waitFrom = 0, streamAt = 0, _deepAt = 0, _seenAt = 0,
  badAt = {}, busyAt = 0, farUntil = 0,
}

local function clearPlantMarks()
  for _, m in ipairs(PLANT.marks) do pcall(function() m:Destroy() end) end
  PLANT.marks = {}
  if PLANT.markFolder then
    pcall(function() PLANT.markFolder:Destroy() end)
    PLANT.markFolder = nil
  end
end

local function plantRayParams()
  local rp = RaycastParams.new()
  rp.FilterType = Enum.RaycastFilterType.Exclude
  local ignore = {}
  local ch = me.Character
  if ch then ignore[#ignore + 1] = ch end
  if TREE.ring then ignore[#ignore + 1] = TREE.ring end
  if PLANT.markFolder then ignore[#ignore + 1] = PLANT.markFolder end
  for _, nm in ipairs({ "TreeAuraRing", "ForestHubHP", "TreeAuraHP", "KillAuraHP" }) do
    local o = WS:FindFirstChild(nm)
    if o then ignore[#ignore + 1] = o end
  end

  local map = WS:FindFirstChild("Map")
  local fol = map and map:FindFirstChild("Foliage")
  if fol then ignore[#ignore + 1] = fol end
  rp.FilterDescendantsInstances = ignore
  return rp
end

local function plantGroundAt(pos)
  local rp = plantRayParams()
  local hit = nil
  pcall(function() hit = WS:Raycast(pos + Vector3.new(0, 45, 0), Vector3.new(0, -120, 0), rp) end)
  if not hit then return nil, false end
  local ok = hit.Material == Enum.Material.Grass
    or hit.Material == Enum.Material.LeafyGrass
    or hit.Material == Enum.Material.Ground
    or hit.Material == Enum.Material.Mud

  local inst = hit.Instance
  local underGround = inst:IsA("Terrain")
  if not underGround then
    local p = inst
    for _ = 1, 5 do
      if p and p.Name == "Ground" then underGround = true break end
      p = p and p.Parent
    end
  end
  return hit.Position, (ok and underGround)
end

local function plantGated(ang)
  local half = math.rad(PLANT.gate or 0) / 2
  if half <= 0 then return false end
  local north = -math.pi / 2
  local d = math.abs((ang - north + math.pi) % (2 * math.pi) - math.pi)
  return d < half
end

--// 已有树/树苗的位置快照（0.6 秒缓存），用来避免在同一处重复种出双层树
local function treeSnapshot()
  local now = os.clock()
  if PLANT._occ and now - (PLANT._occAt or 0) < 0.6 then return PLANT._occ end
  local list = {}
  local map = WS:FindFirstChild("Map")
  local fol = map and map:FindFirstChild("Foliage")
  if fol then
    for _, o in ipairs(fol:GetChildren()) do
      if o:IsA("Model") and (o:GetAttribute("Resource") == "Tree"
        or string.find(string.lower(o.Name), "tree", 1, true)) then
        local p = o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
        if p then list[#list + 1] = p.Position end
      end
    end
  end
  pcall(function()
    for _, o in ipairs(CS:GetTagged("Plantable")) do
      -- 地上散落、还没种下去的树苗不算「已占用」，否则会把落点白白占掉
      if o:GetAttribute("Interaction") ~= "Item" then
        local p = o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
        if p then list[#list + 1] = p.Position end
      end
    end
  end)
  PLANT._occ = list
  PLANT._occAt = now
  return list
end

local function plantSpotFree(pos, sp)
  local r2 = (sp * 0.5) ^ 2
  for _, p in ipairs(treeSnapshot()) do
    local dx, dz = p.X - pos.X, p.Z - pos.Z
    if dx * dx + dz * dz < r2 then return false end
  end
  for _, p in ipairs(PLANT.doneSpots) do
    local dx, dz = p.X - pos.X, p.Z - pos.Z
    if dx * dx + dz * dz < r2 then return false end
  end
  return true
end

--// ---------- 全图树苗：扫描 / 流式补载 ----------
local function saplingPart(o)
  if not o or not o:IsA("Model") then return nil end
  local p = o.PrimaryPart
  if not (p and p.Parent) then p = o:FindFirstChild("Handle") end
  if not (p and p:IsA("BasePart")) then p = o:FindFirstChildWhichIsA("BasePart") end
  return p
end

--// 判定「散落的可拿树苗」：排除已经种进地里的树
local function isLooseSapling(o)
  if not o or not o:IsA("Model") or not o.Parent then return false end
  local res = o:GetAttribute("Resource")
  if res == "Tree" or res == "Stump" then return false end
  if o:GetAttribute("Planted") == true then return false end
  local par = o.Parent
  if par and par.Name == "Foliage" then return false end
  if o:GetAttribute("Interaction") == "Item" then return true end
  if CS:HasTag(o, "Plantable") then return true end
  local n = string.lower(o.Name)
  return string.find(n, "sapling", 1, true) ~= nil
    or string.find(n, "seedling", 1, true) ~= nil
end

--// 全图扫苗：标签 → Items 全部散落物 → 整张地图兜底（限频）
local function scanSaplings()
  local list, seen = {}, {}
  local function add(o)
    if seen[o] or not isLooseSapling(o) then return end
    local p = saplingPart(o)
    if not p then return end
    seen[o] = true
    list[#list + 1] = { o = o, pos = p.Position }
  end
  pcall(function()
    for _, o in ipairs(CS:GetTagged("Plantable")) do add(o) end
  end)
  local items = WS:FindFirstChild("Items")
  if items then
    pcall(function()
      for _, o in ipairs(items:GetChildren()) do
        if o:IsA("Model") and string.find(string.lower(o.Name), "sapling", 1, true) then add(o) end
      end
    end)
  end
  -- 一件都没找到时，再全地图深层扫一次（6 秒最多一次，避免卡顿）
  if #list == 0 then
    local now = os.clock()
    if now - (PLANT._deepAt or 0) > 6 then
      PLANT._deepAt = now
      pcall(function()
        for _, d in ipairs(WS:GetDescendants()) do
          if d:IsA("Model") and string.find(string.lower(d.Name), "sapling", 1, true) then add(d) end
        end
      end)
    end
  end
  PLANT.saps = #list
  return list
end

--// 没苗时把篝火周围一圈的区块流式加载进来，避免远处的苗没加载到
local function saplingStreamSweep()
  local now = os.clock()
  if now - (PLANT.streamAt or 0) < 12 then return end
  PLANT.streamAt = now
  local mf = mainFire()
  local c = mf and mf:FindFirstChild("Center")
  local rp = rootPart()
  local base = (c and c.Position) or (rp and rp.Position)
  if not base then return end
  task.spawn(function()
    local offs = {
      { 0, 0 }, { 240, 0 }, { -240, 0 }, { 0, 240 }, { 0, -240 },
      { 170, 170 }, { -170, 170 }, { 170, -170 }, { -170, -170 },
    }
    for _, off in ipairs(offs) do
      pcall(function()
        me:RequestStreamAroundAsync(base + Vector3.new(off[1], 20, off[2]), 2)
      end)
      task.wait(0.04)
    end
  end)
end

local function plantSpots()
  local mf = mainFire()
  local c = mf and mf:FindFirstChild("Center")
  if not c then return {} end
  local center = c.Position
  local sp = math.max(2, tonumber(PLANT.spacing) or 8)
  local rad = math.max(sp, tonumber(PLANT.radius) or 40)
  local spots = {}
  if PLANT.shape == "square" then
    local n = math.floor(rad / sp)
    for ix = -n, n do
      for iz = -n, n do
        local edge = (math.abs(ix) == n or math.abs(iz) == n)
        if (not PLANT.hollow) or edge then
          local x, z = ix * sp, iz * sp
          local r = math.sqrt(x * x + z * z)
          if r >= PLANT.minFire then
            local ang = math.atan2(z, x)
            if not plantGated(ang) then
              spots[#spots + 1] = { pos = Vector3.new(center.X + x, center.Y, center.Z + z), r = r, ang = ang }
            end
          end
        end
      end
    end
  else
    local rings = math.max(1, math.floor(rad / sp))
    local startRing = 1
    if PLANT.hollow then
      -- 空心只种最外圈（单层）；hollowRings 控制圈数，默认 1
      local layers = math.max(1, math.floor(tonumber(PLANT.hollowRings) or 1))
      startRing = math.max(1, rings - layers + 1)
    end
    for ri = startRing, rings do
      local rr = ri * sp
      if rr >= PLANT.minFire then
        local cnt = math.max(6, math.floor(2 * math.pi * rr / sp))
        for i = 1, cnt do
          local ang = (i - 1) * 2 * math.pi / cnt
          if not plantGated(ang) then
            spots[#spots + 1] = {
              pos = Vector3.new(center.X + math.cos(ang) * rr, center.Y, center.Z + math.sin(ang) * rr),
              r = rr,
              ang = ang,
            }
          end
        end
      end
    end
  end
  -- 过滤掉已经有树/树苗的位置，避免同一处反复种出双层
  local free = {}
  for _, s in ipairs(spots) do
    if plantSpotFree(s.pos, sp) then free[#free + 1] = s end
  end
  spots = free
  -- 按「内圈 → 外圈，同圈顺时针」固定顺序，续种不会乱跳
  table.sort(spots, function(a, b)
    if a.r ~= b.r then return a.r < b.r end
    return (a.ang or 0) < (b.ang or 0)
  end)
  PLANT.spots = #spots
  return spots
end

local function plantPreview()
  clearPlantMarks()
  if not PLANT.preview then
    PLANT.canPlant = 0
    return 0
  end
  local spots = plantSpots()
  PLANT.spots = #spots
  if #spots == 0 then PLANT.canPlant = 0 return 0 end
  local folder = Instance.new("Folder")
  folder.Name = "ForestHubPlantPreview"
  folder.Parent = WS
  PLANT.markFolder = folder
  local step = math.max(1, math.ceil(#spots / 200))
  local shown, okCount = 0, 0
  for i = 1, #spots, step do
    local s = spots[i]
    local g, okMat = plantGroundAt(s.pos)
    if g then
      local p = Instance.new("Part")
      p.Name = "PlantMark"
      p.Size = Vector3.new(1.8, 1.8, 1.8)
      p.Anchored = true
      p.CanCollide = false
      p.CanQuery = false
      p.CanTouch = false
      p.CastShadow = false
      p.Material = Enum.Material.ForceField
      p.Transparency = 0.78
      p.Color = (okMat or not PLANT.needGround) and Color3.fromRGB(90, 255, 130) or Color3.fromRGB(255, 86, 66)
      p.CFrame = CFrame.new(g + Vector3.new(0, 0.95, 0))
      p.Parent = folder
      PLANT.marks[#PLANT.marks + 1] = p
      shown = shown + 1
      if okMat or not PLANT.needGround then okCount = okCount + 1 end
    end
  end
  PLANT.canPlant = okCount
  return shown
end

local function plantRun()
  if PLANT.busy then return 0 end
  PLANT.busy = true
  PLANT.busyAt = os.clock()
  PLANT.stopFlag = false
  PLANT.hold = nil
  local IH = getInteraction()
  if not IH and not FN_PLANT then
    PLANT.busy = false
    PLANT.status = "找不到交互模块"
    PLANT.hold = "error"
    return 0
  end

  -- 刚在远处被连续拒收：先歇一会儿，别硬刷请求；角色回到篝火边立刻恢复
  local mf0 = mainFire()
  local c0 = mf0 and mf0:FindFirstChild("Center")
  local rp0 = rootPart()
  if c0 and rp0 and (rp0.Position - c0.Position).Magnitude < 130 then
    PLANT.farUntil = 0
  end
  if os.clock() < (PLANT.farUntil or 0) then
    PLANT.busy = false
    PLANT.hold = "far"
    PLANT.status = "落点太远被拒 · 回到篝火边自动继续"
    return 0
  end

  local spots = plantSpots()
  PLANT.spots = #spots
  if #spots == 0 then
    PLANT.busy = false
    PLANT.hold = "spot"
    PLANT.status = "种植区已种满 · 等待新落点"
    return 0
  end

  -- 全图取苗：每次开种前重新扫一遍（标签 + Items + 深层兜底）
  local saps = scanSaplings()
  if #saps == 0 then
    PLANT.busy = false
    PLANT.hold = "sap"
    PLANT.status = "全图暂无树苗 · 等待刷新"
    saplingStreamSweep()
    return 0
  end

  local total = math.min(#saps, #spots)
  PLANT.total = total
  PLANT.status = string.format("全图树苗 %d · 待种落点 %d · 本轮 %d", #saps, #spots, total)
  local ch0 = me.Character
  local hrp0 = ch0 and ch0:FindFirstChild("HumanoidRootPart")
  task.spawn(function()
    local done, skipped, failed, far = 0, 0, 0, 0
    local didTeleport = false
    local used = {}

    -- 每个落点挑「离它最近的可用树苗」，全图的苗都会参与
    local function takeNearest(spot)
      local best, bestD = nil, math.huge
      local now = os.clock()
      for _, s in ipairs(saps) do
        if not used[s] and not (PLANT.badAt[s] and now - PLANT.badAt[s] < 10) then
          local p = saplingPart(s.o)
          if p and s.o.Parent and isLooseSapling(s.o) then
            local d = (p.Position - spot).Magnitude
            if d < bestD then best, bestD = s, d end
          end
        end
      end
      if best then used[best] = true end
      return best
    end

    for i = 1, total do
      if PLANT.stopFlag then break end
      local spot = spots[i].pos
      local ent = takeNearest(spot)
      if not ent then break end -- 苗已用完，下一轮继续等刷新
      local sapObj = ent.o
      local g, okMat = plantGroundAt(spot)
      local pass = g ~= nil and ((not PLANT.needGround) or okMat)
      if pass then

        -- 静默模式：角色完全不动，站在原地就能种远处（可选兜底：超距传送）
        if PLANT.teleport then
          local chNow = me.Character
          local hrpNow = chNow and chNow:FindFirstChild("HumanoidRootPart")
          if hrpNow and (g - hrpNow.Position).Magnitude > 16 then
            pcall(function() chNow:PivotTo(CFrame.new(g + Vector3.new(0, 3, 0))) end)
            didTeleport = true
            task.wait(0.12)
          end
        end

        pcall(function() if FN_DRAG_START then FN_DRAG_START:FireServer(sapObj) end end)
        task.wait(0.06)
        pcall(function() sapObj:PivotTo(CFrame.new(g + Vector3.new(0, 0.8, 0))) end)
        task.wait(0.1)
        local ok, res
        if FN_PLANT then

          ok, res = pcall(function() return FN_PLANT:InvokeServer(sapObj, Vector3.new(g.X, g.Y, g.Z)) end)
        else
          ok, res = pcall(function() return IH.AttemptPlantItem(sapObj) end)
        end
        task.wait(0.18)
        if (ok and (res == true or type(res) == "table")) or sapObj.Parent == nil then
          done = done + 1
          PLANT.doneSpots[#PLANT.doneSpots + 1] = spot
        else
          failed = failed + 1
          PLANT.badAt[sapObj] = os.clock()
          if g and hrp0 and (g - hrp0.Position).Magnitude > 24 then far = far + 1 end
        end
        if sapObj.Parent and FN_DRAG_STOP then
          pcall(function() FN_DRAG_STOP:FireServer(sapObj) end)
        end
      else
        skipped = skipped + 1
      end
      PLANT.status = string.format("种 %d/%d · 成功 %d · 失败 %d%s", i, total, done, failed,
        far > 0 and (" · 超距 " .. far) or "")
      PLANT.busyAt = os.clock()
      if i % 2 == 0 then pcall(UI.refresh) end
    end
    PLANT.planted = PLANT.planted + done
    PLANT._occAt = 0
    -- 静默模式角色从未离开原位，无需回位
    if didTeleport and hrp0 and ch0 and ch0.Parent then
      pcall(function() ch0:PivotTo(hrp0.CFrame) end)
    end
    if PLANT.stopFlag then
      PLANT.status = string.format("已停止 · 成功 %d/%d · 跳过 %d", done, total, skipped)
    elseif done == 0 then
      if failed > 0 and far == failed then
        -- 全部因为离落点太远被服务器拒收：不硬刷请求，提示靠近或开兜底
        PLANT.hold = "far"
        PLANT.farUntil = os.clock() + 20
        PLANT.status = "落点太远被拒 · 靠近篝火或开「超距传送」"
      else
        PLANT.hold = "retry"
        if failed > 0 then
          PLANT.status = string.format("种植被拒 %d 次 · 稍后重试%s", failed,
            far > 0 and "（远距拒收，可开「超距传送」）" or "")
        elseif skipped > 0 then
          PLANT.status = string.format("落点不可种 %d 个 · 稍后重试", skipped)
        else
          PLANT.status = "树苗暂时不可用 · 等待刷新"
        end
      end
    else
      PLANT.status = string.format("本轮种下 %d/%d · 失败 %d%s",
        done, total, failed, far > 0 and ("（远距拒收 " .. far .. "，可开「超距传送」）") or "")
    end
    -- 清理过期的失败记录，避免越积越多
    if #saps > 0 and next(PLANT.badAt) ~= nil then
      local keep, n = {}, 0
      for k, t in pairs(PLANT.badAt) do
        if os.clock() - t < 30 then keep[k] = t n = n + 1 end
      end
      if n == 0 or n > 120 then PLANT.badAt = keep end
    end
    PLANT.stopFlag = false
    PLANT.busy = false
    pcall(UI.refresh)
  end)
  return total
end

local function plantToggle(on)
  if on then
    if PLANT.on then return true end
    PLANT.on = true
    PLANT.stopFlag = false
    PLANT.doneSpots = {}
    PLANT._occAt = 0
    PLANT.hold = nil
    PLANT.waitFrom = 0
    PLANT.streamAt = 0
    PLANT.farUntil = 0
    PLANT.status = "自动种植已开启 · 全图找苗"
    task.spawn(function()
      while PLANT.on do
        if PLANT.busy and os.clock() - (PLANT.busyAt or 0) > 90 then
          PLANT.busy = false
          PLANT.stopFlag = true
          PLANT.status = "种植线程超时 · 已自动重启"
        end
        if not PLANT.busy then
          local okRun, errRun = pcall(plantRun)
          if not okRun then
            PLANT.busy = false
            PLANT.status = "种植异常 · " .. tostring(errRun)
          end
        end
        if PLANT.busy then
          PLANT.waitFrom = 0
          task.wait(0.7)
        elseif PLANT.hold == "sap" then
          -- 没苗：原地等待，刷新出来立刻接着按顺序种
          if (PLANT.waitFrom or 0) <= 0 then PLANT.waitFrom = os.clock() end
          local waited = math.floor(os.clock() - PLANT.waitFrom)
          PLANT.status = string.format("等待树苗刷新 · 已等 %ds · 待种落点 %d", waited, PLANT.spots)
          task.wait(1.4)
        elseif PLANT.hold == "spot" then
          PLANT.waitFrom = 0
          task.wait(2.5)
        elseif PLANT.hold == "retry" then
          if (PLANT.waitFrom or 0) <= 0 then PLANT.waitFrom = os.clock() end
          task.wait(2)
        elseif PLANT.hold == "far" then
          PLANT.waitFrom = 0
          task.wait(3)
        else
          PLANT.waitFrom = 0
          task.wait(0.5)
        end
        if PLANT.on and not PLANT.busy then pcall(UI.refresh) end
      end
      PLANT.status = "已停止种植"
      pcall(UI.refresh)
    end)
    pcall(UI.refresh)
    return true
  end
  PLANT.on = false
  if PLANT.busy then PLANT.stopFlag = true end
  PLANT.status = "已停止种植"
  pcall(UI.refresh)
  return true
end

local function plantGroundToggle(on)
  PLANT.needGround = on and true or false
  PLANT.dirty = true
  PLANT.dirtyAt = os.clock()
  return "needGround=" .. tostring(PLANT.needGround)
end

--// ============================================================
--// 自动开箱 · 自动救小孩 · 自动收集
--// ============================================================
local BAG_KEY = { "bag", "sack", "pouch", "袋子", "背包", "布袋" }
local CRATE_KEY = { "crate", "chest", "box", "loot", "supply", "木箱", "箱子", "补给", "宝箱" }

local function nameHit(n, keys)
  local str = string.lower(tostring(n or ""))
  for _, k in ipairs(keys) do
    if string.find(str, k, 1, true) then return true end
  end
  return false
end

local function findBag()
  local containers = { me.Character, me:FindFirstChild("Backpack"), me:FindFirstChild("Inventory") }
  for _, c in ipairs(containers) do
    if c then
      for _, o in ipairs(c:GetChildren()) do
        if nameHit(o.Name, BAG_KEY) then return o end
      end
    end
  end
  return nil
end

local function ensureBag()
  local bag = findBag()
  if bag then return bag end
  local items = WS:FindFirstChild("Items")
  local IH = getInteraction()
  local hrp = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
  if not items or not IH or not hrp or type(IH.AttemptPickItem) ~= "function" then return nil end
  local best, bd = nil, 1e9
  for _, o in ipairs(items:GetChildren()) do
    if nameHit(o.Name, BAG_KEY) then
      local p = o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
      if p then
        local d = (p.Position - hrp.Position).Magnitude
        if d < bd then bd = d best = o end
      end
    end
  end
  if not best then return nil end
  if bd > 12 and me.Character then
    pcall(function()
      local p = best.PrimaryPart or best:FindFirstChildWhichIsA("BasePart")
      if p then me.Character:PivotTo(CFrame.new(p.Position + Vector3.new(2, 2.6, 2))) end
    end)
    task.wait(0.3)
  end
  pcall(function() IH.AttemptPickItem(best) end)
  task.wait(0.45)
  return findBag()
end

local function useBag()
  local bag = findBag() or ensureBag()
  if not bag then return false end
  local IH = getInteraction()
  local done = false
  if IH and type(IH.AttemptHotbarItem) == "function" then
    done = pcall(function() IH.AttemptHotbarItem(bag) end)
  end
  if bag:IsA("Tool") then
    pcall(function()
      if bag.Parent ~= me.Character then bag.Parent = me.Character end
      bag:Activate()
    end)
    done = true
  end
  return done, bag
end

local function fireAllPrompts(obj, waitless, skipPick)
  local n = 0
  if not obj or not obj.Parent then return n end
  pcall(function()
    for _, d in ipairs(obj:GetDescendants()) do
      if d:IsA("ProximityPrompt") then
        if waitless then pcall(function() d.HoldDuration = 0 end) end
        if pcall(function() fireproximityprompt(d) end) then n = n + 1 end
      elseif d:IsA("ClickDetector") then
        if pcall(function() fireclickdetector(d) end) then n = n + 1 end
      end
    end
  end)
  local IH = getInteraction()
  if IH and not skipPick then
    local isItem = obj:GetAttribute("Interaction") == "Item"
      or obj:GetAttribute("Interaction") == "Currency"
    if isItem then
      for _, fn in ipairs({ "AttemptPickItem", "CheckCollectCurrency" }) do
        pcall(function()
          if type(IH[fn]) == "function" then IH[fn](obj) end
        end)
      end
    end
  end
  return n
end

local HEAL_KEY = { "bandage", "medkit", "med kit", "medical", "first aid", "health kit",
  "medbox", "绷带", "医疗", "治疗", "急救" }

local function bringHeals()
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not hrp then return 0 end
  local list = {}
  local seen = {}
  local function scan(container)
    if not container then return end
    pcall(function()
      for _, o in ipairs(container:GetChildren()) do
        if o:IsA("Model") and not seen[o] and nameHit(o.Name, HEAL_KEY) then
          seen[o] = true
          local p = o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
          if p and not o:IsDescendantOf(ch) then list[#list + 1] = o end
        end
      end
    end)
  end
  scan(WS:FindFirstChild("Items"))
  scan(WS:FindFirstChild("Map"))
  if #list == 0 then return 0 end
  local base = hrp.CFrame * CFrame.new(0, 1.4, -3.6)
  local n = 0
  for i, o in ipairs(list) do
    local col = (i - 1) % 3
    local row = math.floor((i - 1) / 3)
    local pos = (base * CFrame.new((col - 1) * 1.5, 0, row * 1.5)).Position
    local ok = pcall(function()
      if FN_DRAG_START then FN_DRAG_START:FireServer(o) end
      task.wait(0.03)
      o:PivotTo(CFrame.new(pos))
      local h = o:FindFirstChild("Handle")
      if h and h:IsA("BasePart") then h.CFrame = CFrame.new(pos) end
      pinVel(o)
      task.wait(0.03)
      if FN_DRAG_STOP then FN_DRAG_STOP:FireServer(o) end
    end)
    if ok then n = n + 1 end
    task.wait(0.06)
  end
  return n, list[1] and list[1].Name or ""
end

local function pickLootNear(pos, radius)
  local items = WS:FindFirstChild("Items")
  local IH = getInteraction()
  if not items or not IH or type(IH.AttemptPickItem) ~= "function" then return 0 end
  local n = 0
  for _, o in ipairs(items:GetChildren()) do
    if o:IsA("Model") then
      -- 箱子本身绝不拾取，避免开完箱把它装走、回位时又被丢回原地
      local isChest = nameHit(o.Name, CRATE_KEY)
      if not isChest and not o:IsDescendantOf(me.Character) then
        local p = o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
        if p and (p.Position - pos).Magnitude <= radius then
          local ok = pcall(function() IH.AttemptPickItem(o) end)
          if ok then n = n + 1 end
        end
      end
    end
  end
  return n
end

local function collectNearItems(pos, radius, dest)
  local items = WS:FindFirstChild("Items")
  if not items then return 0 end
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not hrp then return 0 end
  local drop = dest or (hrp.Position + Vector3.new(0, 1.2, 0))
  local n = 0
  for _, o in ipairs(items:GetChildren()) do
    if o:IsA("Model") then
      local p = o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
      if p and (p.Position - pos).Magnitude <= radius then
        local ok = pcall(function()
          if FN_DRAG_START then FN_DRAG_START:FireServer(o) end
          o:PivotTo(CFrame.new(drop + Vector3.new(
            (math.random() - 0.5) * 0.3, 0.2, (math.random() - 0.5) * 0.3)))
          if FN_DRAG_STOP then FN_DRAG_STOP:FireServer(o) end
        end)
        if ok then n = n + 1 end
      end
    end
  end
  return n
end

--// ---------------- 自动开箱 ----------------
local OPEN = {
  on = false, status = "待机", origin = nil,
  opened = 0, loot = 0, waitless = true, useBag = true, range = 500,
  cache = {}, lastScan = 0, done = {},
}

local function crateUsable(d)
  if not d or not d.Parent then return false end
  if d:GetAttribute("Opened") == true or d:GetAttribute("IsOpen") == true then return false end
  local prompt = d:FindFirstChildWhichIsA("ProximityPrompt", true)
  local click = d:FindFirstChildWhichIsA("ClickDetector", true)
  local attr = d:GetAttribute("Interaction") ~= nil or d:GetAttribute("LootTable") ~= nil
    or d:GetAttribute("Loot") ~= nil or d:GetAttribute("Openable") ~= nil
    or d:GetAttribute("CanOpen") ~= nil or d:GetAttribute("Contents") ~= nil
  return (prompt ~= nil) or (click ~= nil) or attr
end

local function scanCrates(skip)
  local list = {}
  local root = rootPart()
  if not root then return list end
  pcall(function()
    for _, d in ipairs(WS:GetDescendants()) do
      if (d:IsA("Model") or d:IsA("BasePart")) and nameHit(d.Name, CRATE_KEY) then
        if not (skip and skip[d]) and crateUsable(d) and not d:IsDescendantOf(me.Character) then
          local p = (d:IsA("BasePart") and d) or d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart")
          if p then
            list[#list + 1] = { obj = d, pos = p.Position, dist = (p.Position - root.Position).Magnitude }
          end
        end
      end
    end
  end)
  table.sort(list, function(a, b) return a.dist < b.dist end)
  return list
end

local function crateTeleport(p)
  local ch = me.Character
  if not ch then return false end
  local hrp = ch:FindFirstChild("HumanoidRootPart")
  local dir = Vector3.new(1, 0, 0)
  if hrp then
    local d = Vector3.new(hrp.Position.X - p.X, 0, hrp.Position.Z - p.Z)
    if d.Magnitude > 0.5 then dir = d.Unit end
  end
  return pcall(function()
    ch:PivotTo(CFrame.new(p + dir * 3.4 + Vector3.new(0, 2.6, 0)))
  end)
end

local function openStop()
  OPEN.on = false
  local ch = me.Character
  if OPEN.origin and ch then pcall(function() ch:PivotTo(OPEN.origin) end) end
  OPEN.origin = nil
  OPEN.status = "已关闭 · 回到原地"
end

local function openStart()
  if OPEN.on then return true end
  local ch = me.Character
  if not ch then OPEN.status = "没有角色" return false end
  OPEN.origin = ch:GetPivot()
  OPEN.on = true
  OPEN.opened = 0
  OPEN.loot = 0
  OPEN.cache = {}
  OPEN.done = {}
  OPEN.lastScan = 0
  OPEN.status = "启动 · 找箱子中"
  task.spawn(function()
    while OPEN.on do
      if os.clock() - (OPEN.lastScan or 0) > 2 or #OPEN.cache == 0 then
        OPEN.cache = scanCrates(OPEN.done)
        OPEN.lastScan = os.clock()
      end
      local crate = OPEN.cache[1]
      if not crate then
        OPEN.status = "全图没有可开的箱子 · 已开 " .. OPEN.opened
        task.wait(1.2)
      else
        OPEN.status = string.format("前往箱子 %.0f 格 · 已开 %d", crate.dist, OPEN.opened)
        crateTeleport(crate.pos)
        task.wait(0.22)
        -- skipPick=true：只开箱，绝不把箱子本体当道具捡走
        fireAllPrompts(crate.obj, OPEN.waitless, true)
        task.wait(0.28)
        fireAllPrompts(crate.obj, OPEN.waitless, true)
        task.wait(0.3)
        OPEN.opened = OPEN.opened + 1
        OPEN.done[crate.obj] = true
        if OPEN.useBag then pcall(useBag) end
        task.wait(0.2)
        local got = pickLootNear(crate.pos, 14)
        task.wait(0.15)
        got = got + pickLootNear(crate.pos, 14)
        OPEN.loot = OPEN.loot + got
        OPEN.status = string.format("已开 %d 箱 · 收 %d 件 · %.0f格", OPEN.opened, OPEN.loot, crate.dist)
        task.wait(0.3)
      end
    end
  end)
  return true
end

--// ---------------- 自动救小孩 ----------------
local KID_KEY = { "kid", "child", "baby", "cub", "orphan", "小孩", "孩子", "儿童", "婴儿" }
local KID = {
  on = false, status = "待机", origin = nil, rescued = 0, failed = 0, useBag = true,
  campRange = 42, skipped = 0, done = {}, doneIds = {},
  miss = {}, points = 0, locked = 0, progress = 99,
  -- 防引狼：救援途中把小孩附近的狼甩远，避免跟着传回营地
  clearWolves = true, wolfRadius = 68, wolvesMoved = 0, lastClear = 0,
}

local function campCenter()
  local m = WS:FindFirstChild("Map")
  local c = m and m:FindFirstChild("Campground")
  if not c then return nil end
  local mf = c:FindFirstChild("MainFire")
  local p = mf and (mf:FindFirstChild("Center") or mf:FindFirstChildWhichIsA("BasePart"))
  if p then return p.Position end
  local any = c:FindFirstChildWhichIsA("BasePart", true)
  return any and any.Position or nil
end

--// 已救名单持久化：脚本重载后依然记得救过哪些小孩
do
  local saved = getgenv().FOREST_KID_DONE
  if type(saved) ~= "table" then
    saved = {}
    getgenv().FOREST_KID_DONE = saved
  end
  KID.doneIds = saved
end

local function kidKey(o)
  local id = o:GetAttribute("KidId")
  if id ~= nil then return "id:" .. tostring(id) end
  local hr = o:FindFirstChild("HumanoidRootPart") or o.PrimaryPart
  if hr then
    local p = hr.Position
    return string.format("pos:%s@%d_%d_%d", tostring(o.Name),
      math.floor(p.X / 4), math.floor(p.Y / 4), math.floor(p.Z / 4))
  end
  return "name:" .. tostring(o.Name)
end

--// 已在营地 / 已经被救 / 已经互动过的小孩不再处理
local function kidSkipReason(o, pos)
  if not o or not o.Parent then return "已消失" end
  if KID.done[o] then return "本次已处理" end
  if KID.doneIds[kidKey(o)] then return "已救过（记录）" end
  local id = o:GetAttribute("KidId")
  if id ~= nil and KID.doneIds["id:" .. tostring(id)] then return "已救过" end

  -- 名字兜底：已救小孩常被改名或加状态标记
  local nm = string.lower(tostring(o.Name))
  for _, w in ipairs({ "rescued", "saved", "safe", "happy", "done", "已救", "获救" }) do
    if string.find(nm, w, 1, true) then return "名字标记已救" end
  end

  -- 属性兜底：任何「已救/已完成/已互动」属性为 true 都跳过
  for k, v in pairs(o:GetAttributes()) do
    local lk = string.lower(tostring(k))
    if v == true and (string.find(lk, "rescue") or string.find(lk, "save")
      or string.find(lk, "done") or string.find(lk, "complete")
      or string.find(lk, "finish") or string.find(lk, "interact")
      or string.find(lk, "help") or string.find(lk, "friend")) then
      return "属性 " .. tostring(k)
    end
  end

  if o:GetAttribute("Rescued") == true then return "已经被救" end
  if o:GetAttribute("InteractedWith") == true then return "已经互动过" end
  if o:GetAttribute("NotClickable") == true then return "不可互动" end

  local camp = campCenter()
  if camp and pos and (pos - camp).Magnitude <= KID.campRange then return "已经在营地" end
  local cg = WS:FindFirstChild("Map") and WS.Map:FindFirstChild("Campground")
  if cg and o:IsDescendantOf(cg) then return "已经在营地" end
  for _, nm2 in ipairs({ "Rescued", "Saved", "Rescue", "CampKid" }) do
    local c = WS:FindFirstChild(nm2)
    if c and o:IsDescendantOf(c) then return "已在救援区" end
  end
  return nil
end

--// 全图小孩点位：Map.MissingKids 的属性就是每个小孩的世界坐标
local function kidPoints()
  local map = WS:FindFirstChild("Map")
  local mk = map and map:FindFirstChild("MissingKids")
  local list = {}
  if not mk then return list end
  for k, v in pairs(mk:GetAttributes()) do
    if typeof(v) == "Vector3" then
      list[#list + 1] = { id = tostring(k), pos = v }
    end
  end
  table.sort(list, function(a, b) return a.id < b.id end)
  return list
end

--// 营地公告板进度：只有前 KidProgress 个小孩可以救
local function kidProgress()
  local map = WS:FindFirstChild("Map")
  local cg = map and map:FindFirstChild("Campground")
  local nb = cg and cg:FindFirstChild("NoticeBoard")
  if not nb then return 99 end
  return tonumber(nb:GetAttribute("KidProgress")) or 99
end

local function kidPosterIndex(id)
  local map = WS:FindFirstChild("Map")
  local cg = map and map:FindFirstChild("Campground")
  local nb = cg and cg:FindFirstChild("NoticeBoard")
  if not nb then return nil end
  for _, c in ipairs(nb:GetChildren()) do
    if tostring(c:GetAttribute("KidName")) == tostring(id) then
      return tonumber(string.match(c.Name, "(%d+)")) or nil
    end
  end
  return nil
end

--// 按 KidId 或距离找已加载的小孩模型
local function kidModelAt(pt)
  local want = tostring(pt.id)
  local function humOf(o)
    if not (o and o:IsA("Model") and o.Parent) then return nil end
    return o:FindFirstChildOfClass("Humanoid")
  end
  local function posOf(o)
    local hr = o:FindFirstChild("HumanoidRootPart") or o.PrimaryPart
    return hr and hr.Position or nil
  end
  -- 第一优先：点位附近、KidId 匹配的活体（不管有没有 ChildNPC 标签）
  local best, bestD = nil, math.huge
  local function take(o)
    if not humOf(o) then return end
    local p = posOf(o)
    if not p then return end
    local id = o:GetAttribute("KidId")
    if id ~= nil and tostring(id) ~= want then return end
    local d = (p - pt.pos).Magnitude
    if id == nil and d > 45 then return end
    if d < bestD then best, bestD = o, d end
  end
  for _, o in ipairs(CS:GetTagged("ChildNPC")) do take(o) end
  local chars = WS:FindFirstChild("Characters")
  if chars then
    for _, o in ipairs(chars:GetChildren()) do take(o) end
  end
  if best and bestD < 160 then return best end
  -- 第二优先：KidId 全图兜底（小孩已经被带回营地时也能认出来）
  if chars then
    for _, o in ipairs(chars:GetChildren()) do
      if o:IsA("Model") and humOf(o) and tostring(o:GetAttribute("KidId")) == want then
        return o
      end
    end
  end
  return best
end

local function groundPoint(p)
  local rp = RaycastParams.new()
  rp.FilterType = Enum.RaycastFilterType.Exclude
  local ig = {}
  if me.Character then ig[#ig + 1] = me.Character end
  local map = WS:FindFirstChild("Map")
  local fol = map and map:FindFirstChild("Foliage")
  if fol then ig[#ig + 1] = fol end
  rp.FilterDescendantsInstances = ig
  local hit = nil
  pcall(function()
    hit = WS:Raycast(Vector3.new(p.X, p.Y + 500, p.Z), Vector3.new(0, -1400, 0), rp)
  end)
  return hit and hit.Position or p
end

local function scanKids()
  local list, skipped = {}, {}
  local root = rootPart()
  if not root then return list, skipped end
  local seen = {}
  local function add(o)
    if not o or seen[o] or not o:IsA("Model") then return end
    seen[o] = true
    if game.Players:FindFirstChild(o.Name) then return end
    local h = o:FindFirstChildOfClass("Humanoid")
    local hr = o:FindFirstChild("HumanoidRootPart") or o.PrimaryPart
    if not h or not hr or h.Health <= 0 then return end
    local pos = hr.Position
    local reason = kidSkipReason(o, pos)
    if reason then
      skipped[#skipped + 1] = reason
    else
      list[#list + 1] = { m = o, pos = pos, dist = (pos - root.Position).Magnitude }
    end
  end
  -- 游戏内走失小孩带 ChildNPC 标签，优先用它
  pcall(function()
    for _, o in ipairs(CS:GetTagged("ChildNPC")) do add(o) end
  end)
  -- 标签有时会晚几秒才复制，直接按 KidId 属性再补一遍
  pcall(function()
    local chars = WS:FindFirstChild("Characters")
    if not chars then return end
    for _, o in ipairs(chars:GetChildren()) do
      if o:IsA("Model") and o:GetAttribute("KidId") ~= nil and o:FindFirstChildOfClass("Humanoid") then
        add(o)
      end
    end
  end)
  -- 全图点位：模型没加载的先用坐标占位，循环里再流式探测
  KID.progress = kidProgress()
  KID.locked = 0
  for _, pt in ipairs(kidPoints()) do
    local idx = kidPosterIndex(pt.id)
    if idx and idx > KID.progress then
      KID.locked = KID.locked + 1
      skipped[#skipped + 1] = "未解锁 " .. pt.id
    elseif KID.doneIds["id:" .. tostring(pt.id)] then
      skipped[#skipped + 1] = "已救过 " .. pt.id
    else
      local m = kidModelAt(pt)
      if m then
        add(m)
      else
        local gp = groundPoint(pt.pos)
        list[#list + 1] = { pt = pt, pos = gp, dist = (gp - root.Position).Magnitude, pending = true }
      end
    end
  end
  local function scanContainer(c)
    if not c then return end
    pcall(function()
      for _, o in ipairs(c:GetChildren()) do
        if o:IsA("Model") and not seen[o] and nameHit(o.Name, KID_KEY) then add(o) end
      end
    end)
  end
  scanContainer(WS:FindFirstChild("Characters"))
  scanContainer(WS:FindFirstChild("Map"))
  scanContainer(WS:FindFirstChild("Kids"))
  table.sort(list, function(a, b) return a.dist < b.dist end)
  return list, skipped
end

local function findKidPrompt(m)
  local best = nil
  pcall(function()
    for _, d in ipairs(m:GetDescendants()) do
      if d:IsA("ProximityPrompt") and d.Enabled then
        local txt = string.lower(tostring(d.ActionText or ""))
        if string.find(txt, "befriend", 1, true) or string.find(txt, "friend", 1, true)
          or string.find(txt, "interact", 1, true) or string.find(txt, "救", 1, true) then
          best = d
          return
        end
        if not best then best = d end
      end
    end
  end)
  return best
end

--// 救援防引狼：把指定位置附近被激怒/游荡的狼甩到远离营地的方向
local KID_WOLF_KEY = { "wolf", "狼", "bear", "熊", "boar", "野猪" }
local function kidWolfClear(pos, radius)
  if not KID.clearWolves or not pos then return 0 end
  radius = tonumber(radius) or KID.wolfRadius or 68
  local chars = WS:FindFirstChild("Characters")
  if not chars then return 0 end
  local camp = campCenter() or pos
  local moved = 0
  for _, o in ipairs(chars:GetChildren()) do
    if o:IsA("Model") and o:FindFirstChildOfClass("Humanoid") then
      local nm = string.lower(tostring(o.Name))
      local hostile = false
      for _, k in ipairs(KID_WOLF_KEY) do
        if string.find(nm, k, 1, true) then hostile = true break end
      end
      local hr = hostile and o:FindFirstChild("HumanoidRootPart")
      local h = hr and o:FindFirstChildOfClass("Humanoid")
      if hr and h and h.Health > 0 and (hr.Position - pos).Magnitude <= radius then
        local dir = Vector3.new(hr.Position.X - camp.X, 0, hr.Position.Z - camp.Z)
        if dir.Magnitude < 1 then dir = Vector3.new(1, 0, 0) end
        dir = dir.Unit
        local dest = camp + dir * 420 + Vector3.new(math.random(-40, 40), 30, math.random(-40, 40))
        local ok = pcall(function()
          o:PivotTo(CFrame.new(dest))
          h.WalkSpeed = 0
        end)
        if ok then
          moved = moved + 1
          task.spawn(function()
            task.wait(2.5)
            pcall(function()
              if h.Parent then h.WalkSpeed = o:GetAttribute("RunSpeed") or 18 end
            end)
          end)
        end
      end
    end
  end
  if moved > 0 then
    KID.wolvesMoved = (KID.wolvesMoved or 0) + moved
    KID.lastClear = os.clock()
  end
  return moved
end

local function kidStop()
  KID.on = false
  local ch = me.Character
  if KID.origin and ch then pcall(function() ch:PivotTo(KID.origin) end) end
  KID.origin = nil
  KID.status = "已关闭 · 回到原地"
end

local function kidStart()
  if KID.on then return true end
  local ch = me.Character
  if not ch then KID.status = "没有角色" return false end
  KID.origin = ch:GetPivot()
  KID.on = true
  KID.rescued = 0
  KID.failed = 0
  KID.done = {}
  -- KID.doneIds 保留：持久化的已救名单，脚本重载后不清空
  KID.status = "启动 · 找小孩中"
  task.spawn(function()
    while KID.on do
      ch = me.Character or ch
      -- 每一轮先把营地附近的狼甩走，防止上一轮引来的狼在营地蹲人
      local campNow = campCenter()
      if campNow then pcall(kidWolfClear, campNow, 60) end
      local list, skipped = scanKids()
      KID.skipped = #skipped
      KID.points = #list
      local kid = nil
      for _, k in ipairs(list) do
        local missAt = k.pt and KID.miss[k.pt.id]
        if not missAt or os.clock() - missAt > 20 then
          kid = k
          break
        end
      end
      if not kid then
        KID.status = string.format("全图搜索完成 · 已救 %d · 跳过 %d · 未解锁 %d",
          KID.rescued, #skipped, KID.locked or 0)
        if KID.origin and ch and (ch:GetPivot().Position - KID.origin.Position).Magnitude > 30 then
          pcall(function() ch:PivotTo(KID.origin) end)
        end
        task.wait(2)
      else
        local ready = true
        -- 坐标来自 MissingKids 属性：模型没加载就流式请求 + 传送过去探测
        if kid.pending then
          ready = false
          KID.status = string.format("全图搜索 %s · %.0f 格", tostring(kid.pt.id), kid.dist)
          pcall(function() me:RequestStreamAroundAsync(kid.pt.pos, 2) end)
          if ch then
            pcall(function() ch:PivotTo(CFrame.new(kid.pos + Vector3.new(0, 4, 0))) end)
          end
          task.wait(0.5)
          local m = kidModelAt(kid.pt)
          for _ = 1, 3 do
            if m then break end
            task.wait(0.35)
            m = kidModelAt(kid.pt)
          end
          if m then
            local hr0 = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
            kid = { m = m, pos = (hr0 and hr0.Position) or kid.pos, dist = 0 }
            ready = true
          else
            KID.miss[kid.pt.id] = os.clock()
            KID.status = "未加载 " .. tostring(kid.pt.id) .. " · 稍后重试"
            task.wait(0.4)
          end
        end
        if ready and kid.m then
          KID.status = string.format("前往小孩 %.0f 格", kid.dist)
          -- 先把小孩身边的狼甩远，避免传送过去被围、再被一路带回营地
          pcall(kidWolfClear, kid.pos, KID.wolfRadius)
          pcall(function()
            ch:PivotTo(CFrame.new(kid.pos + Vector3.new(2.2, 2.4, 2.2)))
          end)
          task.wait(0.22)
          -- 到了之后再确认一次，期间可能已经被救/回营地
          local hr = kid.m:FindFirstChild("HumanoidRootPart") or kid.m.PrimaryPart
          local still = kid.m.Parent and kidSkipReason(kid.m, hr and hr.Position or kid.pos) == nil
          local rescued = false
          if still then
            local prompt = findKidPrompt(kid.m)
            if prompt then
              pcall(function() fireproximityprompt(prompt) end)
            else
              fireAllPrompts(kid.m, true)
            end
            task.wait(0.6)
            rescued = kid.m:GetAttribute("Rescued") == true
            if not rescued and KID.useBag then
              pcall(useBag)
              task.wait(0.3)
              rescued = kid.m:GetAttribute("Rescued") == true
            end
            if not rescued and kid.m.Parent then
              local camp = campCenter()
              if camp then
                KID.status = "送回营地"
                -- 只把小孩静默送回营地，玩家不再跟去（跟去会把狼群引到营地）
                pcall(function() kid.m:PivotTo(CFrame.new(camp + Vector3.new(0, 2.2, 0))) end)
                pcall(kidWolfClear, camp, 55)
                task.wait(0.18)
                if KID.useBag then pcall(useBag) end
                for _ = 1, 4 do
                  if kid.m:GetAttribute("Rescued") == true then
                    rescued = true
                    break
                  end
                  task.wait(0.25)
                end
              end
            end
          end
          local hr2 = kid.m:FindFirstChild("HumanoidRootPart") or kid.m.PrimaryPart
          local reason2 = kidSkipReason(kid.m, hr2 and hr2.Position or kid.pos)
          local gone = kid.m.Parent == nil
          if kid.m.Parent then
            KID.done[kid.m] = true
          end
          local okDone = rescued or gone
            or (reason2 ~= nil and (string.find(reason2, "已救") ~= nil or string.find(reason2, "营地") ~= nil))
          if okDone then
            pcall(function()
              KID.doneIds[kidKey(kid.m)] = true
              local kidId = kid.m:GetAttribute("KidId")
              if kidId ~= nil then KID.doneIds["id:" .. tostring(kidId)] = true end
            end)
          end
          if rescued then
            KID.rescued = KID.rescued + 1
            KID.status = "已救 " .. KID.rescued .. " 个小孩"
          elseif okDone then
            KID.status = string.format("已跳过（已救/在营地）· 已救 %d", KID.rescued)
          else
            KID.failed = KID.failed + 1
            KID.status = string.format("处理 %d 个 · 成功 %d · 失败 %d", KID.rescued + KID.failed, KID.rescued, KID.failed)
          end
          if KID.origin and ch then
            -- 回原位前把脚边的狼甩掉，避免狼跟着一起回营地
            pcall(kidWolfClear, ch:GetPivot().Position, 45)
            pcall(function() ch:PivotTo(KID.origin) end)
            pcall(kidWolfClear, KID.origin.Position, 55)
          end
          task.wait(0.4)
        end
      end
    end
  end)
  return true
end

--// ---------------- 趣味整活：熊陷阱 / 引狼 ----------------
local FUN = {
  target = nil,
  trapStatus = "待机", trapBusy = false,
  wolfStatus = "待机", wolfBusy = false,
  wolfCount = 8, wolfLock = 5, wolfBait = true,
}

local function funPlayers()
  local list = {}
  for _, p in ipairs(game.Players:GetPlayers()) do
    if p ~= me then list[#list + 1] = p end
  end
  table.sort(list, function(a, b) return a.Name < b.Name end)
  return list
end

local function funTarget()
  local want = tostring(FUN.target or "")
  if want ~= "" then
    for _, p in ipairs(game.Players:GetPlayers()) do
      if p ~= me and (p.Name == want or p.DisplayName == want) then return p end
    end
  end
  return funPlayers()[1]
end

local function funTargetPos(p)
  local ch = p and p.Character
  local hr = ch and ch:FindFirstChild("HumanoidRootPart")
  return hr and hr.Position or nil
end

--// 熊陷阱模型：Interaction=AnimalTrap（放下的捕熊夹），名字兜底 Bear Trap
local function funTraps()
  local out, seen = {}, {}
  local function add(o)
    if not o or seen[o] or not o:IsA("Model") or not o.Parent then return end
    local it = o:GetAttribute("Interaction")
    local nm = string.lower(tostring(o.Name))
    local hit = (it == "AnimalTrap")
      or (it == nil and string.find(nm, "bear trap", 1, true) ~= nil)
    if not hit then return end
    local part = o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
    if not part then return end
    seen[o] = true
    out[#out + 1] = o
  end
  for _, name in ipairs({ "Items", "Structures", "Map" }) do
    local root = WS:FindFirstChild(name)
    if root then
      for _, o in ipairs(root:GetChildren()) do add(o) end
      if name == "Map" then
        for _, folder in ipairs(root:GetChildren()) do
          if folder:IsA("Folder") or folder:IsA("Model") then
            for _, o in ipairs(folder:GetChildren()) do add(o) end
          end
        end
      end
    end
  end
  pcall(function()
    for _, tag in ipairs({ "AnimalTrap", "BearTrap", "Trap" }) do
      for _, o in ipairs(CS:GetTagged(tag)) do add(o) end
    end
  end)
  return out
end

local function funRing(base, i, per)
  per = per or 6
  local ring = math.floor((i - 1) / per)
  local idx = (i - 1) % per
  local r = 1.7 + ring * 1.8
  local ang = idx / per * math.pi * 2 + ring * 0.45
  return base + Vector3.new(math.cos(ang) * r, 0.5, math.sin(ang) * r)
end

--// 静默把全图熊陷阱搬到目标玩家脚下（不移动自己）
local function funTrapTeleport()
  if FUN.trapBusy then return -1, "正在传送中" end
  local p = funTarget()
  if not p then FUN.trapStatus = "没有其他玩家" return -1, FUN.trapStatus end
  local pos = funTargetPos(p)
  if not pos then FUN.trapStatus = "目标玩家不在视野内" return -1, FUN.trapStatus end
  local list = funTraps()
  if #list == 0 then FUN.trapStatus = "全图没有熊陷阱" return 0, FUN.trapStatus end
  FUN.trapBusy = true
  local label = (p.DisplayName ~= "" and p.DisplayName) or p.Name
  FUN.trapStatus = string.format("搬到 %s 脚下 · %d 个", label, #list)
  task.spawn(function()
    local moved = 0
    for i, o in ipairs(list) do
      if o.Parent then
        local dest = funRing(pos, i, 6)
        local ok = pcall(function()
          if FN_DRAG_START then FN_DRAG_START:FireServer(o) end
          task.wait(0.02)
          o:PivotTo(CFrame.new(dest))
          local part = o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
          if part then part.CFrame = CFrame.new(dest) end
          pinVel(o)
          task.wait(0.02)
          if FN_DRAG_STOP then FN_DRAG_STOP:FireServer(o) end
        end)
        if ok then moved = moved + 1 end
      end
      if i % 4 == 0 then pcall(UI.refresh) end
      task.wait(0.05)
    end
    FUN.trapBusy = false
    FUN.trapStatus = string.format("已搬 %d/%d 个到 %s 脚下", moved, #list, label)
    pcall(UI.refresh)
  end)
  return #list
end

--// 静默开启全部熊陷阱：只发远程，不传送玩家、不返回原地
local function funTrapArm()
  local list = funTraps()
  if #list == 0 then FUN.trapStatus = "全图没有熊陷阱" return 0, FUN.trapStatus end
  local ev = RE and RE:FindFirstChild("RequestSetTrap")
  local n = 0
  for _, o in ipairs(list) do
    local ok = false
    if ev then ok = pcall(function() ev:FireServer(o) end) end
    if not ok then
      local cnt = fireAllPrompts(o, true, true)
      ok = cnt > 0
    end
    if ok then n = n + 1 end
    task.wait(0.04)
  end
  FUN.trapStatus = string.format("静默开启 %d/%d 个熊陷阱", n, #list)
  pcall(UI.refresh)
  return n
end

local function funWolves()
  local out = {}
  local chars = WS:FindFirstChild("Characters")
  if not chars then return out end
  for _, o in ipairs(chars:GetChildren()) do
    if o:IsA("Model") then
      local nm = string.lower(tostring(o.Name))
      if string.find(nm, "wolf", 1, true) or string.find(nm, "狼", 1, true) then
        local h = o:FindFirstChildOfClass("Humanoid")
        local hr = o:FindFirstChild("HumanoidRootPart")
        if h and hr and h.Health > 0 then
          out[#out + 1] = { m = o, pos = hr.Position }
        end
      end
    end
  end
  return out
end

--// 把离目标最近的若干只狼搬到队友脚下，并按住一段时间
--// 先用自己当诱饵嘲讽拉仇恨（服务器会把狼的物理所有权交给客户端），再整体搬到队友身边
local function funWolfBring()
  if FUN.wolfBusy then return -1, "正在搬运中" end
  local p = funTarget()
  if not p then FUN.wolfStatus = "没有其他玩家" return -1, FUN.wolfStatus end
  local pos = funTargetPos(p)
  if not pos then FUN.wolfStatus = "目标玩家不在视野内" return -1, FUN.wolfStatus end
  local all = funWolves()
  if #all == 0 then FUN.wolfStatus = "地图上没有狼" return 0, FUN.wolfStatus end
  -- 优先搬离自己最近的狼：这些狼的物理所有权更可能在本客户端，搬过去才会真的留在队友身边
  local myPos = funTargetPos(me)
  local function rank(w)
    local dSelf = myPos and (w.pos - myPos).Magnitude or 1e9
    local dTeam = (w.pos - pos).Magnitude
    return dSelf * 0.7 + dTeam * 0.3
  end
  table.sort(all, function(a, b) return rank(a) < rank(b) end)
  local cap = math.clamp(tonumber(FUN.wolfCount) or 8, 1, 20)
  local list = {}
  for i = 1, math.min(cap, #all) do list[i] = all[i] end
  FUN.wolfBusy = true
  local label = (p.DisplayName ~= "" and p.DisplayName) or p.Name
  FUN.wolfStatus = string.format("搬 %d 只狼到 %s 身边", #list, label)
  task.spawn(function()
    local myCh = me.Character
    local origin = myCh and myCh:GetPivot()
    -- 1) 引诱：把自己丢到狼群里嘲讽，让服务器把狼的所有权转给客户端
    local tauntOK = false
    if FUN.wolfBait ~= false and myCh and origin then
      local cx, cz, n = 0, 0, 0
      for i = 1, math.min(#list, 5) do
        cx = cx + list[i].pos.X
        cz = cz + list[i].pos.Z
        n = n + 1
      end
      if n > 0 then
        local center = Vector3.new(cx / n, 0, cz / n)
        pcall(function()
          myCh:PivotTo(CFrame.new(center + Vector3.new(0, 6, 0)))
        end)
        task.wait(0.3)
        local ev = RE and RE:FindFirstChild("RequestTauntEnemies")
        if ev then tauntOK = pcall(function() ev:FireServer(myCh, 120) end) end
        task.wait(1.0)
        -- 把玩家挪到队友旁边，让追来的狼群锁定这一带
        pcall(function()
          myCh:PivotTo(CFrame.new(pos + Vector3.new(9, 4, 9)))
        end)
        task.wait(0.7)
      end
    end
    -- 2) 钉住：把狼按在队友脚下
    local endAt = os.clock() + math.clamp(tonumber(FUN.wolfLock) or 5, 1, 15)
    while os.clock() < endAt do
      for i, w in ipairs(list) do
        if w.m.Parent then
          local dest = funRing(pos, i, 5)
          pcall(function()
            w.m:PivotTo(CFrame.new(dest))
            local h = w.m:FindFirstChildOfClass("Humanoid")
            if h then h.WalkSpeed = 0 end
          end)
        end
      end
      task.wait(0.22)
    end
    -- 3) 收回：玩家回原位，狼恢复速度
    if origin then pcall(function() myCh:PivotTo(origin) end) end
    for _, w in ipairs(list) do
      if w.m.Parent then
        pcall(function()
          local h = w.m:FindFirstChildOfClass("Humanoid")
          if h then h.WalkSpeed = w.m:GetAttribute("RunSpeed") or 18 end
        end)
      end
    end
    FUN.wolfBusy = false
    FUN.wolfStatus = string.format("已把 %d 只狼放到 %s 身边%s", #list, label,
      tauntOK and "（已嘲讽吸引）" or "")
    pcall(UI.refresh)
  end)
  return #list
end

local function funCfg(k, v)
  k = tostring(k or "")
  if k == "target" then FUN.target = tostring(v or "") end
  if k == "wolfCount" then FUN.wolfCount = math.clamp(tonumber(v) or 8, 1, 20) end
  if k == "wolfLock" then FUN.wolfLock = math.clamp(tonumber(v) or 5, 1, 15) end
  if k == "wolfBait" then FUN.wolfBait = (v ~= false) end
  return FUN.wolfCount, FUN.wolfLock
end

local function funState()
  return string.format("熊陷阱：%s\n引狼：%s", FUN.trapStatus, FUN.wolfStatus)
end

--// ---------------- 玩家属性：移速 / 跳跃 / 飞行 ----------------
local PLAYER = {
  speed = { on = false, value = 50, base = nil },
  jump  = { on = false, value = 100, base = nil, baseUse = nil },
  fly   = { on = false, speed = 80, bv = nil, bg = nil, ctrl = nil, ctrlAt = 0, jumpAt = 0, camMode = nil, jumpConn = nil },
  status = "待机",
}

local function playerHumanoid()
  local ch = me.Character
  return ch, ch and ch:FindFirstChildOfClass("Humanoid")
end

local function speedRestore()
  local _, hum = playerHumanoid()
  if hum and PLAYER.speed.base then
    pcall(function() hum.WalkSpeed = PLAYER.speed.base end)
  end
  PLAYER.speed.base = nil
end

local function jumpRestore()
  local _, hum = playerHumanoid()
  if hum then
    pcall(function()
      if PLAYER.jump.baseUse ~= nil then hum.UseJumpPower = PLAYER.jump.baseUse end
      if PLAYER.jump.base then hum.JumpPower = PLAYER.jump.base end
    end)
  end
  PLAYER.jump.base, PLAYER.jump.baseUse = nil, nil
end

-- 手机飞行按钮：触屏没有 Shift，飞行时给一对升降键
local FLYPAD = { gui = nil, up = false, down = false }

local function flyPadClose()
  FLYPAD.up, FLYPAD.down = false, false
  if FLYPAD.gui then
    local g = FLYPAD.gui
    FLYPAD.gui = nil
    pcall(function() g:Destroy() end)
  end
end

local function flyPadOpen()
  if FLYPAD.gui then return end
  local parent
  pcall(function()
    parent = (gethui and gethui()) or me:FindFirstChildOfClass("PlayerGui")
  end)
  if not parent then return end
  local sg = Instance.new("ScreenGui")
  sg.Name = "ForestHubFlyPad"
  sg.ResetOnSpawn = false
  sg.IgnoreGuiInset = true
  sg.DisplayOrder = 90
  local function make(txt, posY, key)
    local b = Instance.new("TextButton")
    b.Name = "fly_" .. key
    b.Size = UDim2.fromOffset(62, 62)
    b.Position = UDim2.new(1, -86, 0.5, posY)
    b.BackgroundColor3 = Color3.fromRGB(26, 30, 38)
    b.BackgroundTransparency = 0.2
    b.Text = txt
    b.TextColor3 = Color3.fromRGB(240, 244, 250)
    b.TextSize = 30
    b.Font = Enum.Font.GothamBold
    b.AutoButtonColor = false
    b.Active = true
    b.Parent = sg
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = b
    local s = Instance.new("UIStroke")
    s.Color = Color3.fromRGB(110, 190, 255)
    s.Transparency = 0.55
    s.Parent = b
    local function press()
      FLYPAD[key] = true
      b.BackgroundColor3 = Color3.fromRGB(46, 108, 168)
    end
    local function release()
      FLYPAD[key] = false
      b.BackgroundColor3 = Color3.fromRGB(26, 30, 38)
    end
    b.MouseButton1Down:Connect(press)
    b.MouseButton1Up:Connect(release)
    b.MouseLeave:Connect(release)
    return b
  end
  make("↑", -44, "up")
  make("↓", 30, "down")
  sg.Parent = parent
  FLYPAD.gui = sg
end

local function flyStop()
  PLAYER.fly.on = false
  if PLAYER.fly.bv then pcall(function() PLAYER.fly.bv:Destroy() end) end
  if PLAYER.fly.bg then pcall(function() PLAYER.fly.bg:Destroy() end) end
  PLAYER.fly.bv, PLAYER.fly.bg = nil, nil
  if PLAYER.fly.jumpConn then
    pcall(function() PLAYER.fly.jumpConn:Disconnect() end)
    PLAYER.fly.jumpConn = nil
  end
  pcall(flyPadClose)
  local ch, hum = playerHumanoid()
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if hum then pcall(function() hum.PlatformStand = false end) end
  if hrp then pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end) end
  if PLAYER.fly.camMode ~= nil then
    local m = PLAYER.fly.camMode
    pcall(function() me.CameraMode = m end)
    PLAYER.fly.camMode = nil
  end
  PLAYER.status = "飞行已关闭"
end

-- 取移动摇杆/键盘的统一输入向量（手机摇杆也能用）
local function flyControls()
  local now = os.clock()
  if PLAYER.fly.ctrl and now - (PLAYER.fly.ctrlAt or 0) < 1 then
    return PLAYER.fly.ctrl
  end
  PLAYER.fly.ctrlAt = now
  local obj
  pcall(function()
    local ps = me:FindFirstChild("PlayerScripts")
    local pm = ps and ps:FindFirstChild("PlayerModule")
    if pm then obj = require(pm):GetControls() end
  end)
  if obj then PLAYER.fly.ctrl = obj end
  return PLAYER.fly.ctrl
end

local function flyMoveVector()
  local v
  local ctrl = flyControls()
  if ctrl then
    pcall(function() v = ctrl:GetMoveVector() end)
  end
  if not v then return nil end
  local side = v.X or 0
  local fwd = 0
  local okz, z = pcall(function() return v.Z end)
  if okz and type(z) == "number" then
    fwd = z
  else
    local oky, y = pcall(function() return v.Y end)
    if oky and type(y) == "number" then fwd = y end
  end
  if math.abs(side) < 0.02 and math.abs(fwd) < 0.02 then return nil end
  return side, fwd
end

local function flyStart()
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not ch or not hrp then return false, "没有角色" end
  if PLAYER.fly.on then return true end
  PLAYER.fly.ctrl, PLAYER.fly.ctrlAt = nil, 0
  pcall(function() PLAYER.fly.ctrl = flyControls() end)
  local bv = Instance.new("BodyVelocity")
  bv.Name = "ForestHubFly"
  bv.MaxForce = Vector3.new(1e7, 1e7, 1e7)
  bv.Velocity = Vector3.zero
  bv.Parent = hrp
  local bg = Instance.new("BodyGyro")
  bg.Name = "ForestHubFlyGyro"
  bg.MaxTorque = Vector3.new(1e7, 1e7, 1e7)
  bg.P = 4000
  bg.D = 300
  bg.CFrame = hrp.CFrame
  bg.Parent = hrp
  PLAYER.fly.bv, PLAYER.fly.bg = bv, bg
  PLAYER.fly.on = true
  PLAYER.fly.jumpAt = 0
  -- 手机跳跃键：监听属性变化，避免轮询漏掉瞬间的 true
  pcall(function()
    local hum0 = ch:FindFirstChildOfClass("Humanoid")
    if hum0 then
      PLAYER.fly.jumpConn = hum0:GetPropertyChangedSignal("Jump"):Connect(function()
        if hum0.Jump then PLAYER.fly.jumpAt = os.clock() end
      end)
    end
  end)
  if UIS.TouchEnabled then pcall(flyPadOpen) end
  -- 手机默认 Follow 相机 + 朝向锁定会互相追，切成 Classic 更稳
  pcall(function()
    if me.CameraMode ~= Enum.CameraMode.Classic then
      PLAYER.fly.camMode = me.CameraMode
      me.CameraMode = Enum.CameraMode.Classic
    end
  end)
  PLAYER.status = "飞行中 · 摇杆/WASD 移动 · 屏幕右侧 ↑↓ 升降 · 跳跃键上升"
  return true
end

local function flyTick()
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not hrp or not PLAYER.fly.bv or not PLAYER.fly.bg then
    if PLAYER.fly.on then flyStop() end
    return
  end
  local hum = ch:FindFirstChildOfClass("Humanoid")
  local cam = WS.CurrentCamera
  local up = Vector3.new(0, 1, 0)
  local dir = Vector3.zero
  local sp = math.clamp(tonumber(PLAYER.fly.speed) or 80, 10, 400)

  -- 键盘：WASD 水平平移
  local kx, kz = 0, 0
  if UIS:IsKeyDown(Enum.KeyCode.W) then kz = kz + 1 end
  if UIS:IsKeyDown(Enum.KeyCode.S) then kz = kz - 1 end
  if UIS:IsKeyDown(Enum.KeyCode.D) then kx = kx + 1 end
  if UIS:IsKeyDown(Enum.KeyCode.A) then kx = kx - 1 end

  if cam then
    local look = cam.CFrame.LookVector
    local right = cam.CFrame.RightVector
    if kx ~= 0 or kz ~= 0 then
      local flat = Vector3.new(look.X, 0, look.Z)
      if flat.Magnitude < 0.05 then
        flat = Vector3.new(cam.CFrame.UpVector.X, 0, cam.CFrame.UpVector.Z)
      end
      if flat.Magnitude > 0.05 then
        dir = dir + flat.Unit * kz + right * kx
      end
    else
      -- 摇杆（手机 / 手柄）：水平移动，升降交给 ↑↓ 按钮或跳跃键
      local side, fwd = flyMoveVector()
      if side then
        local flatLook = Vector3.new(look.X, 0, look.Z)
        if flatLook.Magnitude > 0.05 then
          dir = dir + flatLook.Unit * fwd
        end
        dir = dir + right * side
      elseif hum and hum.MoveDirection.Magnitude > 0.08 then
        -- 兜底：MoveDirection 本身已是相机换算后的世界方向
        local md = hum.MoveDirection
        dir = dir + Vector3.new(md.X, 0, md.Z)
      end
    end
    PLAYER.fly.bg.CFrame = CFrame.new(hrp.Position) * (cam.CFrame - cam.CFrame.Position)
  end

  -- 键盘升降
  if UIS:IsKeyDown(Enum.KeyCode.Space) then dir = dir + up end
  if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then dir = dir - up end

  -- 手机屏幕上的 ↑↓ 按钮
  if FLYPAD.up then dir = dir + up end
  if FLYPAD.down then dir = dir - up end

  -- 手机跳跃按钮 = 上升（按住持续升，点一下给一小段脉冲）
  if hum and hum.Jump then PLAYER.fly.jumpAt = os.clock() end
  if os.clock() - (PLAYER.fly.jumpAt or 0) < 0.22 then
    dir = dir + up * 1.1
  end

  PLAYER.fly.bv.Velocity = dir.Magnitude > 0.02 and dir.Unit * sp or Vector3.zero
end

local function playerTick()
  local _, hum = playerHumanoid()
  if not hum then return end
  if PLAYER.speed.on then
    local target = math.clamp(tonumber(PLAYER.speed.value) or 50, 16, 400)
    if math.abs(hum.WalkSpeed - target) > 0.2 then hum.WalkSpeed = target end
  end
  if PLAYER.jump.on then
    local v = math.clamp(tonumber(PLAYER.jump.value) or 100, 30, 500)
    if not hum.UseJumpPower then hum.UseJumpPower = true end
    if math.abs((hum.JumpPower or 0) - v) > 0.2 then hum.JumpPower = v end
  end
  if PLAYER.fly.on then flyTick() end
end

--// ---------------- 地图解锁：以篝火为中心螺旋扩大 ----------------
local SPIRAL = {
  on = false, alt = 260, rmax = 1350, status = "待机",
  origin = nil, cx = 0, cz = 0, angle = 0, radius = 40,
}

local function mapAttrsUnlock()
  pcall(function()
    WS:SetAttribute("MapRange", 1400)
    WS:SetAttribute("MapUnlocked", true)
  end)
  pcall(function() RS:SetAttribute("UnlockMap", true) end)
end

local function spiralStop()
  SPIRAL.on = false
  local ch = me.Character
  if SPIRAL.origin and ch then pcall(function() ch:PivotTo(SPIRAL.origin) end) end
  SPIRAL.origin = nil
  SPIRAL.status = "已停止"
end

local function spiralStart()
  if SPIRAL.on then return true end
  local c = campCenter()
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not c or not ch or not hrp then return false, "没有角色或营地" end
  SPIRAL.cx, SPIRAL.cz = c.X, c.Z
  SPIRAL.origin = ch:GetPivot()
  SPIRAL.angle = 0
  SPIRAL.radius = 40
  SPIRAL.on = true
  SPIRAL.status = "解锁全图 · 螺旋扫描"
  mapAttrsUnlock()
  task.spawn(function()
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    local groundY = c.Y
    local tick = 0
    while SPIRAL.on do
      local c2 = me.Character
      local h2 = c2 and c2:FindFirstChild("HumanoidRootPart")
      if not c2 or not h2 then break end
      local x = SPIRAL.cx + math.cos(SPIRAL.angle) * SPIRAL.radius
      local z = SPIRAL.cz + math.sin(SPIRAL.angle) * SPIRAL.radius
      tick = tick + 1
      if tick % 6 == 0 then
        local ig = {}
        if c2 then ig[#ig + 1] = c2 end
        local map = WS:FindFirstChild("Map")
        local fol = map and map:FindFirstChild("Foliage")
        if fol then ig[#ig + 1] = fol end
        rp.FilterDescendantsInstances = ig
        local hit = nil
        pcall(function()
          hit = WS:Raycast(Vector3.new(x, 900, z), Vector3.new(0, -1600, 0), rp)
        end)
        if hit then groundY = hit.Position.Y end
      end
      local y = groundY + math.clamp(tonumber(SPIRAL.alt) or 260, 60, 1200)
      pcall(function() c2:PivotTo(CFrame.new(x, y, z)) end)
      pcall(function()
        h2.AssemblyLinearVelocity = Vector3.zero
        h2.AssemblyAngularVelocity = Vector3.zero
      end)
      local r = math.max(SPIRAL.radius, 80)
      SPIRAL.angle = SPIRAL.angle + math.min(1.6, 320 / r) * 0.06
      if SPIRAL.radius < SPIRAL.rmax then
        SPIRAL.radius = math.min(SPIRAL.rmax, SPIRAL.radius + 2.6)
      end
      SPIRAL.status = string.format("解锁全图 · 半径 %d / %d 格",
        math.floor(SPIRAL.radius), math.floor(SPIRAL.rmax))
      task.wait(0.06)
    end
    if SPIRAL.on then SPIRAL.on = false end
    if SPIRAL.origin then
      local c3 = me.Character
      if c3 then pcall(function() c3:PivotTo(SPIRAL.origin) end) end
      SPIRAL.origin = nil
    end
    SPIRAL.status = "完成 · 已解锁全图"
  end)
  return true
end

--// ---------------- 快捷传送 ----------------
local function tpExact(pos)
  local ch = me.Character
  if not ch then return false end
  return pcall(function() ch:PivotTo(CFrame.new(pos)) end)
end

local function tpCampfire()
  local c = campCenter()
  if not c then return 0 end
  return tpExact(c + Vector3.new(5, 4, 5)) and 1 or 0
end

local function tpScrapper()
  local sc = scrapper()
  if not sc then return 0 end
  local holes = sc:FindFirstChild("Holes") or sc:FindFirstChild("Chute")
  local base = nil
  if holes and holes:IsA("BasePart") then
    base = holes.Position
  else
    local ok, cf = pcall(function() return sc:GetPivot() end)
    base = ok and cf.Position or nil
  end
  if not base then return 0 end
  return tpExact(base + Vector3.new(0, 4, 7)) and 1 or 0
end

local function tpCrate()
  local list = scanCrates(nil)
  local best = nil
  for _, c in ipairs(list) do
    if crateUsable(c.obj) and not OPEN.done[c.obj] then best = c break end
  end
  if not best and #list > 0 then best = list[1] end
  if not best then return 0 end
  local top = best.pos + Vector3.new(0, 5, 0)
  local okBox, cf, size = pcall(function() return best.obj:GetBoundingBox() end)
  if okBox and cf and size then
    top = cf.Position + Vector3.new(0, size.Y / 2 + 3.2, 0)
  else
    local part = best.obj:IsA("BasePart") and best.obj or best.obj:FindFirstChildWhichIsA("BasePart")
    if part then top = part.Position + Vector3.new(0, part.Size.Y / 2 + 3.2, 0) end
  end
  return tpExact(top) and 1 or 0
end

--// ---------------- 自动收集金币 / 花 ----------------
local COIN_KEY = { "coin", "gold", "cash", "money", "金币", "钱" }
local FLOWER_KEY = { "flower", "bloom", "petal", "花" }
local COLL = { coin = false, flower = false, gem = false, status = "待机", coins = 0, coins_text = 0,
  flowers = 0, gems = 0, busy = false, origin = nil }

local function collectNearest(keys)
  local ch = me.Character
  local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
  if not hrp then return nil end
  local containers = { WS:FindFirstChild("Items"), WS:FindFirstChild("Map") }
  local best, bd = nil, 1e9
  for _, c in ipairs(containers) do
    if c then
      pcall(function()
        for _, o in ipairs(c:GetChildren()) do
          if o:IsA("Model") and nameHit(o.Name, keys) then
            local p = o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
            if p then
              local d = (p.Position - hrp.Position).Magnitude
              if d < bd then bd = d best = o end
            end
          end
        end
      end)
    end
  end
  return best, bd
end

local collectTag = function(tag)
  local ok, res = pcall(function() return CS:GetTagged(tag) end)
  return (ok and res) or {}
end

local function collectLoop()
  task.spawn(function()
    while COLL.coin or COLL.flower or COLL.gem do
      local did = false
      local IH = getInteraction()

      -- 金币：直接调用游戏内收集接口，不需要传送
      if COLL.coin then
        local coins = collectTag("Coins")
        for _, c in ipairs(coins) do
          if not COLL.coin then break end
          if c and c.Parent then
            local ok = false
            if IH and type(IH.CheckCollectCurrency) == "function" then
              ok = pcall(function() IH.CheckCollectCurrency(c) end)
            end
            if ok then
              COLL.coins = (COLL.coins_text or 0) + 1
              COLL.coins_text = COLL.coins
              did = true
              COLL.status = string.format("金币 +1（本轮 %d）· 花 %d", COLL.coins_text, COLL.flowers)
            end
            task.wait(0.09)
          end
        end
      end

      -- 钻石：宝石物品，先静默拾取，不行就拖到面前
      if COLL.gem then
        local gems = collectTag("Gem")
        for _, g in ipairs(gems) do
          if not COLL.gem then break end
          if g and g.Parent then
            local ok = false
            if IH and type(IH.AttemptPickItem) == "function" then
              ok = pcall(function() IH.AttemptPickItem(g) end)
            end
            task.wait(0.18)
            if g.Parent ~= nil then
              local hrp = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
              local p = g.PrimaryPart or g:FindFirstChildWhichIsA("BasePart")
              if hrp and p then
                pcall(function()
                  if FN_DRAG_START then FN_DRAG_START:FireServer(g) end
                  task.wait(0.03)
                  g:PivotTo(CFrame.new(hrp.Position + Vector3.new(0, -2.2, 0)))
                  task.wait(0.03)
                  if FN_DRAG_STOP then FN_DRAG_STOP:FireServer(g) end
                end)
              end
            end
            COLL.gems = COLL.gems + 1
            did = true
            COLL.status = string.format("金币 %d · 花 %d · 钻石 %d",
              COLL.coins_text or 0, COLL.flowers, COLL.gems)
            task.wait(0.15)
          end
        end
      end

      -- 花：靠近 + 拾取
      if COLL.flower then
        local flowers = collectTag("Flower")
        local ch = me.Character
        local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
        if hrp and #flowers > 0 then
          local best, bd = nil, 1e9
          for _, f in ipairs(flowers) do
            local fp = f.PrimaryPart or f:FindFirstChildWhichIsA("BasePart")
            if fp then
              local d = (fp.Position - hrp.Position).Magnitude
              if d < bd then bd = d best = f end
            end
          end
          if best then
            local p = best.PrimaryPart or best:FindFirstChildWhichIsA("BasePart")
            if p then
              did = true
              if IH and type(IH.AttemptPickItem) == "function" then
                pcall(function() IH.AttemptPickItem(best) end)
              end
              pcall(function() IH.CheckPrimaryInteraction(best) end)
              task.wait(0.1)
              if best.Parent == nil then
                COLL.flowers = COLL.flowers + 1
              end
              COLL.status = string.format("金币 %d · 花 %d（静默 · 最近 %.0f 格）",
                COLL.coins_text or 0, COLL.flowers, bd)
            end
          end
        end
      end

      if not did then
        COLL.status = "等待刷新 · 金币 " .. tostring(COLL.coins_text or 0)
          .. " 花 " .. COLL.flowers .. " 钻石 " .. COLL.gems
        task.wait(0.8)
      else
        task.wait(0.2)
      end
    end
    COLL.status = string.format("已停止 · 金币 %d · 花 %d · 钻石 %d",
      COLL.coins_text or 0, COLL.flowers, COLL.gems)
  end)
end

local HB = RUN.Heartbeat:Connect(function()
  local now = os.clock()
  pcall(function() tickTree(now) end)
  pcall(function() tickKill(now) end)
  pcall(updateTreeHP)
  pcall(updateKillHP)
  pcall(treeRingUpdate)
  if GOD.on then pcall(godTick, now) end
  pcall(playerTick)
  if PLANT.dirty and now - (PLANT.dirtyAt or 0) > 0.35 then
    PLANT.dirty = false
    pcall(plantSpots)
    if PLANT.preview then pcall(plantPreview) end
    pcall(UI.refresh)
  end
  if now - UI.last >= 0.18 then
    UI.last = now
    pcall(UI.refresh)
  end
end)

function UI.refresh()
  local ok, f = pcall(function() return getgenv().FH_UI_REFRESH end)
  if ok and type(f) == "function" then pcall(f) end
end

getgenv().FH_TREE_START  = treeStart
getgenv().FH_TREE_STOP   = treeStop
getgenv().FH_KILL_START  = killStart
getgenv().FH_KILL_STOP   = killStop
getgenv().FH_FEED        = feedFire
getgenv().FH_FOOD_FIRE   = foodToFire
getgenv().FH_BRING_HEALS = bringHeals
getgenv().FH_FOOD_FIRE_CFG = foodFireCfg
getgenv().FH_FOODFIRE_STATE = function()
  return FOODFIRE.status .. " | 半径 " .. math.floor(FOODFIRE.radius)
end
getgenv().FH_CLEAR_AIR   = clearAir
getgenv().FH_SCRAP_TP    = scrapTeleport
getgenv().FH_SCRAP_DROP  = scrapDrop
getgenv().FH_SCRAP_CATS  = function(junk, log)
  if junk ~= nil then SCRAP.cats.junk = junk and true or false end
  if log ~= nil then SCRAP.cats.log = log and true or false end
  return string.format("junk=%s log=%s", tostring(SCRAP.cats.junk), tostring(SCRAP.cats.log))
end
getgenv().FH_SCRAP_GET   = function() return SCRAP.cats.junk, SCRAP.cats.log end
getgenv().FH_CAT_SEND    = sendByCat
getgenv().FH_CAT_CFG     = function(t)
  t = tostring(t or "")
  if t == "fire" or t == "shred" or t == "front" then CAT.target = t end
  return CAT_TARGET_CN[CAT.target] or CAT.target
end
getgenv().FH_CAT_STATE   = function() return CAT_TARGET_CN[CAT.target] or CAT.target end
getgenv().FH_CAT_OF      = itemCat
getgenv().FH_CAT_COUNT   = function(cat)
  local items = WS:FindFirstChild("Items")
  if not items then return 0 end
  local n = 0
  for _, o in ipairs(items:GetChildren()) do
    if o:IsA("Model") and (cat == nil or itemCat(o) == cat) then n = n + 1 end
  end
  return n
end
getgenv().FH_FUN_TARGET   = function(name) FUN.target = tostring(name or "") return FUN.target end
getgenv().FH_FUN_TRAP_TP  = funTrapTeleport
getgenv().FH_FUN_TRAP_ARM = funTrapArm
getgenv().FH_FUN_WOLF     = funWolfBring
getgenv().FH_FUN_CFG      = funCfg
getgenv().FH_FUN_STATE    = funState
getgenv().FH_FUN_COUNT    = function()
  local t, w = funTraps(), funWolves()
  return #t, #w
end
getgenv().FH_AXE_TP     = axeTeleportAll
getgenv().FH_FIRE_STACK  = fireStack
getgenv().FH_GOD_START   = godStart
getgenv().FH_GOD_STOP    = godStop
getgenv().FH_AXE_RUN     = axeRun
getgenv().FH_EAT         = eatRun
getgenv().FH_GOD_HEIGHT  = function(h)
  GOD.height = math.clamp(tonumber(h) or GOD.height, 50, 2000)
  if GOD.on then
    godLift(nil)
    GOD.status = string.format("碰撞箱已抬到 %d 格高空", math.floor(GOD.height))
  end
  return "height=" .. GOD.height
end
getgenv().FH_PLAYER_STATE = function()
  return string.format("移速 %s(%d) · 跳跃 %s(%d) · 飞行 %s(%d) · %s",
    PLAYER.speed.on and "开" or "关", math.floor(PLAYER.speed.value or 50),
    PLAYER.jump.on and "开" or "关", math.floor(PLAYER.jump.value or 100),
    PLAYER.fly.on and "开" or "关", math.floor(PLAYER.fly.speed or 80),
    PLAYER.status)
end
getgenv().FH_PLAYER_CFG = function(kind, on, val)
  kind = tostring(kind or "")
  if kind == "speed" then
    if val ~= nil then PLAYER.speed.value = math.clamp(tonumber(val) or PLAYER.speed.value, 16, 400) end
    if on == true then
      local _, hum = playerHumanoid()
      PLAYER.speed.base = hum and hum.WalkSpeed or nil
      PLAYER.speed.on = true
    elseif on == false then
      PLAYER.speed.on = false
      speedRestore()
    end
  elseif kind == "jump" then
    if val ~= nil then PLAYER.jump.value = math.clamp(tonumber(val) or PLAYER.jump.value, 30, 500) end
    if on == true then
      local _, hum = playerHumanoid()
      if hum then
        PLAYER.jump.base = hum.JumpPower
        PLAYER.jump.baseUse = hum.UseJumpPower
      end
      PLAYER.jump.on = true
    elseif on == false then
      PLAYER.jump.on = false
      jumpRestore()
    end
  elseif kind == "fly" then
    if val ~= nil then PLAYER.fly.speed = math.clamp(tonumber(val) or PLAYER.fly.speed, 10, 400) end
    if on == true then
      local ok = flyStart()
      if not ok then return false end
    elseif on == false then
      flyStop()
    end
  end
  return getgenv().FH_PLAYER_STATE()
end
getgenv().FH_MAP_UNLOCK = function()
  mapAttrsUnlock()
  return "地图已解锁"
end
getgenv().FH_MAP_START  = spiralStart
getgenv().FH_MAP_STOP   = spiralStop
getgenv().FH_MAP_STATE  = function() return SPIRAL.status end
getgenv().FH_MAP_CFG    = function(alt, rmax)
  if alt ~= nil then SPIRAL.alt = math.clamp(tonumber(alt) or SPIRAL.alt, 60, 1200) end
  if rmax ~= nil then SPIRAL.rmax = math.clamp(tonumber(rmax) or SPIRAL.rmax, 200, 1400) end
  return string.format("alt=%d rmax=%d", math.floor(SPIRAL.alt), math.floor(SPIRAL.rmax))
end
getgenv().FH_TP_CAMP   = tpCampfire
getgenv().FH_TP_SCRAP  = tpScrapper
getgenv().FH_TP_CRATE  = tpCrate
getgenv().FH_OPEN_START  = openStart
getgenv().FH_OPEN_STOP   = openStop
getgenv().FH_OPEN_CFG    = function(waitless, useBag)
  if waitless ~= nil then OPEN.waitless = waitless and true or false end
  if useBag ~= nil then OPEN.useBag = useBag and true or false end
  return "waitless=" .. tostring(OPEN.waitless) .. " bag=" .. tostring(OPEN.useBag)
end
getgenv().FH_KID_START   = kidStart
getgenv().FH_KID_STOP    = kidStop
getgenv().FH_COLL_CFG    = function(coin, flower, gem)
  local wasIdle = not (COLL.coin or COLL.flower or COLL.gem)
  if coin ~= nil then COLL.coin = coin and true or false end
  if flower ~= nil then COLL.flower = flower and true or false end
  if gem ~= nil then COLL.gem = gem and true or false end
  if (COLL.coin or COLL.flower or COLL.gem) then
    if wasIdle then
      local ch = me.Character
      COLL.origin = ch and ch:GetPivot() or nil
      COLL.coins_text = 0
      collectLoop()
    end
  else
    local ch = me.Character
    if COLL.origin and ch then pcall(function() ch:PivotTo(COLL.origin) end) end
    COLL.origin = nil
  end
  return "coin=" .. tostring(COLL.coin) .. " flower=" .. tostring(COLL.flower)
    .. " gem=" .. tostring(COLL.gem)
end
getgenv().FH_PLANT_HOLLOW = function(on, rings)
  if on ~= nil then PLANT.hollow = on and true or false end
  if rings ~= nil then PLANT.hollowRings = math.max(1, math.floor(tonumber(rings) or 1)) end
  PLANT.dirty = true
  PLANT.dirtyAt = os.clock()
  return "hollow=" .. tostring(PLANT.hollow) .. " rings=" .. tostring(PLANT.hollowRings)
end

getgenv().FH_PLANT_LAYERS = function(n)
  if n ~= nil then PLANT.hollowRings = math.max(1, math.floor(tonumber(n) or 1)) end
  PLANT.dirty = true
  PLANT.dirtyAt = os.clock()
  return PLANT.hollowRings
end
getgenv().FH_FOOD_FIND   = findFoods
getgenv().FH_PICK_STEP   = pickStep
getgenv().FH_PICK_SEND   = pickSend
getgenv().FH_PICK_LIST   = refreshItemNames
getgenv().FH_PICK_SET    = function(n)
  n = tostring(n or "")
  if n == "" then return "empty" end
  if #PICK.names == 0 then refreshItemNames() end
  local ln = string.lower(n)
  for i, v in ipairs(PICK.names) do
    if string.lower(v.en) == ln or v.cn == n or string.find(v.cn, n, 1, true) then
      PICK.idx = i
      PICK.cur = v.en
      PICK.curCn = v.cn
      PICK.status = "已选 " .. v.cn
      return "ok " .. v.en
    end
  end

  local items = WS:FindFirstChild("Items")
  if items then
    for _, d in ipairs(items:GetChildren()) do
      local en = string.lower(d.Name)
      if en == ln or string.find(en, ln, 1, true) then
        PICK.cur = d.Name
        PICK.curCn = cnName(d.Name)
        PICK.status = "已选 " .. PICK.curCn
        return "raw " .. d.Name
      end
    end
  end
  PICK.cur = n
  PICK.curCn = cnName(n)
  PICK.status = "已选 " .. PICK.curCn
  return "raw " .. n
end
getgenv().FH_PICK_NAMES  = function()
  if #PICK.names == 0 then refreshItemNames() end
  local t = {}
  for i, v in ipairs(PICK.names) do
    t[i] = v.cn .. "(" .. v.en .. ")"
  end
  return table.concat(t, ", ")
end
getgenv().FH_PLANT       = plantToggle
getgenv().FH_PLANT_GROUND = plantGroundToggle
getgenv().FH_PLANT_SPOTS = plantSpots
getgenv().FH_PLANT_SCAN  = function() return #scanSaplings() end
getgenv().FH_PLANT_INFO  = function()
  return string.format("on=%s busy=%s hold=%s saps=%d spots=%d status=%s",
    tostring(PLANT.on), tostring(PLANT.busy), tostring(PLANT.hold), PLANT.saps, PLANT.spots, PLANT.status)
end
getgenv().FH_PLANT_PREVIEW = plantPreview
getgenv().FH_PLANT_STOP  = function() return plantToggle(false) end
getgenv().FH_PLANT_TELEPORT = function(on)
  if on ~= nil then PLANT.teleport = on and true or false end
  return "teleport=" .. tostring(PLANT.teleport)
end
getgenv().FH_PLANT_CFG   = function(sh, r, sp, gate)
  if sh then PLANT.shape = sh end
  if r then PLANT.radius = tonumber(r) or PLANT.radius end
  if sp then PLANT.spacing = tonumber(sp) or PLANT.spacing end
  if gate then PLANT.gate = tonumber(gate) or PLANT.gate end
  PLANT.dirty = true
  PLANT.dirtyAt = os.clock()
  return string.format("shape=%s r=%s sp=%s gate=%s hollow=%s rings=%s spots=%d can=%d preview=%s",
    PLANT.shape, tostring(PLANT.radius), tostring(PLANT.spacing), tostring(PLANT.gate),
    tostring(PLANT.hollow), tostring(PLANT.hollowRings), PLANT.spots, PLANT.canPlant, tostring(PLANT.preview))
end
getgenv().FH_GOD_STATE = function()
  return "god=" .. tostring(GOD.on) .. " h=" .. math.floor(GOD.height or 300)
    .. " bumps=" .. tostring(GOD.bumps or 0) .. " status=" .. GOD.status
    .. " | axet=" .. AXET.status .. " found=" .. AXET.found .. " moved=" .. AXET.moved
end
getgenv().FH_STATE = function()
  return "tree=" .. tostring(TREE.on) .. "(cuts=" .. TREE.cuts .. " cap=" .. TREE.cutLimit .. ")"
    .. " kill=" .. tostring(KILL.on) .. "(kills=" .. KILL.kills .. " hits=" .. KILL.hits
    .. " cap=" .. KILL.killLimit .. " tgts=" .. KILL.maxTargets .. " ap=" .. tostring(KILL.autoApproach) .. ")"
    .. " food=" .. FOOD.status
    .. " pick=" .. ((PICK.curCn ~= "" and (PICK.curCn .. "/" .. PICK.cur)) or PICK.cur)
    .. " plant=" .. PLANT.status .. "(spots=" .. PLANT.spots .. " saps=" .. PLANT.saps .. " can=" .. PLANT.canPlant .. " marks=" .. #PLANT.marks .. " preview=" .. tostring(PLANT.preview) .. ")"
    .. " fire=" .. FIRE.status
    .. " scrap=" .. SCRAP.status
    .. " god=" .. tostring(GOD.on)
    .. " axet=" .. AXET.status
    .. " open=" .. tostring(OPEN.on) .. "(" .. OPEN.status .. ")"
    .. " kid=" .. tostring(KID.on) .. "(" .. KID.status .. ")"
    .. " coll=" .. COLL.status
    .. " foodfire=" .. FOODFIRE.status
    .. " weapons=" .. tostring(findTool(true) ~= nil)
end
getgenv().FH_BOX_STATE = function()
  return "开箱: " .. OPEN.status .. "\n救小孩: " .. KID.status
end
getgenv().FH_COLL_STATE = function()
  return COLL.status
end
getgenv().FH_COUNT = function()
  return "burn=" .. #collectBurnable() .. " scrapRaw=" .. #collectScrappable(false, true)
    .. " scrapAll=" .. #collectScrappable(true, true) .. " axetFound=" .. AXET.found
end

getgenv().FH_TREE_CFG = function(range, limit, cutLimit, tp)
  if range ~= nil then TREE.range = math.max(5, math.floor(tonumber(range) or TREE.range)) end
  if limit ~= nil then TREE.limit = math.max(1, math.floor(tonumber(limit) or TREE.limit)) end
  if cutLimit ~= nil then TREE.cutLimit = math.max(0, math.floor(tonumber(cutLimit) or 0)) end
  if tp ~= nil then TREE.tp = tp and true or false end
  return string.format("range=%d limit=%d cap=%d tp=%s", TREE.range, TREE.limit, TREE.cutLimit, tostring(TREE.tp))
end

getgenv().FH_KILL_CFG = function(range, maxTargets, killLimit, silent)
  if range ~= nil then KILL.range = math.max(5, math.floor(tonumber(range) or KILL.range)) end
  if maxTargets ~= nil then KILL.maxTargets = math.max(1, math.floor(tonumber(maxTargets) or KILL.maxTargets)) end
  if killLimit ~= nil then KILL.killLimit = math.max(0, math.floor(tonumber(killLimit) or 0)) end
  if silent ~= nil then KILL.silent = silent and true or false end
  return string.format("range=%d targets=%d cap=%d silent=%s",
    KILL.range, KILL.maxTargets, KILL.killLimit, tostring(KILL.silent))
end

getgenv().FH_PICK_CFG = function(count)
  if count ~= nil then PICK.count = math.max(0, math.floor(tonumber(count) or 0)) end
  return "count=" .. tostring(PICK.count)
end

getgenv().FOREST_HUB_CLEANUP = function()
  pcall(function() HB:Disconnect() end)
  pcall(function() treeStop() end)
  pcall(function() killStop() end)
  pcall(function() godStop() end)
  pcall(function() clearPlantMarks() end)
  pcall(function() if OPEN.on then openStop() end end)
  pcall(function() if KID.on then kidStop() end end)
  pcall(function() COLL.coin = false COLL.flower = false end)
  pcall(function() if PLAYER.speed.on then PLAYER.speed.on = false speedRestore() end end)
  pcall(function() if PLAYER.jump.on then PLAYER.jump.on = false jumpRestore() end end)
  pcall(function() if PLAYER.fly.on then flyStop() end end)
  pcall(function() if SPIRAL.on then spiralStop() end end)
end

task.defer(function()
  pcall(function()
    for _, o in ipairs(WS:GetChildren()) do
      if o.Name == "ForestHubHP" or o.Name == "TreeAuraHP" or o.Name == "KillAuraHP"
        or o.Name == "ForestHubPlantPreview" then
        pcall(function() o:Destroy() end)
      end
    end
  end)
end)

task.defer(function()
  pcall(function() plantPreview() end)
  pcall(function() refreshItemNames() end)
  pcall(UI.refresh)
end)
getgenv().FOREST_HUB_LOADED = "FOREST_HUB_LOADED"

--// 把内核接口收进本地表（不再依赖 getgenv 桥接；getgenv 仍同步写入便于调试）
local API = {}
for _, k in ipairs({
  "FOREST_HUB_CLEANUP",
  "FH_TREE_START",
  "FH_TREE_STOP",
  "FH_KILL_START",
  "FH_KILL_STOP",
  "FH_FEED",
  "FH_FOOD_FIRE",
  "FH_BRING_HEALS",
  "FH_FOOD_FIRE_CFG",
  "FH_FOODFIRE_STATE",
  "FH_CLEAR_AIR",
  "FH_SCRAP_TP",
  "FH_SCRAP_DROP",
  "FH_SCRAP_CATS",
  "FH_SCRAP_GET",
  "FH_CAT_SEND",
  "FH_CAT_CFG",
  "FH_CAT_STATE",
  "FH_CAT_OF",
  "FH_CAT_COUNT",
  "FH_AXE_TP",
  "FH_FUN_TARGET",
  "FH_FUN_TRAP_TP",
  "FH_FUN_TRAP_ARM",
  "FH_FUN_WOLF",
  "FH_FUN_CFG",
  "FH_FUN_STATE",
  "FH_FUN_COUNT",
  "FH_FIRE_STACK",
  "FH_GOD_START",
  "FH_GOD_STOP",
  "FH_AXE_RUN",
  "FH_EAT",
  "FH_GOD_HEIGHT",
  "FH_PLAYER_STATE",
  "FH_PLAYER_CFG",
  "FH_MAP_UNLOCK",
  "FH_MAP_START",
  "FH_MAP_STOP",
  "FH_MAP_STATE",
  "FH_MAP_CFG",
  "FH_TP_CAMP",
  "FH_TP_SCRAP",
  "FH_TP_CRATE",
  "FH_OPEN_START",
  "FH_OPEN_STOP",
  "FH_OPEN_CFG",
  "FH_KID_START",
  "FH_KID_STOP",
  "FH_COLL_CFG",
  "FH_PLANT_HOLLOW",
  "FH_PLANT_LAYERS",
  "FH_FOOD_FIND",
  "FH_PICK_STEP",
  "FH_PICK_SEND",
  "FH_PICK_LIST",
  "FH_PICK_SET",
  "FH_PICK_NAMES",
  "FH_PLANT",
  "FH_PLANT_GROUND",
  "FH_PLANT_SPOTS",
  "FH_PLANT_SCAN",
  "FH_PLANT_INFO",
  "FH_PLANT_PREVIEW",
  "FH_PLANT_STOP",
  "FH_PLANT_TELEPORT",
  "FH_PLANT_CFG",
  "FH_GOD_STATE",
  "FH_STATE",
  "FH_BOX_STATE",
  "FH_COLL_STATE",
  "FH_COUNT",
  "FH_TREE_CFG",
  "FH_KILL_CFG",
  "FH_PICK_CFG",
}) do
  local ok, v = pcall(function() return getgenv()[k] end)
  if ok then API[k] = v end
end
return API
end)()

--// ============================================================
--// 1. 界面：WindUI
--// ============================================================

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
    Title = "LA HUB · 森林99夜",
    Icon = "trees",
    Author = "LA HUB",
    Folder = "LA_HUB_Forest99",
    Size = UDim2.fromOffset(620, 470),
    Transparent = true,
    AutoScale = true,
    Resizable = false,
    SideBarWidth = 176,
    HideSearchBar = true,
    ScrollBarEnabled = true,
    ToggleKey = Enum.KeyCode.RightShift,
    OpenButton = {
        Title = "LA HUB",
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
        -- 某些旧版本不支持 OpenButton / Topbar，降级为最小参数重试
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
    -- 可能是上一次的 WindUI 窗口引用没清干净，强清一次再试
    pcall(function()
        if WindUI and WindUI.Window then WindUI.Window = nil end
    end)
    pcall(function()
        local h = gethui and gethui() or nil
        local g = h and h:FindFirstChild("WindUI")
        if g then g:Destroy() end
    end)
    local ok3, w3 = pcall(function() return WindUI:CreateWindow(WindowCfg) end)
    if ok3 and type(w3) == "table" then Window = w3 end
end

if not Window then
    warn("[LA HUB] WindUI 窗口创建失败，已停止功能内核")
    pcall(function() if FH.FOREST_HUB_CLEANUP then FH.FOREST_HUB_CLEANUP() end end)
    return
end

local TabAuto = Window:Tab({ Title = "自动化",  Desc = "光环 · 防护 · 快捷操作" })
local TabBox = Window:Tab({ Title = "开箱与救援",  Desc = "自动开箱 · 自动救小孩" })
local TabColl = Window:Tab({ Title = "自动收集",  Desc = "金币 · 花 · 自动拾取" })
local TabTP = Window:Tab({ Title = "传送",  Desc = "篝火 · 粉碎机 · 未开启箱子" })
local TabItem = Window:Tab({ Title = "物品与种植",  Desc = "拾取 · 投喂 · 批量种植" })
local TabPlayer = Window:Tab({ Title = "玩家",  Desc = "移速 · 跳跃高度 · 飞行" })
local TabFun = Window:Tab({ Title = "趣味",  Desc = "熊陷阱 · 引狼 · 队友整活" })
local TabInfo = Window:Tab({ Title = "运行状态",  Desc = "实时日志与总开关" })

--// ---------- 自动化 ----------

local tgTree
tgTree = SecAura:Toggle({
    Title = "树光环",
    Desc = "自动砍伐身边的树（背包里要有斧头）",
    Value = false,
    Callback = safe(function(on)
        if on then
            local ok = FH.FH_TREE_START and FH.FH_TREE_START()
            if ok == false then
                toast("树光环", "启动失败：没有斧头或找不到伤害远端", "triangle-alert")
                pcall(function() tgTree:Set(false) end)
                return
            end
            toast("树光环", "已开启，靠近树木自动砍伐", "trees")
        else
            if FH.FH_TREE_STOP then FH.FH_TREE_STOP() end
        end
    end),
})

SecAura:Slider({
    Title = "砍树范围",
    Desc = "以角色为中心的搜索半径（格）",
    Value = { Min = 10, Max = 60, Default = 25 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_TREE_CFG then FH.FH_TREE_CFG(v) end
    end),
})

SecAura:Slider({
    Title = "同时砍几棵",
    Desc = "一轮同时锁定并砍伐的树木数量",
    Value = { Min = 1, Max = 10, Default = 3 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_TREE_CFG then FH.FH_TREE_CFG(nil, v) end
    end),
})

SecAura:Toggle({
    Title = "自动传送到树旁",
    Desc = "范围内没树时，自动飞到 240 格内最近的树旁边继续砍",
    Value = false,
    Callback = safe(function(on)
        if FH.FH_TREE_CFG then FH.FH_TREE_CFG(nil, nil, nil, on) end
        toast("砍树光环", on and "已开启自动传送" or "已关闭自动传送", "plane")
    end),
})

local tgKill
tgKill = SecAura:Toggle({
    Title = "击杀光环",
    Desc = "自动攻击范围内的动物与敌对 NPC",
    Value = false,
    Callback = safe(function(on)
        if on then
            local ok = FH.FH_KILL_START and FH.FH_KILL_START()
            if ok == false then
                toast("击杀光环", "启动失败：没有武器或找不到伤害远端", "triangle-alert")
                pcall(function() tgKill:Set(false) end)
                return
            end
            toast("击杀光环", "已开启，范围内自动清怪", "swords")
        else
            if FH.FH_KILL_STOP then FH.FH_KILL_STOP() end
        end
    end),
})

SecAura:Slider({
    Title = "击杀范围",
    Desc = "搜索怪物的半径（格）",
    Value = { Min = 10, Max = 80, Default = 40 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_KILL_CFG then FH.FH_KILL_CFG(v) end
    end),
})

SecAura:Slider({
    Title = "同时锁定",
    Desc = "一次最多锁定几个目标",
    Value = { Min = 1, Max = 12, Default = 6 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_KILL_CFG then FH.FH_KILL_CFG(nil, v) end
    end),
})

local tgGod
tgGod = SecAura:Toggle({
    Title = "上帝模式（碰撞箱上天）",
    Desc = "把自己的碰撞箱抬到高空，怪物打不到；关闭后回到地面",
    Value = false,
    Callback = safe(function(on)
        if on then
            local ok = FH.FH_GOD_START and FH.FH_GOD_START()
            if ok == false then
                toast("上帝模式", "启动失败：没有角色", "triangle-alert")
                pcall(function() tgGod:Set(false) end)
                return
            end
            toast("上帝模式", "碰撞箱已抬到高空 · 怪物打不到你", "shield")
        else
            if FH.FH_GOD_STOP then FH.FH_GOD_STOP() end
            toast("上帝模式", "已关闭 · 回到地面", "shield")
        end
    end),
})

SecAura:Slider({
    Title = "抬升高度",
    Desc = "碰撞箱离地多少格（还被摸到会自动再加高）",
    Value = { Min = 50, Max = 1200, Default = 300 },
    Step = 10,
    Callback = safe(function(v)
        if FH.FH_GOD_HEIGHT then FH.FH_GOD_HEIGHT(v) end
    end),
})


local eatCount = 160

SecQuick:Slider({
    Title = "吃到饱食度",
    Desc = "饱食度达到这个数值就自动停止进食",
    Value = { Min = 20, Max = 200, Default = 160 },
    Step = 5,
    Callback = safe(function(v)
        eatCount = math.floor(tonumber(v) or 160)
    end),
})

SecQuick:Button({
    Title = "绷带/治疗箱到面前",
    Desc = "把地图上的治疗物品搬到面前",
    Callback = safe(function()
        local n = FH.FH_BRING_HEALS and FH.FH_BRING_HEALS()
        if not n or n == 0 then
            toast("治疗物品", "地图上没有找到绷带或治疗箱", "triangle-alert")
        else
            toast("治疗物品", "已传送 " .. tostring(n) .. " 件到面前", "briefcase-medical")
        end
    end),
})

SecQuick:Button({
    Title = "食物全上篝火",
    Desc = "把地图上所有食物搬到篝火堆成一圈",
    Callback = safe(function()
        local n = FH.FH_FOOD_FIRE and FH.FH_FOOD_FIRE()
        if not n or n == 0 then
            toast("篝火聚食", "没有找到可搬的食物", "triangle-alert")
            return
        end
        toast("篝火聚食", "开始搬运 " .. tostring(n) .. " 份食物", "flame")
    end),
})

SecQuick:Button({
    Title = "自动进食",
    Desc = "吃到设定的饱食度就停，不会吃撑",
    Callback = safe(function()
        local r = FH.FH_EAT and FH.FH_EAT(eatCount)
        if r == 0 then
            toast("自动进食", "启动失败：找不到交互模块或角色", "triangle-alert")
        else
            toast("自动进食", "已开始，吃完自动回到原位", "apple")
        end
    end),
})

SecQuick:Button({
    Title = "寻找斧头",
    Desc = "扫描全图斧头，击杀持有者后拾取",
    Callback = safe(function()
        toast("寻找斧头", "开始扫描全图…", "search")
        task.spawn(function()
            local ok = FH.FH_AXE_RUN and FH.FH_AXE_RUN()
            if ok then
                toast("寻找斧头", "已拿到斧头", "check")
            else
                toast("寻找斧头", "没有找到可拾取的斧头", "triangle-alert")
            end
        end)
    end),
})

SecQuick:Button({
    Title = "斧头全部收拢",
    Desc = "把地图上所有斧头传送到面前",
    Callback = safe(function()
        local n = FH.FH_AXE_TP and FH.FH_AXE_TP()
        toast("斧头收拢", type(n) == "number" and ("正在传送 " .. n .. " 把") or "已开始", "move")
    end),
})

SecQuick:Button({
    Title = "清空空中物品",
    Desc = "清理悬空杂物，减少卡顿",
    Callback = safe(function()
        local n = FH.FH_CLEAR_AIR and FH.FH_CLEAR_AIR()
        toast("清空空中物品", type(n) == "number" and ("正在清理 " .. n .. " 件") or "已开始", "trash-2")
    end),
})

--// 地图解锁（以篝火为中心螺旋扩大）

local tgMap
tgMap = SecMap:Toggle({
    Title = "自动解锁全图",
    Desc = "从篝火上方起飞，圆形旋转且半径不断扩大，边飞边解锁地图",
    Value = false,
    Callback = safe(function(on)
        if on then
            local ok = FH.FH_MAP_START and FH.FH_MAP_START()
            if ok == false then
                toast("自动解锁全图", "启动失败：没有角色或找不到篝火", "triangle-alert")
                pcall(function() tgMap:Set(false) end)
                return
            end
            toast("自动解锁全图", "已开启 · 从篝火上方螺旋扩大", "map")
        else
            if FH.FH_MAP_STOP then FH.FH_MAP_STOP() end
            toast("自动解锁全图", "已关闭 · 回到原位", "map")
        end
    end),
})

SecMap:Slider({
    Title = "飞行高度",
    Desc = "在篝火上方的离地高度（格）",
    Value = { Min = 80, Max = 800, Default = 260 },
    Step = 10,
    Callback = safe(function(v)
        if FH.FH_MAP_CFG then FH.FH_MAP_CFG(v, nil) end
    end),
})

SecMap:Slider({
    Title = "最大半径",
    Desc = "螺旋扩大到多少格半径（全图约 1400 格）",
    Value = { Min = 300, Max = 1400, Default = 1350 },
    Step = 25,
    Callback = safe(function(v)
        if FH.FH_MAP_CFG then FH.FH_MAP_CFG(nil, v) end
    end),
})

SecMap:Button({
    Title = "立即解锁地图",
    Desc = "直接把本地地图范围拉满，不需要飞行",
    Callback = safe(function()
        if FH.FH_MAP_UNLOCK then FH.FH_MAP_UNLOCK() end
        toast("解锁地图", "地图已显示全图", "unlock")
    end),
})

local paraMap = TabAuto:Paragraph({
    Title = "解锁状态",
    Desc = "待机",
})

--// ---------- 开箱与救援 ----------

local tgOpen
tgOpen = SecBox:Toggle({
    Title = "自动开箱子",
    Desc = "传送到箱子旁开箱，自动装袋，关闭后自动回原地",
    Value = false,
    Callback = safe(function(on)
        if on then
            local ok = FH.FH_OPEN_START and FH.FH_OPEN_START()
            if ok == false then
                toast("自动开箱子", "启动失败：没有角色", "triangle-alert")
                pcall(function() tgOpen:Set(false) end)
                return
            end
            toast("自动开箱子", "已开启 · 正在找箱子", "package")
        else
            if FH.FH_OPEN_STOP then FH.FH_OPEN_STOP() end
            toast("自动开箱子", "已关闭 · 回到原地", "package")
        end
    end),
})

SecBox:Toggle({
    Title = "交互无等待",
    Desc = "把交互长按时间归零，直接触发",
    Value = true,
    Callback = safe(function(on)
        if FH.FH_OPEN_CFG then FH.FH_OPEN_CFG(on, nil) end
    end),
})

SecBox:Toggle({
    Title = "自动用袋子装",
    Desc = "开完箱自动使用背包里的袋子装战利品",
    Value = true,
    Callback = safe(function(on)
        if FH.FH_OPEN_CFG then FH.FH_OPEN_CFG(nil, on) end
    end),
})


local tgKid
tgKid = SecKid:Toggle({
    Title = "自动救小孩",
    Desc = "只救森林里的走失小孩，营地内/已被救的自动跳过",
    Value = false,
    Callback = safe(function(on)
        if on then
            local ok = FH.FH_KID_START and FH.FH_KID_START()
            if ok == false then
                toast("自动救小孩", "启动失败：没有角色", "triangle-alert")
                pcall(function() tgKid:Set(false) end)
                return
            end
            toast("自动救小孩", "已开启 · 正在找小孩", "heart")
        else
            if FH.FH_KID_STOP then FH.FH_KID_STOP() end
            toast("自动救小孩", "已关闭 · 回到原地", "heart")
        end
    end),
})

local paraBox = TabBox:Paragraph({
    Title = "运行状态",
    Desc = "待机",
})

--// ---------- 自动收集 ----------

local tgCoin
tgCoin = SecColl:Toggle({
    Title = "自动收集金币",
    Desc = "传送到金币旁，自动拾取",
    Value = false,
    Callback = safe(function(on)
        if FH.FH_COLL_CFG then FH.FH_COLL_CFG(on, nil) end
        toast("自动收集金币", on and "已开启" or "已关闭", "coins")
    end),
})

local tgFlower
tgFlower = SecColl:Toggle({
    Title = "自动收集花",
    Desc = "传送到花旁边，自动采集",
    Value = false,
    Callback = safe(function(on)
        if FH.FH_COLL_CFG then FH.FH_COLL_CFG(nil, on) end
        toast("自动收集花", on and "已开启" or "已关闭", "flower-2")
    end),
})

local tgGem
tgGem = SecColl:Toggle({
    Title = "自动收集钻石",
    Desc = "自动拾取地图上的宝石物品并搬到脚下",
    Value = false,
    Callback = safe(function(on)
        if FH.FH_COLL_CFG then FH.FH_COLL_CFG(nil, nil, on) end
        toast("自动收集钻石", on and "已开启" or "已关闭", "gem")
    end),
})

local paraColl = TabColl:Paragraph({
    Title = "收集状态",
    Desc = "待机",
})

--// ---------- 传送 ----------

SecTP:Button({
    Title = "传送到篝火",
    Desc = "瞬移到营地篝火旁",
    Callback = safe(function()
        local n = FH.FH_TP_CAMP and FH.FH_TP_CAMP()
        if n == 1 then
            toast("传送", "已到篝火旁", "flame")
        else
            toast("传送", "找不到篝火或角色", "triangle-alert")
        end
    end),
})

SecTP:Button({
    Title = "传送到粉碎机",
    Desc = "瞬移到碎料机投料口上方",
    Callback = safe(function()
        local n = FH.FH_TP_SCRAP and FH.FH_TP_SCRAP()
        if n == 1 then
            toast("传送", "已到粉碎机上方", "recycle")
        else
            toast("传送", "找不到粉碎机投料口", "triangle-alert")
        end
    end),
})

SecTP:Button({
    Title = "传送到未开启箱子",
    Desc = "瞬移到最近的还没开过的箱子旁",
    Callback = safe(function()
        local n = FH.FH_TP_CRATE and FH.FH_TP_CRATE()
        if n == 1 then
            toast("传送", "已到箱子旁", "package")
        else
            toast("传送", "附近没有箱子", "triangle-alert")
        end
    end),
})

--// ---------- 物品与种植 ----------

SecFoodFire:Button({
    Title = "一键食物上篝火",
    Desc = "把地图上全部食物搬到篝火堆成一圈",
    Callback = safe(function()
        local n = FH.FH_FOOD_FIRE and FH.FH_FOOD_FIRE()
        if not n or n == 0 then
            toast("篝火聚食", "没有找到可搬的食物", "triangle-alert")
            return
        end
        toast("篝火聚食", "开始搬运 " .. tostring(n) .. " 份食物", "flame")
    end),
})

SecFoodFire:Slider({
    Title = "食物堆半径",
    Desc = "圈越大食物越散开，圈小会叠得更高",
    Value = { Min = 3, Max = 24, Default = 9 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_FOOD_FIRE_CFG then FH.FH_FOOD_FIRE_CFG(v) end
    end),
})

SecFoodFire:Button({
    Title = "绷带/治疗箱到面前",
    Desc = "把地图上的绷带、医疗包、治疗箱搬到面前",
    Callback = safe(function()
        local n, nm = FH.FH_BRING_HEALS and FH.FH_BRING_HEALS()
        if not n or n == 0 then
            toast("治疗物品", "地图上没有找到绷带或治疗箱", "triangle-alert")
        else
            toast("治疗物品", "已传送 " .. tostring(n) .. " 件到面前", "briefcase-medical")
        end
    end),
})

local paraFoodFire = SecFoodFire:Paragraph({
    Title = "搬运状态",
    Desc = "待机",
})


local pickMap, pickValues = {}, {}
do
    local raw = ""
    pcall(function() raw = FH.FH_PICK_NAMES and FH.FH_PICK_NAMES() or "" end)
    for seg in string.gmatch(raw, "[^,]+") do
        local s = string.match(seg, "^%s*(.-)%s*$") or ""
        local cn, en = string.match(s, "^(.-)%((.-)%)$")
        if cn and en and cn ~= "" and en ~= "" then
            local label = cn .. " · " .. en
            if not pickMap[label] then
                pickMap[label] = en
                pickValues[#pickValues + 1] = label
            end
        end
    end
    if #pickValues == 0 then pickValues[1] = "（地图暂无物品）" end
end

SecPick:Dropdown({
    Title = "物品类型",
    Desc = "列表来自地图上现有的可交互物品",
    Values = pickValues,
    Value = pickValues[1],
    SearchBarEnabled = true,
    Callback = safe(function(v)
        local en = pickMap[v]
        if en and FH.FH_PICK_SET then FH.FH_PICK_SET(en) end
    end),
})

pcall(function()
    local en = pickMap[pickValues[1]]
    if en and FH.FH_PICK_SET then FH.FH_PICK_SET(en) end
end)

SecPick:Slider({
    Title = "传送数量",
    Desc = "0 = 传送全部同类物品",
    Value = { Min = 0, Max = 50, Default = 0 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_PICK_CFG then FH.FH_PICK_CFG(v) end
    end),
})

pcall(function() if FH.FH_PICK_CFG then FH.FH_PICK_CFG(0) end end)

SecPick:Button({
    Title = "传送到面前",
    Desc = "把选中的物品拉到自己身前",
    Callback = safe(function()
        local n = FH.FH_PICK_SEND and FH.FH_PICK_SEND("me")
        toast("物品传送", type(n) == "number" and ("正在传送 " .. n .. " 件") or "已开始", "move")
    end),
})

SecPick:Button({
    Title = "扔进篝火",
    Desc = "把选中的物品全部送到篝火上方",
    Callback = safe(function()
        local n = FH.FH_PICK_SEND and FH.FH_PICK_SEND("fire")
        toast("扔进篝火", type(n) == "number" and ("正在投喂 " .. n .. " 件") or "已开始", "flame")
    end),
})

SecPick:Button({
    Title = "送进粉碎机",
    Desc = "把选中的物品送到粉碎机投料口",
    Callback = safe(function()
        local n = FH.FH_PICK_SEND and FH.FH_PICK_SEND("shred")
        toast("送进粉碎机", type(n) == "number" and ("正在传送 " .. n .. " 件") or "已开始", "recycle")
    end),
})


SecPlant:Dropdown({
    Title = "种植形状",
    Desc = "圆形围绕篝火，方形逐行铺开",
    Values = { "圆形", "方形" },
    Value = "圆形",
    Callback = safe(function(v)
        if FH.FH_PLANT_CFG then FH.FH_PLANT_CFG(v == "方形" and "square" or "circle") end
    end),
})

SecPlant:Toggle({
    Title = "空心种植",
    Desc = "只种最外圈，中间留空（关闭则铺满）",
    Value = true,
    Callback = safe(function(on)
        if FH.FH_PLANT_HOLLOW then FH.FH_PLANT_HOLLOW(on, nil) end
    end),
})

SecPlant:Slider({
    Title = "空心层数",
    Desc = "最外圈种几层，1 = 单层（推荐），2 以上会加厚",
    Value = { Min = 1, Max = 3, Default = 1 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_PLANT_LAYERS then FH.FH_PLANT_LAYERS(v) end
        if FH.FH_PLANT_PREVIEW then task.spawn(function() FH.FH_PLANT_PREVIEW() end) end
    end),
})

SecPlant:Slider({
    Title = "种植半径",
    Desc = "最远种到离篝火多少格",
    Value = { Min = 10, Max = 100, Default = 40 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_PLANT_CFG then FH.FH_PLANT_CFG(nil, v) end
    end),
})

SecPlant:Slider({
    Title = "株距",
    Desc = "树苗之间的间隔（格），最小 2 格",
    Value = { Min = 2, Max = 20, Default = 8 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_PLANT_CFG then FH.FH_PLANT_CFG(nil, nil, v) end
    end),
})

SecPlant:Button({
    Title = "预览落点",
    Desc = "在地上标出可种植的位置（绿色可种）",
    Callback = safe(function()
        toast("预览落点", "正在扫描地面…", "eye")
        task.spawn(function()
            local n = FH.FH_PLANT_PREVIEW and FH.FH_PLANT_PREVIEW()
            toast("预览落点", type(n) == "number" and ("已标出 " .. n .. " 个落点") or "没有可用落点", "eye")
        end)
    end),
})

SecPlant:Toggle({
    Title = "需要落脚点",
    Desc = "开启后只种在草地/泥土上；关闭则只要有地面就种",
    Value = false,
    Callback = safe(function(on)
        if FH.FH_PLANT_GROUND then FH.FH_PLANT_GROUND(on) end
        toast("需要落脚点", on and "只种在草地与泥土" or "任何地面都能种", "footprints")
    end),
})

local tgPlant
tgPlant = SecPlant:Toggle({
    Title = "自动种植",
    Desc = "把全图树苗拿来按顺序种 · 没苗时原地等待刷新，有苗继续种",
    Value = false,
    Callback = safe(function(on)
        if on then
            local ok = FH.FH_PLANT and FH.FH_PLANT(true)
            if ok == false then
                toast("自动种植", "启动失败：没有树苗或没有可用落点", "triangle-alert")
                pcall(function() tgPlant:Set(false) end)
                return
            end
            toast("自动种植", "已开启 · 全图取苗，缺苗自动等待", "sprout")
        else
            if FH.FH_PLANT_STOP then FH.FH_PLANT_STOP() end
            toast("自动种植", "已关闭", "sprout")
        end
    end),
})

SecPlant:Toggle({
    Title = "超距传送兜底",
    Desc = "仅当静默种植被服务器拒收时，才瞬移到落点补种（默认关闭）",
    Value = false,
    Callback = safe(function(on)
        if FH.FH_PLANT_TELEPORT then FH.FH_PLANT_TELEPORT(on) end
        toast("超距传送", on and "已开启 · 远距失败会瞬移补种" or "已关闭 · 纯静默原地种植", "move")
    end),
})


SecFire:Button({
    Title = "堆篝火",
    Desc = "把所有可燃物堆到篝火上方 10 格",
    Callback = safe(function()
        local n = FH.FH_FIRE_STACK and FH.FH_FIRE_STACK(10)
        toast("堆篝火", type(n) == "number" and ("开始搬运 " .. n .. " 件") or "已开始", "flame")
    end),
})

SecFire:Dropdown({
    Title = "废料类型",
    Desc = "多选：只传送勾选的类别（可同时选废品和原木）",
    Values = { "废品", "原木" },
    Value = { "废品", "原木" },
    Multi = true,
    AllowNone = true,
    Callback = safe(function(sel)
        local j, l = false, false
        if type(sel) == "table" then
            for _, s in ipairs(sel) do
                if s == "废品" then j = true end
                if s == "原木" then l = true end
            end
        elseif sel == "废品" then
            j = true
        elseif sel == "原木" then
            l = true
        end
        if FH.FH_SCRAP_CATS then FH.FH_SCRAP_CATS(j, l) end
        toast("废料类型", string.format("废品 %s · 原木 %s", j and "✓" or "✗", l and "✓" or "✗"), "list")
    end),
})

SecFire:Button({
    Title = "废料传送",
    Desc = "把选中的废料/原木传到粉碎机上方",
    Callback = safe(function()
        local j, l = false, false
        if FH.FH_SCRAP_GET then j, l = FH.FH_SCRAP_GET() end
        if not j and not l then
            toast("废料传送", "未选择任何类别，请先在「废料类型」里勾选", "triangle-alert")
            return
        end
        local n = FH.FH_SCRAP_TP and FH.FH_SCRAP_TP()
        toast("废料传送", type(n) == "number" and ("正在传送 " .. n .. " 件") or "已开始", "truck")
    end),
})

SecFire:Button({
    Title = "废料分解",
    Desc = "抬起选中的废料/原木后松手，让它落进投料口",
    Callback = safe(function()
        local j, l = false, false
        if FH.FH_SCRAP_GET then j, l = FH.FH_SCRAP_GET() end
        if not j and not l then
            toast("废料分解", "未选择任何类别，请先在「废料类型」里勾选", "triangle-alert")
            return
        end
        local n = FH.FH_SCRAP_DROP and FH.FH_SCRAP_DROP()
        toast("废料分解", type(n) == "number" and ("正在投放 " .. n .. " 件") or "已开始", "package")
    end),
})

--// ---------- 分类一键传送 ----------

local catTargetName = "面前"
SecCat:Dropdown({
    Title = "传送落点",
    Desc = "分类传送的目标：面前 / 篝火上方（可燃物会被烧掉）/ 粉碎机投料口",
    Values = { "面前", "篝火上", "粉碎机上" },
    Value = "面前",
    Callback = safe(function(v)
        local map = { ["面前"] = "front", ["篝火上"] = "fire", ["粉碎机上"] = "shred" }
        local key = map[tostring(v)] or "front"
        catTargetName = tostring(v)
        if FH.FH_CAT_CFG then FH.FH_CAT_CFG(key) end
        toast("传送落点", "分类传送将送到：" .. catTargetName, "map-pin")
    end),
})

local CAT_BTN = {
    { key = "equip", title = "一键传送装备", desc = "护甲 / 头盔 / 靴子 / 手套等可穿戴装备" },
    { key = "log", title = "一键传送原木", desc = "原木 / 木头 / 木材 / 木板 / 树枝" },
    { key = "junk", title = "一键传送废品", desc = "带可粉碎标记的废品" },
    { key = "food", title = "一键传送食物", desc = "浆果 / 蘑菇 / 肉 / 鱼 / 蔬菜" },
    { key = "weapon", title = "一键传送武器", desc = "斧头 / 刀 / 矛 / 弓 / 枪等" },
    { key = "blueprint", title = "一键传送建筑蓝图", desc = "蓝图 / 图纸 / 配方 / 设计图" },
}

for _, b in ipairs(CAT_BTN) do
    SecCat:Button({
        Title = b.title,
        Desc = b.desc,
        Callback = safe(function()
            local n, why = FH.FH_CAT_SEND and FH.FH_CAT_SEND(b.key)
            if type(n) ~= "number" then
                toast(b.title, "内核未就绪", "triangle-alert")
            elseif n == -1 then
                toast(b.title, tostring(why or "找不到落点"), "triangle-alert")
            elseif n == 0 then
                toast(b.title, "地图上没有该类物品", "search-x")
            else
                toast(b.title, "正在传送 " .. n .. " 件到" .. catTargetName, b.icon)
            end
        end),
    })
end

--// ---------- 趣味整活（独立「趣味」标签页） ----------

local function funPlayerNames()
    local list = {}
    local lp = game.Players.LocalPlayer
    for _, p in ipairs(game.Players:GetPlayers()) do
        if p ~= lp then list[#list + 1] = p.Name end
    end
    table.sort(list)
    return list
end

local FUN_NAMES = funPlayerNames()

local ddFunTarget
ddFunTarget = SecFun:Dropdown({
    Title = "目标玩家",
    Desc = "队友列表：熊陷阱和狼都往这个人身上招呼",
    Values = FUN_NAMES,
    Value = FUN_NAMES[1],
    Callback = safe(function(v)
        if FH.FH_FUN_TARGET then FH.FH_FUN_TARGET(v) end
    end),
})

SecFun:Button({
    Title = "刷新队友列表",
    Desc = "有人中途加入后点一下这个",
    Callback = safe(function()
        local names = funPlayerNames()
        if #names == 0 then
            toast("趣味整活", "当前没有其他玩家", "users")
            return
        end
        pcall(function()
            if ddFunTarget then
                ddFunTarget.Values = names
                if ddFunTarget.Refresh then ddFunTarget:Refresh() end
            end
        end)
        if FH.FH_FUN_TARGET then FH.FH_FUN_TARGET(names[1]) end
        toast("趣味整活", "已刷新 · " .. #names .. " 个队友", "users")
    end),
})

SecFun:Button({
    Title = "熊陷阱 → 队友脚下",
    Desc = "把全图所有熊陷阱静默搬到目标玩家脚下（自己不移动）",
    Callback = safe(function()
        local n, why = FH.FH_FUN_TRAP_TP and FH.FH_FUN_TRAP_TP()
        if type(n) ~= "number" then
            toast("熊陷阱传送", tostring(why or "内核未就绪"), "triangle-alert")
        elseif n <= 0 then
            toast("熊陷阱传送", tostring(why or "全图没有熊陷阱"), "search-x")
        else
            toast("熊陷阱传送", "正在搬 " .. n .. " 个到队友脚下", "target")
        end
    end),
})

SecFun:Button({
    Title = "一键开启全部熊陷阱",
    Desc = "静默开启全图熊陷阱，不传送、不返回原地",
    Callback = safe(function()
        local n, why = FH.FH_FUN_TRAP_ARM and FH.FH_FUN_TRAP_ARM()
        if type(n) ~= "number" then
            toast("开启熊陷阱", tostring(why or "内核未就绪"), "triangle-alert")
        elseif n <= 0 then
            toast("开启熊陷阱", tostring(why or "全图没有熊陷阱"), "search-x")
        else
            toast("开启熊陷阱", "已静默开启 " .. n .. " 个", "power")
        end
    end),
})

SecFun:Slider({
    Title = "引狼数量",
    Desc = "一次把多少只狼搬到队友身边",
    Value = { Min = 1, Max = 20, Default = 8 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_FUN_CFG then FH.FH_FUN_CFG("wolfCount", v) end
    end),
})

SecFun:Slider({
    Title = "引狼时长",
    Desc = "把狼按在队友身边的秒数，时间越长越容易被咬",
    Value = { Min = 1, Max = 15, Default = 5 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_FUN_CFG then FH.FH_FUN_CFG("wolfLock", v) end
    end),
})

SecFun:Button({
    Title = "把狼带到队友身边",
    Desc = "把离队友最近的狼搬到他脚下并按住，让狼群围攻他",
    Callback = safe(function()
        local n, why = FH.FH_FUN_WOLF and FH.FH_FUN_WOLF()
        if type(n) ~= "number" then
            toast("引狼", tostring(why or "内核未就绪"), "triangle-alert")
        elseif n <= 0 then
            toast("引狼", tostring(why or "地图上没有狼"), "search-x")
        else
            toast("引狼", "正在把 " .. n .. " 只狼带到队友身边", "paw-print")
        end
    end),
})

local paraFun = SecFun:Paragraph({
    Title = "整活状态",
    Desc = "待机",
})

--// ---------- 玩家 ----------

local tgSpeed
tgSpeed = SecPlayer:Toggle({
    Title = "移速",
    Desc = "锁定走路速度，被攻击/状态变化也不会掉",
    Value = false,
    Callback = safe(function(on)
        local r = FH.FH_PLAYER_CFG and FH.FH_PLAYER_CFG("speed", on)
        if on and r == false then
            pcall(function() tgSpeed:Set(false) end)
            toast("移速", "开启失败：没有角色", "triangle-alert")
            return
        end
        toast("移速", on and "已开启 · 速度已锁定" or "已关闭", "gauge")
    end),
})

SecPlayer:Slider({
    Title = "移速数值",
    Desc = "16 ~ 400 格/秒，默认 50",
    Value = { Min = 16, Max = 400, Default = 50 },
    Step = 1,
    Callback = safe(function(v)
        if FH.FH_PLAYER_CFG then FH.FH_PLAYER_CFG("speed", nil, v) end
    end),
})

local tgJump
tgJump = SecPlayer:Toggle({
    Title = "跳跃高度",
    Desc = "锁定跳跃力度，跳得更高",
    Value = false,
    Callback = safe(function(on)
        local r = FH.FH_PLAYER_CFG and FH.FH_PLAYER_CFG("jump", on)
        if on and r == false then
            pcall(function() tgJump:Set(false) end)
            toast("跳跃高度", "开启失败：没有角色", "triangle-alert")
            return
        end
        toast("跳跃高度", on and "已开启" or "已关闭", "arrow-up")
    end),
})

SecPlayer:Slider({
    Title = "跳跃力度",
    Desc = "30 ~ 500，默认 100",
    Value = { Min = 30, Max = 500, Default = 100 },
    Step = 5,
    Callback = safe(function(v)
        if FH.FH_PLAYER_CFG then FH.FH_PLAYER_CFG("jump", nil, v) end
    end),
})

local tgFly
tgFly = SecPlayer:Toggle({
    Title = "飞行",
    Desc = "手机摇杆 / 键盘 WASD 都能飞 · 手机右侧 ↑↓ 按钮升降 · 电脑空格上升 Shift 下降",
    Value = false,
    Callback = safe(function(on)
        local r = FH.FH_PLAYER_CFG and FH.FH_PLAYER_CFG("fly", on)
        if on and r == false then
            pcall(function() tgFly:Set(false) end)
            toast("飞行", "开启失败：没有角色", "triangle-alert")
            return
        end
        toast("飞行", on and "已开启 · 摇杆即可移动" or "已关闭", "plane")
    end),
})

SecPlayer:Slider({
    Title = "飞行速度",
    Desc = "10 ~ 400，默认 80",
    Value = { Min = 10, Max = 400, Default = 80 },
    Step = 5,
    Callback = safe(function(v)
        if FH.FH_PLAYER_CFG then FH.FH_PLAYER_CFG("fly", nil, v) end
    end),
})

--// ---------- 运行状态 ----------
local paraState = TabInfo:Paragraph({
    Title = "内核状态",
    Desc = "读取中…",
})

local TOPKEYS = { "tree=", "kill=", "food=", "pick=", "plant=", "fire=", "scrap=", "god=", "axet=", "weapons=" }

local function prettyState(s)
    s = tostring(s or "")
    for _, k in ipairs(TOPKEYS) do
        s = s:gsub(" " .. k, "\n" .. k, 1)
    end
    return s
end

local alive = true


SecOps:Button({
    Title = "刷新统计",
    Desc = "统计可燃物 / 废料 / 斧头数量",
    Callback = safe(function()
        local txt = FH.FH_COUNT and FH.FH_COUNT() or "统计不可用"
        toast("当前统计", tostring(txt), "bar-chart-3")
    end),
})

SecOps:Button({
    Title = "全部停止",
    Desc = "关闭树光环、击杀光环、上帝模式与种植",
    Color = Color3.fromHex("#EF4F1D"),
    Callback = safe(function()
        if FH.FH_TREE_STOP then FH.FH_TREE_STOP() end
        if FH.FH_KILL_STOP then FH.FH_KILL_STOP() end
        if FH.FH_GOD_STOP then FH.FH_GOD_STOP() end
        if FH.FH_PLANT_STOP then FH.FH_PLANT_STOP() end
        if FH.FH_OPEN_STOP then FH.FH_OPEN_STOP() end
        if FH.FH_KID_STOP then FH.FH_KID_STOP() end
        if FH.FH_COLL_CFG then FH.FH_COLL_CFG(false, false, false) end
        pcall(function() tgTree:Set(false) end)
        pcall(function() tgKill:Set(false) end)
        pcall(function() tgGod:Set(false) end)
        pcall(function() tgPlant:Set(false) end)
        pcall(function() tgOpen:Set(false) end)
        pcall(function() tgKid:Set(false) end)
        pcall(function() tgCoin:Set(false) end)
        pcall(function() tgFlower:Set(false) end)
        pcall(function() tgGem:Set(false) end)
        toast("全部停止", "所有自动化已关闭", "octagon-x")
    end),
})

SecOps:Button({
    Title = "关闭界面",
    Desc = "退出界面并断开后台循环",
    Color = Color3.fromHex("#83889E"),
    Callback = safe(function()
        alive = false
        if FH.FOREST_HUB_CLEANUP then pcall(FH.FOREST_HUB_CLEANUP) end
        pcall(function() Window:Destroy() end)
    end),
})

TabInfo:Paragraph({
    Title = "使用提示",
    Desc = "· 树光环需要背包里有斧头，只会砍树\n· 击杀光环需要手里或背包里有武器\n· 种植需要地图上有可种植树苗，默认空心\n· 开箱/救小孩需要背包里有袋子\n· 上帝模式会把碰撞箱抬到高空\n· 救小孩会自动把小孩身边的狼甩远，不会再引狼回营地\n· 趣味页的熊陷阱/引狼都是对队友的恶搞功能，先在下拉框选中目标玩家\n· RightShift 可随时开关界面",
})

task.spawn(function()
    while alive do
        task.wait(1)
        if not alive then break end
        local ok, txt = pcall(function()
            return FH.FH_STATE and FH.FH_STATE() or "内核未就绪"
        end)
        if ok and txt then
            pcall(function() paraState:SetDesc(prettyState(txt)) end)
        end
        pcall(function()
            if paraBox and FH.FH_BOX_STATE then paraBox:SetDesc(FH.FH_BOX_STATE()) end
        end)
        pcall(function()
            if paraColl and FH.FH_COLL_STATE then paraColl:SetDesc(FH.FH_COLL_STATE()) end
        end)
        pcall(function()
            if paraFoodFire and FH.FH_FOODFIRE_STATE then paraFoodFire:SetDesc(FH.FH_FOODFIRE_STATE()) end
        end)
        pcall(function()
            if paraFun and FH.FH_FUN_STATE then
                local txt = FH.FH_FUN_STATE()
                local t, w = 0, 0
                if FH.FH_FUN_COUNT then t, w = FH.FH_FUN_COUNT() end
                paraFun:SetDesc(txt .. string.format("\n全图熊陷阱 %d 个 · 狼 %d 只", t, w))
            end
        end)
    end
end)

-- WindUI 会记忆上次的开关状态，这里立即归零，保证界面与内核一致
pcall(function() tgTree:Set(false) end)
pcall(function() tgKill:Set(false) end)
pcall(function() tgGod:Set(false) end)
pcall(function() tgPlant:Set(false) end)
pcall(function() tgOpen:Set(false) end)
pcall(function() tgKid:Set(false) end)
pcall(function() tgCoin:Set(false) end)
pcall(function() tgFlower:Set(false) end)
pcall(function() tgGem:Set(false) end)

-- 关闭窗口时一并清理内核
local coreCleanup = FH.FOREST_HUB_CLEANUP
FH.FOREST_HUB_CLEANUP = function()
    alive = false
    pcall(coreCleanup)
    pcall(function() Window:Destroy() end)
end

task.spawn(function()
    task.wait(1.2)
    toast("LA HUB · 森林99夜", "已加载 · RightShift 开关界面", "check")
end)
