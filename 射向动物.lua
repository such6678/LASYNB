local U = {
  pcall = pcall,
  wait = task.wait,
  clock = os.clock,
  spawn = task.spawn,
  fmt = string.format,
  floor = math.floor,
  min = math.min,
  max = math.max,
  vec3 = Vector3.new,
  zero = Vector3.zero,
  cf = CFrame.new,
  look = CFrame.lookAt,
  ud2 = UDim2.new,
  size = UDim2.new(0, 640, 0, 480),
  num = function(v, d)
    if type(v) ~= "number" then
      return d
    end
    return v
  end,
}

local S = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local PL = S.LocalPlayer
local RM = RS:WaitForChild("Remotes")
local SH = RS:WaitForChild("Shared")

local M = {
  reach = require(SH:WaitForChild("ScopeReach")),
  guns = require(SH:WaitForChild("GunShop")),
  afk = require(SH:WaitForChild("AfkStation")),
  crt = require(SH:WaitForChild("Creatures")),
}

local N = {
  shoot = RM:WaitForChild("HerdShoot"),
  refuse = RM:WaitForChild("HerdRefused"),
  kill = RM:WaitForChild("HerdKill"),
  spawn = RM:WaitForChild("HerdSpawn"),
  buy = RM:WaitForChild("GunShopBuy"),
  equip = RM:WaitForChild("GunShopEquip"),
  afkup = RM:WaitForChild("AfkUpgrade"),
  egg = RM:WaitForChild("EggAction"),
}

local C = {
  shootGap = 1.2,
  waitBase = 3.0,
  waitMax = 12,
  settle = 0.6,
  lockGap = 5.5,
  tick = 0.35,
  actGap = 3,
  petGap = 12,
  sellGap = 4,
  tol = 4,
}

local T = {
  onShoot = false,
  onGunBuy = false,
  onGunEquip = false,
  onDummy = false,
  onPet = false,
  onSell = false,
  sellMax = 1000000,
  minRank = 1,
  fired = {},
  herds = {},
  shots = 0,
  kills = 0,
  sold = 0,
  hold = false,
  holdCF = nil,
  holdPos = nil,
  lastAct = 0,
  lastPet = 0,
  lastSell = 0,
  nextShot = 0,
  cool = 0,
  msg = "待机",
  note = "-",
  busy = false,
  holdOff = false,
  started = false,
  alive = true,
  conns = {},
}

local RK = {}

local f = {}
local Wind = nil
local SBtn = nil

f.rank = function()
  for i, a in ipairs(M.crt.index()) do
    if a.name then
      RK[a.name] = i
    end
  end
end

f.ch = function()
  local c = PL.Character
  if not c then
    return nil
  end
  local h = c:FindFirstChildOfClass("Humanoid")
  local r = c:FindFirstChild("HumanoidRootPart")
  if not h or not r or h.Health <= 0 then
    return nil
  end
  return c, r, h
end

f.money = function()
  return U.num(PL:GetAttribute("Money"), 0)
end

f.line = function()
  local p = CS:GetTagged("ScopeZone")[1]
  if not p then
    return nil
  end
  local pos, dir = M.reach.lineOf(p)
  if not pos or not dir then
    return nil
  end
  return pos, dir
end

f.stand = function(pos, dir)
  local c, r, h = f.ch()
  if not c then
    return nil
  end
  local up = h.HipHeight + r.Size.Y / 2
  local base = pos + U.vec3(0, up, 0)
  local goal = U.cf(base)
  if dir then
    goal = U.look(base, base + dir)
  end
  c:PivotTo(goal)
  r.AssemblyLinearVelocity = U.zero
  return goal
end

f.onLine = function()
  local pos = f.line()
  local c, r = f.ch()
  if not pos or not c then
    return false
  end
  return (r.Position - pos).Magnitude <= C.tol
end

f.lock = function()
  local pos, dir = f.line()
  if not pos then
    return false
  end
  local goal = f.stand(pos, dir)
  if not goal then
    return false
  end
  T.hold = true
  T.holdCF = goal
  T.holdPos = goal.Position
  return true
