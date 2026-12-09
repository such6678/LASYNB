local w1 = {
  lib = nil,
  win = nil,
}
local v1 = {
  plr = game:GetService("Players"),
  run = game:GetService("RunService"),
  rep = game:GetService("ReplicatedStorage"),
  cam = workspace.CurrentCamera,
  dr = Drawing,
  vec2 = Vector2.new,
  vec3 = Vector3.new,
  rgb = Color3.fromRGB,
  ud2 = UDim2.fromOffset,
  http = game.HttpGet,
  mods = nil,
}
local v2 = {
  autoAtk = false,
  fireRate = 0.13,
  aimPart = "Head",
  maxDist = 500,
  teamFilter = false,
  autoReload = true,
  esp = false,
  box = true,
  topRay = true,
  tracer = true,
  name = true,
  hp = true,
  dist = true,
  renderDist = 1200,
  textSize = 12,
  guard = true,
  tether = true,
}
local v3 = {
  char = nil,
  root = nil,
  target = nil,
  lastFire = 0,
  lastSwitch = 0,
  shots = 0,
  pool = {},
  atkConn = nil,
  espConn = nil,
  cheatRem = nil,
  reportRem = nil,
  hooked = false,
  rp = RaycastParams.new(),
  tether = nil,
  muzzle = nil,
}
local r6, r20, r21, r22, r23

local function r1()
  local ch = v1.plr.LocalPlayer.Character
  v3.char = ch
  v3.root = ch and ch:FindFirstChild("HumanoidRootPart") or nil
  if not ch then
    v3.target = nil
  end
end

v1.plr.LocalPlayer.CharacterAdded:Connect(function()
  task.wait(0.6)
  r1()
end)

local function r2()
  if not v1.mods then
    return nil
  end
  local ok, wc = pcall(require, v1.mods.Client.Game.WeaponClient)
  if not ok or not wc.LoadedWeapons then
    return nil
  end
  for _, g in pairs(wc.LoadedWeapons) do
    if g.Equipped and g.Settings and g.Settings.WeaponType == "Gun" then
      if g.Tool and g.Tool.Parent == v3.char then
        return g
      end
    end
  end
end

