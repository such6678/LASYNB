--[[
  PRISON HUB v2 · 监狱生活 (Prison Life, place 155615604)

  · 面板：WindUI（开源原版，不改样式），右上角标题栏自带收起按钮
  · 不转相机：静默自动攻击，直接向 ShootEvent 发包
      ShootEvent:FireServer({ { 头部起点, 命中点, 命中部件 } })
    （和游戏原版 GunController 完全一致的参数结构）
  · 伤害结算：直接上报要打的那个部件（UpperTorso / Torso / HumanoidRootPart），
    服务端按部件扣血，不再靠本地射线"擦到护栏就算空"
  · 攻击距离：150 格，只打最近的一个人
  · 射速：按枪自己的 FireRate 连发，没有任何额外等待
  · 换弹：弹匣见底立刻补，远程调用不占主线程，补完当帧继续打
  · 3D 透视：世界空间 Beam 沿骨骼描角色 + 穿墙轮廓 + 头顶信息
  · 弹道特效：枪口 → 真实命中点，直线；另可叠加一根白色细直线
  · 玩家：移动速度、跳跃高度、穿墙
]]

if getgenv().PRISON_DESTROY then pcall(getgenv().PRISON_DESTROY) end

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local VIM        = game:GetService("VirtualInputManager")
local RS         = game:GetService("ReplicatedStorage")
local Tween      = game:GetService("TweenService")

local lp  = Players.LocalPlayer
local cam = workspace.CurrentCamera
local nc  = newcclosure or function(f) return f end

local GUN_REMOTES = RS:FindFirstChild("GunRemotes")
local ShootEvent  = GUN_REMOTES and GUN_REMOTES:FindFirstChild("ShootEvent")
local ReloadFn    = GUN_REMOTES and GUN_REMOTES:FindFirstChild("FuncReload")

local playKillSound

--============================================================
-- 配置
--============================================================
local CFG = {
    esp          = true,
    espRange     = 400,
    espBones     = true,
    espHighlight = true,
    espInfo      = true,
    espColor     = Color3.fromRGB(255, 70, 85),
    teamColor    = Color3.fromRGB(90, 220, 160),
    espTeam      = false,     -- 队友是否也描边（灰色系）
    espAll       = true,      -- 透视显示所有人，按职业上色
    guardColor   = Color3.fromRGB(80, 170, 255),   -- 警察 蓝
    inmateColor  = Color3.fromRGB(240, 180, 70),   -- 犯人 橙
    maxEsp       = 14,

    autoAttack   = true,
    attackRange  = 150,       -- 最大攻击距离（超出 150 格一律不打）
    nearestOnly  = true,      -- 只打最近的那一个，不换更远的目标
    attackDelay  = 0,         -- 攻击间隔：0 = 不等待，能开就开
    lead         = 0,         -- 预瞄补偿（秒）：服务端会核对上报点是否真在部件上，带偏反而全空
    lagComp      = 0.07,      -- 起点延迟补偿（秒）：服务端看到的你比本地慢一截，高速移动时用这个对齐
    fireCooldown = 0.01,      -- 发送间隔下限：低于枪械射速时无效，调大可主动放慢
    autoReload   = true,
    infiniteAmmo = false,     -- 无限子弹：伪造弹药会被服务端丢弃，默认关闭
    reloadCap    = 1,         -- 换弹状态最长锁定 1 秒（之后立刻恢复攻击判定）
    teamCheck    = true,
    onlyCriminals= true,      -- 只打罪犯；其他人先动手才还击
    visibleOnly  = true,      -- 服务端会自己打射线，隔墙打只扣子弹不掉血

    tracer       = true,
    tracerColor  = Color3.fromRGB(255, 60, 70),
    tracerLine   = true,      -- 白色直线弹道：和上面那条红光是两套，各画各的
    silent       = true,      -- 静默：不转相机，直接发包

    spin         = true,      -- 角色自转：只转模型朝向，相机视角不动
    spinSpeed    = 3.0,       -- 自转速度（弧度/秒），越大转越快

    walkSpeedOn  = false,
    walkSpeed    = 60,        -- 移动速度（格/秒）
    jumpOn       = false,
    jumpHeight   = 20,        -- 跳跃高度（格）
    noclip       = false,     -- 穿墙：本机关掉自己所有碰撞，服务端不管客户端碰撞
    removeDoors  = false,     -- 删除全部门：持续关掉门部件的碰撞

    -- 传送点（实测坐标，落地稳定）
    jailPos      = Vector3.new(-975, 106, 2058),   -- 罪犯出生点
    courtyardPos = Vector3.new(842, 99, 2478),     -- 操场出生点（实测落地 drift=0）
    noFireRate   = true,      -- 按枪的真实射速连发，不再额外加延迟
    killSound    = true,      -- 击败音效

    autoArrest   = false,     -- 全图抓捕：自动传送到罪犯身边并拘捕
    arrestRange  = 6,         -- 停在距目标多远的位置（服务端校验要求 7.5 以内）
    arrestDelay  = 0.25,      -- 两次拘捕请求的最小间隔（秒）
    lootGuns     = { "Remington 870", "AK-47", "MP5" },  -- 三个按钮分别对应这三把（游戏里没有 Thompson，MP5 是唯一冲锋枪）
    lootWant     = nil,       -- 当前正在取的那把枪（按钮点下后设值）
    lootReturn   = true,      -- 取到后返回开始时的位置
}

local S = {
    destroyed = false,
    esp = {},
    lastFire = 0,
    shots = 0,
    reloading = false,
    target = nil,
    avoid = {},       -- 打不到的目标 -> 冷却到期时间
    missStreak = 0,
    hits = 0,
    misses = 0,
    rangeStat = {},   -- 距离分段命中统计：{ shots, hits }
    blocked = {},     -- 目标被遮挡次数
    hpSeen = {},      -- 目标 -> 上次血量（用于掉血提示）
    dmg = 0,          -- 累计造成伤害
    spinAutoOff = false,  -- 是否为了自转关掉了 AutoRotate（用于恢复）
    wsBase = nil,     -- 开启移速前的原值，关掉时还原
    jumpBase = nil,   -- 开启跳跃前的原值
    jumpUsePower = nil,
    lootBusy = false,
    lootHome = nil,   -- 刷枪开始时的位置
    arrestTarget = nil,
    arrestTries = nil,
    avoidArrest = {},
    lastCuffTry = nil,
    noclipY = nil,
    lock = nil,
    lockPart = nil,
    lockAt = 0,
    shotAt = 0,
    shotAtTime = 0,
    shotAtTarget = nil,
}