end

f.keep = function()
  if not T.hold then
    return
  end
  local c, r = f.ch()
  if not c then
    return
  end
  if (r.Position - T.holdPos).Magnitude > C.tol then
    c:PivotTo(T.holdCF)
    r.AssemblyLinearVelocity = U.zero
  end
end

f.drop = function()
  T.hold = false
  T.holdCF = nil
  T.holdPos = nil
end

f.target = function()
  local hv = workspace:FindFirstChild("HerdView")
  if not hv then
    return nil
  end
  local now = U.clock()
  local best = nil
  local top = -1
  for _, m in ipairs(hv:GetChildren()) do
    local id = m:IsA("Model") and m:GetAttribute("HerdId")
    if id then
      local t = T.fired[id]
      if not t or now - t >= C.lockGap then
        local z = m:GetPivot().Position.Z
        if M.reach.canShoot(PL, z) then
          local rk = RK[m.Name] or 0
          if rk >= T.minRank and rk > top then
            top = rk
            best = { id = id, name = m.Name, rank = rk }
          end
        end
      end
    end
  end
  return best
end

f.clean = function()
  local now = U.clock()
  for id, t in pairs(T.fired) do
    if now - t > C.lockGap * 3 then
      T.fired[id] = nil
    end
  end
end

f.fire = function(t)
  T.fired[t.id] = U.clock()
  T.shots = T.shots + 1
  U.pcall(function()
    N.shoot:FireServer(t.id, false)
  end)
  T.note = U.fmt("开火 %s 等级%d", t.name, t.rank)
end

f.shootOnce = function()
  if PL:GetAttribute("AfkTraining") then
    T.msg = "训练中，暂停射击"
    return false
  end
  if U.clock() < T.nextShot then
    return false
  end
  if not f.onLine() then
    if not f.lock() then
      T.msg = "找不到射击线"
      return false
    end
    U.wait(0.5)
  end
  local t = f.target()
  if not t then
    T.msg = "等待动物进入射程"
    return false
  end
  if not T.onShoot then
    return false
  end
  f.fire(t)
  T.msg = "静默开火 " .. t.name
  T.nextShot = U.clock() + C.shootGap
  return true
end

f.topGun = function()
  local own = M.guns.owned(PL)
  local top = 0
  for _, g in ipairs(M.guns.Guns) do
    if own[g[1]] and g[1] > top then
      top = g[1]
    end
  end
  return top
end

f.equipGun = function()
  local top = f.topGun()
  if top <= 0 then
    return
  end
  if PL:GetAttribute("GunId") == top then
    T.msg = "枪械已最优 #" .. top
    return
  end
  U.pcall(function()
    N.equip:FireServer(top)
  end)
  T.note = "装备枪 #" .. top
  U.wait(0.8)
end

f.pad = function()
  local p = CS:GetTagged("GunShopPad")[1]
  if p then
    return p.Position
  end
  return nil
end

f.home = function()
  if T.holdCF then
    return T.holdCF
  end
  local pos, dir = f.line()
  if not pos then
    return nil
  end
  local c, r, h = f.ch()
  if not c then
    return nil
  end
  local up = h.HipHeight + r.Size.Y / 2
  local base = pos + U.vec3(0, up, 0)
  if dir then
    return U.look(base, base + dir)
  end
  return U.cf(base)
end

f.back = function(goal)
  if not goal or not PL.Character then
    return
  end
  PL.Character:PivotTo(goal)
  local r = PL.Character:FindFirstChild("HumanoidRootPart")
  if r then
    r.AssemblyLinearVelocity = U.zero
  end
end