local function r3()
  local list = {}
  local chars = workspace:FindFirstChild("Characters")
  if not chars or not v3.root then
    return list
  end
  local gun = r2()
  if not gun then
    return list
  end
  local myPos = v3.root.Position
  local me = v1.plr.LocalPlayer
  for _, m in ipairs(chars:GetChildren()) do
    if m:IsA("Model") and m ~= v3.char and m.Parent then
      local hum = m:FindFirstChildOfClass("Humanoid")
      local head = m:FindFirstChild("Head")
      if r20(m, hum, head) then
        local plr = v1.plr:GetPlayerFromCharacter(m)
        local pass = true
        if v2.teamFilter and plr and plr.Team and me.Team then
          pass = plr.Team ~= me.Team
        end
        if pass then
          local d = (head.Position - myPos).Magnitude
          if d <= v2.maxDist and r6(m, head, gun) then
            list[#list + 1] = { m = m, h = head, hum = hum, d = d }
          end
        end
      end
    end
  end
  table.sort(list, function(a, b)
    return a.d < b.d
  end)
  return list
end

local function r4()
  local list = r3()
  if #list == 0 then
    return nil
  end
  local best = list[1]
  local cur = v3.target
  if cur and r20(cur.m, cur.m:FindFirstChildOfClass("Humanoid"), cur.h) then
    local head = cur.h
    local cd = (head.Position - v3.root.Position).Magnitude
    if cd <= v2.maxDist and r6(cur.m, head, r2()) then
      if best.d > cd * 0.65 then
        return cur
      end
      if os.clock() - v3.lastSwitch < 0.1 then
        return cur
      end
    end
  end
  v3.lastSwitch = os.clock()
  return best
end

local function r5(pos)
  local sp = v1.cam:WorldToViewportPoint(pos)
  if sp.Z <= 0 then
    return nil
  end
  return v1.vec2(sp.X, sp.Y)
end

r23 = function(from, to, target, rp)
  local dir = to - from
  if dir.Magnitude < 0.1 then
    return false
  end
  local hit = workspace:Raycast(from, dir, rp)
  if not hit then
    return false
  end
  local inst = hit.Instance
  if target and inst:IsDescendantOf(target) then
    return false
  end
  if not inst.CanQuery then
    return false
  end
  return true
end

r6 = function(m, part, gun)
  local rp = gun and gun.RayParams or v3.rp
  rp.FilterType = Enum.RaycastFilterType.Exclude
  rp.FilterDescendantsInstances = { v3.char, m }
  local muzzle = r21()
  if muzzle and r23(muzzle, part.Position, m, rp) then
    return false
  end
  return not r23(v3.root.Position, part.Position, m, rp)
end

r20 = function(m, hum, head)
  if not m or not m.Parent or not head then
    return false
  end
  if not hum or hum.Health <= 0 then
    return false
  end
  if m:GetAttribute("Safe") then
    return false
  end
  local st = hum:GetState()
  if st == Enum.HumanoidStateType.Dead or st == Enum.HumanoidStateType.Ragdoll then
    return false
  end
  if not m:FindFirstChild("HumanoidRootPart") then
    return false
  end
  return true
end

r21 = function()
  local gun = r2()
  local base = gun and gun:GetBase()
  local tip = base and base:FindFirstChild("Tip")
  v3.muzzle = tip and tip.WorldPosition or nil
  return v3.muzzle
end

r22 = function(show, head)
  if not v3.tether then
    v3.tether = v1.dr.new("Line")
    v3.tether.Thickness = 2
    v3.tether.Color = v1.rgb(255, 255, 255)
    v3.tether.Transparency = 0.15
  end
  local ln = v3.tether
  if not show or not head then
    ln.Visible = false
    return
  end
  local gun = r2()
  local base = gun and gun:GetBase()
  local tip = base and base:FindFirstChild("Tip")
  if not tip then
    ln.Visible = false
    return
  end
  local a = r5(tip.WorldPosition)
  local b = r5(head.Position)
  if not a or not b then
    ln.Visible = false
    return
  end
  ln.From = a
  ln.To = b
  ln.Visible = v2.tether
end

local function r8(gun, tgt)
  local now = os.clock()
  local gap = math.max(v2.fireRate, (gun.Settings.ShootTime or 0.12) * 0.9)
  if now - v3.lastFire < gap or gun.Reloading then
    return
  end
  if gun.CurrentAmmo <= 0 then
    if v2.autoReload then
      task.spawn(function()
        pcall(function()
          gun:Reload()
        end)
      end)
    end
    return
  end
  local part = tgt.m:FindFirstChild(v2.aimPart) or tgt.h
  if not part then
    return
  end
  if not r6(tgt.m, part, gun) then
    return
  end
  v3.lastFire = now
  local key = tick()
  local hit = {
    Instance = part,
    Position = part.Position,
    Material = Enum.Material.Sand,
    Distance = tgt.d,
    Normal = v1.vec3(0, 1, 0),
  }
  local ok = pcall(function()
    gun.Tool.FireWeapon:FireServer(key)
    gun.Tool.GunHit:FireServer(key, { hit })
  end)
  if not ok then
    return
  end
  v3.shots = v3.shots + 1
end

local function r9()
  if v3.atkConn then
    v3.atkConn:Disconnect()
    v3.atkConn = nil
  end
  if not v2.autoAtk then
    v3.target = nil
    r22(false)
    return
  end
  v3.atkConn = v1.run.RenderStepped:Connect(function()
    if not v2.autoAtk then
      return
    end
    if not v3.char or not v3.root then
      r1()
    end
    if not v3.root then
      return
    end
    local gun = r2()
    if not gun then
      return
    end
    local tgt = r4()
    if not tgt then
      v3.target = nil
      r22(false)
      return
    end
    local part = tgt.m:FindFirstChild(v2.aimPart) or tgt.h
    if not part or not r6(tgt.m, part, gun) then
      v3.target = nil
      r22(false)
      return
    end
    v3.target = tgt
    r22(true, tgt.h)
    r8(gun, tgt)
  end)
end

local function r10(m, dist, hum)
  local p = v3.pool[m]
  if not p then
    p = {
      lines = {},
      texts = {},
      ray = v1.dr.new("Line"),
      tracer = v1.dr.new("Line"),
      bar1 = v1.dr.new("Line"),
      bar2 = v1.dr.new("Line"),
    }
    for i = 1, 12 do
      p.lines[i] = v1.dr.new("Line")
    end
    for i = 1, 3 do
      p.texts[i] = v1.dr.new("Text")
    end
    p.ray.Thickness = 2
    p.tracer.Thickness = 1
    p.bar1.Thickness = 2
    p.bar2.Thickness = 2
    for _, t in ipairs(p.texts) do
      t.Size = v2.textSize
      t.Center = true
      t.Outline = true
      t.OutlineColor = v1.rgb(0, 0, 0)
      t.Font = 3
    end
    v3.pool[m] = p
  end
  local cf, size = m:GetBoundingBox()
  local hx, hy, hz = size.X * 0.5, size.Y * 0.5, size.Z * 0.5
  local corners = {
    cf * v1.vec3(-hx, -hy, -hz),
    cf * v1.vec3(hx, -hy, -hz),
    cf * v1.vec3(hx, -hy, hz),
    cf * v1.vec3(-hx, -hy, hz),
    cf * v1.vec3(-hx, hy, -hz),
    cf * v1.vec3(hx, hy, -hz),
    cf * v1.vec3(hx, hy, hz),
    cf * v1.vec3(-hx, hy, hz),
  }
  local pts = {}
  for i = 1, 8 do
    pts[i] = r5(corners[i])
  end
  local edges = {
    { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 1 },
    { 5, 6 }, { 6, 7 }, { 7, 8 }, { 8, 5 },
    { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 },
  }
  local t = math.clamp(dist / v2.renderDist, 0, 1)
  local col = v1.rgb(255, math.floor(60 + 160 * t), math.floor(60 - 20 * t))
  for i = 1, 12 do
    local ln = p.lines[i]
    local a, b = pts[edges[i][1]], pts[edges[i][2]]
    if v2.box and a and b then
      ln.From = a
      ln.To = b
      ln.Color = col
      ln.Visible = true
    else
      ln.Visible = false
    end
  end
  local topW = cf * v1.vec3(0, hy, 0)
  local topUp = cf * v1.vec3(0, hy + 4, 0)
  local pa, pb = r5(topW), r5(topUp)
  if v2.topRay and pa and pb then
    p.ray.From = pa
    p.ray.To = pb
    p.ray.Color = col
    p.ray.Visible = true
    local ba, bb = r5(topUp + v1.vec3(-0.7, 0, 0)), r5(topUp + v1.vec3(0.7, 0, 0))
    if ba and bb then
      p.bar1.From = ba
      p.bar1.To = bb
      p.bar1.Color = col
      p.bar1.Visible = true
      p.bar2.From = pa
      p.bar2.To = v1.vec2(pa.X + 6, pa.Y + 6)
      p.bar2.Color = col
      p.bar2.Visible = true
    else
      p.bar1.Visible = false
      p.bar2.Visible = false
    end
  else
    p.ray.Visible = false
    p.bar1.Visible = false
    p.bar2.Visible = false
  end
  if v2.tracer and v3.root and pa then
    local s = r5(v3.root.Position)
    if s then
      p.tracer.From = s
      p.tracer.To = pa
      p.tracer.Color = col
      p.tracer.Visible = true
    else
      p.tracer.Visible = false
    end
  else
    p.tracer.Visible = false
  end
  if not pa then
    for _, tx in ipairs(p.texts) do
      tx.Visible = false
    end
    return
  end
  local pct = hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 0
  p.texts[1].Text = m.Name
  p.texts[1].Position = v1.vec2(pa.X, pa.Y - 46)
  p.texts[1].Color = col
  p.texts[1].Visible = v2.name
  p.texts[2].Text = string.format("%d/%d", math.floor(hum.Health), math.floor(hum.MaxHealth))
  p.texts[2].Position = v1.vec2(pa.X, pa.Y - 32)
  p.texts[2].Color = v1.rgb(math.floor(255 * (1 - pct)), math.floor(255 * pct), 60)
  p.texts[2].Visible = v2.hp
  p.texts[3].Text = string.format("%dm", math.floor(dist))
  p.texts[3].Position = v1.vec2(pa.X, pa.Y - 18)
  p.texts[3].Color = col
  p.texts[3].Visible = v2.dist
end

local function r11(valid)
  for m, p in pairs(v3.pool) do
    if not valid[m] then
      for _, ln in ipairs(p.lines) do
        ln.Visible = false
      end
      p.ray.Visible = false
      p.tracer.Visible = false
      p.bar1.Visible = false
      p.bar2.Visible = false
      for _, tx in ipairs(p.texts) do
        tx.Visible = false
      end
    end
  end
end

local function r12()
  if v3.espConn then
    v3.espConn:Disconnect()
    v3.espConn = nil
  end
  if not v2.esp then
    r11({})
    return
  end
  v3.espConn = v1.run.RenderStepped:Connect(function()
    if not v2.esp then
      return
    end
    if not v3.char or not v3.root then
      r1()
    end
    if not v3.root then
      return
    end
    local chars = workspace:FindFirstChild("Characters")
    if not chars then
      return
    end
    local valid = {}
    for _, m in ipairs(chars:GetChildren()) do
      if m:IsA("Model") and m ~= v3.char and m.Parent then
        local hum = m:FindFirstChildOfClass("Humanoid")
        local root = m:FindFirstChild("HumanoidRootPart")
        if r20(m, hum, m:FindFirstChild("Head")) and root then
          local d = (root.Position - v3.root.Position).Magnitude
          if d <= v2.renderDist then
            valid[m] = true
            r10(m, d, hum)
          end
        end
      end
    end
    r11(valid)
  end)
end

local function r13()
  if v3.hooked or not v2.guard then
    return
  end
  local remotes = v1.rep:FindFirstChild("Remotes")
  local req = remotes and remotes:FindFirstChild("Requests")
  local cheat = req and req:FindFirstChild("PotentialCheat")
  local report = req and req:FindFirstChild("PlayerReport")
  v3.cheatRem = cheat
  v3.reportRem = report
  local block = {}
  if cheat then
    block[cheat] = true
  end
  if report then
    block[report] = true
  end
  local ok = pcall(function()
    local old
    old = hookmetamethod(game, "__namecall", function(self, ...)
      local method = getnamecallmethod()
      if (method == "FireServer" or method == "InvokeServer") and block[self] then
        return nil
      end
      return old(self, ...)
    end)
  end)
  v3.hooked = ok
end

local function r14()
  for _, p in pairs(v3.pool) do
    for _, ln in ipairs(p.lines) do
      pcall(function()
        ln:Remove()
      end)
    end
    for _, key in ipairs({ "ray", "tracer", "bar1", "bar2" }) do
      pcall(function()
        p[key]:Remove()
      end)
    end
    for _, tx in ipairs(p.texts) do
      pcall(function()
        tx:Remove()
      end)
    end
  end
  v3.pool = {}
end

local function r15()
  v2.autoAtk = false
  v2.esp = false
  r9()
  r12()
  r14()
  v3.target = nil
end

local function r17(win)
  local tab = win:Tab({ Title = "自动攻击", Icon = "crosshair" })
  local sec = tab:Section({ Title = "开火" })
  sec:Toggle({
    Title = "自动攻击",
    Desc = "自动锁定最近的敌人并开火",
    Value = false,
    Callback = function(s)
      v2.autoAtk = s
      r9()
    end,
  })
  sec:Slider({
    Title = "射速间隔",
    Step = 0.01,
    Value = { Min = 0.05, Max = 0.5, Default = 0.13 },
    Callback = function(v)
      v2.fireRate = v
    end,
  })
  sec:Dropdown({
    Title = "瞄准部位",
    Values = { "Head", "Torso", "UpperTorso", "HumanoidRootPart" },
    Value = "Head",
    Callback = function(v)
      v2.aimPart = v
    end,
  })
  sec:Slider({
    Title = "最大距离",
    Step = 10,
    Value = { Min = 100, Max = 1500, Default = 500 },
    Callback = function(v)
      v2.maxDist = v
    end,
  })
  local sec2 = tab:Section({ Title = "行为" })
  sec2:Toggle({
    Title = "队伍过滤",
    Desc = "只攻击不同队伍的玩家",
    Value = false,
    Callback = function(s)
      v2.teamFilter = s
    end,
  })
  sec2:Toggle({
    Title = "自动换弹",
    Value = true,
    Callback = function(s)
      v2.autoReload = s
    end,
  })
  sec2:Toggle({
    Title = "牵引线",
    Desc = "锁定目标时从枪口拉一道白线到目标头部",
    Value = true,
    Callback = function(s)
      v2.tether = s
      if not s then
        r22(false)
      end
    end,
  })
end

local function r18(win)
  local tab = win:Tab({ Title = "3D绘制", Icon = "scan" })
  local sec = tab:Section({ Title = "绘制" })
  sec:Toggle({
    Title = "3D描绘",
    Desc = "以三维方框描绘角色",
    Value = false,
    Callback = function(s)
      v2.esp = s
      r12()
    end,
  })
  sec:Toggle({
    Title = "顶部射线",
    Value = true,
    Callback = function(s)
      v2.topRay = s
    end,
  })
  sec:Toggle({
    Title = "射线连线",
    Desc = "从自身指向目标顶端的连线",
    Value = true,
    Callback = function(s)
      v2.tracer = s
    end,
  })
  sec:Toggle({
    Title = "方框",
    Value = true,
    Callback = function(s)
      v2.box = s
    end,
  })
  local sec2 = tab:Section({ Title = "信息" })
  sec2:Toggle({
    Title = "名称",
    Value = true,
    Callback = function(s)
      v2.name = s
    end,
  })
  sec2:Toggle({
    Title = "血量",
    Value = true,
    Callback = function(s)
      v2.hp = s
    end,
  })
  sec2:Toggle({
    Title = "距离",
    Value = true,
    Callback = function(s)
      v2.dist = s
    end,
  })
  sec2:Slider({
    Title = "渲染距离",
    Step = 50,
    Value = { Min = 200, Max = 3000, Default = 1200 },
    Callback = function(v)
      v2.renderDist = v
    end,
  })
  sec2:Slider({
    Title = "文字大小",
    Step = 1,
    Value = { Min = 10, Max = 20, Default = 12 },
    Callback = function(v)
      v2.textSize = v
      for _, p in pairs(v3.pool) do
        for _, tx in ipairs(p.texts) do
          tx.Size = v
        end
      end
    end,
  })
end

local function r19(win)
  local tab = win:Tab({ Title = "设置", Icon = "settings" })
  local sec = tab:Section({ Title = "防护" })
  sec:Toggle({
    Title = "反作弊拦截",
    Desc = "拦截本地上报的反作弊举报",
    Value = true,
    Callback = function(s)
      v2.guard = s
      if s then
        v3.hooked = false
        r13()
      end
    end,
  })
  local sec2 = tab:Section({ Title = "操作" })
  sec2:Button({
    Title = "清除绘制",
    Callback = function()
      r14()
    end,
  })
  sec2:Button({
    Title = "全部关闭",
    Callback = function()
      r15()
    end,
  })
  sec2:Button({
    Title = "刷新角色",
    Callback = function()
      r1()
    end,
  })
end

local function r16()
  local urls = {
    "https://github.com/Footagesus/WindUI/releases/download/1.6.66/main.lua",
    "https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua",
  }
  local lib
  for _, u in ipairs(urls) do
    if lib then
      break
    end
    local ok, res = pcall(function()
      local src = v1.http(game, u)
      local chunk = loadstring(src)
      if not chunk then
        return nil
      end
      pcall(setfenv, chunk, getfenv(1))
      return chunk()
    end)
    if ok and type(res) == "table" then
      lib = res
    end
  end
  if not lib then
    warn("[WindUI] 加载失败")
    return
  end
  w1.lib = lib
  local win = lib:CreateWindow({
    Title = "血液区域",
    Icon = "crosshair",
    Author = "AiCode",
    Folder = "BloodZone",
    Size = v1.ud2(470, 380),
    ToggleKey = Enum.KeyCode.RightShift,
    HideSearchBar = true,
    Transparent = true,
  })
  w1.win = win
  r17(win)
  r18(win)
  r19(win)
  lib:Notify({ Title = "已加载", Content = "自动攻击与3D绘制就绪", Duration = 4 })
end

v1.mods = v1.rep:FindFirstChild("Modules")
r1()
r13()
r16()
