local r1, r2, r3, r4, r5, r6, r7, r8, r9, r10
local r11, r12, r13, r14, r15, r16, r17, r18, r19, r20
local r21, r22, r23, r24, r25, r26, r27, r28, r29, r30, r31
local r32, r33, r34, r35, r36, r37
local v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12
local v13, v14, v15, v16, v17, v18, v19, v20, v21, v22, v23
local v24, v25, v26, v27, v28, v29, v30, v31, v32, v33, v34

v1 = game:GetService("Players")
v2 = game:GetService("RunService")
v3 = game:GetService("TweenService")
v4 = game:GetService("UserInputService")
v5 = v1.LocalPlayer
assert(v5, "AURORA ESP requires a client LocalScript")
v6 = v5:WaitForChild("PlayerGui")
v7 = workspace.CurrentCamera
v8 = getgenv and getgenv() or {}

local oldCleanup = v8.AuroraESPCleanup
if type(oldCleanup) == "function" then
  pcall(oldCleanup)
end

v9 = {
  espEnabled = true, showEnemy = true, showTeam = false,
  box = true, health = true, nameText = true, distance = true, tracer = false,
  maxDist = 300, enemyColor = "red", teamColor = "green",
  teamFilter = true, theme = "White", snow = true, density = 1,
  snowSpeed = 1, scale = 1, motion = true, open = true, page = 1, alerts = true,
  aimEnabled = false, aimTeam = false, aimRange = 500, aimFov = 180,
  aimPredict = 5, aimSmooth = 3, aimPart = 1, aimWall = true, aimCircle = true,
  boxThick = 2, circleThick = 2,
}

v10 = {
  White = { ink = Color3.fromRGB(230, 230, 232), panel = Color3.fromRGB(248, 248, 250),
    card = Color3.fromRGB(245, 245, 247), white = Color3.fromRGB(27, 27, 30),
    muted = Color3.fromRGB(73, 73, 81), accent = Color3.fromRGB(33, 33, 36),
    border = Color3.fromRGB(255, 255, 255), icon = Color3.fromRGB(63, 63, 70),
    onAccent = Color3.fromRGB(255, 255, 255), off = Color3.fromRGB(193, 193, 199) },
  Black = { ink = Color3.fromRGB(17, 17, 19), panel = Color3.fromRGB(23, 23, 26),
    card = Color3.fromRGB(36, 36, 40), white = Color3.fromRGB(247, 247, 249),
    muted = Color3.fromRGB(200, 200, 208), accent = Color3.fromRGB(242, 242, 246),
    border = Color3.fromRGB(112, 112, 122), icon = Color3.fromRGB(218, 218, 225),
    onAccent = Color3.fromRGB(22, 22, 25), off = Color3.fromRGB(73, 73, 81) },
}

v11 = {}
for k, val in pairs(v10.White) do v11[k] = val end
v11.green = Color3.fromRGB(43, 159, 120)
v11.red = Color3.fromRGB(222, 86, 108)
v11.islandText = Color3.fromRGB(250, 250, 252)
v11.islandMuted = Color3.fromRGB(170, 174, 183)
v11.islandGreen = Color3.fromRGB(112, 233, 169)
v11.islandRed = Color3.fromRGB(255, 110, 130)

v12 = {}
v13 = { page = 1, open = true, motion = true, alerts = true, depth = true }
v14 = {}
v15 = {}
v16 = {}
v17 = {}
v18 = {}
v19 = {}
v20 = {}
v21 = {}
v22 = {}
v23 = { mode = "idle", deadline = 0, view = "idle", lastHit = -100, jelly = 0, vel = 0, width = 202, height = 42 }
v24 = Vector2.zero
v25 = { alive = true }
v26 = Random.new()
v27 = { W = 884, H = 620 }
v28 = { enemy = 0, team = 0, total = 0, joined = 0, left = 0 }
v30 = setmetatable({}, { __mode = "k" })
v34 = setmetatable({}, { __mode = "k" })
local aimLockCol = Color3.fromRGB(255, 90, 110)
local aimIdleCol = Color3.fromRGB(150, 165, 185)
v31 = { target = nil, switchTime = 0, lastPos = nil }
v32 = Drawing.new("Circle")
v32.Thickness = 1.5
v32.Filled = false
v32.Color = aimIdleCol
v32.Transparency = 0.55
v32.NumSides = 64
v32.Visible = false
v33 = {}
v29 = {
  red = Color3.fromRGB(222, 86, 108), orange = Color3.fromRGB(240, 160, 64),
  cyan = Color3.fromRGB(64, 196, 214), green = Color3.fromRGB(43, 159, 120),
  purple = Color3.fromRGB(168, 120, 222), white = Color3.fromRGB(240, 240, 244),
}
local ESP_TEAM_COL = Color3.fromRGB(60, 230, 130)
local ESP_ENEMY_COL = Color3.fromRGB(255, 70, 90)

local colorNames = { "红", "橙", "青", "绿", "紫", "白" }
local colorKeys = { "red", "orange", "cyan", "green", "purple", "white" }
local colorIndex = { red = 1, orange = 2, cyan = 3, green = 4, purple = 5, white = 6 }
local partNames = { "头部", "躯干", "脚" }
local predictNames = { "关闭", "轻度", "标准", "高度", "满预判" }
local predictValues = { 0, 0.25, 0.5, 0.8, 1 }
local smoothNames = { "硬锁", "极快", "快速", "平滑" }
local smoothValues = { 1, 0.55, 0.25, 0.1 }
local pageNames = { "ESP", "自瞄" }
local pageSubs = { "ENEMY / ALLY VISION", "AIM ASSIST / LOCK" }

r14 = function(node, property, key)
  v12[#v12 + 1] = { node = node, property = property, key = key }
  node[property] = v11[key]
  return node
end

r1 = function(class, props, parent)
  local o = Instance.new(class)
  for k, val in pairs(props) do o[k] = val end
  o.Parent = parent
  return o
end

r2 = function(signal, callback, bag)
  local conn = signal:Connect(callback)
  table.insert(bag or v14, conn)
  return conn
end

r3 = function(bag)
  for _, conn in ipairs(bag) do conn:Disconnect() end
  table.clear(bag)
end

r4 = function(obj, radius)
  r1("UICorner", { CornerRadius = UDim.new(0, radius) }, obj)
  return obj
end

r5 = function(parent, name, x, y, w, h, color, radius, alpha)
  local node = r1("Frame", {
    Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
    BackgroundColor3 = color or v11.card, BackgroundTransparency = alpha or 0, BorderSizePixel = 0,
  }, parent)
  if radius then r4(node, radius) end
  for _, key in ipairs({ "ink", "panel", "card", "white", "muted", "accent", "border", "icon" }) do
    if node.BackgroundColor3 == v11[key] then r14(node, "BackgroundColor3", key); break end
  end
  return node
end

r6 = function(parent, value, x, y, w, h, size, color, bold)
  local node = r1("TextLabel", {
    BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y),
    Size = UDim2.fromOffset(w, h), Text = value, TextSize = math.max(13, size),
    TextTransparency = 0, TextColor3 = color or v11.white,
    Font = bold and Enum.Font.GothamBold or Enum.Font.GothamSemibold,
    TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
  }, parent)
  for _, key in ipairs({ "white", "muted", "accent", "icon" }) do
    if node.TextColor3 == v11[key] then r14(node, "TextColor3", key); break end
  end
  return node
end