f.buyGun = function()
  local own = M.guns.owned(PL)
  local cash = f.money()
  local pick = 0
  local cost = 0
  for _, g in ipairs(M.guns.Guns) do
    local id = g[1]
    local def = M.guns.ById[id]
    if not own[id] and id > pick and def then
      local price = M.guns.price(PL, def)
      if U.num(price, 0) > 0 and price <= cash then
        pick = id
        cost = price
      end
    end
  end
  if pick <= 0 then
    T.msg = "枪械：资金不足"
    return
  end
  local spot = f.pad()
  if not spot then
    T.msg = "找不到枪店"
    return
  end
  local home = f.home()
  f.stand(spot)
  U.wait(0.5)
  U.pcall(function()
    N.buy:FireServer(pick)
  end)
  T.note = U.fmt("买枪 #%d $%s", pick, cost)
  U.wait(1.6)
  f.equipGun()
  f.back(home)
end

f.station = function()
  local root = workspace:FindFirstChild("AfkStations")
  local m = root and root:FindFirstChild(tostring(PL.UserId))
  if m then
    return m:GetPivot().Position
  end
  return nil
end

f.dummy = function()
  local lv = M.afk.level(PL)
  if lv >= M.afk.top() then
    T.msg = "假人已满级"
    return
  end
  local nxt = M.afk.after(lv)
  local price = nxt and nxt.Price
  if type(price) ~= "number" then
    return
  end
  if f.money() < price then
    T.msg = U.fmt("假人需 $%s", price)
    return
  end
  local spot = f.station()
  if not spot then
    T.msg = "找不到训练位"
    return
  end
  local home = f.home()
  f.stand(spot)
  U.wait(0.6)
  U.pcall(function()
    N.afkup:FireServer()
  end)
  U.wait(1.5)
  if M.afk.level(PL) > lv then
    T.note = "假人升级 " .. tostring(nxt.Name)
  else
    T.msg = "假人升级失败"
  end
  f.back(home)
end

f.pet = function()
  U.pcall(function()
    N.egg:FireServer("EquipBest")
  end)
  T.note = "已装备最优动物"
end

f.pets = function()
  local raw = PL:GetAttribute("EquippedPets")
  if type(raw) ~= "string" or raw == "" then
    return {}
  end
  local out = {}
  for entry in string.gmatch(raw, "([^,]+)") do
    local id, animal, mut, size, cash = string.match(entry, "^(%d+)|([^|]*)|([^|]*)|([^|]*)|([%d%.]+)")
    if id then
      table.insert(out, {
        id = tonumber(id),
        animal = animal,
        mut = mut,
        size = tonumber(size) or 1,
        cash = tonumber(cash) or 0,
      })
    end
  end
  return out
end

