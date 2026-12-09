local r1, r2, r3, r4, r5, r6, r7, r8, r9, r10
local r11, r12, r13, r14, r15, r16, r17, r18, r19, r20
local r21, r22, r23, r24, r25, r26, r27, r28, r29, r30, r31
local r32, r33, r34, r35, r36, r37, r38, r39, r40, r41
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

local oldCleanup = v8.AuroraMM2Cleanup or v8.AuroraESPCleanup
if type(oldCleanup) == "function" then
  pcall(oldCleanup)
end
for _, old in ipairs(v6:GetChildren()) do
  if old:IsA("ScreenGui") and old.Name == "AuroraMM2Hub" then
    pcall(function() old:Destroy() end)
  end
end

v9 = {
  espEnabled = true, showMurderer = true, showSheriff = true, showInnocent = true,
  box = true, health = true, nameText = true, distance = true, tracer = false,
  maxDist = 500, boxThick = 2,
  killAura = false, killRange = 30, killRate = 8,
  sheriffAura = false, sheriffRange = 120, sheriffRate = 5,
  silentGun = true, fullMapGun = false,
  murdererAura = false, murdererRange = 12, murdererRate = 8, fullMapKnife = false,
  coinFarm = false, coinSpeed = 300, coinAutoStop = true, coinTouch = true,
  gunESP = true, gunESPDist = true,
  theme = "White", snow = true, density = 1, snowSpeed = 1, scale = 1,
  motion = true, open = true, page = 1, alerts = true,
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
v11.roleMurderer = Color3.fromRGB(255, 70, 90)
v11.roleSheriff = Color3.fromRGB(64, 156, 255)
v11.roleInnocent = Color3.fromRGB(60, 230, 130)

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
v23 = { mode = "idle", deadline = 0, view = "idle", lastHit = -100, jelly = 0, vel = 0, width = 202, height = 42, coinBlack = {}, coinMiss = {} }
v24 = Vector2.zero
v25 = { alive = true }
v26 = Random.new()
v27 = { W = 884, H = 620 }
v28 = { murderer = 0, sheriff = 0, innocent = 0, total = 0, joined = 0, left = 0 }
v30 = setmetatable({}, { __mode = "k" })
v34 = setmetatable({}, { __mode = "k" })
v33 = {}
v31 = {}
local ROLE_MURDERER = "杀手"
local ROLE_SHERIFF = "警察"
local ROLE_INNOCENT = "平民"
v29 = {
  red = Color3.fromRGB(222, 86, 108), orange = Color3.fromRGB(240, 160, 64),
  cyan = Color3.fromRGB(64, 196, 214), green = Color3.fromRGB(43, 159, 120),
  purple = Color3.fromRGB(168, 120, 222), white = Color3.fromRGB(240, 240, 244),
}
local ESP_ROLE_COL = { [ROLE_MURDERER] = v11.roleMurderer, [ROLE_SHERIFF] = v11.roleSheriff, [ROLE_INNOCENT] = v11.roleInnocent }

local pageNames = { "绘制", "光环", "实用" }
local pageSubs = { "ROLE VISION / HIGHLIGHT", "AUTO ATTACK / AURA", "UTILITY / FARM" }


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
    roleText = Drawing.new("Text"), tracer = Drawing.new("Line"),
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
  d.hpText.Center = false
  d.hpText.Outline = true
  d.roleText.Size = 13
  d.roleText.Center = true
  d.roleText.Outline = true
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

r24 = function(plr)
  if plr == v5 then return nil end
  local ch = plr.Character
  if not ch or ch.Parent == nil then return nil end
  local hum = ch:FindFirstChildOfClass("Humanoid")
  if not hum or hum.Health <= 0 then return nil end
  local root = ch:FindFirstChild("HumanoidRootPart")
  if not root then return nil end
  local role, weapon = ROLE_INNOCENT, nil
  local function scan(container)
    if not container then return end
    for _, t in ipairs(container:GetChildren()) do
      if t:IsA("Tool") then
        if t.Name == "Knife" then
          role, weapon = ROLE_MURDERER, t
        elseif t.Name == "Gun" then
          role, weapon = ROLE_SHERIFF, t
        end
      end
    end
  end
  scan(plr:FindFirstChildOfClass("Backpack"))
  scan(ch)
  return role, ch, hum, root, weapon
end

r37 = function()
  local myChar = v5.Character
  if not myChar then return nil end
  local hum = myChar:FindFirstChildOfClass("Humanoid")
  if not hum or hum.Health <= 0 then return nil end
  local root = myChar:FindFirstChild("HumanoidRootPart")
  if not root then return nil end
  local role, weapon = ROLE_INNOCENT, nil
  local function scan(container)
    if not container then return end
    for _, t in ipairs(container:GetChildren()) do
      if t:IsA("Tool") then
        if t.Name == "Knife" then
          role, weapon = ROLE_MURDERER, t
        elseif t.Name == "Gun" then
          role, weapon = ROLE_SHERIFF, t
        end
      end
    end
  end
  scan(v5:FindFirstChildOfClass("Backpack"))
  scan(myChar)
  return role, weapon, root
end

r25 = function(role)
  return ESP_ROLE_COL[role] or v11.roleInnocent
end

r23 = function()
  v7 = workspace.CurrentCamera
  if not v7 then return end
  local vp = v7.ViewportSize
  local center = Vector2.new(vp.X / 2, vp.Y / 2)
  local maxDist = v9.maxDist
  local camPos = v7.CFrame.Position
  local counts = { murderer = 0, sheriff = 0, innocent = 0 }
  local seen = {}

  for _, plr in ipairs(v1:GetPlayers()) do
    local role, ch, hum, root = r24(plr)
    local d = v22[plr]
    if role ~= nil then
      local allowed = false
      if role == ROLE_MURDERER then
        allowed = v9.showMurderer
      elseif role == ROLE_SHERIFF then
        allowed = v9.showSheriff
      else
        allowed = v9.showInnocent
      end
      local dist = (camPos - root.Position).Magnitude
      if allowed and dist <= maxDist then
        local headPos = root.Position + Vector3.new(0, 2.3, 0)
        local footPos = root.Position - Vector3.new(0, 3.4, 0)
        local sp = v7:WorldToViewportPoint(headPos)
        local fp = v7:WorldToViewportPoint(footPos)
        if sp.Z > 0 then
          d = r21(plr)
          seen[plr] = true
          if role == ROLE_MURDERER then
            counts.murderer = counts.murderer + 1
          elseif role == ROLE_SHERIFF then
            counts.sheriff = counts.sheriff + 1
          else
            counts.innocent = counts.innocent + 1
          end
          local col = r25(role)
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
          else
            d.box.Visible = false
          end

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
            d.nameText.Text = plr.Name
            d.nameText.Position = Vector2.new(centerX, topY - 34)
            d.nameText.Color = col
            d.nameText.Transparency = 0.05
            d.roleText.Visible = true
            d.roleText.Text = "[" .. role .. "]"
            d.roleText.Position = Vector2.new(centerX, topY - 19)
            d.roleText.Color = col
            d.roleText.Transparency = 0.1
          else
            d.nameText.Visible = false
            d.roleText.Visible = false
          end

          if v9.distance then
            d.distText.Visible = true
            d.distText.Text = tostring(math.floor(dist + 0.5)) .. "m"
            d.distText.Position = Vector2.new(centerX, bottomY + 4)
            d.distText.Color = col
            d.distText.Transparency = 0.25
          else
            d.distText.Visible = false
          end

          if v9.tracer then
            d.tracer.Visible = true
            d.tracer.From = center
            d.tracer.To = Vector2.new(centerX, topY + height / 2)
            d.tracer.Color = col
            d.tracer.Transparency = 0.72
          else
            d.tracer.Visible = false
          end
        elseif d then
          r22(d)
        end
      elseif d then
        r22(d)
      end
    elseif d then
      r22(d)
    end
  end

  for plr, obj in pairs(v22) do
    if not seen[plr] then r22(obj) end
  end

  v28.murderer = counts.murderer
  v28.sheriff = counts.sheriff
  v28.innocent = counts.innocent
  v28.total = counts.murderer + counts.sheriff + counts.innocent
end

r33 = function(weapon, targetRoot, targetChar, silent)
  if not weapon or not targetRoot then return false end
  if weapon.Name == "Knife" then
    local events = weapon:FindFirstChild("Events")
    local stab = events and events:FindFirstChild("KnifeStabbed")
    if not stab then return false end
    pcall(function() stab:FireServer() end)
    local touch = events:FindFirstChild("HandleTouched")
    if touch then pcall(function() touch:FireServer(targetRoot) end) end
    return true
  end
  if weapon.Name == "Gun" then
    local shoot = weapon:FindFirstChild("Shoot")
    if not shoot then return false end
    local aimPos = targetRoot.Position + Vector3.new(0, 1.4, 0)
    local aimCF = CFrame.new(aimPos)
    local origin
    if silent then
      origin = CFrame.new(aimPos + Vector3.new(0, 0.2, 2.4))
    else
      local myChar = v5.Character
      local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
      if not myRoot then return false end
      local att = myRoot:FindFirstChild("GunRaycastAttachment")
      origin = att and att.WorldCFrame
      if not origin then
        local handle = weapon:FindFirstChild("Handle")
        origin = handle and handle.CFrame or myRoot.CFrame
      end
    end
    pcall(function() shoot:FireServer(origin, aimCF) end)
    return true
  end
  return false
end

r35 = function(dt)
  if not (v9.killAura or v9.sheriffAura or v9.murdererAura) then return end
  local myRole, myWeapon, myRoot = r37()
  if not myWeapon or not myRoot then return end
  local mode, range, rate, filter, full = nil, nil, nil, nil, false
  if v9.sheriffAura and myRole == ROLE_SHERIFF and myWeapon.Name == "Gun" then
    mode, range, rate, filter = "gun", v9.sheriffRange, v9.sheriffRate, "sheriff"
    full = v9.fullMapGun
  elseif v9.murdererAura and myRole == ROLE_MURDERER and myWeapon.Name == "Knife" then
    mode, range, rate, filter = "knife", v9.murdererRange, v9.murdererRate, "murderer"
    full = v9.fullMapKnife
  elseif v9.killAura then
    mode, range, rate, filter = "any", v9.killRange, v9.killRate, "all"
  end
  if not mode then return end
  if full and mode == "knife" then
    r38()
    return
  end
  local now = os.clock()
  local interval = 1 / math.max(full and math.min(rate, 4) or rate, 0.5)
  if now - (v23.atkAt or 0) < interval then return end
  v23.atkAt = now
  local silent = myWeapon.Name == "Gun" and v9.silentGun
  if silent and mode == "gun" then range = math.huge end
  if full then
    for _, plr in ipairs(v1:GetPlayers()) do
      local role, ch, hum, root = r24(plr)
      if role ~= nil and root then
        r33(myWeapon, root, ch, silent)
      end
    end
    return
  end
  local best, bestDist = nil, math.huge
  for _, plr in ipairs(v1:GetPlayers()) do
    local role, ch, hum, root = r24(plr)
    if role ~= nil then
      local hit = false
      if filter == "all" then
        hit = true
      elseif filter == "sheriff" then
        hit = role == ROLE_MURDERER
      else
        hit = role ~= ROLE_MURDERER
      end
      if hit then
        local dist = (myRoot.Position - root.Position).Magnitude
        if dist <= range and dist < bestDist then
          bestDist = dist
          best = { root = root, ch = ch }
        end
      end
    end
  end
  if best then
    v23.atkCount = (v23.atkCount or 0) + 1
    r33(myWeapon, best.root, best.ch, silent)
  end
end

r38 = function()
  if v23.sweep or not v25.alive then return end
  if os.clock() - (v23.atkAt or 0) < 1 then return end
  local myRole, weapon, myRoot = r37()
  if myRole ~= ROLE_MURDERER or not weapon or weapon.Name ~= "Knife" then return end
  v23.sweep = true
  local origin = myRoot.CFrame
  local list = {}
  for _, plr in ipairs(v1:GetPlayers()) do
    local role, ch, hum, root = r24(plr)
    if role ~= nil then list[#list + 1] = { ch = ch, hum = hum, root = root } end
  end
  for _, t in ipairs(list) do r33(weapon, t.root, t.ch, true) end
  task.spawn(function()
    pcall(function()
      task.wait(0.3)
      for _, t in ipairs(list) do
        if not v25.alive then break end
        if t.root.Parent and t.ch.Parent and t.hum.Health > 0 then
          local me = v5.Character and v5.Character:FindFirstChild("HumanoidRootPart")
          if me then
            local dir = me.Position - t.root.Position
            if dir.Magnitude < 0.1 then dir = Vector3.new(0, 0, 2) end
            pcall(function() me.CFrame = CFrame.new(t.root.Position + dir.Unit * 2.2) end)
            task.wait(0.07)
            r33(weapon, t.root, t.ch, true)
            task.wait(0.1)
          end
        end
      end
      local me = v5.Character and v5.Character:FindFirstChild("HumanoidRootPart")
      if me and v25.alive then pcall(function() me.CFrame = origin end) end
    end)
    v23.sweep = false
    v23.atkAt = os.clock()
  end)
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
  Name = "AuroraMM2Hub", ResetOnSpawn = false, IgnoreGuiInset = true,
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
r6(v21.railDrag, "LA︱破坏者谜团2", 30, 18, 240, 32, 24, v11.white, true)
r6(v21.railDrag, "R O L E   V I S I O N", 32, 51, 300, 15, 9, v11.muted)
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
v19[3] = r1("CanvasGroup", {
  Name = "Page3", Size = UDim2.fromOffset(824, 620), BackgroundTransparency = 1,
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
  local target = r11(v19[1], "RoleTargets", 30, 0, 764, 300)
  r6(target, "绘制对象", 24, 12, 680, 30, 19, v11.icon, true)
  r12(target, "绘制总开关", "一键开启或关闭全部绘制", 48,
    function() return v9.espEnabled end, function(val) v9.espEnabled = val end)
  r12(target, "绘制杀手", "红色标记手持匕首的杀手", 118,
    function() return v9.showMurderer end, function(val) v9.showMurderer = val end)
  r12(target, "绘制警察", "蓝色标记手持手枪的警察", 188,
    function() return v9.showSheriff end, function(val) v9.showSheriff = val end)
  r12(target, "绘制平民", "绿色标记没有武器的平民", 258,
    function() return v9.showInnocent end, function(val) v9.showInnocent = val end)

  local elements = r11(v19[1], "ElementSettings", 30, 336, 764, 300)
  r6(elements, "绘制元素", 24, 10, 680, 30, 19, v11.icon, true)
  r12(elements, "方框", "角色轮廓方框", 44,
    function() return v9.box end, function(val) v9.box = val end)
  r12(elements, "血条", "目标当前血量", 108,
    function() return v9.health end, function(val) v9.health = val end)
  r12(elements, "名字", "玩家名与角色标签", 172,
    function() return v9.nameText end, function(val) v9.nameText = val end)
  r32(elements, "方框粗细", "拖动滑块调整方框边框厚度", 240, 1, 8, 1,
    function() return v9.boxThick end, function(val) v9.boxThick = val end,
    function(val) return math.floor(val) .. " px" end)

  local extra = r11(v19[1], "ExtraSettings", 30, 652, 764, 240)
  r6(extra, "附加信息", 24, 10, 680, 30, 19, v11.icon, true)
  r12(extra, "距离", "在方框下方显示距离", 44,
    function() return v9.distance end, function(val) v9.distance = val end)
  r12(extra, "指示线", "从屏幕中心连向目标", 108,
    function() return v9.tracer end, function(val) v9.tracer = val end)
  r32(extra, "最大距离", "超过该距离不再绘制", 176, 50, 1000, 25,
    function() return v9.maxDist end, function(val) v9.maxDist = val end,
    function(val) return math.floor(val) .. " m" end)
end

do
  local kill = r11(v19[2], "KillAura", 30, 0, 764, 320)
  r6(kill, "杀戮光环", 24, 12, 680, 30, 19, v11.icon, true)
  r12(kill, "启用杀戮光环", "持有任意武器时自动攻击范围内所有角色", 48,
    function() return v9.killAura end, function(val) v9.killAura = val end)
  r32(kill, "范围", "自动攻击的半径", 118, 5, 200, 5,
    function() return v9.killRange end, function(val) v9.killRange = val end,
    function(val) return math.floor(val) .. " m" end)
  r32(kill, "频率", "每秒发起攻击的次数", 202, 1, 20, 1,
    function() return v9.killRate end, function(val) v9.killRate = val end,
    function(val) return math.floor(val) .. " 次/秒" end)

  local sheriff = r11(v19[2], "SheriffAura", 30, 340, 764, 320)
  r6(sheriff, "警察光环", 24, 12, 680, 30, 19, v11.icon, true)
  r12(sheriff, "启用警察光环", "持枪时静默击杀视野外的杀手", 48,
    function() return v9.sheriffAura end, function(val) v9.sheriffAura = val end)
  r12(sheriff, "静默击杀", "无视距离与墙壁，直接结算命中", 118,
    function() return v9.silentGun end, function(val) v9.silentGun = val end)
  r12(sheriff, "全图杀戮", "无视范围攻击地图内全体玩家", 188,
    function() return v9.fullMapGun end, function(val) v9.fullMapGun = val end)
  r32(sheriff, "范围", "关闭静默后开枪的最大距离", 258, 10, 500, 10,
    function() return v9.sheriffRange end, function(val) v9.sheriffRange = val end,
    function(val) return math.floor(val) .. " m" end)
  r32(sheriff, "频率", "每秒开枪的次数", 342, 1, 15, 1,
    function() return v9.sheriffRate end, function(val) v9.sheriffRate = val end,
    function(val) return math.floor(val) .. " 次/秒" end)

  local murderer = r11(v19[2], "MurdererAura", 30, 790, 764, 320)
  r6(murderer, "杀手光环", 24, 12, 680, 30, 19, v11.icon, true)
  r12(murderer, "启用杀手光环", "持刀时自动击杀附近的警察与平民", 48,
    function() return v9.murdererAura end, function(val) v9.murdererAura = val end)
  r12(murderer, "全图杀戮", "瞬移逐个处决全图玩家", 118,
    function() return v9.fullMapKnife end, function(val) v9.fullMapKnife = val end)
  r32(murderer, "范围", "只对进入该半径的目标挥刀", 188, 3, 60, 3,
    function() return v9.murdererRange end, function(val) v9.murdererRange = val end,
    function(val) return math.floor(val) .. " m" end)
  r32(murderer, "频率", "每秒挥刀的次数", 272, 1, 20, 1,
    function() return v9.murdererRate end, function(val) v9.murdererRate = val end,
    function(val) return math.floor(val) .. " 次/秒" end)

  local note = r11(v19[2], "AuraNote", 30, 1170, 764, 210)
  r6(note, "使用说明", 24, 12, 680, 30, 19, v11.icon, true)
  r6(note, "光环需要你当前持有对应武器才会生效", 24, 50, 700, 24, 14, v11.muted)
  r6(note, "警察光环 - 手持 Gun，静默结算，可开启全图杀戮", 24, 78, 700, 24, 14, v11.muted)
  r6(note, "杀手光环 - 手持 Knife，全图模式会瞬移逐个处决", 24, 106, 700, 24, 14, v11.muted)
  r6(note, "杀戮光环 - 按当前持有的武器自动选择攻击方式", 24, 134, 700, 24, 14, v11.muted)
end

do
  local coin = r11(v19[3], "CoinFarm", 30, 0, 764, 360)
  r6(coin, "金币自动拾取", 24, 12, 680, 30, 19, v11.icon, true)
  r12(coin, "自动拾取金币", "开启后无视墙壁直飞最近金币，拾取后立刻转向下一个", 48,
    function() return v9.coinFarm end, function(val) v9.coinFarm = val; v23.coinTarget = nil; v23.coinLast = nil end)
  r32(coin, "飞行速度", "穿墙直飞时的移动速度，越大转向越快", 118, 60, 600, 10,
    function() return v9.coinSpeed end, function(val) v9.coinSpeed = val end,
    function(val) return math.floor(val) .. " 格/秒" end)
  r12(coin, "钱袋满自动关闭", "钱袋装满后自动停止并提示", 202,
    function() return v9.coinAutoStop end, function(val) v9.coinAutoStop = val end)
  r12(coin, "贴脸触碰", "贴到金币位置时补一次触碰判定，提高拾取成功率", 272,
    function() return v9.coinTouch end, function(val) v9.coinTouch = val end)
  v21.coinStatus = r6(coin, "状态：未开启", 24, 342, 700, 24, 14, v11.muted)

  local gun = r11(v19[3], "GunDrop", 30, 372, 764, 250)
  r6(gun, "掉落武器", 24, 12, 680, 30, 19, v11.icon, true)
  r12(gun, "绘制掉落枪", "标记警察倒地后掉在地图里的枪", 48,
    function() return v9.gunESP end, function(val) v9.gunESP = val end)
  r12(gun, "显示距离", "在方框下方显示与你之间的距离", 118,
    function() return v9.gunESPDist end, function(val) v9.gunESPDist = val end)
  r6(gun, "只标记无人持有的枪，玩家手里的枪不会重复绘制", 24, 190, 700, 24, 13, v11.muted)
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
r40 = function(root)
  local best, bestDist = nil, math.huge
  local now = os.clock()
  for _, map in ipairs(workspace:GetChildren()) do
    local container = map:FindFirstChild("CoinContainer")
    if container then
      for _, coin in ipairs(container:GetChildren()) do
        if coin:IsA("BasePart") and coin.Parent then
          local black = v23.coinBlack[coin]
          if not black or black < now then
            local dist = (coin.Position - root.Position).Magnitude
            if dist < bestDist and dist <= 1200 then
              bestDist = dist
              best = coin
            end
          end
        end
      end
    end
  end
  return best, bestDist
end

r39 = function(dt)
  if not v9.coinFarm or not v25.alive then return end
  local now = os.clock()
  local myChar = v5.Character
  local hum = myChar and myChar:FindFirstChildOfClass("Humanoid")
  local root = myChar and myChar:FindFirstChild("HumanoidRootPart")
  if not root or not hum or hum.Health <= 0 then
    v23.coinTarget = nil
    v23.coinLast = nil
    return
  end
  if now - (v23.coinCheck or 0) > 0.6 then
    v23.coinCheck = now
    local main = v6:FindFirstChild("MainGUI")
    local lobby = main and main:FindFirstChild("Lobby")
    local dock = lobby and lobby:FindFirstChild("Dock")
    local bags = dock and dock:FindFirstChild("CoinBags")
    local entry = bags and bags:FindFirstChild("Container") and bags.Container:FindFirstChild("Coin")
    local count = entry and entry:FindFirstChild("Coins")
    local full = entry and entry:FindFirstChild("Full")
    local notif = bags and bags:FindFirstChild("FullBagNotification", true)
    if count then v23.coinBag = count.Text end
    if v9.coinAutoStop and ((full and full.Visible) or (notif and notif.Visible)) then
      v9.coinFarm = false
      v23.coinTarget = nil
      v23.coinLast = nil
      r18()
      r19("钱袋已满", "金币自动拾取已自动关闭", "red")
      return
    end
  end
  local last = v23.coinLast
  if last then
    if last.Parent == nil then
      v23.coinGrabCount = (v23.coinGrabCount or 0) + 1
      v23.coinMiss[last] = nil
      v23.coinLast = nil
    elseif now - (v23.coinLastAt or 0) > 0.45 then
      local miss = (v23.coinMiss[last] or 0) + 1
      v23.coinMiss[last] = miss
      v23.coinBlack[last] = now + (miss >= 2 and 12 or 0.3)
      v23.coinLast = nil
    end
  end
  local target = v23.coinTarget
  if target and not target.Parent then
    target = nil
    v23.coinTarget = nil
  end
  if not target then
    target = r40(root)
    v23.coinTarget = target
  end
  if not target then
    v23.coinDist = nil
    v23.coinDir = nil
    return
  end
  local rs = v23.coinRS
  if not rs then
    rs = game:GetService("ReplicatedStorage")
    v23.coinRS = rs
  end
  local remotes = rs:FindFirstChild("Remotes")
  local gameplay = remotes and remotes:FindFirstChild("Gameplay")
  local getCoin = gameplay and gameplay:FindFirstChild("GetCoin")
  local dest = target.Position + Vector3.new(0, 1.2, 0)
  local delta = dest - root.Position
  local dist = delta.Magnitude
  local picked = 0
  while dist <= 5 and picked < 5 do
    if v9.coinTouch then
      pcall(function() firetouchinterest(target, root, 1) end)
      pcall(function() firetouchinterest(target, root, 0) end)
    end
    if getCoin and getCoin:IsA("RemoteEvent") then
      pcall(function() getCoin:FireServer(target) end)
    end
    v23.coinBlack[target] = now + 0.3
    v23.coinLast = target
    v23.coinLastAt = now
    v23.coinTarget = nil
    picked = picked + 1
    target = r40(root)
    if not target then break end
    v23.coinTarget = target
    dest = target.Position + Vector3.new(0, 1.2, 0)
    delta = dest - root.Position
    dist = delta.Magnitude
  end
  if not target then
    v23.coinDist = nil
    v23.coinDir = nil
    return
  end
  v23.coinDist = dist
  local want = delta.Magnitude > 0.001 and delta.Unit or v23.coinDir
  local cur = v23.coinDir
  if cur and want then
    local blend = math.min(1, dt * 16)
    local mixed = cur * (1 - blend) + want * blend
    cur = mixed.Magnitude > 0.001 and mixed.Unit or want
  else
    cur = want
  end
  v23.coinDir = cur
  local speed = math.max(v9.coinSpeed, 40)
  local stepDist = math.min(dist, speed * dt)
  if cur and stepDist > 0 then
    pcall(function()
      root.CFrame = CFrame.new(root.Position + cur * stepDist) * root.CFrame.Rotation
      root.AssemblyLinearVelocity = Vector3.zero
    end)
  end
end

r41 = function()
  v7 = workspace.CurrentCamera
  if not v7 then return end
  if not v9.gunESP then
    for _, entry in pairs(v31) do
      entry.box.Visible = false
      entry.label.Visible = false
      entry.dist.Visible = false
    end
    return
  end
  local camPos = v7.CFrame.Position
  local seen = {}
  local function check(tool)
    if not tool:IsA("Tool") or tool.Name ~= "Gun" then return end
    local p = tool.Parent
    while p and p ~= workspace do
      if p:IsA("Backpack") then return end
      if v1:GetPlayerFromCharacter(p) then return end
      p = p.Parent
    end
    local handle = tool:FindFirstChild("Handle") or tool:FindFirstChildWhichIsA("BasePart")
    if not handle then return end
    local entry = v31[tool]
    if not entry then
      entry = { box = Drawing.new("Square"), label = Drawing.new("Text"), dist = Drawing.new("Text") }
      entry.box.Thickness = 2
      entry.box.Filled = false
      entry.box.Color = Color3.fromRGB(255, 205, 90)
      entry.label.Size = 13
      entry.label.Center = true
      entry.label.Outline = true
      entry.label.Color = Color3.fromRGB(255, 205, 90)
      entry.label.Text = "掉落枪"
      entry.dist.Size = 12
      entry.dist.Center = true
      entry.dist.Outline = true
      entry.dist.Color = Color3.fromRGB(255, 226, 160)
      v31[tool] = entry
    end
    seen[tool] = true
    local pos = handle.Position
    local dist3 = (camPos - pos).Magnitude
    local sp = v7:WorldToViewportPoint(pos + Vector3.new(0, 1, 0))
    local fp = v7:WorldToViewportPoint(pos - Vector3.new(0, 1, 0))
    if dist3 <= v9.maxDist and sp.Z > 0 and fp.Z > 0 then
      local h = math.max(14, math.abs(fp.Y - sp.Y))
      local w = math.max(12, h * 0.9)
      entry.box.Size = Vector2.new(w, h)
      entry.box.Position = Vector2.new(sp.X - w / 2, sp.Y)
      entry.box.Visible = true
      entry.label.Position = Vector2.new(sp.X, sp.Y - 19)
      entry.label.Visible = true
      entry.dist.Position = Vector2.new(sp.X, sp.Y + h + 2)
      entry.dist.Text = string.format("%d m", math.floor(dist3))
      entry.dist.Visible = v9.gunESPDist
    else
      entry.box.Visible = false
      entry.label.Visible = false
      entry.dist.Visible = false
    end
  end
  for _, node in ipairs(workspace:GetChildren()) do
    if node:IsA("Tool") then check(node) end
    if node:IsA("Model") then
      for _, child in ipairs(node:GetChildren()) do
        if child:IsA("Tool") then check(child) end
      end
    end
  end
  for tool, entry in pairs(v31) do
    if not seen[tool] then
      entry.box.Visible = false
      entry.label.Visible = false
      entry.dist.Visible = false
      if not tool.Parent then
        pcall(function()
          entry.box:Remove()
          entry.label:Remove()
          entry.dist:Remove()
        end)
        v31[tool] = nil
      end
    end
  end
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
  else
    for _, d in pairs(v22) do r22(d) end
    v28.murderer, v28.sheriff, v28.innocent, v28.total = 0, 0, 0, 0
  end

  r35(dt)
  r39(dt)
  r41()

  statusClock = statusClock + dt
  if statusClock >= 0.4 then
    statusClock = 0
    if v9.espEnabled then
      v21.idleHealth.Text = v28.murderer .. "杀/" .. v28.sheriff .. "警/" .. v28.innocent .. "民"
    else
      v21.idleHealth.Text = "OFF"
    end
    if v21.coinStatus then
      local text = "状态：未开启"
      if v9.coinFarm then
        if v23.coinTarget then
          text = "状态：穿墙直飞 · 距离 " .. string.format("%d m", math.floor(v23.coinDist or 0))
        else
          text = "状态：搜索金币中"
        end
        if (v23.coinGrabCount or 0) > 0 then
          text = text .. "    已拾 " .. v23.coinGrabCount
        end
      end
      if v23.coinBag then text = text .. "    钱袋 " .. v23.coinBag end
      v21.coinStatus.Text = text
    end
    local myRole, myWeapon = r37()
    if myWeapon then
      v21.idleDot.BackgroundColor3 = r25(myRole)
    elseif v9.espEnabled then
      v21.idleDot.BackgroundColor3 = v28.murderer > 0 and v11.islandRed or v11.islandGreen
    else
      v21.idleDot.BackgroundColor3 = v11.islandMuted
    end
  end

  r20()
  v21.alert.Visible = v23.view == "alert" or v21.alert.GroupTransparency < 0.999
  v21.idle.Visible = v23.view == "idle" or v21.idle.GroupTransparency < 0.999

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
  r26()
  for _, entry in pairs(v31) do
    for _, obj in pairs(entry) do pcall(function() obj:Remove() end) end
  end
  table.clear(v31)
  v23.coinTarget = nil
  v23.coinLast = nil
  table.clear(v23.coinBlack)
  table.clear(v23.coinMiss)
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
  if v8.AuroraMM2Cleanup == r29 then v8.AuroraMM2Cleanup = nil end
end

v8.AuroraMM2Cleanup = r29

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
    if v25.alive then r19("脚本已就绪", "杀手 / 警察 / 平民 识别已启动", "green") end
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
    Title = "LA HUB · 破坏者谜团", Icon = "skull", Author = "LA HUB",
    Folder = "LAHub_MM2WindUI", Size = UDim2.fromOffset(560, 470),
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
    local tab=Window:Tab({Title="透视",Icon="eye",Desc="ESP · 角色识别"})
    T(tab,"espEnabled","绘制总开关","启用穿墙透视")
    T(tab,"showMurderer","绘制杀手","标记杀手")
    T(tab,"showSheriff","绘制警察","标记警察")
    T(tab,"showInnocent","绘制平民","标记平民")
    T(tab,"box","方框","绘制角色方框")
    T(tab,"health","血条","绘制血量")
    T(tab,"nameText","名字","显示名称")
    T(tab,"distance","距离","显示距离")
    T(tab,"tracer","指示线","绘制追踪线")
    S(tab,"boxThick","方框粗细","线条粗细",1,6,1)
    S(tab,"maxDist","最大距离","ESP 生效距离",50,1000,10)
end
do
    local tab=Window:Tab({Title="光环",Icon="zap",Desc="杀戮 · 警察 · 杀手"})
    T(tab,"killAura","启用杀戮光环","自动击杀最近目标")
    S(tab,"killRange","杀戮范围","光环生效距离",5,150,5)
    S(tab,"killRate","杀戮频率","每秒触发次数",1,20,1)
    T(tab,"sheriffAura","启用警察光环","警察自动开火")
    S(tab,"sheriffRange","警察范围","警察光环距离",20,300,10)
    S(tab,"sheriffRate","警察频率","每秒触发次数",1,15,1)
    T(tab,"murdererAura","启用杀手光环","杀手自动攻击")
    S(tab,"murdererRange","杀手范围","杀手光环距离",5,100,5)
    S(tab,"murdererRate","杀手频率","每秒触发次数",1,20,1)
end
do
    local tab=Window:Tab({Title="枪械",Icon="crosshair",Desc="静默 · 全图"})
    T(tab,"silentGun","静默击杀","静默开火命中目标")
    T(tab,"fullMapGun","全图杀戮","无视距离锁定目标")
    T(tab,"gunESP","绘制掉落枪","标记地面枪械")
    T(tab,"gunESPDist","显示距离","枪械显示距离")
end
do
    local tab=Window:Tab({Title="金币",Icon="coins",Desc="自动拾取 · 飞行"})
    T(tab,"coinFarm","自动拾取金币","自动收集掉落金币")
    S(tab,"coinSpeed","飞行速度","拾取飞行速度",100,600,20)
    T(tab,"coinAutoStop","钱袋满自动关闭","容量满后停止")
    T(tab,"coinTouch","贴脸触碰","近距离直接触碰拾取")
end

