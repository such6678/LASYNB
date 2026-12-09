local PL = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RUN = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local SRC = RS:WaitForChild("src", 20)

local cfg = { god = false, stamina = false }
local st = { healed = 0, refilled = 0, dashed = 0 }
local win = nil
local world = nil
local lpe = nil
local COMPS = nil
local PAIR = nil

local function notify(t, c, d)
  if not win then
    return
  end
  pcall(function()
    win:Notify({ Title = t, Content = c, Duration = d or 3 })
  end)
end

local function findCtx()
  for _, v in pairs(getgc(true)) do
    if type(v) == "function" then
      local ok, ups = pcall(getupvalues, v)
      if ok then
        for _, u in ipairs(ups) do
          if type(u) == "table" then
            local rep = rawget(u, "replicator")
            if type(rep) == "table" and rawget(rep, "world") ~= nil then
              return u
            end
          end
        end
      end
    end
  end
  return nil
end

local function bindWorld()
  if world and lpe and COMPS and PAIR then
    return true
  end
  if not SRC then
    return false
  end
  local okc, comps = pcall(require, SRC.ecs.components)
  if not okc then
    return false
  end
  local okj, jecs = pcall(require, SRC.vendor.jecs)
  if not okj or type(jecs) ~= "table" or type(jecs.pair) ~= "function" then
    return false
  end
  local ctx = findCtx()
  if not ctx then
    return false
  end
  world = ctx.replicator.world
  lpe = ctx.local_player_entity
  COMPS = comps
  PAIR = jecs.pair
  return world ~= nil and lpe ~= nil
end

local function applyGod()
  if not world:has(lpe, COMPS.Invulnerable) then
    world:add(lpe, COMPS.Invulnerable)
    st.healed = st.healed + 1
  end
  local key = PAIR(COMPS.Expire, COMPS.Invulnerable)
  local cur = world:get(lpe, key)
  if not cur or cur.after - os.clock() < 3600 then
    world:set(lpe, key, { from = os.clock(), after = os.clock() + 86400 })
  end
  local hp = world:get(lpe, COMPS.Health)
  if hp and hp.value < hp.max then
    world:set(lpe, COMPS.Health, { value = hp.max, max = hp.max })
  end
end

local function clearGod()
  if world:has(lpe, COMPS.Invulnerable) then
    world:remove(lpe, COMPS.Invulnerable)
    local key = PAIR(COMPS.Expire, COMPS.Invulnerable)
    pcall(function()
      world:remove(lpe, key)
    end)
  end
end

local function fillEnergy()
  local en = world:get(lpe, COMPS.Energy)
  if en and en.value < en.max then
    world:set(lpe, COMPS.Energy, { value = en.max, fill_rate = en.fill_rate, max = en.max })
    st.refilled = st.refilled + 1
  end
end

local function fillDashes()
  local dc = world:get(lpe, COMPS.DashCounter)
  if dc and dc.count < dc.max then
    world:set(lpe, COMPS.DashCounter, {
      sleep = false,
      last_update = os.clock(),
      count = dc.max,
      interval = dc.interval,
      max = dc.max,
    })
    st.dashed = st.dashed + 1
  end
end

local function keepFull()
  if not world or not lpe or not COMPS or not PAIR then
    return
  end
  if cfg.god then
    applyGod()
  end
  if cfg.stamina then
    fillEnergy()
    fillDashes()
  end
end

local function buildUI()
  local chunk = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/download/1.6.66/main.lua"))
  if not chunk then
    error("WindUI 加载失败")
  end
  pcall(setfenv, chunk, getfenv(1))
  local W = chunk()
  local w = W:CreateWindow({
    Title = "像素之刃",
    Icon = "shield",
    Author = "LA HUB",
    Folder = "PixelBlade",
    Size = UDim2.fromOffset(500, 360),
  })
  win = w
  local tab = w:Tab({ Title = "功能", Icon = "shield" })

  local s1 = tab:Section({ Title = "无敌" })
  s1:Toggle({
    Title = "启用无敌",
    Desc = "挂载游戏原生无敌状态，免疫一切伤害",
    Value = false,
    Callback = function(v)
      cfg.god = v
      if v then
        if not bindWorld() then
          notify("无敌", "正在绑定游戏世界，请稍候", 3)
        end
      elseif world and lpe and COMPS and PAIR then
        pcall(clearGod)
      end
      notify("无敌", v and "已开启" or "已关闭", 2)
    end,
  })

  local s2 = tab:Section({ Title = "无限体力" })
  s2:Toggle({
    Title = "启用无限体力",
    Desc = "体力常满，冲刺次数常满（无冷却）",
    Value = false,
    Callback = function(v)
      cfg.stamina = v
      if v and not bindWorld() then
        notify("无限体力", "正在绑定游戏世界，请稍候", 3)
      end
      notify("无限体力", v and "已开启（含冲刺无冷却）" or "已关闭", 2)
    end,
  })

  local s3 = tab:Section({ Title = "状态" })
  s3:Button({
    Title = "查看状态",
    Desc = "显示血量、体力、冲刺次数与无敌状态",
    Callback = function()
      if not bindWorld() then
        notify("状态", "尚未绑定游戏世界", 3)
        return
      end
      local hp = world:get(lpe, COMPS.Health)
      local en = world:get(lpe, COMPS.Energy)
      local dc = world:get(lpe, COMPS.DashCounter)
      notify("状态", ("血量 %.0f/%.0f · 体力 %.0f/%.0f · 冲刺 %d/%d · 无敌 %s"):format(
        hp and hp.value or 0,
        hp and hp.max or 0,
        en and en.value or 0,
        en and en.max or 0,
        dc and dc.count or 0,
        dc and dc.max or 0,
        tostring(world:has(lpe, COMPS.Invulnerable))
      ), 4)
    end,
  })
end

local function boot()
  pcall(buildUI)
  bindWorld()
  RUN.Heartbeat:Connect(function()
    if not world then
      bindWorld()
    end
    keepFull()
  end)
  UIS.InputBegan:Connect(function(i, p)
    if p then
      return
    end
    if i.KeyCode == Enum.KeyCode.RightShift then
      cfg.god = not cfg.god
      if not cfg.god and world and COMPS and PAIR then
        pcall(clearGod)
      end
      notify("无敌", cfg.god and "已开启" or "已关闭", 2)
    elseif i.KeyCode == Enum.KeyCode.RightAlt then
      cfg.stamina = not cfg.stamina
      notify("无限体力", cfg.stamina and "已开启（含冲刺无冷却）" or "已关闭", 2)
    end
  end)
end

boot()
return "loaded"