f.sell = function()
  local list = f.pets()
  if #list == 0 then
    T.msg = "没有可出售动物"
    return
  end
  table.sort(list, function(a, b)
    if a.cash == b.cash then
      return a.id < b.id
    end
    return a.cash < b.cash
  end)
  local best = list[#list]
  local target = nil
  for _, e in ipairs(list) do
    if e.cash <= T.sellMax and e.id ~= best.id then
      target = e
      break
    end
  end
  if not target then
    T.msg = U.fmt("没有低于 $%s 的动物", T.sellMax)
    return
  end
  U.pcall(function()
    N.egg:FireServer("Sell", target.id)
  end)
  T.sold = T.sold + 1
  T.note = U.fmt("出售 %s $%s", target.animal, target.cash)
end

f.text = function()
  local total = 0
  local near = 0
  local hv = workspace:FindFirstChild("HerdView")
  if hv then
    for _, m in ipairs(hv:GetChildren()) do
      if m:IsA("Model") and m:GetAttribute("HerdId") then
        total = total + 1
        if M.reach.canShoot(PL, m:GetPivot().Position.Z) then
          near = near + 1
        end
      end
    end
  end
  return table.concat({
    U.fmt("动物 %d 只 | 射程内 %d 只", total, near),
    U.fmt("枪 #%s | 假人 Lv%d | 钱 $%s", tostring(U.num(PL:GetAttribute("GunId"), 0)), M.afk.level(PL), tostring(f.money())),
    U.fmt("开火 %d | 击杀 %d | 出售 %d", T.shots, T.kills, T.sold),
    U.fmt("自适应冷却 %.1f 秒", T.cool),
    "状态: " .. T.msg,
    "记录: " .. T.note,
  }, "\n")
end

f.show = function()
  if SBtn then
    U.pcall(function()
      SBtn:SetDesc(f.text())
    end)
  end
end

f.step = function()
  local now = U.clock()
  if T.onGunBuy and now - T.lastAct > C.actGap then
    T.lastAct = now
    T.holdOff = true
    f.buyGun()
    T.holdOff = false
  elseif T.onGunEquip and now - T.lastAct > C.actGap then
    T.lastAct = now
    f.equipGun()
  end
  if T.onDummy and now - T.lastAct > C.actGap then
    T.lastAct = now
    T.holdOff = true
    f.dummy()
    T.holdOff = false
  end
  if T.onPet and now - T.lastPet > C.petGap then
    T.lastPet = now
    f.pet()
  end
  if T.onSell and now - T.lastSell > C.sellGap then
    T.lastSell = now
    f.sell()
  end
  if T.onShoot and not T.holdOff then
    f.keep()
    f.shootOnce()
    f.clean()
  end
  f.show()
end

f.run = function()
  if T.started then
    return
  end
  T.started = true
  U.spawn(function()
    while T.alive do
      U.wait(C.tick)
      if not T.busy then
        T.busy = true
        U.pcall(f.step)
        T.busy = false
      end
    end
  end)
end

f.events = function()
  local c1 = N.kill.OnClientEvent:Connect(function()
    T.kills = T.kills + 1
    T.cool = U.max(C.waitBase, T.cool * 0.7)
    T.note = U.fmt("击杀累计 %d", T.kills)
  end)
  table.insert(T.conns, c1)
  local c2 = N.refuse.OnClientEvent:Connect(function(_, why)
    if why == "Wait" then
      T.cool = U.min(T.cool + 1.5, C.waitMax)
      T.nextShot = U.clock() + T.cool
      T.msg = U.fmt("冷却 %.1f 秒", T.cool)
    elseif why == "Line" then
      T.msg = "未在射击线"
      f.drop()
    elseif why == "Far" then
      T.nextShot = U.clock() + C.shootGap
      T.msg = "目标超出射程"
    elseif why == "Gone" then
      T.nextShot = U.clock() + C.shootGap
      T.msg = "目标已消失"
    else
      T.nextShot = U.clock() + C.shootGap
      T.msg = "被拒绝 " .. tostring(why)
    end
  end)
  table.insert(T.conns, c2)
  local c3 = PL.CharacterAdded:Connect(function()
    f.drop()
    T.fired = {}
  end)
  table.insert(T.conns, c3)
end

f.ui = function()
  local win = Wind:CreateWindow({
    Title = "Animal Sniper",
    Icon = "crosshair",
    Author = "AiCode",
    Folder = "AnimalSniper",
    Size = U.size,
    MinSize = Vector2.new(560, 380),
    MaxSize = Vector2.new(900, 620),
    ToggleKey = Enum.KeyCode.RightShift,
    Theme = "Dark",
    Resizable = true,
    SideBarWidth = 150,
  })
  local t1 = win:Tab({ Title = "射击", Icon = "crosshair" })
  local t2 = win:Tab({ Title = "升级", Icon = "trending-up" })
  local t3 = win:Tab({ Title = "状态", Icon = "activity" })
  local s1 = t1:Section({ Title = "自动攻击动物" })
  s1:Toggle({
    Title = "自动攻击（静默）",
    Desc = "静默：不开镜、不移动，动物进射程就直接开一枪",
    Type = "Checkbox",
    Value = false,
    Callback = function(on)
      T.onShoot = on
      if on then
        T.msg = "自动攻击已启动"
      else
        f.drop()
        T.msg = "已停止"
      end
    end,
  })
  s1:Slider({
    Title = "最低动物等级",
    Desc = "1 为全部，数值越大只打高等级",
    Step = 1,
    Value = { Min = 1, Max = 251, Default = 1 },
    Callback = function(v)
      local n = U.num(tonumber(v), 1)
      if n < 1 then
        n = 1
      end
      T.minRank = U.floor(n)
    end,
  })
  s1:Button({
    Title = "立即开一枪",
    Callback = function()
      U.spawn(function()
        U.pcall(f.shootOnce)
        f.show()
      end)
    end,
  })
  local s2 = t2:Section({ Title = "枪械" })
  s2:Toggle({
    Title = "自动升级枪械",
    Desc = "钱够才买下一把，买完自动装备",
    Type = "Checkbox",
    Value = false,
    Callback = function(on)
      T.onGunBuy = on
      T.msg = on and "枪械升级已启动" or "枪械升级已停止"
    end,
  })
  s2:Toggle({
    Title = "自动装备最好枪",
    Desc = "在已拥有的枪里取最高编号",
    Type = "Checkbox",
    Value = false,
    Callback = function(on)
      T.onGunEquip = on
      T.msg = on and "自动装备枪已启动" or "自动装备枪已停止"
    end,
  })
  local s3 = t2:Section({ Title = "假人与动物" })
  s3:Toggle({
    Title = "自动升级假人",
    Desc = "钱够才升，到顶自动停",
    Type = "Checkbox",
    Value = false,
    Callback = function(on)
      T.onDummy = on
      T.msg = on and "假人升级已启动" or "假人升级已停止"
    end,
  })
  s3:Toggle({
    Title = "自动装备最好动物",
    Desc = "调用游戏内置最优装备",
    Type = "Checkbox",
    Value = false,
    Callback = function(on)
      T.onPet = on
      if on then
        U.spawn(function()
          U.pcall(f.pet)
          f.show()
        end)
      end
    end,
  })
  local s5 = t2:Section({ Title = "自动出售" })
  s5:Toggle({
    Title = "自动出售低收入动物",
    Desc = "卖掉价值低于阀值的动物，从最低开始",
    Type = "Checkbox",
    Value = false,
    Callback = function(on)
      T.onSell = on
      T.msg = on and "自动出售已启动" or "自动出售已停止"
    end,
  })
  s5:Slider({
    Title = "出售阀值（万）",
    Desc = "价值低于此数的动物会被卖掉，默认 100 万",
    Step = 10,
    Value = { Min = 10, Max = 10000, Default = 100 },
    Callback = function(v)
      local n = U.num(tonumber(v), 100)
      if n < 10 then
        n = 10
      end
      T.sellMax = U.floor(n) * 10000
    end,
  })
  s5:Button({
    Title = "立即卖一只",
    Desc = "按当前阀值卖掉最低价值的一只",
    Callback = function()
      U.spawn(function()
        U.pcall(f.sell)
        f.show()
      end)
    end,
  })
  local s4 = t3:Section({ Title = "运行状态" })
  SBtn = s4:Button({
    Title = "刷新",
    Desc = "点击刷新数据",
    Callback = function()
      f.show()
    end,
  })
  f.show()
end

f.wipe = function()
  local old = getgenv().__AS_STATE
  if old then
    old.alive = false
    if old.conns then
      for _, c in ipairs(old.conns) do
        U.pcall(function()
          c:Disconnect()
        end)
      end
    end
  end
  local cg = game:GetService("CoreGui")
  for _, v in ipairs(cg:GetChildren()) do
    if v.Name == "WindUI" then
      U.pcall(function()
        v:Destroy()
      end)
    end
  end
  U.pcall(function()
    local hui = gethui()
    if hui then
      for _, v in ipairs(hui:GetChildren()) do
        if v.Name == "WindUI" then
          v:Destroy()
        end
      end
    end
  end)
end

f.start = function()
  f.wipe()
  T.alive = true
  T.conns = {}
  getgenv().__AS_STATE = T
  f.rank()
  f.events()
  local ok, res = U.pcall(function()
    local src = game:HttpGet("https://github.com/Footagesus/WindUI/releases/download/1.6.66/main.lua")
    local chunk = loadstring(src)
    pcall(setfenv, chunk, getfenv(1))
    return chunk()
  end)
  if not (ok and res) then
    warn("WindUI 加载失败: " .. tostring(res))
    return
  end
  Wind = res
  f.ui()
  f.run()
end

f.start()