--============================================================
-- 调试环形日志（只占内存，不画任何东西）：getgenv().PRISON_LOG
--============================================================
local LOG = {}
getgenv().PRISON_LOG = LOG
local function dbg(tag, dist, kind)
    LOG[#LOG + 1] = string.format("%s d=%.1f %s", tostring(kind), tonumber(dist) or 0, tostring(tag))
    while #LOG > 60 do table.remove(LOG, 1) end
end

local function bucketOf(d)
    if d <= 50 then return "0-50" end
    if d <= 100 then return "50-100" end
    if d <= 200 then return "100-200" end
    if d <= 400 then return "200-400" end
    if d <= 800 then return "400-800" end
    return "800+"
end

local conns = {}
local function track(c) conns[#conns + 1] = c; return c end

--============================================================
-- 基础
--============================================================
local function humOf(m) return m and m:FindFirstChildOfClass("Humanoid") end
local function rootOf(m) return m and (m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Torso")) end

local function isTeammate(p)
    if not p or p == lp then return true end
    local a = lp.Team and lp.Team.Name
    local b = p.Team and p.Team.Name
    if a and b then return a == b end
    return false
end

--============================================================
-- 敌对判定：默认只打罪犯，其他人先动手才还击
--============================================================
local aggression = {}   -- Player -> 威胁到期时间
local hpSnap = {}       -- Player -> 上次血量

local function gunInHand(p)
    local c = p and p.Character
    if not c then return nil end
    for _, t in ipairs(c:GetChildren()) do
        if t:IsA("Tool") and t:GetAttribute("ToolType") == "Gun" then return t end
    end
    return nil
end

local function gunAim(t)
    local m = t and (t:FindFirstChild("Muzzle") or t:FindFirstChild("Handle"))
    if not m then return nil, nil end
    return m.CFrame.LookVector, m.Position
end

local function isAggressive(p)
    -- 游戏自带标记：犯人一旦袭警/伤人，服务端会在他 Character 上写 Hostile=true
    local c = p.Character
    if c and c:GetAttribute("Hostile") == true then return true end
    local exp = aggression[p]
    if exp and exp > os.clock() then return true end
    -- 拿枪指着我的，直接算先动手
    local myChar = lp.Character
    local myHead = myChar and myChar:FindFirstChild("Head")
    if not myHead then return false end
    local t = gunInHand(p)
    if not t then return false end
    local look, from = gunAim(t)
    if not look or not from then return false end
    local d = myHead.Position - from
    if d.Magnitude > 70 then return false end
    return look:Dot(d.Unit) > 0.8
end

-- 有人掉血 -> 找出附近枪口对着他的人，标记为攻击者（20 秒内可打）
local function scanAggression(now)
    for _, p in ipairs(Players:GetPlayers()) do
        local h = humOf(p.Character)
        if h then
            local prev = hpSnap[p]
            if prev and h.Health < prev - 0.5 and h.Health > 0 then
                local vr = rootOf(p.Character)
                if vr then
                    for _, q in ipairs(Players:GetPlayers()) do
                        if q ~= p then
                            local qt = gunInHand(q)
                            if qt then
                                local look, from = gunAim(qt)
                                if from then
                                    local d = vr.Position - from
                                    local near = d.Magnitude
                                    if near < 25 or (near < 90 and look and look:Dot(d.Unit) > 0.7) then
                                        aggression[q] = now + 20
                                    end
                                end
                            end
                        end
                    end
                end
            end
            hpSnap[p] = h.Health
        else
            hpSnap[p] = nil
        end
    end
end

local function damageable(p)
    local c = p and p.Character
    if not c then return false end
    if c:FindFirstChildOfClass("ForceField") then return false end
    local h = humOf(c)
    if not h or h.Health <= 0 then return false end
    local mine = lp.Team and lp.Team.Name
    local theirs = p.Team and p.Team.Name
    if mine and theirs and mine == theirs then return false end
    if mine == "Guards" and theirs == "Inmates" and c:GetAttribute("Hostile") ~= true then return false end
    if theirs == "Neutral" then return false end
    return true
end

local function isEnemy(p)
    if not p or p == lp then return false end
    if not CFG.teamCheck then return true end
    if not damageable(p) then return false end

    local t = p.Team and p.Team.Name
    if t == "Criminals" then return true end          -- 罪犯：直接打
    if t == "Inmates" then return true end            -- 已过 Hostile 门槛，服务端会结算
    if t == "Guards" and lp.Team and lp.Team.Name ~= "Guards" then return true end  -- 非警察可还击警察
    if CFG.onlyCriminals then
        return isAggressive(p)                        -- 其他人：先动手才还击
    end
    return true
end

getgenv().PRISON_IS_ENEMY = isEnemy
getgenv().PRISON_AGGRO = aggression

--============================================================
-- 枪械（全部从游戏属性读，适配所有枪）
--============================================================
local function isGun(t)
    if not t or not t:IsA("Tool") then return false end
    if t:GetAttribute("ToolType") == "Gun" then return true end
    return t:FindFirstChild("Muzzle") ~= nil
end

local fireRateBase = {}
local function baseFireRate(t)
    local fr = tonumber(t:GetAttribute("FireRate")) or 0.2
    if fr >= 0.05 then fireRateBase[t.Name] = fr end
    return fireRateBase[t.Name] or fr
end

local function gunRank(t)
    local b = t:GetAttribute("Behavior")
    if b == "Taser" then return 0 end
    local dmg = tonumber(t:GetAttribute("Damage")) or 10
    local pellets = tonumber(t:GetAttribute("ProjectileCount")) or 1
    local fr = baseFireRate(t) + (tonumber(t:GetAttribute("ChargeTime")) or 0)
    local dps = dmg * pellets / math.max(fr, 0.05)
    if b == "Shotgun" then dps = dps * 0.45 end
    return dps
end

local function equippedGun()
    local ch = lp.Character
    if not ch then return nil end
    local best, bestR
    for _, c in ipairs(ch:GetChildren()) do
        if isGun(c) then
            local r = gunRank(c)
            if not bestR or r > bestR then best, bestR = c, r end
        end
    end
    return best
end

local lastEquipTry = 0
local function ensureGun()
    local g = equippedGun()
    if g then return g end
    local hum = humOf(lp.Character)
    local bp = lp:FindFirstChildOfClass("Backpack")
    if not (hum and bp) then return nil end
    local best, bestR
    for _, c in ipairs(bp:GetChildren()) do
        if isGun(c) then
            local r = gunRank(c)
            if not bestR or r > bestR then best, bestR = c, r end
        end
    end
    if best then
        -- 装备请求做 0.15 秒防抖，避免每帧刷同一个包；
        -- 不等 EquipTool 的复制回来（那会让渲染线程卡住），下一帧自然就能用上
        local now = os.clock()
        if now - lastEquipTry > 0.15 then
            lastEquipTry = now
            pcall(function() hum:EquipTool(best) end)
        end
        if best.Parent == lp.Character then return best end
    end
    return nil
end

local function muzzleOf(tool)
    if not tool then return nil end
    local m = tool:FindFirstChild("Muzzle")
    if m and m:IsA("BasePart") then return m end
    local h = tool:FindFirstChild("Handle")
    if h and h:IsA("BasePart") then return h end
    return nil
end

local function ammoOf(tool)
    -- 只认服务端同步的 CurrentAmmo。Local_CurrentAmmo 是客户端预测值，
    -- 被本地改写后会长驻 999，拿它判断永远等不到空仓，换弹就永远不触发。
    return tool:GetAttribute("CurrentAmmo")
end

local function tryReload(tool)
    -- 换弹走游戏自己的 FuncReload，服务端才会把账本补满。
    -- 实测：本地伪造 CurrentAmmo 会被服务端回写覆盖，靠伪造弹药撑不住连发。
    -- 这里只发一次请求，由攻击循环每帧看"有弹了没"，补完当帧继续打。
    if not CFG.autoReload or not ReloadFn or not tool then return end
    local now = os.clock()
    if S.reloadAsked and now - S.reloadAsked < 0.35 then return end
    S.reloadAsked = now
    S.reloadAt = now
    S.reloading = true
    S.reloadUntil = now + (CFG.reloadCap or 1)

    task.spawn(function()
        pcall(function() ReloadFn:InvokeServer() end)
        if S.reloadAt == now then
            S.reloading = false
            S.reloadUntil = nil
        end
    end)
end

-- 换弹守夜：只要弹匣见底就立刻补，不占用攻击循环
local function reloadKeeper()
    if CFG.infiniteAmmo then return end
    if not CFG.autoReload or S.destroyed then return end
    local g = equippedGun()
    if not g then return end
    local a = ammoOf(g)
    local maxAmmo = tonumber(g:GetAttribute("MaxAmmo")) or 0
    if a == nil then return end
    -- 实测：弹匣见底时服务端会自己重发满弹，主动换弹只在还有余弹时才有意义。
    -- 阈值取 1/4，太早补会白丢剩余子弹，太晚补会卡在残弹上打不出伤害。
    local low = maxAmmo > 0 and a <= math.max(1, math.floor(maxAmmo * 0.25))
    if low then
        tryReload(g)
    end
end

--============================================================
-- 3D 透视
--============================================================
local PART_NAMES = {
    "Head", "UpperTorso", "LowerTorso", "Torso",
    "LeftUpperArm", "LeftLowerArm", "LeftHand", "Left Arm",
    "RightUpperArm", "RightLowerArm", "RightHand", "Right Arm",
    "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "Left Leg",
    "RightUpperLeg", "RightLowerLeg", "RightFoot", "Right Leg",
    "HumanoidRootPart",
}

local BONES_R15 = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"},
}

local BONES_R6 = {
    {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"},
    {"Torso", "Left Leg"}, {"Torso", "Right Leg"},
}

local function makeEsp(ch)
    local folder = Instance.new("Folder")
    folder.Name = "PH3D_" .. ch.Name
    folder.Parent = workspace

    local anchor = Instance.new("Part")
    anchor.Size = Vector3.new(0.2, 0.2, 0.2)
    anchor.Transparency = 1
    anchor.Anchored = true
    anchor.CanCollide = false
    anchor.CanQuery = false
    anchor.CanTouch = false
    anchor.Massless = true
    anchor.Parent = folder

    local parts = {}
    for _, n in ipairs(PART_NAMES) do
        local p = ch:FindFirstChild(n)
        if p and p:IsA("BasePart") then parts[n] = p end
    end

    local obj = { folder = folder, anchor = anchor, parts = parts, edges = {}, ch = ch }

    for _, e in ipairs(BONES_R15) do
        local a0 = Instance.new("Attachment"); a0.Parent = anchor
        local a1 = Instance.new("Attachment"); a1.Parent = anchor
        local beam = Instance.new("Beam")
        beam.Attachment0 = a0
        beam.Attachment1 = a1
        beam.Width0 = 0.12
        beam.Width1 = 0.12
        beam.Color = ColorSequence.new(CFG.espColor)
        beam.LightEmission = 1
        beam.LightInfluence = 0
        beam.FaceCamera = true
        beam.Segments = 1
        beam.Transparency = NumberSequence.new(0.1)
        beam.Enabled = false
        beam.Parent = anchor
        obj.edges[#obj.edges + 1] = { a0 = a0, a1 = a1, beam = beam, e = e }
    end

    if CFG.espHighlight then
        local hl = Instance.new("Highlight")
        hl.Adornee = ch
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.FillTransparency = 1
        hl.OutlineTransparency = 0.05
        hl.OutlineColor = CFG.espColor
        hl.Parent = folder
        obj.hl = hl
    end

    if CFG.espInfo then
        local bb = Instance.new("BillboardGui")
        bb.Adornee = ch:FindFirstChild("Head") or rootOf(ch)
        bb.Size = UDim2.fromOffset(190, 40)
        bb.StudsOffsetWorldSpace = Vector3.new(0, 1.6, 0)
        pcall(function() bb.AlwaysOnTop = true end)
        bb.MaxDistance = CFG.espRange
        bb.Parent = folder

        local txt = Instance.new("TextLabel")
        txt.BackgroundTransparency = 1
        txt.Size = UDim2.fromScale(1, 1)
        txt.Font = Enum.Font.GothamBold
        txt.TextSize = 13
        txt.TextColor3 = CFG.espColor
        txt.TextStrokeTransparency = 0.3
        txt.Text = ""
        txt.Parent = bb
        obj.billboard, obj.text = bb, txt
    end

    return obj
end

local function destroyEsp(obj)
    if obj then pcall(function() obj.folder:Destroy() end) end
end

local function refreshParts(obj, ch)
    for _, n in ipairs(PART_NAMES) do
        local p = ch:FindFirstChild(n)
        if p and p:IsA("BasePart") then obj.parts[n] = p end
    end
end

local function teamColorOf(p)
    local t = p.Team and p.Team.Name
    if t == "Criminals" then return CFG.espColor end
    if t == "Guards" then return CFG.guardColor end
    if t == "Inmates" then return CFG.inmateColor end
    return Color3.fromRGB(200, 200, 200)
end

local function teamTagOf(p)
    local t = p.Team and p.Team.Name
    if t == "Criminals" then return "罪" end
    if t == "Guards" then return "警" end
    if t == "Inmates" then return "犯" end
    return "?"
end

local function updateEspObj(obj, ch, dist, color, tag)
    local parts = obj.parts
    local bones = (parts["UpperTorso"] or parts["LowerTorso"]) and BONES_R15 or BONES_R6
    local idx = 1
    for _, e in ipairs(bones) do
        local a, b = parts[e[1]], parts[e[2]]
        local item = obj.edges[idx]
        if item then
            if a and b and CFG.espBones then
                item.a0.WorldPosition = a.Position
                item.a1.WorldPosition = b.Position
                item.beam.Color = ColorSequence.new(color)
                item.beam.Enabled = true
            else
                item.beam.Enabled = false
            end
        end
        idx = idx + 1
    end
    for i = idx, #obj.edges do obj.edges[i].beam.Enabled = false end

    if obj.hl then obj.hl.OutlineColor = color end
    if obj.text then
        local h = humOf(ch)
        obj.text.TextColor3 = color
        local pre = tag and ("[" .. tag .. "] ") or ""
        obj.text.Text = string.format("%s%s  %d%%  %dm", pre, ch.Name, h and math.floor(h.Health) or 0, math.floor(dist))
    end
end

--============================================================
-- 3D 弹道
--============================================================
local FX, FX_ANCHOR
local function ensureFx()
    if FX and FX.Parent then return true end
    local ok = pcall(function()
        local f = Instance.new("Folder")
        f.Name = "PHFx"
        f.Parent = workspace
        local a = Instance.new("Part")
        a.Anchored = true
        a.CanCollide = false
        a.CanQuery = false
        a.CanTouch = false
        a.Transparency = 1
        a.Size = Vector3.new(0.2, 0.2, 0.2)
        a.Parent = f
        FX, FX_ANCHOR = f, a
    end)
    return ok
end

local function spawnTracer(fromPos, toPos)
    if not CFG.tracer then return end
    if not ensureFx() then return end
    local dist = (toPos - fromPos).Magnitude
    if dist < 1 then return end

    -- 连发时如果每发都画一条 12 段×3 层的 Beam，一秒能堆上千个实例，客户端直接卡死。
    -- 这里限流 + 只画一根直线，视觉一样是"枪口到命中点"，但开销降到 1/20。
    local now = os.clock()
    if now - (S.lastTracer or 0) < 0.03 then return end
    S.lastTracer = now
    if #FX:GetChildren() > 90 then return end

    pcall(function()
        local a0 = Instance.new("Attachment")
        a0.Parent = FX_ANCHOR
        a0.WorldPosition = fromPos
        local a1 = Instance.new("Attachment")
        a1.Parent = FX_ANCHOR
        a1.WorldPosition = toPos

        local glow = Instance.new("Beam")
        glow.Attachment0 = a0
        glow.Attachment1 = a1
        glow.Color = ColorSequence.new(CFG.tracerColor)
        glow.Width0 = 2.2
        glow.Width1 = 1.2
        glow.LightEmission = 1
        glow.LightInfluence = 0
        glow.FaceCamera = true
        glow.Segments = 1
        glow.Transparency = NumberSequence.new(0.35)
        glow.Parent = FX

        local core = Instance.new("Beam")
        core.Attachment0 = a0
        core.Attachment1 = a1
        core.Color = ColorSequence.new(Color3.fromRGB(255, 245, 235))
        core.Width0 = 0.6
        core.Width1 = 0.3
        core.LightEmission = 1
        core.LightInfluence = 0
        core.FaceCamera = true
        core.Segments = 1
        core.Transparency = NumberSequence.new(0)
        core.Parent = FX

        local impact = Instance.new("Part")
        impact.Shape = Enum.PartType.Ball
        impact.Material = Enum.Material.Neon
        impact.Color = Color3.fromRGB(255, 120, 120)
        impact.Size = Vector3.new(0.5, 0.5, 0.5)
        impact.Anchored = true
        impact.CanCollide = false
        impact.CanQuery = false
        impact.CanTouch = false
        impact.CFrame = CFrame.new(toPos)
        impact.Parent = FX
        Tween:Create(impact, TweenInfo.new(0.12), { Size = Vector3.new(1.8, 1.8, 1.8), Transparency = 1 }):Play()

        task.delay(0.15, function()
            pcall(function() glow:Destroy() end)
            pcall(function() core:Destroy() end)
            pcall(function() a0:Destroy() end)
            pcall(function() a1:Destroy() end)
            pcall(function() impact:Destroy() end)
        end)
    end)
end

--============================================================
-- 白色直线弹道：枪口 → 命中点，一根不拐弯的细长白线
--============================================================
local function spawnTracerLine(fromPos, toPos)
    if not CFG.tracerLine then return end
    local dist = (toPos - fromPos).Magnitude
    if dist < 1 then return end
    if not ensureFx() then return end

    -- 和红光各自限流：两边同时开也不会互相吞掉
    local now = os.clock()
    if now - (S.lastTracerLine or 0) < 0.03 then return end
    S.lastTracerLine = now

    pcall(function()
        local a0 = Instance.new("Attachment")
        a0.Parent = FX_ANCHOR
        a0.WorldPosition = fromPos
        local a1 = Instance.new("Attachment")
        a1.Parent = FX_ANCHOR
        a1.WorldPosition = toPos

        local line = Instance.new("Beam")
        line.Attachment0 = a0
        line.Attachment1 = a1
        line.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
        -- 比红光精细，否则 2.2 宽的红光会把白线整个盖住，看起来还是红的
        line.Width0 = 0.9
        line.Width1 = 0.9
        line.LightEmission = 1
        line.LightInfluence = 0
        line.FaceCamera = true
        line.Segments = 1
        line.Transparency = NumberSequence.new(0)
        line.Parent = FX

        -- Beam.Transparency 是 NumberSequence，TweenService 补不了（创建直接报错），
        -- 只能在生命周期里手动改两次：先是实白，后段淡一半，最后直接销毁。
        task.delay(0.1, function()
            pcall(function() line.Transparency = NumberSequence.new(0.55) end)
        end)

        task.delay(0.2, function()
            pcall(function() line:Destroy() end)
            pcall(function() a0:Destroy() end)
            pcall(function() a1:Destroy() end)
        end)
    end)
end

--============================================================
-- 静默开火：不碰相机，直接发包
--============================================================
local seeParams = RaycastParams.new()
seeParams.FilterType = Enum.RaycastFilterType.Exclude
pcall(function() seeParams.CollisionGroup = "ClientBullet" end)

local function canSee(fromPos, toPos, ignoreChar)
    local ignore = {}
    if lp.Character then ignore[#ignore + 1] = lp.Character end
    if ignoreChar then ignore[#ignore + 1] = ignoreChar end
    seeParams.FilterDescendantsInstances = ignore
    local dir = toPos - fromPos
    local ray = workspace:Raycast(fromPos, dir, seeParams)
    if not ray then return true end
    return (ray.Position - fromPos).Magnitude >= dir.Magnitude - 0.8
end

local function pickTarget(gun)
    local myRoot = rootOf(lp.Character)
    if not myRoot then return nil end

    local maxD = CFG.attackRange
    local gunRange = gun and tonumber(gun:GetAttribute("Range"))
    if gunRange and gunRange > 0 then maxD = math.min(maxD, gunRange) end

    local muzzle = gun and muzzleOf(gun)
    local fromPos = muzzle and muzzle.Position or myRoot.Position
    local myHead = lp.Character and lp.Character:FindFirstChild("Head")
    local eyePos = myHead and myHead.Position or fromPos

    local now = os.clock()
    local lock = S.lock
    local best, bestPart, bestD, bestScore
    local lockPart, lockD, lockOk

    for _, p in ipairs(Players:GetPlayers()) do
        local ban = S.avoid[p]
        if isEnemy(p) and not (ban and ban > now) then
            local c = p.Character
            local h = humOf(c)
            local head = c and c:FindFirstChild("Head")
            local r = rootOf(c)
            if h and h.Health > 0 and head and r then
                local d = (r.Position - myRoot.Position).Magnitude
                if d <= maxD then
                    local chosen
                    if not CFG.visibleOnly then
                        chosen = head
                    else
                        local candidates = {
                            c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso"),
                            head,
                            r,
                        }
                        for _, part in ipairs(candidates) do
                            if part and canSee(eyePos, part.Position, c) then
                                chosen = part
                                break
                            end
                        end
                    end
                    if chosen then
                        if p == lock then
                            lockOk, lockD, lockPart = true, d, chosen
                        end
                        local score = d + (chosen == head and 6 or 0)
                        if not bestScore or score < bestScore then
                            best, bestPart, bestD, bestScore = p, chosen, d, score
                        end
                    end
                end
            end
        end
    end

    if lockOk and best and best ~= lock then
        local elapsed = now - (S.lockAt or 0)
        if bestD >= lockD * 0.65 or elapsed < 0.1 then
            best, bestPart, bestD = lock, lockPart, lockD
        end
    end

    if best and best ~= S.lock then
        S.lock = best
        S.lockAt = now
    end
    S.lockPart = bestPart

    return best, bestPart, bestD, muzzle
end

local function bodyPart(ch)
    if not ch then return nil end
    return ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso")
        or ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Head")
end

local function fireSilent(gun, aimPart, target)
    if not ShootEvent or not target then return false end
    local muzzle = muzzleOf(gun)
    if not muzzle then return false end

    -- 上报部件 = pickTarget 选出的"真正露在外面的那个"。
    -- 只露一个头时就上报 Head，服务端射线打头结算，不再因为躯干被墙挡而判空。
    local part = aimPart
    if not part or not part.Parent then part = bodyPart(target.Character) end
    if not part then return false end

    local myHead = lp.Character and lp.Character:FindFirstChild("Head")
    local from = myHead and myHead.Position or muzzle.Position
    local myRoot = rootOf(lp.Character)
    local myVel = myRoot and myRoot.AssemblyLinearVelocity or Vector3.zero
    local lag = CFG.lagComp or 0
    if lag > 0 and myVel.Magnitude > 4 then
        from = from - myVel * lag
    end
    local vel = part.AssemblyLinearVelocity
    local lead = CFG.lead or 0
    local to = part.Position
    if lead > 0 and vel.Magnitude > 1 then
        to = to + vel * lead
    end
    local dist = (to - from).Magnitude
    if dist < 0.5 then return false end
    S.lastShotDist = dist

    local ok = pcall(function()
        ShootEvent:FireServer({ { from, to, part } })
    end)
    if ok then
        S.shots = S.shots + 1
        S.blocked[target] = nil
        local key = bucketOf(dist)
        local st = S.rangeStat[key]
        if not st then st = { 0, 0 }; S.rangeStat[key] = st end
        st[1] = st[1] + 1
        dbg(part.Name, dist, string.format("FIRE v=%.0f", myVel.Magnitude))
        spawnTracer(muzzle.Position, to)
        spawnTracerLine(muzzle.Position, to)
    end
    return ok
end

--============================================================
-- 主循环
--============================================================
local ESP_INTERVAL = 1 / 30
local lastEsp = 0

local function updateEsp()
    if not CFG.esp or S.destroyed then
        for ch, obj in pairs(S.esp) do destroyEsp(obj); S.esp[ch] = nil end
        return
    end
    local now = os.clock()
    if now - lastEsp < ESP_INTERVAL then return end
    lastEsp = now

    local myRoot = rootOf(lp.Character)
    local myPos = myRoot and myRoot.Position or cam.CFrame.Position
    local alive = {}

    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            local ch = p.Character
            local root = rootOf(ch)
            local head = ch and ch:FindFirstChild("Head")
            local h = humOf(ch)
            if ch and root and head and h and h.Health > 0 then
                local d = (root.Position - myPos).Magnitude
                local tm = isTeammate(p)
                if d <= CFG.espRange and (CFG.espAll or isEnemy(p) or (CFG.espTeam and tm)) then
                    local color, tag
                    if tm then
                        color, tag = CFG.teamColor, "队"
                    elseif CFG.espAll then
                        color, tag = teamColorOf(p), teamTagOf(p)
                    else
                        color = CFG.espColor
                    end
                    alive[ch] = true
                    local obj = S.esp[ch]
                    if not obj then
                        obj = makeEsp(ch)
                        S.esp[ch] = obj
                    end
                    if not obj.parts.Head then refreshParts(obj, ch) end
                    updateEspObj(obj, ch, d, color, tag)
                    if obj.billboard then
                        obj.billboard.Adornee = head
                        obj.billboard.Enabled = true
                    end
                end
            end
        end
    end

    for ch, obj in pairs(S.esp) do
        if not alive[ch] then destroyEsp(obj); S.esp[ch] = nil end
    end
end

--============================================================
-- 命中提示：只在真的造成伤害时闪一下，平时完全不可见
--============================================================
local hitGui, hitLabel, hitSerial

local function ensureHitUi()
    if hitGui and hitGui.Parent then return end
    local pg = lp:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    hitGui = Instance.new("ScreenGui")
    hitGui.Name = "PHHit"
    hitGui.ResetOnSpawn = false
    hitGui.IgnoreGuiInset = true
    hitGui.DisplayOrder = 200
    hitGui.Parent = pg

    hitLabel = Instance.new("TextLabel")
    hitLabel.Name = "Hit"
    hitLabel.AnchorPoint = Vector2.new(0.5, 0.5)
    hitLabel.Position = UDim2.fromScale(0.5, 0.46)
    hitLabel.Size = UDim2.fromOffset(170, 30)
    hitLabel.BackgroundTransparency = 1
    hitLabel.Font = Enum.Font.GothamBlack
    hitLabel.TextScaled = true
    hitLabel.TextColor3 = Color3.fromRGB(255, 236, 140)
    hitLabel.TextStrokeTransparency = 0.35
    hitLabel.TextStrokeColor3 = Color3.fromRGB(20, 10, 0)
    hitLabel.Text = ""
    hitLabel.TextTransparency = 1
    hitLabel.Visible = false
    hitLabel.Active = false
    hitLabel.Parent = hitGui
end

local function showHit(dmg, killed)
    ensureHitUi()
    if not hitLabel then return end
    hitSerial = (hitSerial or 0) + 1
    local id = hitSerial

    hitLabel.Text = killed and "击杀" or ("+" .. tostring(dmg))
    hitLabel.TextColor3 = killed and Color3.fromRGB(255, 92, 92) or Color3.fromRGB(255, 236, 140)
    hitLabel.Position = UDim2.fromScale(0.5, 0.46)
    hitLabel.TextTransparency = 0
    hitLabel.Visible = true

    local t0 = os.clock()
    task.spawn(function()
        while os.clock() - t0 < 0.6 do
            if hitSerial ~= id or not hitLabel then return end
            local a = (os.clock() - t0) / 0.6
            hitLabel.TextTransparency = a
            hitLabel.Position = UDim2.fromScale(0.5, 0.46 - 0.05 * a)
            task.wait(0.03)
        end
        if hitSerial == id and hitLabel then hitLabel.Visible = false end
    end)
end

getgenv().PRISON_TEST_HIT = showHit   -- 供外部验证用
getgenv().PRISON_TEST_KILL = function() pcall(playKillSound) end

getgenv().PRISON_RANGE_STAT = S.rangeStat

-- 伤害监测：直接盯目标血量。掉血就弹提示，不再靠"等 0.35s 校验单发"。
local function watchDamage()
    local t = S.target
    local h = t and t.Character and humOf(t.Character)
    if not h then return end
    local last = S.hpSeen[t]
    if last == nil then S.hpSeen[t] = h.Health; return end
    if h.Health < last - 0.1 then
        local lost = math.floor(last - h.Health)
        S.hits = S.hits + 1
        S.dmg = (S.dmg or 0) + lost
        S.shotAt = 0
        S.shotAtTime = os.clock()
        local key = bucketOf(S.lastShotDist or 0)
        local st = S.rangeStat[key]
        if not st then st = { 0, 0 }; S.rangeStat[key] = st end
        st[2] = st[2] + 1
        dbg(t.Name, S.lastShotDist or 0, "DMG-" .. tostring(lost))
        pcall(showHit, lost, h.Health <= 0)
        if h.Health <= 0 then pcall(playKillSound) end
    end
    S.hpSeen[t] = h.Health
end

local function attackStep()
    if not CFG.autoAttack or S.destroyed then return end

    -- 换弹状态只用于显示，超时自动清掉，不影响攻击
    if S.reloading and S.reloadUntil and os.clock() > S.reloadUntil then
        S.reloading = false
        S.reloadUntil = nil
    end

    local ch = lp.Character
    local hum = humOf(ch)
    if not hum or hum.Health <= 0 then return end

    pcall(watchDamage)

    -- 抓捕模式下手持手铐，不参与射击：所有开枪/换弹流程整体跳过
    if CFG.autoArrest then return end

    local gun = ensureGun()
    if not gun then
        -- 打空后服务端会把枪收走，这段时间背包是空的；每帧试着装，枪一到手立刻继续
        S.reloading = true
        return
    end

    local now = os.clock()

    -- 服务端按 ToolProperties 模块里的 FireRate 限速结算，Tool 属性改写不影响它。
    -- 所以发送节奏直接对齐枪的真实射速：多发不发，少发不亏。
    local pace = baseFireRate(gun) + (tonumber(gun:GetAttribute("ChargeTime")) or 0)
    if not CFG.noFireRate then pace = pace * 1.5 end
    pace = math.max(pace, CFG.fireCooldown or 0)
    if now - S.lastFire < pace then return end

    -- 服务端按自己的弹药账本丢弃请求：账本归零后继续发包只有特效没有伤害。
    -- 所以先看真实计数，见底就先走一次真实换弹，补完再打。
    local ammo = ammoOf(gun)
    local maxAmmo = tonumber(gun:GetAttribute("MaxAmmo")) or 0
    if CFG.infiniteAmmo then
        pcall(function()
            gun:SetAttribute("CurrentAmmo", 999)
            gun:SetAttribute("Local_CurrentAmmo", 999)
        end)
        S.reloading = false
    elseif ammo ~= nil and ammo <= 0 then
        tryReload(gun)
        S.reloading = true
        return
    else
        S.reloading = false
        -- 剩余弹药不够打完这一波就先补，避免打到一半断火
        if CFG.autoReload and maxAmmo > 0 and ammo ~= nil and ammo <= math.max(1, math.floor(maxAmmo * 0.2)) then
            tryReload(gun)
        end
    end

    local target, aimPart = pickTarget(gun)
    if not target or not aimPart then return end

    if target ~= S.shotAtTarget then
        S.shotAtTarget = target
        S.shotAt = 0
        S.shotAtTime = now
    end
    if S.shotAt >= 6 and now - S.shotAtTime >= 1.0 then
        S.avoid[target] = now + 1.5
        S.lock = nil
        S.shotAtTarget = nil
        S.shotAt = 0
        return
    end

    S.lastFire = now
    S.target = target
    S.shotAt = S.shotAt + 1
    S.shotAtTarget = target

    if CFG.silent then
        fireSilent(gun, aimPart, target)
    else
        -- 非静默：只点鼠标，不转视角（打你自己瞄的地方）
        local vp = cam.ViewportSize
        pcall(function()
            VIM:SendMouseButtonEvent(math.floor(vp.X / 2), math.floor(vp.Y / 2), 0, true, game, 0)
            task.wait(0.02)
            VIM:SendMouseButtonEvent(math.floor(vp.X / 2), math.floor(vp.Y / 2), 0, false, game, 0)
        end)
        local muzzle = muzzleOf(gun)
        if muzzle then
            spawnTracer(muzzle.Position, aimPart.Position)
            spawnTracerLine(muzzle.Position, aimPart.Position)
        end
    end
end

-- 死了/重生：把上一局的残留状态清掉，不然换弹标记会一直挂在那里
track(lp.CharacterAdded:Connect(function()
    S.reloading = false
    S.reloadUntil = nil
    S.target = nil
    S.hpSeen = {}
    S.avoid = {}
    S.lastFire = 0
    S.lock = nil
    S.lockPart = nil
    S.shotAt = 0
    S.shotAtTarget = nil
end))

-- 角色自转：只改 HumanoidRootPart 的朝向，位置与相机都不动。
-- 必须关掉 Humanoid.AutoRotate，否则一移动角色就被掰回移动方向。
local SPIN_BLOCK = {
    [Enum.HumanoidStateType.Seated] = true,
    [Enum.HumanoidStateType.Swimming] = true,
    [Enum.HumanoidStateType.Dead] = true,
    [Enum.HumanoidStateType.FallingDown] = true,
    [Enum.HumanoidStateType.PlatformStanding] = true,
}

local function spinStep(dt)
    local ch = lp.Character
    local hum = humOf(ch)
    local root = rootOf(ch)
    if not hum or not root then return end

    if not CFG.spin then
        if S.spinAutoOff then
            hum.AutoRotate = true
            S.spinAutoOff = false
        end
        return
    end

    -- 这些状态下身体由物理引擎接管，写 CFrame 不生效，硬写只会卡住不动。
    -- 实测 Swimming/Seated 时 yaw 不累积，所以要先把 AutoRotate 还回去，等状态恢复再接管。
    if hum.Sit or hum.Health <= 0 or SPIN_BLOCK[hum:GetState()] then
        if S.spinAutoOff then
            hum.AutoRotate = true
            S.spinAutoOff = false
        end
        return
    end

    if hum.AutoRotate then
        hum.AutoRotate = false
        S.spinAutoOff = true
    end

    local cf = root.CFrame
    local rotation = cf - cf.Position          -- 只取纯旋转部分
    local step = (CFG.spinSpeed or 3) * (dt or 0.016)
    root.CFrame = CFrame.new(cf.Position) * rotation * CFrame.Angles(0, step, 0)
end

--============================================================
-- 玩家：移速 / 跳跃 / 穿墙
--============================================================
local noclipRestore = {}

playKillSound = function()
    if not CFG.killSound then return end
    pcall(function()
        local cam = workspace.CurrentCamera
        -- 两层叠音：低频命中 + 高频叮，比单声 ping 厚得多
        local low = Instance.new("Sound")
        low.SoundId = "rbxassetid://10209803"
        low.Volume = 0.45
        low.PlaybackSpeed = 1.35
        low.Parent = cam
        low:Play()

        local hi = Instance.new("Sound")
        hi.SoundId = "rbxasset://sounds/switch3.wav"
        hi.Volume = 0.5
        hi.PlaybackSpeed = 0.85
        hi.Parent = cam
        hi:Play()

        task.delay(2.5, function()
            pcall(function() low:Destroy() end)
            pcall(function() hi:Destroy() end)
        end)
    end)
end

-- 穿墙：游戏每帧会把 Head 的 CanCollide 抢回 true，所以每帧强制关。
-- 单靠 CanCollide 不够：身体还在 Players_CanCollide 碰撞组里，墙照样拦人，
-- 必须把整个人临时换到 Nothing 组。
local function noclipRevert()
    for p, info in pairs(noclipRestore) do
        if p.Parent then
            -- 恢复时不能用污染值：如果记录时部件已经在 Nothing 组，还原回去还是穿墙状态
            local group = info.group
            if group == "Nothing" then group = "Players" end
            pcall(function() p.CollisionGroup = group end)
            pcall(function() p.CanCollide = info.collide end)
        end
    end
    noclipRestore = {}
end

-- 穿墙不能把整个角色扔进 Nothing 组：实测 Nothing 与所有组都不碰，
-- 地板也一起失效，人会直接坠出地图。
-- 正确做法：只关掉躯干以上部件的碰撞（墙、门、护栏都是横向拦人），
-- 双腿保留碰撞当“支柱”，这样能穿墙但踩得住地板。
local NOCLIP_KEEP = {
    LeftLeg = true, RightLeg = true, ["Left Leg"] = true, ["Right Leg"] = true,
    LeftFoot = true, RightFoot = true, LowerTorso = true,
}

-- 地板识别：向下打射线，法线朝上且距离很近的才是地板。
-- 返回 true 表示脚下有地板可踩。
local noclipRay = RaycastParams.new()
noclipRay.FilterType = Enum.RaycastFilterType.Exclude

local function hasFloorUnder(ch, root)
    if not root then return false end
    noclipRay.FilterDescendantsInstances = { ch }
    local hit = workspace:Raycast(root.Position, Vector3.new(0, -14, 0), noclipRay)
    if not hit then return false end
    -- 法线朝上 = 地面，不是墙面
    return hit.Normal.Y > 0.7
end

local function noclipApply(ch)
    for p in pairs(noclipRestore) do
        if not p.Parent then noclipRestore[p] = nil end
    end
    local root = ch:FindFirstChild("HumanoidRootPart")
    if not root then return end

    if not S.noclipY then S.noclipY = root.Position.Y end

    -- 脚下没地板就立刻恢复碰撞，避免坠出地图
    if not hasFloorUnder(ch, root) then
        if next(noclipRestore) then
            noclipRevert()
            S.noclipY = nil
        end
        return
    end

    if root.Position.Y < S.noclipY - 6 then
        noclipRevert()
        S.noclipY = nil
        return
    end
    for _, p in ipairs(ch:GetDescendants()) do
        if p:IsA("BasePart") and not NOCLIP_KEEP[p.Name] then
            if p.CanCollide or p.CollisionGroup ~= "Nothing" then
                local info = noclipRestore[p]
                if not info then
                    info = { collide = p.CanCollide, group = p.CollisionGroup }
                    noclipRestore[p] = info
                end
                pcall(function() p.CanCollide = false end)
                pcall(function() p.CollisionGroup = "Nothing" end)
            end
        end
    end
end

local function playerStep()
    local ch = lp.Character
    local hum = humOf(ch)
    if not hum then return end

    if CFG.walkSpeedOn then
        if not S.wsBase then S.wsBase = hum.WalkSpeed end
        if math.abs(hum.WalkSpeed - CFG.walkSpeed) > 0.05 then hum.WalkSpeed = CFG.walkSpeed end
    elseif S.wsBase then
        pcall(function() hum.WalkSpeed = S.wsBase end)
        S.wsBase = nil
    end

    if CFG.jumpOn then
        if not S.jumpBase then
            S.jumpBase = hum.JumpHeight
            S.jumpUsePower = hum.UseJumpPower
        end
        -- 游戏把 UseJumpPower 设为 true 时 JumpHeight 是无效字段，得先切回 JumpHeight 模式
        if hum.UseJumpPower then hum.UseJumpPower = false end
        if math.abs(hum.JumpHeight - CFG.jumpHeight) > 0.05 then hum.JumpHeight = CFG.jumpHeight end
    elseif S.jumpBase then
        pcall(function() hum.JumpHeight = S.jumpBase end)
        pcall(function() hum.UseJumpPower = S.jumpUsePower or false end)
        S.jumpBase = nil
        S.jumpUsePower = nil
    end

    -- 穿墙必须每帧强制：游戏会把 Head 的 CanCollide 改回 true（测得约 0.3 秒一次），
    -- 按 0.3 秒节流补会有很大的空档，人就被头挡住穿不过去。
    -- 每帧都关也不会掉下地面：关完仍站在地板上（实测 2.5 秒高度零变化）。
    if CFG.noclip then
        noclipApply(ch)
    elseif next(noclipRestore) then
        noclipRevert()
        S.noclipY = nil
    end
end

--============================================================
-- 传送
--============================================================
local function teleportTo(pos, label)
    local ch = lp.Character
    local hrp = rootOf(ch)
    local hum = humOf(ch)
    if not (hrp and hum and hum.Health > 0) then return false end
    -- 护盾期间传送会被反作弊判异常然后自杀，等护盾消失再动
    if ch:FindFirstChildOfClass("ForceField") then return false end
    pcall(function() hrp.CFrame = CFrame.new(pos) end)
    return true
end

--   门是服务端权威实例，Delete 掉会被同步回来；改 CanCollide 不会。
--   所以这里持续把门部件的碰撞关掉，效果就是门彻底形同虚设。
--============================================================
local doorRestore = {}

-- 实测地图门结构（两套，完全不同的层级）：
--   Workspace.Doors.*        —— 门框 frame(cc=false) + 扫描器 scn(cc=false) + 门板 block(cc=true)
--                              挡人的是 block 模型里的部件，hitbox 嵌在 block 内部
--   Workspace.CellDoors.*    —— 牢门，hitbox 直接挂在模型下
-- 门框永远不该动（那正是“只删了门框”的来源），只关真正挡人的部件。
local function isDoorBlocker(part)
    local chain = part:GetFullName():lower()
    if not (chain:find("door") or chain:find("gate")) then return false end
    -- 门框与扫描器不挡人，跳过
    local parent = part.Parent
    if parent then
        local pn = parent.Name:lower()
        if pn == "frame" or pn == "scn" then return false end
    end
    return true
end

local function doorsApply()
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("BasePart") and d.CanCollide and isDoorBlocker(d) then
            if doorRestore[d] == nil then
                doorRestore[d] = { collide = d.CanCollide, group = d.CollisionGroup }
            end
            pcall(function() d.CanCollide = false end)
            pcall(function() d.CollisionGroup = "Nothing" end)
        end
    end
end

local function doorsRevert()
    for d, info in pairs(doorRestore) do
        if d.Parent then
            pcall(function() d.CanCollide = info.collide end)
            pcall(function() d.CollisionGroup = info.group end)
        end
    end
    doorRestore = {}
end

-- 每 0.5 秒扫一次：门数量不多，不需要每帧全图遍历
local lastDoorScan = 0
local function doorsStep()
    if CFG.removeDoors then
        local now = os.clock()
        if now - lastDoorScan > 0.5 then
            lastDoorScan = now
            doorsApply()
        end
    elseif next(doorRestore) then
        doorsRevert()
    end
end

--============================================================
-- 自动：全图抓捕 / 刷枪
--============================================================
local Teams = game:GetService("Teams")
local CS = game:GetService("CollectionService")
local Remotes = RS:FindFirstChild("Remotes")
local ArrestFn = Remotes and Remotes:FindFirstChild("ArrestPlayer")
local GiverEv = Remotes and Remotes:FindFirstChild("GiverPressed")

local function isGuard()
    return lp.Team ~= nil and lp.Team.Name == "Guards"
end

-- 服务端只接受罪犯，以及 "Hostile 且被电击" 或 "正在闯禁区" 的犯人
local function arrestable(p)
    local ch = p and p.Character
    local h = humOf(ch)
    if not h or h.Health <= 0 then return nil end
    local r = rootOf(ch)
    if not r then return nil end
    if ch:FindFirstChildOfClass("ForceField") then return nil end
    local t = p.Team and p.Team.Name
    if t == "Criminals" then return r end
    if t == "Inmates" then
        local hostile = ch:GetAttribute("Hostile")
        local tased = ch:GetAttribute("Tased")
        local trespassing = ch:GetAttribute("Trespassing")
        if (hostile and tased) or trespassing then return r end
    end
    return nil
end

local function nearestArrestable()
    local myRoot = rootOf(lp.Character)
    local best, bestD, bestRoot
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and not isTeammate(p) then
            local r = arrestable(p)
            if r then
                local d = myRoot and (r.Position - myRoot.Position).Magnitude or 0
                if not bestD or d < bestD then best, bestD, bestRoot = p, d, r end
            end
        end
    end
    return best, bestRoot, bestD
end

local function hasTool(name)
    local ch = lp.Character
    local bp = lp:FindFirstChildOfClass("Backpack")
    if bp then
        for _, c in ipairs(bp:GetChildren()) do
            if c.Name == name then return true end
        end
    end
    if ch then
        for _, c in ipairs(ch:GetChildren()) do
            if c.Name == name then return true end
        end
    end
    return false
end

local lastArrest = 0

-- 手铐：背包或手上找到就装备。服务端拘捕要看到手上拿着手铐，
-- 成功拘捕后服务端会把目标设为拘押状态，被拘的对象会从可抓名单里消失。
local function ensureHandcuffs(hum, ch)
    local equipped
    for _, c in ipairs(ch:GetChildren()) do
        if c:IsA("Tool") and c.Name == "Handcuffs" then equipped = c break end
    end
    if equipped then return equipped end

    local bp = lp:FindFirstChildOfClass("Backpack")
    if not bp then return nil end
    local inBag
    for _, c in ipairs(bp:GetChildren()) do
        if c.Name == "Handcuffs" then inBag = c break end
    end
    if not inBag then return nil end

    local now = os.clock()
    if now - (S.lastCuffTry or 0) > 0.4 then
        S.lastCuffTry = now
        pcall(function() hum:EquipTool(inBag) end)
    end
    return nil
end

local function arrestStep()
    if not CFG.autoArrest or S.destroyed then
        S.arrestTarget = nil
        S.arrestTries = nil
        return
    end
    if not (ArrestFn and isGuard()) then return end
    local ch = lp.Character
    local hum = humOf(ch)
    local hrp = rootOf(ch)
    if not (hum and hrp and hum.Health > 0) then return end
    -- 出生护盾期间传送到其他玩家身边会触发反作弊然后自杀，护盾没消就干等着
    if ch:FindFirstChildOfClass("ForceField") then return end

    ensureHandcuffs(hum, ch)

    local now = os.clock()
    if now - lastArrest < (CFG.arrestDelay or 0.25) then return end

    local target, targetRoot = nearestArrestable()
    if not target or not targetRoot then
        S.arrestTarget = nil
        S.arrestTries = nil
        return
    end

    -- 同一个目标连续失败多次才换人，避免在两个目标之间反复跳
    if S.arrestTarget ~= target then
        S.arrestTarget = target
        S.arrestTries = 0
    end
    local tries = S.arrestTries or 0
    if tries >= 12 then
        S.avoidArrest[target] = now + 3
        S.arrestTarget = nil
        S.arrestTries = nil
        return
    end
    if (S.avoidArrest[target] or 0) > now then return end

    local dist = (targetRoot.Position - hrp.Position).Magnitude
    local range = CFG.arrestRange or 6
    if dist > range then
        -- 落在目标身边、抬高 1 格，避免碎进模型或地板
        local goal = targetRoot.Position - targetRoot.CFrame.LookVector * range
        pcall(function() hrp.CFrame = CFrame.new(Vector3.new(goal.X, goal.Y + 1, goal.Z)) end)
        return
    end

    lastArrest = now
    S.arrestTries = tries + 1
    task.spawn(function()
        pcall(function() ArrestFn:InvokeServer(target.Character, 1) end)
    end)
end

-- 获取点：TouchGiver 模型附近就是枪的领取位置
local function giverPoints()
    local list = {}
    for _, inst in ipairs(CS:GetTagged("TouchGiver")) do
        local ok, pv = pcall(function() return inst:GetPivot().Position end)
        if ok then list[#list + 1] = pv end
    end
    for _, inst in ipairs(CS:GetTagged("Giver")) do
        if inst:IsA("BasePart") then list[#list + 1] = inst.Position end
    end
    return list
end

local function giverModel(toolName)
    local giver = workspace:FindFirstChild("Prison_ITEMS")
    giver = giver and giver:FindFirstChild("giver")
    if not giver then return nil end
    for _, c in ipairs(giver:GetChildren()) do
        if c.Name == toolName then return c end
    end
    return nil
end

local function nearPoint(pos, points, range)
    for _, p in ipairs(points) do
        if (p - pos).Magnitude <= range then return true end
    end
    return false
end

-- 站到获取点上方：取获取点的完整坐标再抬高 1 格，不能只借水平坐标，
-- 否则两边楼层不同时人会直接被塞进地板里。
local function standAt(hrp, point)
    return CFrame.new(Vector3.new(point.X, point.Y + 1, point.Z))
end

local function lootStep()
    if not CFG.lootWant or S.destroyed then
        if S.lootBusy then
            S.lootBusy = false
            S.lootHome = nil
            S.lootTarget = nil
        end
        return
    end
    if not GiverEv then return end

    local ch = lp.Character
    local hum = humOf(ch)
    local hrp = rootOf(ch)
    if not (hum and hrp and hum.Health > 0) then return end
    if not lp:FindFirstChildOfClass("Backpack") then return end
    -- 出生护盾期间传送会被反作弊判为异常，等护盾消失再动
    if ch:FindFirstChildOfClass("ForceField") then return end

    -- 一次只处理一个按钮点下去的那把枪
    local missing = CFG.lootWant
    if not missing then
        S.lootBusy = false
        return
    end

    if hasTool(missing) then
        -- 拿到了：回开始时的位置，不留人被卡在获取点
        if CFG.lootReturn and S.lootHome then
            pcall(function() hrp.CFrame = S.lootHome end)
        end
        S.lootBusy = false
        S.lootHome = nil
        CFG.lootWant = nil
        return
    end

    if not S.lootBusy then
        S.lootBusy = true
        S.lootHome = hrp.CFrame
        S.lootTarget = nil
        S.lootMoveAt = nil
    end

    local now = os.clock()
    local points = giverPoints()
    local model = giverModel(missing)

    local function standPoint()
        local best, bd
        if model then
            local ok, mp = pcall(function() return model:GetPivot().Position end)
            if ok then
                for _, p in ipairs(points) do
                    local d = (p - mp).Magnitude
                    if not bd or d < bd then best, bd = p, d end
                end
            end
        end
        return best
    end

    if S.lootTarget ~= missing then
        -- 换枪：站到这把枪对应的获取点上，然后原地反复领
        local goal = standPoint()
        if goal then
            S.lootTarget = missing
            S.lootMoveAt = now
            pcall(function() hrp.CFrame = standAt(hrp, goal) end)
        end
        return
    end

    -- 已经站在获取点上就不动，原地反复领；被挤开了才再靠一次
    if not nearPoint(hrp.Position, points, 9) and S.lootMoveAt and now - S.lootMoveAt > 0.6 then
        local goal = standPoint()
        if goal then
            S.lootMoveAt = now
            pcall(function() hrp.CFrame = standAt(hrp, goal) end)
        end
        return
    end

    if model and now - (S.lootPressAt or 0) > 0.5 then
        S.lootPressAt = now
        pcall(function() GiverEv:FireServer(model) end)
    end
end

local lastAggro = 0
local lastReloadCheck = 0
local function onRender(dt)
    pcall(spinStep, dt)
    pcall(playerStep)
    pcall(doorsStep)
    pcall(arrestStep)
    pcall(lootStep)

    local ok1, e1 = pcall(updateEsp)
    if not ok1 then getgenv().PRISON_ERR = "esp: " .. tostring(e1) end
    local ok2, e2 = pcall(attackStep)
    if not ok2 then
        getgenv().PRISON_ERR = "atk: " .. tostring(e2)
        getgenv().PRISON_ERR_AT = os.clock()
    end
    local rt = os.clock()
    if rt - lastReloadCheck > 0.15 then
        lastReloadCheck = rt
        pcall(reloadKeeper)
    end
    local t = os.clock()
    if t - lastAggro > 0.5 then
        lastAggro = t
        pcall(scanAggression, t)
    end
end

if not pcall(function()
        RunService:BindToRenderStep("PrisonHubV2", Enum.RenderPriority.Camera.Value + 1, onRender)
    end) then
    track(RunService.RenderStepped:Connect(onRender))
end

--============================================================
-- WindUI 面板（开源版本原样加载，不改它的尺寸/样式）
--   手机上默认收起，只留右上角一个小球，点一下才展开
--============================================================
local UIS = game:GetService("UserInputService")
local MOBILE = UIS.TouchEnabled
local windWindow

do
    -- 三个源轮流试，任一成功即可，避免单点 DNS 故障导致整个面板没了
    local UI_SOURCES = {
        "https://raw.githubusercontent.com/Footagesus/WindUI/refs/heads/main/dist/main.lua",
        "https://raw.githubusercontent.com/Footagesus/WindUI/refs/heads/main/dist/main.lua",
        "https://raw.githubusercontent.com/Footagesus/WindUI/refs/heads/main/dist/main.lua",
    }
    local okUI, WindUI = false, nil
    for _, src in ipairs(UI_SOURCES) do
        local okGet, body = pcall(function() return game:HttpGet(src, true) end)
        if okGet and type(body) == "string" and #body > 1000 then
            local okLoad, mod = pcall(function() return loadstring(body)() end)
            if okLoad and type(mod) == "table" then
                okUI, WindUI = true, mod
                break
            end
        end
    end

    if not (okUI and type(WindUI) == "table") then
        warn("[PRISON HUB] WindUI 加载失败（三个源都不可用）")
        WindUI = nil
    end
    if WindUI then

    local okBuild, err = pcall(function()
    windWindow = WindUI:CreateWindow({
        Title = "PRISON HUB",
        Icon = "shield",
        Author = "监狱生活",
        Folder = "PRISON HUB",
        Size = UDim2.fromOffset(430, 420),
        Transparent = true,
        Theme = "Dark",
        SideBarWidth = 160,
        HideSearchBar = true,
        ScrollBarEnabled = true,
    })

    --=============== 战斗 ===============
    local T = windWindow:Tab({ Title = "自动攻击", Icon = "crosshair" })

    T:Toggle({
        Title = "静默自动攻击",
        Desc = "不转视角、不点鼠标，直接发包",
        Value = CFG.autoAttack,
        Callback = function(v) CFG.autoAttack = v end,
    })

    T:Slider({
        Title = "攻击距离",
        Desc = "超出这个距离一律不打",
        Step = 5,
        Value = { Min = 20, Max = 400, Default = CFG.attackRange },
        Callback = function(v) CFG.attackRange = v end,
    })

    T:Slider({
        Title = "连发间隔（秒）",
        Desc = "发送间隔下限，低于枪械射速无效；调大可主动放慢",
        Step = 0.01,
        Value = { Min = 0.01, Max = 0.5, Default = CFG.fireCooldown },
        Callback = function(v) CFG.fireCooldown = v end,
    })

    T:Slider({
        Title = "移动延迟补偿（秒）",
        Desc = "边跑边打空枪就调大，站着打失准就调小",
        Step = 0.01,
        Value = { Min = 0, Max = 0.25, Default = CFG.lagComp },
        Callback = function(v) CFG.lagComp = v end,
    })

    T:Toggle({
        Title = "自动换弹",
        Desc = "弹匣见底立刻走真实换弹，补完继续结算伤害",
        Value = CFG.autoReload,
        Callback = function(v) CFG.autoReload = v end,
    })

    T:Toggle({
        Title = "无限子弹",
        Desc = "伪造弹药会被服务端丢弃，打满弹匣后无伤害；建议保持关闭",
        Value = CFG.infiniteAmmo,
        Callback = function(v) CFG.infiniteAmmo = v end,
    })

    T:Toggle({
        Title = "突破射速限制",
        Desc = "按枪的真实射速连发，伤害不再有间隔",
        Value = CFG.noFireRate,
        Callback = function(v) CFG.noFireRate = v end,
    })

    T:Toggle({
        Title = "队友判断",
        Desc = "同队不锁定、不攻击",
        Value = CFG.teamCheck,
        Callback = function(v) CFG.teamCheck = v end,
    })

    T:Toggle({
        Title = "只打罪犯",
        Desc = "其他职业先动手才还击",
        Value = CFG.onlyCriminals,
        Callback = function(v) CFG.onlyCriminals = v end,
    })

    T:Toggle({
        Title = "需要视线",
        Desc = "关掉 = 隔墙也打（服务端多半会判空，白扣子弹）",
        Value = CFG.visibleOnly,
        Callback = function(v) CFG.visibleOnly = v end,
    })

    --=============== 传送 ===============
    local TP = windWindow:Tab({ Title = "传送", Icon = "map-pin" })

    TP:Button({
        Title = "自动越狱",
        Desc = "传送到罪犯出生点",
        Callback = function()
            if not teleportTo(CFG.jailPos) then
                pcall(function() WindUI:Notify({ Title = "传送失败", Content = "护盾期间不能传送", Duration = 2 }) end)
            end
        end,
    })

    TP:Button({
        Title = "操场",
        Desc = "传送到操场（Courtyard）",
        Callback = function()
            if not teleportTo(CFG.courtyardPos) then
                pcall(function() WindUI:Notify({ Title = "传送失败", Content = "护盾期间不能传送", Duration = 2 }) end)
            end
        end,
    })

    --=============== 透视 ===============
    local E = windWindow:Tab({ Title = "透视", Icon = "eye" })

    E:Toggle({
        Title = "3D 透视",
        Value = CFG.esp,
        Callback = function(v) CFG.esp = v end,
    })

    E:Slider({
        Title = "透视距离",
        Step = 25,
        Value = { Min = 50, Max = 1500, Default = CFG.espRange },
        Callback = function(v) CFG.espRange = v end,
    })

    E:Toggle({
        Title = "骨骼连线",
        Value = CFG.espBones,
        Callback = function(v) CFG.espBones = v end,
    })

    E:Toggle({
        Title = "穿墙轮廓",
        Value = CFG.espHighlight,
        Callback = function(v) CFG.espHighlight = v end,
    })

    E:Toggle({
        Title = "头顶信息",
        Desc = "名字 / 血量 / 距离",
        Value = CFG.espInfo,
        Callback = function(v) CFG.espInfo = v end,
    })

    E:Toggle({
        Title = "显示所有人",
        Desc = "关掉 = 只画敌人",
        Value = CFG.espAll,
        Callback = function(v) CFG.espAll = v end,
    })

    E:Toggle({
        Title = "显示队友",
        Value = CFG.espTeam,
        Callback = function(v) CFG.espTeam = v end,
    })

    --=============== 特效 ===============
    local F = windWindow:Tab({ Title = "特效", Icon = "zap" })

    F:Toggle({
        Title = "弹道特效",
        Desc = "枪口 → 真实命中点",
        Value = CFG.tracer,
        Callback = function(v) CFG.tracer = v end,
    })

    F:Toggle({
        Title = "白色直线弹道",
        Desc = "枪口到命中点一根直白线",
        Value = CFG.tracerLine,
        Callback = function(v) CFG.tracerLine = v end,
    })

    F:Toggle({
        Title = "角色自转",
        Desc = "角色原地转，视角不动",
        Value = CFG.spin,
        Callback = function(v) CFG.spin = v end,
    })

    F:Slider({
        Title = "自转速度",
        Desc = "越大转得越快",
        Step = 0.5,
        Value = { Min = 0.5, Max = 30, Default = CFG.spinSpeed },
        Callback = function(v) CFG.spinSpeed = v end,
    })

    F:Toggle({
        Title = "击败音效",
        Desc = "击杀时响一声",
        Value = CFG.killSound,
        Callback = function(v) CFG.killSound = v end,
    })

    --=============== 玩家 ===============
    local P = windWindow:Tab({ Title = "玩家", Icon = "user" })

    P:Toggle({
        Title = "移动速度",
        Desc = "只影响自己，关掉恢复原值",
        Value = CFG.walkSpeedOn,
        Callback = function(v) CFG.walkSpeedOn = v end,
    })

    P:Slider({
        Title = "速度值",
        Step = 1,
        Value = { Min = 16, Max = 200, Default = CFG.walkSpeed },
        Callback = function(v) CFG.walkSpeed = v end,
    })

    P:Toggle({
        Title = "跳跃高度",
        Desc = "关掉恢复原值",
        Value = CFG.jumpOn,
        Callback = function(v) CFG.jumpOn = v end,
    })

    P:Slider({
        Title = "高度值",
        Step = 1,
        Value = { Min = 5, Max = 200, Default = CFG.jumpHeight },
        Callback = function(v) CFG.jumpHeight = v end,
    })

    P:Toggle({
        Title = "穿墙",
        Desc = "关掉自己身体部件的碰撞，能直接穿过墙和门",
        Value = CFG.noclip,
        Callback = function(v) CFG.noclip = v end,
    })

    P:Toggle({
        Title = "删除全部门",
        Desc = "关掉地图上所有门和铁门的碰撞，可以直接通行",
        Value = CFG.removeDoors,
        Callback = function(v) CFG.removeDoors = v end,
    })

    --=============== 自动 ===============
    local A = windWindow:Tab({ Title = "自动", Icon = "bot" })

    A:Toggle({
        Title = "全图抓捕罪犯",
        Desc = "需要警察阵营；开启后手持手铐自动拘捕，不开枪",
        Value = CFG.autoArrest,
        Callback = function(v) CFG.autoArrest = v end,
    })

    A:Slider({
        Title = "抓捕站位距离",
        Desc = "停在目标多远的位置，服务端要求 7.5 以内",
        Step = 1,
        Value = { Min = 1, Max = 7, Default = CFG.arrestRange },
        Callback = function(v) CFG.arrestRange = v end,
    })

    A:Toggle({
        Title = "取到后返回原地",
        Desc = "拿到枪后回到开始时的位置",
        Value = CFG.lootReturn,
        Callback = function(v) CFG.lootReturn = v end,
    })

    for _, gunName in ipairs(CFG.lootGuns) do
        A:Button({
            Title = "获取 " .. gunName,
            Desc = "需要警察阵营；自动跑到获取点领到手后停下",
            Callback = function()
                CFG.lootWant = gunName
                S.lootBusy = false
                S.lootTarget = nil
            end,
        })
    end

    --=============== 状态 ===============
    local ST = windWindow:Tab({ Title = "状态", Icon = "info" })
    local para = ST:Paragraph({ Title = "实时状态", Desc = "读取中…" })

    task.spawn(function()
        while not S.destroyed do
            task.wait(0.5)
            if para then
                local c = lp.Character
                local g = c and c:FindFirstChildOfClass("Tool")
                local ammo = g and tostring(g:GetAttribute("CurrentAmmo")) or "-"
                local maxAmmo = g and tostring(g:GetAttribute("MaxAmmo")) or "-"
                local t = S.target
                local hp = "-"
                local th = t and t.Character and humOf(t.Character)
                if th then hp = string.format("%d%%", math.floor(th.Health)) end
                local txt = string.format(
                    "武器: %s | 弹量: %s/%s | 换弹: %s\n距离: %dm | 间隔: %.2fs | 补偿: %.2fs\n目标: %s (%s)\n开火: %d 发 | 伤害: %d",
                    g and g.Name or "无", ammo, maxAmmo, S.reloading and "是" or "否",
                    math.floor(CFG.attackRange), CFG.fireCooldown, CFG.lagComp,
                    t and t.Name or "无", hp, S.shots, S.dmg or 0
                )
                pcall(function() para:SetDesc(txt) end)
            end
        end
    end)
    end)
    if not okBuild then
        warn("[PRISON HUB] UI 构建失败: " .. tostring(err))
        windWindow = nil
    end

    end -- if WindUI
end

--============================================================
-- 清理
--============================================================
getgenv().PRISON_DESTROY = function()
    S.destroyed = true
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for ch, obj in pairs(S.esp) do destroyEsp(obj); S.esp[ch] = nil end
    if FX then pcall(function() FX:Destroy() end); FX = nil end
    if windWindow then pcall(function() windWindow:Destroy() end); windWindow = nil end
    CFG.noclip = false
    CFG.walkSpeedOn = false
    CFG.jumpOn = false
    CFG.autoArrest = false
    CFG.lootWant = nil
    CFG.removeDoors = false
    pcall(doorsRevert)
    pcall(noclipRevert)
    pcall(function()
        local hum = humOf(lp.Character)
        if hum then
            hum.AutoRotate = true
            if S.wsBase then hum.WalkSpeed = S.wsBase end
            if S.jumpBase then hum.JumpHeight = S.jumpBase end
        end
    end)
    pcall(function() RunService:UnbindFromRenderStep("PrisonHubV2") end)
    getgenv().PRISON_DESTROY = nil
end

getgenv().PRISON_CFG = CFG
getgenv().PRISON_STATE = S

print("[PRISON HUB v10] WindUI · 150 studs · nearest · auto reload")