r7 = function(obj, alpha, color, thickness)
  return r1("UIStroke", {
    Color = color or v11.accent, Transparency = alpha or 0.85,
    Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
  }, obj)
end

r8 = function(obj, top, bottom, rotation)
  return r1("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = rotation or 90 }, obj)
end

r9 = function(obj, props, duration, easing)
  if not v25.alive then return end
  local bag = v15[obj] or {}
  for key in pairs(props) do if bag[key] then bag[key]:Cancel() end end
  v15[obj] = bag
  local anim = v3:Create(obj, TweenInfo.new(v9.motion and (duration or 0.35) or 0.01,
    easing or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
  for key in pairs(props) do bag[key] = anim end
  anim.Completed:Once(function()
    for key in pairs(props) do if bag[key] == anim then bag[key] = nil end end
    if next(bag) == nil and v15[obj] == bag then v15[obj] = nil end
  end)
  anim:Play()
  return anim
end

r10 = function(parent, value, x, y, w, h, light)
  local node = r4(r1("TextButton", {
    Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
    Text = value, TextSize = 16, TextColor3 = light and v11.onAccent or v11.white,
    Font = Enum.Font.GothamBold, BackgroundColor3 = light and v11.accent or v11.card,
    BackgroundTransparency = light and 0 or 0.32, BorderSizePixel = 0, AutoButtonColor = false,
  }, parent), 16)
  r14(node, "BackgroundColor3", light and "accent" or "card")
  r14(node, "TextColor3", light and "onAccent" or "white")
  local scale = r1("UIScale", { Scale = 1 }, node)
  local baseAlpha = light and 0 or 0.32
  r2(node.MouseEnter, function()
    if node.BackgroundTransparency < 1 then r9(node, { BackgroundTransparency = math.max(0, baseAlpha - 0.14) }, 0.18) end
  end)
  r2(node.MouseLeave, function()
    if node.BackgroundTransparency < 1 then r9(node, { BackgroundTransparency = baseAlpha }, 0.18) end
    r9(scale, { Scale = 1 }, 0.48, Enum.EasingStyle.Elastic)
  end)
  r2(node.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
      r9(scale, { Scale = 0.92 }, 0.12)
    end
  end)
  r2(node.InputEnded, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
      r9(scale, { Scale = 1 }, 0.58, Enum.EasingStyle.Elastic)
    end
  end)
  return node
end

r11 = function(parent, name, x, y, w, h)
  local node = r5(parent, name, x, y, w, h, v11.card, 23, 0.14)
  r8(node, Color3.new(1, 1, 1), Color3.fromRGB(219, 219, 224), 110)
  r7(node, 0.27, v11.border)
  local data = { node = node, x = x, y = y, page = parent, order = 1 }
  for _, entry in ipairs(v17) do if entry.page == parent then data.order = data.order + 1 end end
  v17[#v17 + 1] = data
  return node
end

r12 = function(parent, title, detail, y, getter, setter)
  local width = parent.Size.X.Offset
  r6(parent, title, 24, y, width - 116, 29, 18, v11.white, true)
  r6(parent, detail, 24, y + 33, width - 48, 30, 14, v11.muted)
  local hit = r10(parent, "", width - 82, y + 6, 58, 34)
  r4(hit, 24)
  local knob = r5(hit, "Thumb", 28, 4, 26, 26, Color3.new(1, 1, 1), 24)
  local function refresh()
    local on = getter()
    r9(hit, { BackgroundColor3 = on and v11.accent or v11.off }, 0.23)
    r9(knob, { Position = UDim2.fromOffset(on and 28 or 4, 4) }, 0.23)
  end
  r2(hit.Activated, function() setter(not getter()); refresh() end)
  v18[#v18 + 1] = refresh
  refresh()
end

r13 = function(parent, title, y, values, getter, setter)
  local available = parent.Size.X.Offset - 48
  r6(parent, title, 24, y, available, 28, 18, v11.white, true)
  local buttons = {}
  local function refresh()
    for i, node in ipairs(buttons) do
      r9(node, { BackgroundColor3 = getter() == i and v11.accent or v11.card,
        TextColor3 = getter() == i and v11.onAccent or v11.muted }, 0.25)
    end
  end
  for i, val in ipairs(values) do
    local width = (available - (#values - 1) * 8) / #values
    buttons[i] = r10(parent, val, 24 + (i - 1) * (width + 8), y + 42, width, 40)
    buttons[i].TextSize = 14
    r2(buttons[i].Activated, function() setter(i); refresh() end)
  end
  v18[#v18 + 1] = refresh
  refresh()
end

r32 = function(parent, title, detail, y, min, max, step, getter, setter, fmt)
  local available = parent.Size.X.Offset - 48
  r6(parent, title, 24, y, available - 80, 28, 18, v11.white, true)
  local valueText = r6(parent, "", available - 56, y, 80, 28, 17, v11.accent, true)
  valueText.TextXAlignment = Enum.TextXAlignment.Right
  r6(parent, detail, 24, y + 30, available, 30, 14, v11.muted)
  local trackY = y + 58
  local track = r5(parent, "Track", 24, trackY, available, 8, v11.off, 4)
  local fill = r5(track, "Fill", 0, 0, 0, 8, v11.accent, 4)
  local knob = r5(track, "Knob", 0, -5, 18, 18, Color3.new(1, 1, 1), 9)
  local range = max - min
  local function apply(value)
    local clamped = math.clamp(value, min, max)
    local snapped = math.floor(clamped / step + 0.5) * step
    setter(snapped)
    local ratio = range > 0 and (snapped - min) / range or 0
    fill.Size = UDim2.fromOffset(available * ratio, 8)
    knob.Position = UDim2.fromOffset(available * ratio - 9, -5)
    valueText.Text = fmt and fmt(snapped) or tostring(math.floor(snapped))
  end
  local function fromX(screenX)
    local ax = track.AbsolutePosition.X
    local aw = math.max(track.AbsoluteSize.X, 1)
    apply(min + (screenX - ax) / aw * range)
  end
  local active = false
  local function begin(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
      active = true
      fromX(input.Position.X)
    end
  end
  local bag = {}
  r2(track.InputBegan, begin, bag)
  local hit = r1("TextButton", {
    Name = "SliderHit", Position = UDim2.new(0, 12, 0, trackY - 12),
    Size = UDim2.fromOffset(available + 24, 32), BackgroundTransparency = 1, Text = "",
    AutoButtonColor = false, ZIndex = 3,
  }, parent)
  r2(hit.InputBegan, begin, bag)
  r2(v4.InputChanged, function(input)
    if not active then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
      fromX(input.Position.X)
    end
  end, bag)
  r2(v4.InputEnded, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
      active = false
    end
  end, bag)
  local function refresh()
    apply(getter())
  end
  v18[#v18 + 1] = refresh
  v33[#v33 + 1] = bag
  refresh()
end

r21 = function(plr)
  local d = v22[plr]
  if d then return d end
  d = {
    box = Drawing.new("Square"), hpb = Drawing.new("Square"), hpf = Drawing.new("Square"),
    nameText = Drawing.new("Text"), distText = Drawing.new("Text"), hpText = Drawing.new("Text"),
    tracer = Drawing.new("Line"),
  }
  d.box.Thickness = 2
  d.box.Filled = false
  d.hpb.Filled = true
  d.hpf.Filled = true
  d.nameText.Size = 13
  d.nameText.Center = true
  d.nameText.Outline = true
  d.distText.Size = 12
  d.distText.Center = true
  d.distText.Outline = true
  d.hpText.Size = 12
  d.hpText.Center = true
  d.hpText.Outline = true
  d.tracer.Thickness = 1
  for _, obj in pairs(d) do obj.Visible = false end
  v22[plr] = d
  return d
end

r22 = function(d)
  if not d then return end
  for _, obj in pairs(d) do obj.Visible = false end
end

r26 = function()
  for _, d in pairs(v22) do
    for _, obj in pairs(d) do pcall(function() obj:Remove() end) end
  end
  table.clear(v22)
end

r37 = function(ch, root, partIndex)
  local name = partIndex == 1 and "Head" or partIndex == 2 and "UpperTorso" or "LeftFoot"
  local part = ch:FindFirstChild(name)
  if not part and partIndex == 2 then part = ch:FindFirstChild("Torso") end
  if not part and partIndex == 3 then part = ch:FindFirstChild("Left Leg") or ch:FindFirstChild("LeftLowerLeg") end
  if part and part:IsA("BasePart") then return part.Position end
  local dy = partIndex == 1 and 1.47 or partIndex == 2 and 0 or -2.01
  return root.Position + Vector3.new(0, dy, 0)
end

r33 = function(origin, dest, targetChar)
  if not v9.aimWall then return true end
  local delta = dest - origin
  local dist = delta.Magnitude
  if dist < 0.05 then return true end
  local params = RaycastParams.new()
  params.FilterType = Enum.RaycastFilterType.Exclude
  params.FilterDescendantsInstances = { v5.Character }
  params.IgnoreWater = true
  local result = workspace:Raycast(origin, delta, params)
  if not result then return true end
  local hit = result.Instance
  if not hit then return true end
  if hit:IsDescendantOf(targetChar) then return true end
  if hit.CanCollide == false then return true end
  return false
end

r34 = function(myParent, partIndex)
  local cam = v7
  if not cam then return nil end
  local origin = cam.CFrame.Position
  local viewport = cam.ViewportSize
  local center = Vector2.new(viewport.X / 2, viewport.Y / 2)
  local fov = v9.aimFov
  local range = v9.aimRange or 500
  local best, bestScore = nil, math.huge
  for _, plr in ipairs(v1:GetPlayers()) do
    local friendly, ch, hum, root = r24(plr, myParent)
    if friendly ~= nil then
      if (not friendly) or v9.aimTeam then
        if hum.Health > 0 then
          local dist = (origin - root.Position).Magnitude
          if dist <= range then
            local aimPos = r37(ch, root, partIndex)
            local lead = predictValues[v9.aimPredict] or 0
            if lead > 0 then
              local vel = v34[plr] or root.Velocity
              local travel = math.clamp(dist / 300, 0, 0.8)
              aimPos = aimPos + vel * travel * lead
            end
            local sp, on = cam:WorldToViewportPoint(aimPos)
            if on and sp.Z > 0 then
              local offset = Vector2.new(sp.X, sp.Y) - center
              local screenDist = offset.Magnitude
              if screenDist <= fov then
                if r33(origin, aimPos, ch) then
                  local score = screenDist + dist * 0.04
                  if score < bestScore then
                    bestScore = score
                    best = { plr = plr, ch = ch, root = root, pos = aimPos, dist = dist }
                  end
                end
              end
            end
          end
        end
      end
    end
  end
  return best
end

r24 = function(plr, myParent)
  if plr == v5 then return nil end
  local ch = plr.Character
  if not ch or ch.Parent == nil then return nil end
  local hum = ch:FindFirstChildOfClass("Humanoid")
  if not hum or hum.Health <= 0 then return nil end
  local root = ch:FindFirstChild("HumanoidRootPart")
  if not root then return nil end
  local friendly = false
  if myParent ~= nil and ch.Parent == myParent then
    friendly = true
  end
  if v9.teamFilter and not friendly then
    local parentName = ch.Parent.Name
    if parentName == "bodies" or parentName == "debris" then return nil end
  end
  return friendly, ch, hum, root
end

r25 = function(key)
  local k = colorKeys[key] or "red"
  return v29[k]
end

r35 = function(dt)
  local cam = v7
  if not cam then return end
  local viewport = cam.ViewportSize
  local center = Vector2.new(viewport.X / 2, viewport.Y / 2)
  if v9.aimCircle and v9.aimEnabled then
    v32.Visible = true
    v32.Position = center
    v32.Radius = v9.aimFov
    v32.Thickness = v9.circleThick
    v32.Color = v31.target and aimLockCol or aimIdleCol
  else
    v32.Visible = false
  end
  if not v9.aimEnabled then
    v31.target = nil
    v31.smoothPos = nil
    return
  end
  local myChar = v5.Character
  local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
  if not myHum or myHum.Health <= 0 then
    v31.target = nil
    v31.smoothPos = nil
    return
  end
  v31.scanAcc = (v31.scanAcc or 0) + dt
  if v31.scanAcc >= 0.05 then
    v31.scanAcc = 0
    local found = r34(myChar.Parent, v9.aimPart)
    local now = os.clock()
    if found then
      local changed = not v31.target or v31.target.plr ~= found.plr
      if changed and now - (v31.switchTime or 0) >= 0.1 then
        v31.target = found
        v31.switchTime = now
        v31.smoothPos = nil
      elseif not changed then
        v31.target.pos = found.pos
        v31.target.root = found.root
      end
    else
      v31.target = nil
      v31.smoothPos = nil
    end
  end
  local target = v31.target
  if not target or not target.root or not target.root.Parent then return end
  local origin = cam.CFrame.Position
  local basePos = target.ch and r37(target.ch, target.root, v9.aimPart) or target.root.Position
  local bsp = cam:WorldToViewportPoint(basePos)
  local dist = (origin - target.root.Position).Magnitude
  local boff = Vector2.new(bsp.X, bsp.Y) - center
  if bsp.Z <= 0 or boff.Magnitude > v9.aimFov or dist > (v9.aimRange or 500) then
    v31.target = nil
    v31.smoothPos = nil
    return
  end
  local aimPos = basePos
  local lead = predictValues[v9.aimPredict] or 0
  if lead > 0 then
    local rawVel = target.root.Velocity
    local sv = v34[target.plr]
    sv = sv and (sv + (rawVel - sv) * 0.25) or rawVel
    v34[target.plr] = sv
    local travel = math.clamp(dist / 300, 0, 0.8)
    aimPos = aimPos + sv * travel * lead
  end
  local sp = v31.smoothPos
  sp = sp and (sp + (aimPos - sp) * 0.5) or aimPos
  v31.smoothPos = sp
  local look = CFrame.lookAt(origin, sp)
  local smooth = smoothValues[v9.aimSmooth] or 0.25
  if smooth >= 0.99 then
    cam.CFrame = look
  else
    local k = 1 - math.exp(-dt * (1 / math.max(smooth, 0.016)) * 4)
    cam.CFrame = cam.CFrame:Lerp(look, math.clamp(k, 0, 1))
  end
  v32.Color = aimLockCol
end

r23 = function()
  v7 = workspace.CurrentCamera
  if not v7 then return end
  local myChar = v5.Character
  local myParent = myChar and myChar.Parent or nil
  local vp = v7.ViewportSize
  local center = Vector2.new(vp.X / 2, vp.Y / 2)
  local maxDist = v9.maxDist
  local counts = { enemy = 0, team = 0 }
  local seen = {}

  for _, plr in ipairs(v1:GetPlayers()) do
    local friendly, ch, hum, root = r24(plr, myParent)
    if friendly ~= nil then
      local allowed = friendly and v9.showTeam or (not friendly and v9.showEnemy)
      if allowed then
        local dist = (v7.CFrame.Position - root.Position).Magnitude
        if dist <= maxDist then
          local headPos = root.Position + Vector3.new(0, 2.3, 0)
          local footPos = root.Position - Vector3.new(0, 3.4, 0)
          local sp = v7:WorldToViewportPoint(headPos)
          local fp = v7:WorldToViewportPoint(footPos)
          if sp.Z > 0 then
            local d = r21(plr)
            seen[plr] = true
            if friendly then counts.team = counts.team + 1 else counts.enemy = counts.enemy + 1 end
            local col = friendly and ESP_TEAM_COL or ESP_ENEMY_COL
            local height = math.max(10, math.abs(fp.Y - sp.Y))
            local width = math.max(7, height * 0.46)
            local x = sp.X - width / 2
            local topY = sp.Y
            local bottomY = topY + height
            local centerX = sp.X

            if v9.box then
              d.box.Visible = true
              d.box.Position = Vector2.new(x, topY)
              d.box.Size = Vector2.new(width, height)
              d.box.Color = col
              d.box.Transparency = 0.25
              d.box.Thickness = v9.boxThick
            else d.box.Visible = false end

            if v9.health then
              local ratio = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
              local barW = math.max(8, width)
              d.hpb.Visible = true
              d.hpb.Position = Vector2.new(x, topY - 9)
              d.hpb.Size = Vector2.new(barW, 4)
              d.hpb.Color = col
              d.hpb.Transparency = 0.55
              d.hpf.Visible = true
              d.hpf.Position = Vector2.new(x, topY - 9)
              d.hpf.Size = Vector2.new(barW * ratio, 4)
              d.hpf.Color = col
              d.hpf.Transparency = 0.15
              d.hpText.Visible = true
              local hpNow = math.floor(hum.Health + 0.5)
              local hpMax = math.floor(hum.MaxHealth + 0.5)
              local hpKey = hpNow * 10000 + hpMax
              if v30[plr] ~= hpKey then
                d.hpText.Text = hpNow .. "/" .. hpMax
                v30[plr] = hpKey
              end
              d.hpText.Position = Vector2.new(x + barW + 6, topY - 11)
              d.hpText.Color = col
              d.hpText.Transparency = 0.1
            else
              d.hpb.Visible = false
              d.hpf.Visible = false
              d.hpText.Visible = false
            end

            if v9.nameText then
              d.nameText.Visible = true
              d.nameText.Text = plr.Name .. (friendly and "  [友]" or "  [敌]")
              d.nameText.Position = Vector2.new(centerX, topY - 30)
              d.nameText.Color = col
              d.nameText.Transparency = 0.05
            else d.nameText.Visible = false end

            if v9.distance then
              d.distText.Visible = true
              d.distText.Text = tostring(math.floor(dist + 0.5)) .. "m"
              d.distText.Position = Vector2.new(centerX, bottomY + 4)
              d.distText.Color = col
              d.distText.Transparency = 0.25
            else d.distText.Visible = false end

            if v9.tracer then
              d.tracer.Visible = true
              d.tracer.From = center
              d.tracer.To = Vector2.new(centerX, topY + height / 2)
              d.tracer.Color = col
              d.tracer.Transparency = 0.72
            else d.tracer.Visible = false end
          else
            local d = v22[plr]
            if d then r22(d) end
          end
        else
          local d = v22[plr]
          if d then r22(d) end
        end
      else
        local d = v22[plr]
        if d then r22(d) end
      end
    else
      local d = v22[plr]
      if d then r22(d) end
    end
  end

  for plr, d in pairs(v22) do
    if not seen[plr] then r22(d) end
  end

  v28.enemy = counts.enemy
  v28.team = counts.team
  v28.total = counts.enemy + counts.team
end

r19 = function(title, detail, tone)
  if not v25.alive or not v13.alerts then return end
  local now = os.clock()
  local join = tone == "green"
  if v23.mode == "alert" and now - v23.lastHit < 1.2 and v23.title == title then
    v23.damage = (v23.damage or 0) + 1
  else
    v23.damage = 1
  end
  v23.lastHit = now
  v23.mode = "alert"
  v23.title = title
  v23.duration = 3.6
  v23.deadline = now + v23.duration
  v23.started = now
  local color = join and v11.islandGreen or v11.islandRed
  local name = detail:gsub("%s*(已进入服务器|已离开服务器)%s*$", "")
  v21.alertTitle.Text = title
  v21.alertDetail.Text = name
  v21.alertValue.Text = v23.damage > 1 and ("×" .. v23.damage) or (join and "↓" or "↑")
  v21.alertValue.TextColor3 = color
  v21.alertValue.TextSize = v23.damage > 1 and 20 or 26
  v21.alertBadge.BackgroundColor3 = color
  v21.alertIcon.TextColor3 = join and Color3.new(0.06, 0.09, 0.07) or Color3.new(0.12, 0.05, 0.06)
  v21.alertIcon.Text = join and "↓" or "↑"
  v21.alertFooter.Text = join and "PLAYER JOINED" or "PLAYER LEFT"
  v21.islandTrail.BackgroundColor3 = color
  v21.alertValue.Position = UDim2.fromOffset(239, 8)
  r9(v21.alertValue, { Position = UDim2.fromOffset(239, 14) }, 0.5, Enum.EasingStyle.Back)
  r20()
end

r20 = function()
  local now = os.clock()
  local view = v23.deadline > now and "alert" or "idle"
  if view == "alert" and v23.view == "alert" then
    local elapsed = now - (v23.started or now)
    local ratio = math.clamp(1 - elapsed / math.max(v23.duration or 3.6, 0.1), 0, 1)
    v21.islandFill.Size = UDim2.fromScale(ratio, 1)
  end
  if view == v23.view then return end
  v23.view = view
  r9(v21.islandWidth, { Value = view == "alert" and 344 or 202 }, 0.55, Enum.EasingStyle.Quint)
  r9(v21.islandHeight, { Value = view == "alert" and 104 or 42 }, 0.55, Enum.EasingStyle.Quint)
  r9(v21.alert, { GroupTransparency = view == "alert" and 0 or 1 }, 0.22)
  r9(v21.idle, { GroupTransparency = view == "idle" and 0 or 1 }, 0.18)
end

r36 = function()
  if v21.cardsFitted then return end
  v21.cardsFitted = true
  for _, page in ipairs(v19) do
    local cards = {}
    for _, c in ipairs(page:GetChildren()) do
      if c:IsA("GuiObject") then cards[#cards + 1] = c end
    end
    table.sort(cards, function(a, b) return a.Position.Y.Offset < b.Position.Y.Offset end)
    local cursor = 0
    for _, card in ipairs(cards) do
      local inner = 0
      for _, c in ipairs(card:GetChildren()) do
        if c:IsA("GuiObject") then
          local b = c.Position.Y.Offset + c.Size.Y.Offset
          if b > inner then inner = b end
        end
      end
      local need = math.max(inner + 16, 40)
      card.Size = UDim2.fromOffset(card.Size.X.Offset, need)
      card.Position = UDim2.fromOffset(card.Position.X.Offset, cursor)
      cursor = cursor + need + 12
    end
  end
end

r16 = function(index)
  if not v25.alive or index < 1 or index > #v19 then return end
  r36()
  if v13.page == index and v21.pageInitialized then return end
  local direction = index >= v13.page and 1 or -1
  v13.page = index
  v21.pageInitialized = true
  v21.pageTitle.Text = pageNames[index]
  v21.pageSubtitle.Text = pageSubs[index]
  r9(v21.navMarker, { Position = UDim2.fromOffset(12, 59 + (index - 1) * 57) }, 0.36)
  for i, item in ipairs(v20) do
    r9(item.node, { TextColor3 = i == index and v11.accent or v11.muted }, 0.24)
  end
  for i, page in ipairs(v19) do
    for _, child in ipairs(page:GetDescendants()) do
      if child:IsA("GuiButton") then child.Interactable = i == index end
    end
    page.ZIndex = i == index and 2 or 1
    if i == index then
      if not page.Visible then page.Position = UDim2.fromOffset(direction * 14, 0) end
      page.Visible = true
      r9(page, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) }, 0.3)
    elseif page.Visible then
      r9(page, { GroupTransparency = 1, Position = UDim2.fromOffset(-direction * 8, 0) }, 0.2)
    end
  end
  local maxBottom = 0
  for _, page in ipairs(v19) do
    local pb = 0
    for _, card in ipairs(page:GetChildren()) do
      if card:IsA("GuiObject") then
        local b = card.Position.Y.Offset + card.Size.Y.Offset
        if b > pb then pb = b end
      end
    end
    if pb > maxBottom then maxBottom = pb end
    if page.Size.Y.Offset < pb + 24 then
      page.Size = UDim2.fromOffset(page.Size.X.Offset, pb + 24)
    end
  end
  v21.pageHost.CanvasSize = UDim2.fromOffset(0, maxBottom + 48)
  v21.pageHost.CanvasPosition = Vector2.zero
end

r17 = function(value)
  if not v25.alive or value == v13.open then return end
  v13.open = value
  v21.root.Visible = true
  v21.drag = nil
  if value then
    r9(v21.travel, { Value = 0 }, 0.62)
    r9(v21.zoom, { Value = 1 }, 0.68, Enum.EasingStyle.Back)
    r9(v21.progress, { Value = 1 }, 0.3)
  else
    r9(v21.zoom, { Value = 0.9 }, 0.14)
    local ticket = (v21.winTicket or 0) + 1
    v21.winTicket = ticket
    task.delay(v9.motion and 0.14 or 0.01, function()
      if not v25.alive or ticket ~= v21.winTicket or v13.open then return end
      r9(v21.travel, { Value = 1 }, 0.46, Enum.EasingStyle.Quart)
      r9(v21.zoom, { Value = 0.035 }, 0.46, Enum.EasingStyle.Quart)
      r9(v21.progress, { Value = 0 }, 0.37)
      task.delay(v9.motion and 0.48 or 0.03, function()
        if v25.alive and ticket == v21.winTicket and not v13.open then v21.root.Visible = false end
      end)
    end)
  end
end

r18 = function()
  local size = v21.screen.AbsoluteSize
  if size.X <= 0 or size.Y <= 0 then return end
  v21.islandScale.Scale = math.max(0.1, math.min(0.76, (size.X - 28) / 370, size.Y / 460))
  local top = 8 + 42 * v21.islandScale.Scale + 16
  local available = math.max(150, size.Y - top - 12)
  local W = v27.W
  local width = math.min((size.X - 42) * v9.scale, available * 1.62)
  local fitScale = math.max(0.1, width / W) * 0.82
  v27.H = math.clamp(available / fitScale, 430, 720)
  v21.root.Size = UDim2.fromOffset(W, v27.H)
  v21.rim.Size = UDim2.fromOffset(W - 6, v27.H - 6)
  v21.sidebar.Size = UDim2.fromOffset(166, v27.H - 79)
  v21.pageHost.Size = UDim2.fromOffset(824, math.min(624, (v27.H - 169) / 0.8))
  v21.pageHost.Position = UDim2.fromOffset(195, 141)
  local halfX = W * fitScale / 2
  local halfY = v27.H * fitScale / 2
  local x = math.clamp(size.X / 2 + v24.X, halfX + 8, math.max(halfX + 8, size.X - halfX - 8))
  local y = math.clamp(top + available / 2 + v24.Y, halfY + 8, math.max(halfY + 8, size.Y - halfY - 8))
  v21.homePosition = Vector2.new(x, y)
  v21.fitScale = fitScale
end

r15 = function(name)
  if not v25.alive or not v10[name] then return end
  v13.theme = name
  for k, val in pairs(v10[name]) do v11[k] = val end
  for _, entry in ipairs(v12) do
    if entry.node.Parent then r9(entry.node, { [entry.property] = v11[entry.key] }, 0.28) end
  end
  for _, refresh in ipairs(v18) do refresh() end
  for index, item in ipairs(v20) do
    r9(item.node, { TextColor3 = v13.page == index and v11.accent or v11.muted }, 0.25)
  end
end

local function fitSafe() pcall(r18) end

v21.gui = r1("ScreenGui", {
  Name = "AuroraLiquidESP", ResetOnSpawn = false, IgnoreGuiInset = true,
  DisplayOrder = 130, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, v6)
v21.screen = r5(v21.gui, "Screen", 0, 0, 0, 0, v11.ink, nil, 1)
v21.screen.Size = UDim2.fromScale(1, 1)
v21.snow = r5(v21.screen, "SlowSnow", 0, 0, 0, 0, v11.white, nil, 1)
v21.snow.Size = UDim2.fromScale(1, 1)
v21.snow.ClipsDescendants = true
v21.snow.ZIndex = 1
v21.root = r5(v21.screen, "SplitWindow", 0, 0, v27.W, v27.H, v11.ink, nil, 1)
v21.root.AnchorPoint = Vector2.new(0.5, 0.5)
v21.root.Position = UDim2.fromScale(0.5, 0.55)
v21.root.ZIndex = 5
v21.scale = r1("UIScale", { Scale = 1 }, v21.root)
v21.progress = r1("NumberValue", { Value = 0 }, v21.gui)
v21.shell = r4(r1("CanvasGroup", {
  Name = "UnifiedShell", Size = UDim2.fromScale(1, 1), BackgroundColor3 = v11.panel,
  BorderSizePixel = 0, GroupTransparency = 1, ClipsDescendants = true,
}, v21.root), 20)
r7(v21.shell, 0.45, v11.border)
v21.shell.BackgroundTransparency = 0.1
v21.shell:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 32)
r14(v21.shell, "BackgroundColor3", "panel")
r8(v21.shell, Color3.new(1, 1, 1), Color3.fromRGB(214, 214, 220), 115)
v21.zoom = r1("NumberValue", { Value = 0.04 }, v21.gui)
v21.travel = r1("NumberValue", { Value = 1 }, v21.gui)
local rim = r5(v21.shell, "GlassRim", 3, 3, v27.W - 6, v27.H - 6, Color3.new(1, 1, 1), 30, 1)
r7(rim, 0.58, Color3.new(1, 1, 1))
v21.rim = rim
v21.railDrag = r10(v21.shell, "", 0, 0, 600, 78)
v21.railDrag.BackgroundTransparency = 1
r6(v21.railDrag, "LA︱失落前线", 30, 18, 240, 32, 24, v11.white, true)
r6(v21.railDrag, "E S P   V I S I O N", 32, 51, 300, 15, 9, v11.muted)
v21.timeText = r6(v21.shell, os.date("%H:%M"), 642, 24, 100, 28, 14, v11.muted)
v21.timeText.TextXAlignment = Enum.TextXAlignment.Right
v21.minimize = r10(v21.shell, "−", 756, 23, 42, 34)
v21.close = r10(v21.shell, "×", 810, 23, 42, 34)
v21.header = r10(v21.shell, "", 0, 79, v27.W, 54)
v21.header.BackgroundTransparency = 1
v21.pageTitle = r6(v21.header, pageNames[1], 30, 4, 360, 30, 23, v11.white, true)
v21.pageSubtitle = r6(v21.header, pageSubs[1], 412, 9, 440, 23, 9, v11.muted)
v21.pageSubtitle.TextXAlignment = Enum.TextXAlignment.Right
v21.pageHost = r1("ScrollingFrame", {
  Name = "Pages", Position = UDim2.fromOffset(30, 141), Size = UDim2.fromOffset(824, 624),
  BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.fromOffset(0, 1010),
  ScrollBarThickness = 7, ScrollBarImageColor3 = v11.accent,
  ScrollingDirection = Enum.ScrollingDirection.Y, ClipsDescendants = true,
}, v21.shell)
v19[1] = r1("CanvasGroup", {
  Name = "Page1", Size = UDim2.fromOffset(824, 620), BackgroundTransparency = 1,
  GroupTransparency = 0, Visible = true,
}, v21.pageHost)
v19[2] = r1("CanvasGroup", {
  Name = "Page2", Size = UDim2.fromOffset(824, 620), BackgroundTransparency = 1,
  GroupTransparency = 1, Visible = false,
}, v21.pageHost)
v21.sidebar = r5(v21.shell, "VerticalSidebar", 0, 79, 166, v27.H - 79, v11.ink, 0, 0.22)
r5(v21.sidebar, "SidebarLine", 165, 0, 1, 900, v11.border, nil, 0.65)
r6(v21.sidebar, "功能列表", 22, 20, 130, 24, 12, v11.muted)
v21.navMarker = r5(v21.sidebar, "SelectionPill", 12, 59, 142, 46, v11.card, 18, 0.1)
for i, name in ipairs(pageNames) do
  local node = r10(v21.sidebar, name, 12, 59 + (i - 1) * 57, 142, 46)
  node.Name = "Navigation" .. i
  node.BackgroundTransparency = 1
  node.TextSize = 16
  v20[i] = { node = node }
  r2(node.Activated, function() r16(i) end)
end
v21.contentScale = r1("UIScale", { Scale = 0.8 }, v21.pageHost)
v21.header.Position = UDim2.fromOffset(166, 79)
v21.header.Size = UDim2.fromOffset(718, 54)
v21.pageTitle.Size = UDim2.fromOffset(280, 30)
v21.pageSubtitle.Position = UDim2.fromOffset(306, 9)
v21.pageSubtitle.Size = UDim2.fromOffset(386, 23)
v21.fps = r6(v21.shell, "LIVE", 30, 0, 150, 20, 9, v11.muted)
v21.fps.Position = UDim2.new(0, 30, 1, -33)

do
  local target = r11(v19[1], "TargetSettings", 30, 0, 764, 264)
  r6(target, "绘制对象", 24, 12, 680, 30, 19, v11.icon, true)
  r12(target, "ESP 总开关", "一键开启或关闭全部绘制", 48,
    function() return v9.espEnabled end, function(val) v9.espEnabled = val end)
  r12(target, "绘制敌人", "用红色系标记敌方玩家", 118,
    function() return v9.showEnemy end, function(val) v9.showEnemy = val end)
  r12(target, "绘制队友", "用绿色系标记同队玩家", 188,
    function() return v9.showTeam end, function(val) v9.showTeam = val end)

  local elements = r11(v19[1], "ElementSettings", 30, 276, 764, 210)
  r6(elements, "绘制元素", 24, 10, 680, 30, 19, v11.icon, true)
  r12(elements, "方框", "Targets / square outline", 44,
    function() return v9.box end, function(val) v9.box = val end)
  r12(elements, "血条", "Targets / health bar", 108,
    function() return v9.health end, function(val) v9.health = val end)
  r12(elements, "名字", "Targets / player name", 172,
    function() return v9.nameText end, function(val) v9.nameText = val end)
  r32(elements, "方框粗细", "拖动滑块调整方框边框厚度", 240, 1, 8, 1,
    function() return v9.boxThick end, function(val) v9.boxThick = val end,
    function(val) return math.floor(val) .. " px" end)

  local extra = r11(v19[1], "ExtraSettings", 30, 500, 764, 156)
  r6(extra, "附加信息", 24, 10, 680, 30, 19, v11.icon, true)
  r12(extra, "距离", "距屏幕中心的距离", 44,
    function() return v9.distance end, function(val) v9.distance = val end)
  r12(extra, "指示线", "从屏幕中心连向目标", 108,
    function() return v9.tracer end, function(val) v9.tracer = val end)
end

do
  local main = r11(v19[2], "AimMain", 30, 0, 764, 150)
  r6(main, "自动瞄准", 24, 12, 680, 30, 19, v11.icon, true)
  r12(main, "启用自瞄", "空心圈内自动锁定敌人", 48,
    function() return v9.aimEnabled end, function(val) v9.aimEnabled = val end)
  r12(main, "瞄准队友", "同时锁定同队玩家", 118,
    function() return v9.aimTeam end, function(val) v9.aimTeam = val end)

  local fovCard = r11(v19[2], "AimFov", 30, 162, 764, 222)
  r6(fovCard, "瞄准范围", 24, 8, 680, 28, 19, v11.icon, true)
  r32(fovCard, "范围圈大小", "拖动滑块调整屏幕中心空心圈半径", 42, 40, 400, 5,
    function() return v9.aimFov end, function(val) v9.aimFov = val end,
    function(val) return math.floor(val) .. " px" end)
  r32(fovCard, "圆圈粗细", "拖动滑块调整空心圈边线厚度", 126, 1, 8, 1,
    function() return v9.circleThick end, function(val) v9.circleThick = val end,
    function(val) return math.floor(val) .. " px" end)

  local params = r11(v19[2], "AimParams", 30, 396, 764, 480)
  r6(params, "锁定参数", 24, 10, 680, 30, 19, v11.icon, true)
  r13(params, "瞄准部位", 46, partNames,
    function() return v9.aimPart end, function(val) v9.aimPart = val end)
  r32(params, "锁定距离", "拖动滑块调整最大锁定距离", 158, 50, 1000, 10,
    function() return v9.aimRange end, function(val) v9.aimRange = val end,
    function(val) return math.floor(val) .. " m" end)
  r13(params, "移动预判", 270, predictNames,
    function() return v9.aimPredict end, function(val) v9.aimPredict = val end)
  r13(params, "跟随速度", 382, smoothNames,
    function() return v9.aimSmooth end, function(val) v9.aimSmooth = val end)

  local sense = r11(v19[2], "AimSense", 30, 888, 764, 156)
  r6(sense, "判定与显示", 24, 10, 680, 30, 19, v11.icon, true)
  r12(sense, "墙壁检测", "目标被墙阻挡时停止瞄准", 44,
    function() return v9.aimWall end, function(val) v9.aimWall = val end)
  r12(sense, "显示范围圈", "在屏幕中心显示空心圆", 108,
    function() return v9.aimCircle end, function(val) v9.aimCircle = val end)
end

v21.islandRoot = r5(v21.screen, "IslandAnchor", 0, 8, 350, 116, v11.ink, nil, 1)
v21.islandRoot.AnchorPoint = Vector2.new(0.5, 0)
v21.islandRoot.Position = UDim2.new(0.5, 0, 0, 8)
v21.islandRoot.ZIndex = 20
v21.islandScale = r1("UIScale", { Scale = 1 }, v21.islandRoot)
v21.island = r4(r1("CanvasGroup", {
  Name = "DynamicIsland", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(175, 0),
  Size = UDim2.fromOffset(202, 42), BackgroundColor3 = Color3.new(0, 0, 0),
  BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 2,
}, v21.islandRoot), 25)
v21.islandStroke = r7(v21.island, 1, Color3.new(0, 0, 0))
v21.islandJelly = r1("NumberValue", { Value = 0 }, v21.gui)
v21.islandWidth = r1("NumberValue", { Value = 202 }, v21.gui)
v21.islandHeight = r1("NumberValue", { Value = 42 }, v21.gui)

v21.idle = r1("CanvasGroup", { Size = UDim2.fromOffset(202, 42), BackgroundTransparency = 1 }, v21.island)
v21.idleDot = r5(v21.idle, "StatusDot", 16, 17, 8, 8, v11.islandGreen, 8)
r6(v21.idle, "LA HUB", 35, 0, 77, 42, 11, v11.islandText, true)
v21.idleHealth = r6(v21.idle, "扫描中", 117, 0, 68, 42, 11, v11.islandText)
v21.idleHealth.TextXAlignment = Enum.TextXAlignment.Right

v21.alert = r1("CanvasGroup", {
  Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(344, 108),
  BackgroundTransparency = 1, GroupTransparency = 1, Visible = false,
}, v21.island)
v21.alertBadge = r5(v21.alert, "Badge", 17, 17, 38, 38, v11.islandRed, 13, 0.86)
v21.alertIcon = r6(v21.alertBadge, "ESP", 0, 0, 38, 38, 12, v11.islandRed, true)
v21.alertIcon.TextXAlignment = Enum.TextXAlignment.Center
v21.alertTitle = r6(v21.alert, "实时检测", 67, 14, 170, 24, 15, v11.islandText, true)
v21.alertDetail = r6(v21.alert, "玩家动态", 68, 39, 174, 18, 11, v11.islandMuted)
v21.alertValue = r6(v21.alert, "+1", 239, 16, 84, 35, 24, v11.islandRed, true)
v21.alertValue.TextXAlignment = Enum.TextXAlignment.Right
local islandTrack = r5(v21.alert, "IslandTrack", 19, 72, 306, 5, Color3.fromRGB(39, 39, 42), 6)
v21.islandTrail = r5(islandTrack, "Trail", 0, 0, 0, 5, v11.islandRed, 6)
v21.islandFill = r5(islandTrack, "Fill", 0, 0, 0, 5, v11.islandGreen, 6)
v21.alertFooter = r6(v21.alert, "实时检测 · 点击灵动岛切换窗口", 20, 85, 304, 16, 9, v11.islandMuted)
v21.islandHit = r1("TextButton", {
  Name = "ToggleWindow", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
  Text = "", AutoButtonColor = false, ZIndex = 10,
}, v21.island)

r30 = function(input)
  if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
  if v21.drag then return end
  v21.drag = { input = input, point = Vector2.new(input.Position.X, input.Position.Y), origin = Vector2.new(v24.X, v24.Y) }
end

r2(v21.header.InputBegan, r30)
r2(v21.railDrag.InputBegan, r30)
r2(v4.InputChanged, function(input)
  if not v21.drag then return end
  local touch = v21.drag.input.UserInputType == Enum.UserInputType.Touch
  if (touch and input == v21.drag.input) or (not touch and input.UserInputType == Enum.UserInputType.MouseMovement) then
    local delta = Vector2.new(input.Position.X, input.Position.Y) - v21.drag.point
    v24 = v21.drag.origin + delta
    fitSafe()
  end
end)
r2(v4.InputEnded, function(input)
  if v21.drag and (input == v21.drag.input or (v21.drag.input.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1)) then
    v21.drag = nil
  end
end)
r2(v4.WindowFocusReleased, function() v21.drag = nil end)
r2(v4.InputBegan, function(input, processed)
  if not processed and not v4:GetFocusedTextBox() and input.KeyCode == Enum.KeyCode.RightShift then
    r17(not v13.open)
  end
end)
r2(v21.islandHit.Activated, function() r17(not v13.open) end)
r2(v21.minimize.Activated, function() r17(false) end)
r2(v21.close.Activated, function() r17(false) end)
r2(v21.screen:GetPropertyChangedSignal("AbsoluteSize"), fitSafe)

r31 = function(name, joined)
  if joined then v28.joined = v28.joined + 1 else v28.left = v28.left + 1 end
  r19(joined and "玩家加入" or "玩家离开", name .. (joined and " 已进入服务器" or " 已离开服务器"), joined and "green" or "red")
end
r2(v1.PlayerAdded, function(plr)
  task.delay(1.5, function()
    if v25.alive and plr and plr.Parent then r31(plr.Name, true) end
  end)
end)
r2(v1.PlayerRemoving, function(plr)
  local d = v22[plr]
  if d then
    for _, obj in pairs(d) do pcall(function() obj:Remove() end) end
    v22[plr] = nil
  end
  r31(plr.Name, false)
end)

for i = 1, 48 do
  local depth = v26:NextNumber(0.2, 1)
  local diameter = 1.1 + depth * 3
  local node = r5(v21.snow, "Snowflake", 0, 0, diameter, diameter, Color3.new(1, 1, 1), 8, 1)
  v16[i] = {
    node = node, x = v26:NextNumber(), y = v26:NextNumber(-0.08, 1),
    speed = 7 + depth * 15, phase = v26:NextNumber(0, math.pi * 2),
    sway = 5 + depth * 15, opacity = 0.16 + depth * 0.43, depth = depth,
  }
end

local snowAlpha, fpsTime, fpsFrames, clock, statusClock = 0, 0, 0, 0, 0

r27 = function(dt)
  if not v25.alive then return end
  local step = math.min(dt, 0.05)
  clock = clock + step
  local p = v21.progress.Value

  if v9.motion then
    local sub = step / 2
    for _ = 1, 2 do
      v23.vel = v23.vel + (-180 * v23.jelly - 13 * v23.vel) * sub
      v23.jelly = v23.jelly + v23.vel * sub
    end
  else
    v23.jelly, v23.vel = 0, 0
  end
  if math.abs(v23.jelly) < 0.0001 and math.abs(v23.vel) < 0.001 then
    v23.jelly, v23.vel = 0, 0
  end
  local iw = v23.width * (1 + v23.jelly * 0.45)
  local ih = v23.height * (1 - v23.jelly * 0.3)
  if iw ~= v23.cw or ih ~= v23.ch then
    v21.island.Size = UDim2.fromOffset(iw, ih)
    v23.cw, v23.ch = iw, ih
  end

  local visible = math.clamp(p, 0, 1)
  v21.shell.GroupTransparency = 1 - visible
  local travel = math.clamp(v21.travel.Value, 0, 1)
  local screenSize = v21.screen.AbsoluteSize
  local islandCenter = Vector2.new(screenSize.X / 2, 8 + v21.islandHeight.Value * v21.islandScale.Scale / 2)
  local hp = v21.homePosition or Vector2.new(screenSize.X / 2, screenSize.Y / 2)
  local position = hp:Lerp(islandCenter, travel)
  if position.X ~= v23.lx or position.Y ~= v23.ly then
    v21.root.Position = UDim2.fromOffset(position.X, position.Y)
    v23.lx, v23.ly = position.X, position.Y
  end
  local curScale = (v21.fitScale or 1) * v21.zoom.Value
  if curScale ~= v23.ls then
    v21.scale.Scale = curScale
    v23.ls = curScale
  end

  local targetSnow = v13.open and v9.snow and visible or 0
  snowAlpha = snowAlpha + (targetSnow - snowAlpha) * (1 - math.exp(-step * 3))
  v21.snow.Visible = snowAlpha > 0.002
  local count = ({ 18, 32, 48 })[v9.density] or 48
  if snowAlpha > 0.002 then
    local speed = ({ 0.65, 1, 1.6 })[v9.snowSpeed] or 1
    local sy = math.max(screenSize.Y, 1)
    local sx = screenSize.X
    for i = 1, count do
      local flake = v16[i]
      flake.y = flake.y + step * flake.speed * speed / sy
      if flake.y > 1.02 then flake.y = -0.03; flake.x = v26:NextNumber() end
      flake.node.Position = UDim2.fromOffset(flake.x * sx + math.sin(clock * 0.35 + flake.phase) * flake.sway, flake.y * sy)
      flake.node.BackgroundTransparency = 1 - flake.opacity * snowAlpha
    end
  end
  local snowOn = snowAlpha > 0.002
  if count ~= v23.snowCount or snowOn ~= v23.snowOn then
    for i = 1, #v16 do v16[i].node.Visible = i <= count and snowOn end
    v23.snowCount, v23.snowOn = count, snowOn
  end

  if v9.espEnabled then
    v23.espAcc = (v23.espAcc or 0) + dt
    if v23.espAcc >= 0.033 then
      v23.espAcc = 0
      r23()
    end
  end

  r35(dt)

  statusClock = statusClock + dt
  if statusClock >= 0.4 then
    statusClock = 0
    v21.idleHealth.Text = v9.espEnabled and (v28.enemy .. "E/" .. v28.team .. "F") or "OFF"
  end

  r20()
  v21.alert.Visible = v23.view == "alert" or v21.alert.GroupTransparency < 0.999
  v21.idle.Visible = v23.view == "idle" or v21.idle.GroupTransparency < 0.999
  if v9.espEnabled then
    v21.idleDot.BackgroundColor3 = v28.enemy > 0 and v11.islandRed or v11.islandGreen
  else
    v21.idleDot.BackgroundColor3 = v11.islandMuted
  end

  fpsTime, fpsFrames = fpsTime + dt, fpsFrames + 1
  if fpsTime >= 0.75 then
    v21.fps.Text = string.format("LIVE / %d FPS", math.floor(fpsFrames / fpsTime + 0.5))
    v21.timeText.Text = os.date("%H:%M")
    fpsTime, fpsFrames = 0, 0
  end
end

r2(v2.RenderStepped, r27)

r28 = function()
  if not v25.alive then return end
  v25.alive = false
  v21.drag = nil
  r3(v14)
  for _, bag in ipairs(v33) do r3(bag) end
  table.clear(v33)
  pcall(function() v32:Remove() end)
  r26()
  local pending = {}
  for _, bag in pairs(v15) do
    for _, anim in pairs(bag) do pending[anim] = true end
  end
  table.clear(v15)
  for anim in pairs(pending) do pcall(function() anim:Cancel() end) end
end

r29 = function()
  if not v25.alive then return end
  r28()
  v21.gui:Destroy()
  if v8.AuroraESPCleanup == r29 then v8.AuroraESPCleanup = nil end
end

v8.AuroraESPCleanup = r29

v21.gui.Destroying:Connect(function()
  if v25.alive then r28() end
end)

fitSafe()
task.defer(function()
  if not v25.alive then return end
  fitSafe()
  r16(1)
  r17(true)
  task.delay(0.6, function()
    if v25.alive then r19("ESP 已就绪", "实时检测敌我 · 玩家动态", "green") end
  end)
end)


--// ===== WindUI（Footagesus 官方开源版 · 在线加载）=====
local WindUI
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
        if okRun and type(res) == "table" and type(res.CreateWindow) == "function" then return res end
        return nil
    end
    for _, u in ipairs(urls) do
        WindUI = fetch(u)
        if WindUI then break end
    end
end
if not WindUI then
    warn("[WindUI] 官方库加载失败，请检查网络与执行器 HttpGet 权限")
    return
end

-- 隐藏原自建 GUI，改由 WindUI 面板承载界面（功能内核不变）
pcall(function()
    if v21 and v21.gui then
        v21.gui.Enabled = false
        v21.gui.DisplayOrder = -1
    end
end)


local Window = WindUI:CreateWindow({
    Title = "LA HUB · 失落前线", Icon = "radar", Author = "LA HUB",
    Folder = "LAHub_UndergroundFrontWindUI", Size = UDim2.fromOffset(560, 470),
    Transparent = true, Theme = "Dark", SideBarWidth = 168,
    HideSearchBar = true, ScrollBarEnabled = true, ToggleKey = Enum.KeyCode.RightShift,
})
local function T(tab,key,title,desc)
    tab:Toggle({ Title=title, Desc=desc or "", Value=v9[key]==true,
        Callback=function(x) v9[key]=x end })
end
local function S(tab,key,title,desc,min,max,step)
    tab:Slider({ Title=title, Desc=desc or "",
        Value={Min=min,Max=max,Default=v9[key] or min,Step=step},
        Callback=function(x) v9[key]=x end })
end
do
    local tab=Window:Tab({Title="透视",Icon="eye",Desc="ESP · 绘制"})
    T(tab,"espEnabled","ESP 总开关","启用穿墙透视")
    T(tab,"showEnemy","绘制敌人","显示敌方玩家")
    T(tab,"showTeam","绘制队友","显示队友")
    T(tab,"box","方框","绘制角色方框")
    T(tab,"health","血条","绘制血量")
    T(tab,"nameText","名字","显示名称")
    T(tab,"distance","距离","显示距离")
    T(tab,"tracer","指示线","绘制追踪线")
    S(tab,"boxThick","方框粗细","方框线条粗细",1,6,1)
    S(tab,"maxDist","最大距离","ESP 生效距离",50,1000,10)
end
do
    local tab=Window:Tab({Title="自瞄",Icon="crosshair",Desc="范围 · 预判 · 部位"})
    T(tab,"aimEnabled","启用自瞄","自动瞄准最近目标")
    T(tab,"aimTeam","瞄准队友","将队友作为目标")
    S(tab,"aimRange","锁定距离","自瞄最大距离",50,1000,10)
    S(tab,"aimFov","范围圈大小","视野范围半径",30,360,10)
    S(tab,"aimPredict","移动预判","预判强度",0,15,1)
    S(tab,"aimSmooth","跟随速度","瞄准跟随速度",1,10,1)
    S(tab,"aimPart","瞄准部位","1=头 2=躯干 3=腿",1,3,1)
    T(tab,"aimWall","墙壁检测","隔墙瞄准")
    T(tab,"aimCircle","显示范围圈","绘制自瞄范围圈")
end
do
    local tab=Window:Tab({Title="界面设置",Icon="settings",Desc="主题 · 特效"})
    T(tab,"snow","飘雪特效","界面雪花动画")
    T(tab,"motion","界面动效","过渡动画")
    T(tab,"alerts","状态提示","提示消息")
end

