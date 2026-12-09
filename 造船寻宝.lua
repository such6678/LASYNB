--=============================================================
--  Aurora · 造船寻宝 (Build a Boat) 3D 建筑中枢
--  3D 投影 / 一键建造 / 材料自动补充 / 建筑导出导入 / 一键通关
--  基于游戏真实放置接口 workspace.user.BuildingTool.RF
--=============================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Tween = game:GetService("TweenService")
local Http = game:GetService("HttpService")

local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")
local cam = workspace.CurrentCamera
local G = (getgenv and getgenv()) or _G

--// 旧版本清理 \\--
if type(G.AuroraBABFTCleanup) == "function" then pcall(G.AuroraBABFTCleanup) end
for _, old in ipairs(pg:GetChildren()) do
    if old:IsA("ScreenGui") and old.Name == "AuroraBABFTHub" then pcall(function() old:Destroy() end) end
end
if G.AuroraBABFTPreview then pcall(function() G.AuroraBABFTPreview:Destroy() end) end
if G.AuroraFlyConn then pcall(function() G.AuroraFlyConn:Disconnect() end) end
if G.AuroraStateConn then pcall(function() G.AuroraStateConn:Disconnect() end) end

--=============================================================
--  状态
--=============================================================
local S = {
    page = 1,
    proj = false,
    build = nil,          -- {name=, blocks={{n=,cf=CFrame}}}
    buildName = "",
    autoBuild = false,
    buildDelay = 0,
    autoBuy = true,
    exportStage = 0,      -- 0 空闲 / 1 待确认
    exportPreview = false,
    fly = false,
    flySpeed = 300,
    flyHeight = 30,
    progress = 0,
    total = 0,
    built = 0,
    missing = {},
    status = "待机",
}

local UI = {}

G.AuroraFly = G.AuroraFly or { on = false, armed = false, speed = 600, height = 40 }
local F = G.AuroraFly

local ROOT_DIR = "AuroraBABFT"
local BUILD_DIR = ROOT_DIR .. "/Builds"
local BUILD_PARTS = game:GetService("ReplicatedStorage"):FindFirstChild("BuildingParts")

--=============================================================
--  配色
--=============================================================
local C = {
    panel   = Color3.fromRGB(250, 250, 252),
    sidebar = Color3.fromRGB(243, 243, 246),
    card    = Color3.fromRGB(255, 255, 255),
    line    = Color3.fromRGB(228, 228, 234),
    ink     = Color3.fromRGB(24, 24, 28),
    sub     = Color3.fromRGB(120, 120, 130),
    accent  = Color3.fromRGB(28, 28, 32),
    onAcc   = Color3.fromRGB(255, 255, 255),
    green   = Color3.fromRGB(38, 160, 118),
    red     = Color3.fromRGB(221, 76, 100),
    amber   = Color3.fromRGB(228, 158, 46),
    blue    = Color3.fromRGB(60, 132, 232),
    track   = Color3.fromRGB(222, 222, 228),
}

local FONT = Enum.Font.Gotham
local FONTB = Enum.Font.GothamBold
local FONTM = Enum.Font.GothamMedium

--=============================================================
--  基础工具
--=============================================================
local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local function corner(o, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 8)
    c.Parent = o
    return c
end

local function stroke(o, color, thick, trans)
    local s = Instance.new("UIStroke")
    s.Color = color or C.line
    s.Thickness = thick or 1
    s.Transparency = trans or 0
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = o
    return s
end

local function pad(o, n)
    local p = Instance.new("UIPadding")
    p.PaddingLeft = UDim.new(0, n)
    p.PaddingRight = UDim.new(0, n)
    p.PaddingTop = UDim.new(0, n)
    p.PaddingBottom = UDim.new(0, n)
    p.Parent = o
    return p
end

local function txt(parent, text, size, color, font, x, y, w, h)
    return new("TextLabel", {
        BackgroundTransparency = 1,
        Text = text,
        TextSize = size,
        TextColor3 = color,
        Font = font or FONT,
        TextXAlignment = Enum.TextXAlignment.Left,
        Position = UDim2.new(0, x or 0, 0, y or 0),
        Size = UDim2.new(0, w or 200, 0, h or 18),
    }, parent)
end

local function toast(msg, ok)
    local box = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -26),
        Size = UDim2.new(0, 360, 0, 42),
        BackgroundColor3 = ok == false and C.red or C.accent,
        BackgroundTransparency = 0.02,
        ZIndex = 60,
        Visible = true,
    }, pg.AuroraBABFTHub)
    corner(box, 10)
    new("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -24, 1, 0),
        Position = UDim2.new(0, 12, 0, 0),
        Text = msg,
        TextColor3 = C.onAcc,
        Font = FONTM,
        TextSize = 14,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Center,
    }, box)
    box.BackgroundTransparency = 1
    Tween:Create(box, TweenInfo.new(0.18), { BackgroundTransparency = 0.02 }):Play()
    task.delay(2.2, function()
        if box and box.Parent then
            Tween:Create(box, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
            task.wait(0.28)
            box:Destroy()
        end
    end)
end

--=============================================================
--  建筑库文件
--=============================================================
local function ensureDirs()
    local ok = pcall(function()
        if isfolder and not isfolder(ROOT_DIR) then makefolder(ROOT_DIR) end
        if isfolder and not isfolder(BUILD_DIR) then makefolder(BUILD_DIR) end
    end)
    return ok
end

local function listBuilds()
    ensureDirs()
    local out = {}
    local ok, files = pcall(function() return listfiles(BUILD_DIR) end)
    if ok and type(files) == "table" then
        for _, f in ipairs(files) do
            if type(f) == "string" and f:sub(-5):lower() == ".json" then
                out[#out + 1] = f
            end
        end
    end
    table.sort(out)
    return out
end

local function writeBuild(name, data)
    ensureDirs()
    local path = BUILD_DIR .. "/" .. name .. ".json"
    local ok, err = pcall(function() writefile(path, Http:JSONEncode(data)) end)
    return ok, path, err
end

local function readBuild(path)
    local ok, res = pcall(function() return readfile(path) end)
    if not ok or not res then return nil end
    local ok2, data = pcall(function() return Http:JSONDecode(res) end)
    if not ok2 then return nil end
    return data
end

local function sanitize(name)
    local out = name:gsub("[/\\:*?\"|]", "_")
    out = out:gsub(string.char(60), "_")
    out = out:gsub(string.char(62), "_")
    return out
end

local function stamp()
    return os.date("%Y-%m-%d_%H-%M")
end

-- 重名自动加序号，永不覆盖旧文件
local function uniqueName(base)
    local taken = {}
    for _, f in ipairs(listBuilds()) do
        local n = f:match("([^/\\]+)%.json$")
        if n then taken[n] = true end
    end
    if not taken[base] then return base end
    local i = 2
    while taken[base .. "_" .. i] do i = i + 1 end
    return base .. "_" .. i
end

--=============================================================
--  方块 / 地形
--=============================================================
local function zone()
    -- 优先用角色所在的那个区：换队/换局后 TeamColor 可能和实际站位不同步，
    -- 拿错区当基准会把整栋建筑建到别人的场地里（服务器直接拒绝，方块全部消失）
    local ch = lp.Character
    local pos = ch and ch:GetPivot().Position
    if pos then
        for _, v in ipairs(workspace:GetChildren()) do
            if v:IsA("BasePart") and v.Name:find("Zone") then
                local rel = v.CFrame:PointToObjectSpace(pos)
                local h = v.Size * 0.5
                if math.abs(rel.X) <= h.X and math.abs(rel.Z) <= h.Z and math.abs(rel.Y) <= h.Y + 160 then
                    return v
                end
            end
        end
    end
    -- 角色在区外（飞行、水里）时按队伍颜色找
    local tc = lp.TeamColor
    local name = tc and (tostring(tc.Name) .. "Zone") or nil
    if not name and lp.Team and lp.Team.TeamColor then
        name = tostring(lp.Team.TeamColor.Name) .. "Zone"
    end
    if name then
        local z = workspace:FindFirstChild(name)
        if z and z:IsA("BasePart") then return z end
    end
    return nil
end

local function zoneCF()
    local z = zone()
    return z and z.CFrame or CFrame.new(0, -12, 0)
end

local function myBlocks()
    local root = workspace:FindFirstChild("Blocks")
    if not root then return nil end
    return root:FindFirstChild(lp.Name)
end

local function owned(name)
    local d = lp:FindFirstChild("Data")
    local v = d and d:FindFirstChild(name)
    return (v and v.Value) or 0
end

-- 一次读全表，建造循环里每批刷新一次，避免每块都做两次查找
local function ownedMap()
    local map = {}
    local d = lp:FindFirstChild("Data")
    if d then
        for _, v in ipairs(d:GetChildren()) do
            local ok, val = pcall(function() return v.Value end)
            if ok and type(val) == "number" then map[v.Name] = val end
        end
    end
    return map
end

local function gold()
    local d = lp:FindFirstChild("Data")
    local v = d and d:FindFirstChild("Gold")
    return (v and v.Value) or 0
end

local function getTool()
    local ch = lp.Character
    if not ch then return nil end
    local t = ch:FindFirstChild("BuildingTool")
    if t then return t end
    local bp = lp:FindFirstChild("Backpack")
    local bt = bp and bp:FindFirstChild("BuildingTool")
    if bt then
        local hum = ch:FindFirstChildOfClass("Humanoid")
        if hum then
            pcall(function() hum:EquipTool(bt) end)
            task.wait(0.25)
            return ch:FindFirstChild("BuildingTool")
        end
    end
    return nil
end

local function buyMaterial(name)
    local ok, res = pcall(function()
        return workspace.ItemBoughtFromShop:InvokeServer(name, 1)
    end)
    return ok and res == true
end

-- 船体部件缓存：建造时每批刷新一次，避免逐块遍历整艘船
local anchorList = nil

local function refreshAnchors()
    local list = {}
    local folder = myBlocks()
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            local p = m.PrimaryPart or m:FindFirstChild("PPart")
            if p and p:IsA("BasePart") then list[#list + 1] = p end
        end
    end
    anchorList = list
    return list
end

local function scanFor(list, cf, maxDist, fromIdx)
    local p0 = cf.Position
    local best, bestD = nil, maxDist
    for i = fromIdx or #list, 1, -1 do
        local p = list[i]
        if p.Parent then
            local d = (p.Position - p0).Magnitude
            if d < bestD then
                best, bestD = p, d
                if d <= 2.2 then return best end
            end
        end
    end
    return best
end

local function nearestPart(cf, maxDist)
    local md = maxDist or 3.2
    local list = anchorList
    if not list then list = refreshAnchors() end
    local n = #list
    if n == 0 then return nil end
    -- 先只看最近放下的几十块：焊接要落在本次建造的船体上，
    -- 不能因为场地里正好有旧块就把座椅焊到别人的船上
    local p = scanFor(list, cf, md, n)
    if p and (p.Position - cf.Position).Magnitude <= 2.2 then return p end
    local from = math.max(1, n - 40)
    local q = scanFor(list, cf, md, from)
    if q then return q end
    return scanFor(list, cf, md, n)
end

-- 判断某个位置附近是否已经有方块（用来确认服务器真的把上一块同步过来了）
local function hasNear(cf, dist)
    local list = anchorList
    if not list then return false end
    local p0 = cf.Position
    for i = #list, 1, -1 do
        local p = list[i]
        if p.Parent and (p.Position - p0).Magnitude < dist then return true end
    end
    return false
end

-- 大模块（马达、炮座、座椅）中心离邻居更远，吸附半径要跟着放大，否则永远贴不上
local blockReach = {}
local function reachOf(name)
    local r = blockReach[name]
    if r then return r end
    r = 3.2
    local ok, t = pcall(function()
        local bp = game:GetService("ReplicatedStorage"):FindFirstChild("BuildingParts")
        return bp and bp:FindFirstChild(name)
    end)
    if ok and t then
        local p = t.PrimaryPart or t:FindFirstChild("PPart")
        if p and p:IsA("BasePart") then
            local sz = p.Size
            r = math.max(3.2, math.max(sz.X, sz.Y, sz.Z) * 0.5 + 2.4)
        end
    end
    blockReach[name] = r
    return r
end

-- 每个模板的半尺寸，用来算"贴合"所需的中心距离
local halfCache = {}
local function halfOf(name)
    local h = halfCache[name]
    if h then return h end
    h = Vector3.new(1, 1, 1)
    local ok, t = pcall(function()
        local bp = game:GetService("ReplicatedStorage"):FindFirstChild("BuildingParts")
        return bp and bp:FindFirstChild(name)
    end)
    if ok and t then
        local p = t.PrimaryPart or t:FindFirstChild("PPart")
        if p and p:IsA("BasePart") then h = p.Size * 0.5 end
    end
    halfCache[name] = h
    return h
end

local function extentAlong(h, dir)
    return math.abs(dir.X) * h.X + math.abs(dir.Y) * h.Y + math.abs(dir.Z) * h.Z
end

local function placeBlock(name, cf, ownN, cachedTool, allowOrphan)
    local tool = cachedTool or getTool()
    if not tool or not tool.Parent then return false, "未进入建造模式（先站到自己的建造区）" end
    local rf = tool:FindFirstChild("RF")
    if not rf then return false, "缺少 RF 接口" end
    local target = nearestPart(cf, reachOf(name))
    if not target then
        -- 座椅、马达、气球这类小件的目标位置常常是悬空的，
        -- 放大范围找一个最近的船体块，把它拉到贴面位置，服务器才会焊接
        target = nearestPart(cf, 9)
    end
    if not target and anchorList and #anchorList > 0 and not allowOrphan then
        return false, "找不到可焊接的相邻块"
    end
    if target then
        local delta = cf.Position - target.Position
        local d = delta.Magnitude
        if d > 0.01 then
            local dir = delta.Unit
            local need = extentAlong(halfOf(name), dir) + extentAlong(halfOf(target.Parent and target.Parent.Name or ""), dir)
            -- 有缝隙就推过去贴住；缝隙太大说明根本不是这块的邻居，别乱拉
            if d > need + 0.25 and d - need <= 5 then
                cf = CFrame.new(target.Position + dir * need) * (cf - cf.Position)
            end
        end
    end
    local off = target and target.CFrame:ToObjectSpace(cf) or nil
    local ok, res = pcall(function()
        return rf:InvokeServer(name, ownN or owned(name), target, off, false, cf, nil, false)
    end)
    -- 材料不足/位置非法时服务器会返回 false 而不报错，别当成成功
    if ok and res == false then return false, "服务器拒绝放置", cf end
    return ok, res, cf
end

--=============================================================
--  序列化
--=============================================================
local function r3(n)
    return math.floor(n * 1000 + 0.5) / 1000
end

local function cfToData(cf)
    local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
    return {
        x = r3(x), y = r3(y), z = r3(z),
        r = { r3(r00), r3(r01), r3(r02), r3(r10), r3(r11), r3(r12), r3(r20), r3(r21), r3(r22) },
    }
end

local function dataToCF(d)
    local r = d.r or { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
    return CFrame.new(d.x or 0, d.y or 0, d.z or 0, r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9])
end

local function scanBuild()
    local folder = myBlocks()
    if not folder then return {} end
    local z = zone()
    local origin = z and z.CFrame or CFrame.new(0, -12, 0)
    local half = nil
    if z then
        half = z.Size * 0.5 + Vector3.new(16, 60, 16)
    end
    local list = {}
    for _, m in ipairs(folder:GetChildren()) do
        local p = m.PrimaryPart or m:FindFirstChild("PPart")
        if p and p:IsA("BasePart") and m.Parent == folder then
            local inside = true
            if half then
                local rel = origin:PointToObjectSpace(p.Position)
                inside = math.abs(rel.X) <= half.X
                    and math.abs(rel.Y) <= half.Y
                    and math.abs(rel.Z) <= half.Z
            end
            if inside then
                list[#list + 1] = { n = m.Name, cf = origin:ToObjectSpace(p.CFrame), model = m }
            end
        end
    end
    return list
end

local function scanStable()
    local a = scanBuild()
    task.wait(0.13)
    local b = scanBuild()
    -- 用实例本身比对：刚放下的方块会被服务器微调位置，用坐标比对会误判成"已删除"
    local alive = {}
    for _, x in ipairs(b) do alive[x.model] = true end
    local out = {}
    for _, x in ipairs(a) do
        if alive[x.model] then
            x.model = nil
            out[#out + 1] = x
        end
    end
    return out
end

--=============================================================
--  3D 投影
--=============================================================
local previewFolder = nil

local function clearPreview()
    if previewFolder then
        pcall(function() previewFolder:Destroy() end)
        previewFolder = nil
    end
end

local function showPreview(blocks, color)
    clearPreview()
    if not BUILD_PARTS or not blocks or #blocks == 0 then return end
    local folder = Instance.new("Folder")
    folder.Name = "AuroraBABFTPreview"
    folder.Parent = cam
    local origin = zoneCF()
    local col = color or Color3.fromRGB(90, 160, 255)
    local count = 0
    for _, b in ipairs(blocks) do
        local tmpl = BUILD_PARTS:FindFirstChild(b.n)
        if tmpl then
            local m = tmpl:Clone()
            for _, p in ipairs(m:GetDescendants()) do
                if p:IsA("BasePart") then
                    p.Anchored = true
                    p.CanCollide = false
                    p.CanTouch = false
                    p.CanQuery = false
                    p.Transparency = 0.62
                    p.Color = col
                    p.Material = Enum.Material.Neon
                    p.CastShadow = false
                end
            end
            pcall(function() m:PivotTo(origin * b.cf) end)
            m.Parent = folder
            count = count + 1
            if count > 1400 then break end
        end
    end
    previewFolder = folder
    G.AuroraBABFTPreview = folder
end

--=============================================================
--  建造引擎
--=============================================================
local buildRun = 0

local function stopBuild(reason)
    S.autoBuild = false
    buildRun = buildRun + 1
    if reason then S.status = reason end
    if UI and UI.buildToggle then UI.buildToggle(false) end
end

local function materialCheck(blocks)
    local need, missing = {}, {}
    for _, b in ipairs(blocks) do need[b.n] = (need[b.n] or 0) + 1 end
    for name, n in pairs(need) do
        if owned(name) <= 0 then
            if S.autoBuy then buyMaterial(name) end
            if owned(name) <= 0 then missing[#missing + 1] = { name = name, n = n } end
        end
    end
    return missing
end

local function startBuild(blocks, label)
    if S.autoBuild then return end
    if not blocks or #blocks == 0 then toast("没有可建造的方块", false) return end
    if not getTool() then toast("请先回到自己的建造区（需要 BuildingTool）", false) return end

    S.autoBuild = true
    S.progress = 0
    S.built = 0
    S.total = #blocks
    S.status = "准备中"
    local myRun = buildRun + 1
    buildRun = myRun
    if UI and UI.buildToggle then UI.buildToggle(true) end

    task.spawn(function()
        local missing = materialCheck(blocks)
        S.missing = missing
        if #missing > 0 then
            local names = {}
            for i = 1, math.min(#missing, 3) do names[#names + 1] = missing[i].name end
            toast("缺少材料：" .. table.concat(names, "、") .. (S.autoBuy and "（自动购买失败）" or "（已开启自动补充可重试）"), false)
            task.wait(1.2)
        end

        local missSet = {}
        for _, m in ipairs(missing) do missSet[m.name] = true end

        -- 建造顺序：从最底层开始，同一层按 X→Z 扫描。
        -- 这样每块都能贴到已建好的相邻块，服务器才会把它焊到船上；
        -- 顺序一旦乱跳，方块会被当成独立块放下，船就会散架。
        table.sort(blocks, function(a, b)
            local ay, by = a.cf.Y, b.cf.Y
            if math.abs(ay - by) > 0.4 then return ay < by end
            local ax, bx = a.cf.X, b.cf.X
            if math.abs(ax - bx) > 0.4 then return ax < bx end
            return a.cf.Z < b.cf.Z
        end)

        local origin = zoneCF()
        S.status = "建造中"
        local delay = math.clamp(tonumber(S.buildDelay) or 0, 0, 0.3)
        local tool = getTool()

        -- 场地里已经有的位置直接跳过：重复建造时不用再挨个等服务器确认
        local existing = {}
        for _, x in ipairs(scanBuild()) do
            local p = x.cf.Position
            existing[("%d|%d|%d"):format(math.floor(p.X / 1.5 + 0.5), math.floor(p.Y / 1.5 + 0.5), math.floor(p.Z / 1.5 + 0.5))] = true
        end

        local queue, skipped = {}, 0
        for _, b in ipairs(blocks) do
            if not missSet[b.n] then
                local p = b.cf.Position
                local key = ("%d|%d|%d"):format(math.floor(p.X / 1.5 + 0.5), math.floor(p.Y / 1.5 + 0.5), math.floor(p.Z / 1.5 + 0.5))
                if existing[key] then
                    skipped = skipped + 1
                else
                    queue[#queue + 1] = b
                end
            end
        end
        local total = #queue
        if skipped > 0 then S.status = ("%d 块已存在，跳过"):format(skipped) end
        S.total = total
        local okCount = 0

        refreshAnchors()
        -- 服务器放好一块后会自动复制到本地，这里直接把它接进锚点表，
        -- 下一块立刻就能吸附上去，不用整表重扫
        local anchorConn
        local folder = myBlocks()
        if folder then
            anchorConn = folder.ChildAdded:Connect(function(m)
                local p = m.PrimaryPart or m:FindFirstChild("PPart")
                if p and p:IsA("BasePart") then
                    anchorList = anchorList or {}
                    anchorList[#anchorList + 1] = p
                end
            end)
        end

        for i, b in ipairs(queue) do
            if not S.autoBuild or buildRun ~= myRun then break end
            if not tool or not tool.Parent then tool = getTool() end
            if not tool then S.status = "建造工具丢失" break end

            local world = origin * b.cf
            -- 第一块没有邻居可贴，允许它单独落地当整艘船的根
            local orphan = (i == 1)
            local ok, _, finalCF = placeBlock(b.n, world, owned(b.n), tool, orphan)
            -- 附近暂时没有可吸附的块（比如建筑分段），等同步后再试，别直接落成散块
            local tries = 0
            while not ok and tries < 3 do
                tries = tries + 1
                task.wait(0.08)
                refreshAnchors()
                ok, _, finalCF = placeBlock(b.n, world, owned(b.n), tool, orphan)
            end
            if not ok and S.autoBuy then
                buyMaterial(b.n)
                task.wait(0.12)
                ok, _, finalCF = placeBlock(b.n, world, owned(b.n), tool)
            end
            if ok then
                okCount = okCount + 1
                -- 等这一块真的同步到本地，不然下一块找不到它当焊点
                refreshAnchors()
                local guardN = 0
                while not hasNear(finalCF or world, 1.8) and guardN < 5 do
                    guardN = guardN + 1
                    task.wait(0.06)
                    refreshAnchors()
                end
            end

            S.built = okCount
            S.progress = i / math.max(total, 1)
            S.status = ("建造中 %d/%d"):format(i, total)
            if delay > 0.004 then task.wait(delay) end
        end

        if anchorConn then anchorConn:Disconnect() end

        -- 收尾自检：有没有落下没焊上的块（座椅/马达悬空就会这样，坐上去开不动）
        local lonely = 0
        task.wait(0.5)
        refreshAnchors()
        local list = anchorList or {}
        for i = math.max(1, #list - total), #list do
            local p = list[i]
            if p and p.Parent then
                local w = 0
                for _, d in ipairs(p:GetChildren()) do
                    if d:IsA("Weld") or d:IsA("WeldConstraint") then w = w + 1 break end
                end
                if w == 0 then lonely = lonely + 1 end
            end
        end

        if buildRun == myRun then
            S.autoBuild = false
            S.progress = 1
            if lonely > 0 then
                toast(("有 %d 块没焊到船体上（位置悬空），建议删掉重建"):format(lonely), false)
            end
            if total == 0 and skipped > 0 then
                S.status = ("已存在 %d 块"):format(skipped)
                toast(("这 %d 块已经在场地里了"):format(skipped), true)
            else
                S.status = ("完成 %d/%d"):format(S.built, #blocks)
                toast(("建造结束：%d/%d 块"):format(S.built, #blocks), true)
            end
            if UI and UI.buildToggle then UI.buildToggle(false) end
        end
    end)
end

--=============================================================
--  一键通关
--=============================================================
local endPos, endPosAt = nil, -10
local endChest = nil
local lastFlyErr = 0

local function findEnd()
    local now = tick()
    if endPos and now - endPosAt < 2 then return endPos end
    endPosAt = now
    -- 直接路径取，避免每次全树递归搜索（BoatStages 有几千个部件，会卡帧）
    if not endChest or not endChest.Parent then
        local bs = workspace:FindFirstChild("BoatStages")
        local ns = bs and bs:FindFirstChild("NormalStages")
        local the = ns and ns:FindFirstChild("TheEnd")
        endChest = the and the:FindFirstChild("GoldenChest")
    end
    if not endChest then endPos = nil return nil end
    local trig = endChest:FindFirstChild("Trigger")
    if trig and trig:IsA("BasePart") then
        endPos = trig.Position
    else
        endPos = endChest:GetPivot().Position
    end
    return endPos
end

local function boatParts()
    local folder = myBlocks()
    if not folder then return nil end
    local parts = {}
    for _, m in ipairs(folder:GetChildren()) do
        local p = m.PrimaryPart or m:FindFirstChild("PPart")
        if p and p:IsA("BasePart") then parts[#parts + 1] = p end
    end
    if #parts == 0 then return nil end
    return parts
end

local function boatCenter(parts)
    local sum = Vector3.zero
    local low = nil
    for _, p in ipairs(parts) do
        sum = sum + p.Position
        local b = p.Position.Y - p.Size.Y * 0.5
        if not low or b < low then low = b end
    end
    return sum / #parts, low
end

-- 一次性批量移动，比逐块赋值少很多复制/物理开销
local shiftA, shiftB = {}, {}
local function boatShift(parts, move)
    local n = 0
    for _, p in ipairs(parts) do
        if p.Parent then
            n = n + 1
            shiftA[n] = p
            shiftB[n] = p.CFrame + move
        end
    end
    if n == 0 then return end
    for i = n + 1, #shiftA do shiftA[i] = nil shiftB[i] = nil end
    local ok = pcall(function()
        workspace:BulkMoveTo(shiftA, shiftB, Enum.BulkMoveMode.FireCFrameChanged)
    end)
    if not ok then
        for i = 1, n do
            local p = shiftA[i]
            if p and p.Parent then p.CFrame = shiftB[i] end
        end
    end
end

-- 飞行期间本地锚定，避免物理引擎和每帧位移互相拉扯造成顿挫
local flyAnchored = nil
local function flyAnchor(on, parts)
    if on then
        if flyAnchored then return end
        parts = parts or boatParts()
        if not parts then return end
        flyAnchored = {}
        for _, p in ipairs(parts) do
            flyAnchored[#flyAnchored + 1] = { p = p, a = p.Anchored }
            pcall(function() p.Anchored = true end)
        end
    else
        if not flyAnchored then return end
        for _, t in ipairs(flyAnchored) do
            if t.p.Parent then pcall(function() t.p.Anchored = t.a end) end
        end
        flyAnchored = nil
    end
end

local function boatRoot()
    local folder = myBlocks()
    if not folder then return nil end
    for _, m in ipairs(folder:GetChildren()) do
        local p = m.PrimaryPart or m:FindFirstChild("PPart")
        if p and p:IsA("BasePart") then return p end
    end
    return nil
end

local lastArriveAt = -10
local waterY, waterAt = -12.9, -10

-- 水面顶部（BABFT 的 workspace.Water 是透明判定块，顶部即海平面）
local function waterTop()
    local now = tick()
    if now - waterAt < 3 then return waterY end
    waterAt = now
    local w = workspace:FindFirstChild("Water")
    if w and w:IsA("BasePart") then
        waterY = w.Position.Y + w.Size.Y * 0.5
    end
    return waterY
end

-- 三阶段航线：先爬升出水 → 高空巡航 → 到宝箱正上方再下降
local function flyPlan(myPos, bottomY)
    local chest = findEnd()
    if not chest then return nil end

    local h = math.clamp(tonumber(F.height) or 40, 10, 200)
    local body = math.max(0, myPos.Y - (bottomY or myPos.Y))   -- 重心到底部的距离
    local cruiseY = waterTop() + h + body
    if chest.Y + 14 > cruiseY then cruiseY = chest.Y + 14 end

    local flat = Vector3.new(chest.X - myPos.X, 0, chest.Z - myPos.Z)
    local hDist = flat.Magnitude

    if myPos.Y < cruiseY - 3 and hDist > 24 then
        -- 先垂直拉升，绝不在低空横穿水面
        return Vector3.new(myPos.X, cruiseY, myPos.Z), "climb", chest, hDist, cruiseY
    elseif hDist > 26 then
        return Vector3.new(chest.X, cruiseY, chest.Z), "cruise", chest, hDist, cruiseY
    else
        return Vector3.new(chest.X, chest.Y + 6, chest.Z), "land", chest, hDist, cruiseY
    end
end

G.AuroraFlyConn = RunService.RenderStepped:Connect(function(dt)
    G.flyMirror = F.on
    if not F.on then flyAnchor(false) return end
    if dt > 0.05 then dt = 0.05 end

    local ch = lp.Character
    if ch then
        local hum = ch:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health <= 0 then
            F.on = false
            if UI and UI.flyToggle then UI.flyToggle() end
            toast("角色阵亡，飞行已停止", false)
            return
        end
    end

    local parts = boatParts()
    if parts then flyAnchor(true, parts) end
    local myPos, bottomY
    if parts then
        myPos, bottomY = boatCenter(parts)
    else
        myPos = ch and ch:GetPivot().Position
    end
    if not myPos then return end

    local target, stage = flyPlan(myPos, bottomY)
    if not target then return end
    G.flyStage = stage

    local delta = target - myPos
    local dist = delta.Magnitude

    if stage == "land" and dist < 7 then
        if F.armed then
            F.armed = false
            F.on = false
            if UI and UI.flyToggle then UI.flyToggle() end
            if tick() - lastArriveAt > 2 then
                lastArriveAt = tick()
                toast("已抵达终点宝箱", true)
            end
        end
        return
    end
    F.armed = true

    local step = math.min(dist, (F.speed or 600) * dt)
    local move = delta.Unit * step
    if parts then
        boatShift(parts, move)
        if ch then
            local hrp = ch:FindFirstChild("HumanoidRootPart")
            if hrp and (hrp.Position - myPos).Magnitude < 120 then
                pcall(function() ch:PivotTo(ch:GetPivot() + move) end)
            end
        end
    elseif ch then
        pcall(function() ch:PivotTo(ch:GetPivot() + move) end)
    end
end)

--=============================================================
--  界面 ·前线布局
--=============================================================
C.panel = Color3.fromRGB(248, 248, 250)
C.sidebar = Color3.fromRGB(238, 238, 242)
C.line = Color3.fromRGB(230, 230, 236)

local W, H = 740, 540

local hub = new("ScreenGui", {
    Name = "AuroraBABFTHub",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 50,
}, pg)

local win = new("Frame", {
    Name = "Window",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.54, 0),
    Size = UDim2.fromOffset(W, H),
    BackgroundTransparency = 1,
}, hub)

local winScale = new("UIScale", { Scale = 1 }, win)

local shadow = new("ImageLabel", {
    Image = "rbxassetid://6015897843",
    ImageColor3 = Color3.new(0, 0, 0),
    ImageTransparency = 0.76,
    ScaleType = Enum.ScaleType.Slice,
    SliceCenter = Rect.new(49, 49, 450, 450),
    BackgroundTransparency = 1,
    Size = UDim2.new(1, 34, 1, 34),
    Position = UDim2.new(0, -17, 0, -13),
    ZIndex = 0,
}, win)

local shell = new("CanvasGroup", {
    Name = "Shell",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = C.panel,
    BackgroundTransparency = 0.04,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    ZIndex = 1,
}, win)
corner(shell, 26)
stroke(shell, Color3.fromRGB(255, 255, 255), 1.4, 0.35)

-- 品牌区
txt(shell, "LA · 造船寻宝", 21, C.ink, FONTB, 26, 16, 320, 30)
txt(shell, "A U R O R A   B U I L D", 8, C.sub, FONTM, 28, 48, 320, 12)

local timeText = txt(shell, os.date("%H:%M"), 11, C.sub, FONTM, 470, 25, 84, 16)
timeText.TextXAlignment = Enum.TextXAlignment.Right

local function chip(text, x, w, cb)
    local b = new("TextButton", {
        Position = UDim2.fromOffset(x, 22),
        Size = UDim2.fromOffset(w, 28),
        BackgroundColor3 = C.sidebar,
        BackgroundTransparency = 0.1,
        Text = text,
        TextColor3 = C.sub,
        Font = FONTB,
        TextSize = 11,
        AutoButtonColor = false,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, shell)
    corner(b, 9)
    if cb then b.MouseButton1Click:Connect(cb) end
    return b
end

local userScale, fitMul = 1, 1
local scaleSteps = { 1, 1.15, 1.3, 0.85, 0.7 }
local scaleIndex = 1
local scaleBtn

local function clampPos()
    local vp = hub.AbsoluteSize
    if vp.X <= 0 or vp.Y <= 0 then return end
    local sc = winScale.Scale
    local sw = win.Size.X.Offset * sc
    local sh = win.Size.Y.Offset * sc
    local px, py = win.Position.X, win.Position.Y
    local left = vp.X * px.Scale + px.Offset - sw * 0.5
    local top = vp.Y * py.Scale + py.Offset - sh * 0.5
    local nx = math.clamp(left, 6, math.max(6, vp.X - sw - 6))
    local ny = math.clamp(top, 44, math.max(44, vp.Y - sh - 6))
    if math.abs(nx - left) > 0.5 or math.abs(ny - top) > 0.5 then
        win.Position = UDim2.new(px.Scale, px.Offset + (nx - left), py.Scale, py.Offset + (ny - top))
    end
end

local function applyScale()
    local vp = hub.AbsoluteSize
    fitMul = 1
    if vp.X > 0 and vp.Y > 0 then
        fitMul = math.clamp(math.min(vp.X / (W + 80), vp.Y / (H + 72)), 0.6, 1)
    end
    winScale.Scale = math.clamp(fitMul * userScale, 0.45, 1)
    if scaleBtn then
        scaleBtn.Text = "UI " .. string.format("%d%%", math.floor(winScale.Scale * 100 + 0.5))
    end
    task.defer(clampPos)
end

scaleBtn = chip("UI 100%", 566, 56, function()
    scaleIndex = scaleIndex % #scaleSteps + 1
    userScale = scaleSteps[scaleIndex]
    applyScale()
end)
applyScale()
hub:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
    applyScale()
    clampPos()
end)

local minBtn = chip("—", 630, 34)
local closeBtn = chip("×", 672, 34)

-- 侧栏
local side = new("Frame", {
    Name = "Sidebar",
    Position = UDim2.fromOffset(0, 76),
    Size = UDim2.fromOffset(160, H - 76),
    BackgroundColor3 = C.sidebar,
    BackgroundTransparency = 0.28,
    BorderSizePixel = 0,
    ZIndex = 2,
}, shell)

new("Frame", {
    Position = UDim2.fromOffset(159, 14),
    Size = UDim2.new(0, 1, 1, -28),
    BackgroundColor3 = C.line,
    BackgroundTransparency = 0.25,
    BorderSizePixel = 0,
    ZIndex = 2,
}, side)

txt(side, "功能列表", 10, C.sub, FONTM, 20, 16, 120, 16)

local pages = {
    { name = "3D 建筑", sub = "PROJECTION / BUILD" },
    { name = "建筑库", sub = "EXPORT / IMPORT" },
    { name = "实用", sub = "UTILITY" },
}

local pill = new("Frame", {
    Name = "SelectionPill",
    Position = UDim2.fromOffset(10, 40),
    Size = UDim2.fromOffset(140, 44),
    BackgroundColor3 = C.card,
    BorderSizePixel = 0,
    ZIndex = 3,
}, side)
corner(pill, 16)
stroke(pill, C.line, 1, 0.3)

local navBtns = {}
for i, p in ipairs(pages) do
    local b = new("TextButton", {
        Name = "Nav" .. i,
        Position = UDim2.fromOffset(10, 40 + (i - 1) * 50),
        Size = UDim2.fromOffset(140, 44),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 4,
    }, side)
    local t1 = txt(b, p.name, 14, i == 1 and C.ink or C.sub, FONTB, 18, 6, 108, 18)
    local t2 = txt(b, p.sub, 7, C.sub, FONTM, 18, 25, 112, 12)
    t2.TextTransparency = 0.2
    navBtns[i] = { btn = b, title = t1, sub = t2 }
end

txt(side, "v1.0 · 真实接口 · 非猜测", 8, C.sub, FONTM, 20, H - 76 - 30, 140, 12)

-- 标题
local headerTitle = txt(shell, pages[1].name, 21, C.ink, FONTB, 184, 82, 300, 28)
local headerSub = txt(shell, pages[1].sub, 8, C.sub, FONTM, 430, 92, 284, 14)
headerSub.TextXAlignment = Enum.TextXAlignment.Right

-- 内容
local content = new("Frame", {
    Name = "Content",
    Position = UDim2.fromOffset(184, 116),
    Size = UDim2.new(1, -210, 1, -136),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
    ZIndex = 2,
}, shell)

local pageFrames = {}
for i = 1, 3 do
    local sf = new("ScrollingFrame", {
        Name = "Page" .. i,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = C.track,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        Visible = i == 1,
        ZIndex = 2,
    }, content)
    local p = Instance.new("UIPadding")
    p.PaddingLeft = UDim.new(0, 14)
    p.PaddingRight = UDim.new(0, 14)
    p.PaddingTop = UDim.new(0, 6)
    p.PaddingBottom = UDim.new(0, 18)
    p.Parent = sf
    local l = Instance.new("UIListLayout")
    l.Padding = UDim.new(0, 10)
    l.SortOrder = Enum.SortOrder.LayoutOrder
    l.Parent = sf
    pageFrames[i] = sf
end

local function switchPage(i)
    S.page = i
    for k = 1, 3 do
        pageFrames[k].Visible = k == i
        local nav = navBtns[k]
        nav.title.TextColor3 = (k == i) and C.ink or C.sub
        nav.sub.TextTransparency = (k == i) and 0.2 or 0.55
    end
    headerTitle.Text = pages[i].name
    headerSub.Text = pages[i].sub
    Tween:Create(pill, TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
        Position = UDim2.fromOffset(10, 40 + (i - 1) * 50),
    }):Play()
end

for i, nav in ipairs(navBtns) do
    nav.btn.MouseButton1Click:Connect(function() switchPage(i) end)
end

--=============================================================
--  控件工厂
--=============================================================
local function card(parent, title, sub, h)
    local c = new("Frame", {
        Name = "Card",
        LayoutOrder = #parent:GetChildren() + 1,
        Size = UDim2.new(1, 0, 0, h or 96),
        BackgroundColor3 = C.card,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, parent)
    corner(c, 16)
    stroke(c, C.line, 1, 0.35)
    if title then
        txt(c, title, 14, C.ink, FONTB, 16, 13, 340, 18)
        if sub then txt(c, sub, 10, C.sub, FONTM, 16, 31, 430, 14) end
    end
    return c
end

local function switch(parent, x, y, get, set, id)
    local track = new("Frame", {
        Name = "Sw_" .. (id or "X"),
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(40, 22),
        BackgroundColor3 = get() and C.accent or C.track,
        BorderSizePixel = 0,
    }, parent)
    corner(track, 11)
    local knob = new("Frame", {
        Position = UDim2.new(0, get() and 21 or 3, 0, 3),
        Size = UDim2.fromOffset(16, 16),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
    }, track)
    corner(knob, 8)
    local btn = new("TextButton", {
        Name = "Hit",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
    }, track)

    local function render(v)
        Tween:Create(track, TweenInfo.new(0.18), {
            BackgroundColor3 = v and C.accent or C.track,
        }):Play()
        Tween:Create(knob, TweenInfo.new(0.18), {
            Position = UDim2.new(0, v and 21 or 3, 0, 3),
        }):Play()
    end

    local lastTap = 0
    btn.MouseButton1Click:Connect(function()
        local now = tick()
        if now - lastTap < 0.22 then return end
        lastTap = now
        local v = not get()
        set(v)
        task.defer(function() render(get()) end)
    end)
    return { track = track, render = render, sync = function() render(get()) end }
end

local function rowToggle(parent, y, title, desc, get, set, id)
    local t = txt(parent, title, 13, C.ink, FONTM, 16, y, 340, 18)
    local d = nil
    if desc then d = txt(parent, desc, 10, C.sub, FONT, 16, y + 17, 420, 14) end
    local sw = switch(parent, 448, y, get, set, id)
    return { title = t, desc = d, sw = sw }
end

local function rowButton(parent, y, title, desc, btnText, cb)
    txt(parent, title, 13, C.ink, FONTM, 16, y, 300, 18)
    if desc then txt(parent, desc, 10, C.sub, FONT, 16, y + 17, 380, 14) end
    local b = new("TextButton", {
        Position = UDim2.fromOffset(390, y - 2),
        Size = UDim2.fromOffset(96, 30),
        BackgroundColor3 = C.accent,
        Text = btnText,
        TextColor3 = C.onAcc,
        Font = FONTB,
        TextSize = 12,
        AutoButtonColor = false,
        BorderSizePixel = 0,
    }, parent)
    corner(b, 9)
    b.MouseButton1Click:Connect(cb)
    return b
end

local function rowSlider(parent, y, title, minV, maxV, get, set, fmt)
    txt(parent, title, 13, C.ink, FONTM, 16, y, 300, 18)
    local val = txt(parent, fmt(get()), 11, C.sub, FONTB, 392, y + 1, 94, 16)
    val.TextXAlignment = Enum.TextXAlignment.Right
    local bar = new("Frame", {
        Position = UDim2.fromOffset(16, y + 24),
        Size = UDim2.fromOffset(470, 4),
        BackgroundColor3 = C.track,
        BorderSizePixel = 0,
    }, parent)
    corner(bar, 2)
    local fill = new("Frame", {
        Size = UDim2.new((get() - minV) / (maxV - minV), 0, 1, 0),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
    }, bar)
    corner(fill, 2)
    local dot2 = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new((get() - minV) / (maxV - minV), 0, 0.5, 0),
        Size = UDim2.fromOffset(12, 12),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
    }, bar)
    corner(dot2, 6)
    stroke(dot2, C.accent, 2, 0)
    local hit = new("TextButton", {
        Position = UDim2.new(0, 0, 0, -10),
        Size = UDim2.new(1, 0, 0, 24),
        BackgroundTransparency = 1,
        Text = "",
    }, bar)

    local dragging = false
    local function apply(mx)
        local rel = math.clamp((mx - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
        local v = minV + (maxV - minV) * rel
        set(v)
        fill.Size = UDim2.new(rel, 0, 1, 0)
        dot2.Position = UDim2.new(rel, 0, 0.5, 0)
        val.Text = fmt(get())
    end
    hit.MouseButton1Down:Connect(function() dragging = true end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            apply(input.Position.X)
        end
    end)
    return { value = val, fill = fill }
end

--=============================================================
--  第 1 页：3D 建筑
--=============================================================
local p1 = pageFrames[1]

local heroCard = card(p1, "建筑投影", "载入建筑文件后开启投影，建造区即可看到全息预览", 68)
heroCard.Name = "HeroCard"
local heroState = txt(heroCard, "未载入建筑", 11, C.sub, FONTM, 16, 46, 460, 16)

local projCard = card(p1, "投影与建造", "投影只看不建；开启建造会从底部逐块焊接施工", 192)
projCard.Name = "ProjCard"
rowToggle(projCard, 48, "3D 投影", "在建造区显示建筑全息轮廓", function() return S.proj end, function(v)
    S.proj = v
    if v then
        if S.build then
            showPreview(S.build.blocks, Color3.fromRGB(80, 150, 255))
        else
            toast("请先在建筑库载入一个建筑", false)
            S.proj = false
            return
        end
    else
        clearPreview()
    end
end, "Proj")

UI.buildSw = rowToggle(projCard, 100, "自动建造", "逐块调用真实放置接口，可穿墙建造", function() return S.autoBuild end, function(v)
    if v then
        if not S.build then toast("请先在建筑库载入一个建筑", false) return end
        startBuild(S.build.blocks, S.build.name)
    else
        stopBuild("已暂停")
    end
end, "Build").sw

rowSlider(projCard, 156, "建造间隔", 0, 0.2,
    function() return math.clamp(tonumber(S.buildDelay) or 0, 0, 0.2) end,
    function(v) S.buildDelay = math.clamp(v, 0, 0.2) end,
    function(v) return v < 0.005 and "极速（不额外等待）" or string.format("%d ms", math.floor(v * 1000 + 0.5)) end)

local matCard = card(p1, "材料", "缺少的方块类型会自动从商店购买", 116)
matCard.Name = "MatCard"
rowToggle(matCard, 46, "材料不足自动补充", "自动调用商店购买接口补货", function() return S.autoBuy end, function(v) S.autoBuy = v end)
local goldLabel = txt(matCard, "金币 --", 11, C.sub, FONTM, 16, 84, 180, 14)
local missLabel = txt(matCard, "缺少材料：无", 11, C.sub, FONTM, 200, 84, 300, 14)

local progCard = card(p1, "进度", "实时状态", 84)
progCard.Name = "ProgCard"
local progBar = new("Frame", {
    Position = UDim2.fromOffset(16, 46),
    Size = UDim2.fromOffset(470, 8),
    BackgroundColor3 = C.track,
    BorderSizePixel = 0,
}, progCard)
corner(progBar, 4)
local progFill = new("Frame", {
    Size = UDim2.new(0, 0, 1, 0),
    BackgroundColor3 = C.green,
    BorderSizePixel = 0,
}, progBar)
corner(progFill, 4)
local progText = txt(progCard, "待机", 10, C.sub, FONTM, 16, 60, 470, 16)

UI.buildToggle = function()
    if UI.buildSw then UI.buildSw.sync() end
end
UI.flyToggle = function()
    if UI.flySw then UI.flySw.sync() end
end

--=============================================================
--  第 2 页：建筑库（导出 / 导入）
--=============================================================
local p2 = pageFrames[2]

local expCard = card(p2, "导出当前建筑", "命名 · 扫描建造区 · 全息展示 · 再点一次确认", 180)
expCard.Name = "ExpCard"
local expDesc = txt(expCard, "建造区里还没有方块", 10, C.sub, FONTM, 16, 48, 460, 14)

local nameWrap = new("Frame", {
    Name = "NameWrap",
    Position = UDim2.fromOffset(16, 68),
    Size = UDim2.new(1, -32, 0, 32),
    BackgroundColor3 = C.sidebar,
    BorderSizePixel = 0,
}, expCard)
corner(nameWrap, 10)
local nameBox = new("TextBox", {
    Name = "NameBox",
    Position = UDim2.fromOffset(12, 0),
    Size = UDim2.new(1, -24, 1, 0),
    BackgroundTransparency = 1,
    Text = "",
    PlaceholderText = "建筑名称（留空自动命名，重名不覆盖）",
    PlaceholderColor3 = C.sub,
    TextColor3 = C.ink,
    Font = FONTM,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
    ClearTextOnFocus = false,
    BorderSizePixel = 0,
}, nameWrap)

local expBtn = new("TextButton", {
    Name = "ExportBtn",
    Position = UDim2.fromOffset(16, 110),
    Size = UDim2.new(1, -32, 0, 42),
    BackgroundColor3 = C.accent,
    Text = "① 扫描建造区并预览",
    TextColor3 = C.onAcc,
    Font = FONTB,
    TextSize = 13,
    AutoButtonColor = false,
    BorderSizePixel = 0,
}, expCard)
corner(expBtn, 12)

local function resetExport()
    S.exportStage = 0
    S.exportPreview = false
    expBtn.Text = "① 扫描建造区并预览"
    expBtn.BackgroundColor3 = C.accent
    if not (S.proj and S.build) then clearPreview() end
end

local function doExport()
    local blocks = scanStable()
    if #blocks == 0 then toast("建造区是空的，先放几个方块", false) return end

    local want = sanitize((nameBox.Text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    want = string.gsub(want, "%.json$", "")
    want = string.gsub(want, "%.%.", "_")
    want = want:sub(1, 40)
    if want == "" then want = "建造_" .. stamp() end
    local finalName = uniqueName(want)

    local data = {
        name = finalName,
        saved = os.date("%Y-%m-%d %H:%M"),
        zone = (zone() and zone().Name) or "Unknown",
        blocks = {},
    }
    for _, b in ipairs(blocks) do
        local d = cfToData(b.cf)
        d.n = b.n
        data.blocks[#data.blocks + 1] = d
    end
    local ok, path, err = writeBuild(finalName, data)
    if ok then
        nameBox.Text = ""
        toast(("已导出 %d 块 · %s.json"):format(#blocks, finalName), true)
        S.exportStage = 0
        expBtn.Text = "① 扫描建造区并预览"
        expBtn.BackgroundColor3 = C.accent
        expDesc.Text = ("已保存 %d 块：%s.json"):format(#blocks, finalName)
        if S.proj and S.build then showPreview(S.build.blocks, Color3.fromRGB(80, 150, 255)) else clearPreview() end
        if UI.refreshLib then UI.refreshLib() end
    else
        toast("写入失败：" .. tostring(err), false)
    end
end

local lastExportTap = 0
expBtn.MouseButton1Click:Connect(function()
    local now = tick()
    if now - lastExportTap < 0.3 then return end
    lastExportTap = now
    if S.exportStage == 0 then
        local blocks = scanStable()
        if #blocks == 0 then toast("建造区是空的，先放几个方块", false) return end
        S.exportStage = 1
        showPreview(blocks, Color3.fromRGB(255, 170, 60))
        expBtn.Text = ("② 确认导出（%d 块）"):format(#blocks)
        expBtn.BackgroundColor3 = C.green
        expDesc.Text = "橙色全息为即将导出的建筑，再点一次确认"
        S.status = "待确认导出"
        task.delay(20, function()
            if S.exportStage == 1 then
                resetExport()
                expDesc.Text = "已取消（超时）"
                if S.proj and S.build then showPreview(S.build.blocks, Color3.fromRGB(80, 150, 255)) else clearPreview() end
            end
        end)
    else
        doExport()
    end
end)

-- 供其它脚本 / 调试调用
G.AuroraBABFTState = S
G.AuroraBABFTBuild = startBuild
G.AuroraBABFTExport = doExport
G.AuroraBABFTScan = scanStable
G.AuroraBABFTNameBox = nameBox

local libCard = card(p2, "建筑文件", "点击载入到 3D 建筑页，可投影或直接建造", 316)
libCard.Name = "LibCard"
local libScroll = new("ScrollingFrame", {
    Position = UDim2.fromOffset(16, 50),
    Size = UDim2.new(1, -32, 0, 248),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = C.line,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, libCard)

local emptyHint = txt(libCard, "还没有建筑文件，先导出一次试试", 10, C.sub, FONT, 16, 56, 400, 16)
local libCount = txt(libCard, "", 10, C.sub, FONTB, 16, 14, 450, 16)
libCount.TextXAlignment = Enum.TextXAlignment.Right

local function loadBuildFile(path, displayName)
    local data = readBuild(path)
    if not data or not data.blocks then
        toast("文件损坏或格式不对", false)
        return
    end
    local blocks = {}
    for _, b in ipairs(data.blocks) do
        if b.n and b.r then
            blocks[#blocks + 1] = { n = b.n, cf = dataToCF(b) }
        end
    end
    S.build = { name = data.name or displayName, blocks = blocks }
    S.buildName = S.build.name
    heroState.Text = ("已载入：%s · %d 块"):format(S.build.name, #blocks)
    toast(("已载入 %s（%d 块）"):format(S.build.name, #blocks), true)
    if S.proj then showPreview(blocks, Color3.fromRGB(80, 150, 255)) end
    switchPage(1)
end

UI.refreshLib = function()
    for _, ch in ipairs(libScroll:GetChildren()) do
        if ch:IsA("TextButton") or ch:IsA("Frame") then ch:Destroy() end
    end
    local files = listBuilds()
    emptyHint.Visible = #files == 0
    libCount.Text = #files > 0 and ("%d 个建筑"):format(#files) or ""
    for i, path in ipairs(files) do
        local fileName = path:match("([^/\\]+)%.json$") or path
        local row = new("Frame", {
            Position = UDim2.fromOffset(0, (i - 1) * 46),
            Size = UDim2.new(1, 0, 0, 40),
            BackgroundColor3 = C.sidebar,
            BackgroundTransparency = 0.2,
            BorderSizePixel = 0,
        }, libScroll)
        corner(row, 11)
        txt(row, fileName, 11, C.ink, FONTM, 12, 6, 250, 16)
        local meta = txt(row, "建筑文件", 8, C.sub, FONT, 12, 22, 220, 12)

        local loadB = new("TextButton", {
            Position = UDim2.new(1, -154, 0, 6),
            Size = UDim2.fromOffset(72, 28),
            BackgroundColor3 = C.accent,
            Text = "载入",
            TextColor3 = C.onAcc,
            Font = FONTB,
            TextSize = 11,
            AutoButtonColor = false,
            BorderSizePixel = 0,
        }, row)
        corner(loadB, 8)

        local delB = new("TextButton", {
            Position = UDim2.new(1, -76, 0, 6),
            Size = UDim2.fromOffset(64, 28),
            BackgroundColor3 = Color3.fromRGB(244, 240, 242),
            Text = "删除",
            TextColor3 = C.red,
            Font = FONTB,
            TextSize = 11,
            AutoButtonColor = false,
            BorderSizePixel = 0,
        }, row)
        corner(delB, 8)

        loadB.MouseButton1Click:Connect(function()
            local data = readBuild(path)
            if data and data.blocks then
                meta.Text = ("%d 块 · %s"):format(#data.blocks, tostring(data.saved or ""))
            end
            loadBuildFile(path, fileName)
        end)
        delB.MouseButton1Click:Connect(function()
            pcall(function() delfile(path) end)
            toast("已删除 " .. fileName, true)
            UI.refreshLib()
        end)
    end
end

--=============================================================
--  第 3 页：实用
--=============================================================
local p3 = pageFrames[3]

local flyCard = card(p3, "一键通关", "先拉升到水面上方，再平移到终点宝箱，可反复开关", 212)
flyCard.Name = "FlyCard"
UI.flySw = rowToggle(flyCard, 48, "开启飞行", "随时可关；再次开启会重新起飞", function() return F.on end, function(v)
    if v then
        endPos = nil
        endPosAt = -10
        F.armed = false
        local t = findEnd()
        if not t then toast("本局还没加载终点宝箱，稍后再试", false) F.on = false return end
        F.on = true
        toast(("起飞：保持水面上方 %d m"):format(math.floor(math.clamp(tonumber(F.height) or 40, 10, 200))), true)
    else
        F.on = false
    end
end, "Fly").sw
rowSlider(flyCard, 100, "飞行速度", 100, 1500, function() return F.speed end, function(v) F.speed = v end,
    function(v) return string.format("%d 格/秒", math.floor(v)) end)
rowSlider(flyCard, 154, "飞行高度", 10, 200,
    function() return math.clamp(tonumber(F.height) or 40, 10, 200) end,
    function(v) F.height = math.clamp(math.floor(v), 10, 200) end,
    function(v) return string.format("水面上方 %d m", math.floor(v)) end)

local infoCard = card(p3, "信息", "实时读取", 128)
infoCard.Name = "InfoCard"
local infoText = txt(infoCard, "—", 10, C.sub, FONTM, 16, 48, 460, 70)
infoText.TextYAlignment = Enum.TextYAlignment.Top

--=============================================================
--  窗口交互
--=============================================================
do
    local dragging, dragStart, startPos = false, nil, nil
    shell.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            local y = input.Position.Y - win.AbsolutePosition.Y
            if y > 0 and y < 70 then
                dragging = true
                dragStart = input.Position
                startPos = win.Position
            end
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            clampPos()
        end
    end)
end

local minimized = false
minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    win.Size = minimized and UDim2.fromOffset(W, 76) or UDim2.fromOffset(W, H)
    content.Visible = not minimized
    side.Visible = not minimized
    minBtn.Text = minimized and "+" or "—"
    task.defer(clampPos)
end)

closeBtn.MouseButton1Click:Connect(function()
    S.autoBuild = false
    F.on = false
    clearPreview()
    hub:Destroy()
end)

--=============================================================
--  灵动岛
--=============================================================
local islandBtn = new("TextButton", {
    Name = "DynamicIsland",
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, 8),
    Size = UDim2.fromOffset(178, 30),
    BackgroundColor3 = Color3.fromRGB(20, 20, 24),
    BackgroundTransparency = 0.04,
    Text = "",
    AutoButtonColor = false,
    BorderSizePixel = 0,
    ZIndex = 30,
}, hub)
corner(islandBtn, 15)
stroke(islandBtn, Color3.fromRGB(255, 255, 255), 1, 0.86)

local islandScale = new("UIScale", { Scale = 1 }, islandBtn)

local islandDot = new("Frame", {
    Position = UDim2.fromOffset(13, 11.5),
    Size = UDim2.fromOffset(7, 7),
    BackgroundColor3 = Color3.fromRGB(112, 233, 169),
    BorderSizePixel = 0,
    ZIndex = 31,
}, islandBtn)
corner(islandDot, 4)

local islandName = txt(islandBtn, "BA HUB", 10, Color3.fromRGB(250, 250, 252), FONTB, 25, 0, 62, 30)
islandName.ZIndex = 31

local islandText = txt(islandBtn, "待机", 10, Color3.fromRGB(170, 174, 183), FONTM, 0, 0, 100, 30)
islandText.AnchorPoint = Vector2.new(1, 0)
islandText.Position = UDim2.new(1, -14, 0, 0)
islandText.TextXAlignment = Enum.TextXAlignment.Right
islandText.ZIndex = 31

G.islandTweens = G.islandTweens or {}
local function keepTween(t)
    G.islandTweens[#G.islandTweens + 1] = t
    if #G.islandTweens > 24 then table.remove(G.islandTweens, 1) end
    t:Play()
    return t
end

local function popIsland()
    G.islandPopCount = (G.islandPopCount or 0) + 1
    local restoreW = islandBtn.Size.X.Offset
    islandBtn.Size = UDim2.fromOffset(restoreW - 12, 26)
    islandBtn.BackgroundTransparency = 0.02
    task.delay(0.1, function()
        if not islandBtn.Parent then return end
        keepTween(Tween:Create(islandBtn, TweenInfo.new(0.36, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
            Size = UDim2.fromOffset(restoreW, 30),
            BackgroundTransparency = 0.04,
        }))
    end)
end

local hubShown = true
local function setHub(v)
    hubShown = v
    if v then
        win.Visible = true
        shell.Size = UDim2.fromScale(0.96, 0.96)
        shell.GroupTransparency = 0.55
        keepTween(Tween:Create(shell, TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
            Size = UDim2.fromScale(1, 1),
            GroupTransparency = 0,
        }))
    else
        keepTween(Tween:Create(shell, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Size = UDim2.fromScale(0.96, 0.96),
            GroupTransparency = 1,
        }))
        task.delay(0.2, function()
            if not hubShown then win.Visible = false end
        end)
    end
end

local lastIslandTap = 0
local islandBootAt = tick()
islandBtn.MouseButton1Click:Connect(function()
    local now = tick()
    if now - islandBootAt < 1.2 then return end
    if now - lastIslandTap < 0.4 then return end
    lastIslandTap = now
    popIsland()
    setHub(not hubShown)
end)

UI.setIsland = function(text, kind)
    local chars = (utf8 and utf8.len(text)) or #text
    local targetW = math.clamp(146 + chars * 9, 170, 214)
    if math.abs(islandBtn.Size.X.Offset - targetW) > 3 then
        keepTween(Tween:Create(islandBtn, TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
            Size = UDim2.fromOffset(targetW, 30),
        }))
    end
    if islandText.Text ~= text then
        Tween:Create(islandText, TweenInfo.new(0.07), { TextTransparency = 0.45 }):Play()
        task.delay(0.08, function()
            islandText.Text = text
            Tween:Create(islandText, TweenInfo.new(0.16), { TextTransparency = 0 }):Play()
        end)
    end
    local target = Color3.fromRGB(120, 120, 132)
    if kind == "ok" then
        target = Color3.fromRGB(112, 233, 169)
    elseif kind == "warn" then
        target = Color3.fromRGB(255, 170, 60)
    end
    if islandDot.BackgroundColor3 ~= target then
        Tween:Create(islandDot, TweenInfo.new(0.22), { BackgroundColor3 = target }):Play()
    end
end

task.spawn(function()
    while hub.Parent do
        timeText.Text = os.date("%H:%M")
        task.wait(10)
    end
end)

-- 快捷键
UIS.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        local now = tick()
        if now - (G.hubToggleAt or 0) > 0.4 then
            G.hubToggleAt = now
            setHub(not hubShown)
        end
    end
end)

--=============================================================
--  状态刷新
--=============================================================
task.spawn(function()
    while hub.Parent do
        local folder = myBlocks()
        local n = folder and #folder:GetChildren() or 0
        if goldLabel then goldLabel.Text = "金币 " .. tostring(gold()) end
        if missLabel then
            if S.missing and #S.missing > 0 then
                local names = {}
                for i = 1, math.min(#S.missing, 3) do names[#names + 1] = S.missing[i].name end
                missLabel.Text = "缺少：" .. table.concat(names, "、")
                missLabel.TextColor3 = C.red
            else
                missLabel.Text = "缺少材料：无"
                missLabel.TextColor3 = C.sub
            end
        end
        progFill.Size = UDim2.new(math.clamp(S.progress, 0, 1), 0, 1, 0)
        progText.Text = ("%s   ·   建造区 %d 块"):format(S.status, n)
        if UI.setIsland then
            if F.on then
                UI.setIsland("飞行中", "ok")
            elseif S.autoBuild then
                UI.setIsland("建造 " .. math.floor(math.clamp(S.progress, 0, 1) * 100) .. "%", "warn")
            elseif S.proj then
                UI.setIsland("投影中", "ok")
            else
                UI.setIsland("待机", nil)
            end
        end
        local t = findEnd()
        infoText.Text = ("建造区方块：%d\n金币：%d\n终点宝箱：%s\n当前队伍：%s"):format(
            n, gold(),
            t and string.format("%.0f, %.0f, %.0f", t.X, t.Y, t.Z) or "未加载",
            tostring(lp.Team and lp.Team.Name or lp.TeamColor.Name)
        )
        task.wait(0.5)
    end
end)

-- 自动投影跟随（建造区移动/换区时重建）
task.spawn(function()
    while hub.Parent do
        if S.proj and S.build then
            if not previewFolder or not previewFolder.Parent then
                showPreview(S.build.blocks, Color3.fromRGB(80, 150, 255))
            end
        end
        task.wait(2)
    end
end)

UI.refreshLib()
switchPage(1)
setHub(true)
task.delay(0.5, function()
    if hub.Parent then setHub(true) end
end)

G.AuroraBABFTCleanup = function()
    S.autoBuild = false
    F.on = false
    clearPreview()
    if hub then hub:Destroy() end
end

toast("AURORA 已加载 · 右键 Shift 隐藏面板", true)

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

--// ===== WindUI 界面（图标仅在顶栏与标签栏）=====
pcall(function()
    if hub then hub.Enabled = false hub.DisplayOrder = -1 end
end)

local Window = WindUI:CreateWindow({
    Title = "LA HUB · 造船寻宝", Icon = "ship", Author = "LA HUB",
    Folder = "LAHub_BABFWindUI", Size = UDim2.fromOffset(560, 470),
    Transparent = true, Theme = "Dark", SideBarWidth = 168,
    HideSearchBar = true, ScrollBarEnabled = true, ToggleKey = Enum.KeyCode.RightShift,
})

local function T(tab,title,desc,value,cb)
    tab:Toggle({ Title=title, Desc=desc or "", Value=value==true, Callback=cb })
end
local function SL(tab,title,desc,min,max,def,step,cb)
    tab:Slider({ Title=title, Desc=desc or "",
        Value={Min=min,Max=max,Default=def or min,Step=step}, Callback=cb })
end

local function buildNames()
    local out={}
    pcall(function()
        for _,path in ipairs(listBuilds()) do
            out[#out+1]=path:match("([^/\\]+)%.json$") or path
        end
    end)
    return out
end

do
    local tab=Window:Tab({Title="建造",Icon="hammer",Desc="投影 · 自动焊接 · 材料"})
    T(tab,"3D 投影","在建造区显示建筑全息轮廓",S.proj,function(v)
        if v then
            if S.build then showPreview(S.build.blocks, Color3.fromRGB(80,150,255))
            else toast("请先载入建筑",false) return end
        else clearPreview() end
        S.proj=v
    end)
    T(tab,"自动建造","逐块调用真实放置接口",S.autoBuild,function(v)
        if v then
            if not S.build then toast("请先载入建筑",false) return end
            startBuild(S.build.blocks, S.build.name)
        else stopBuild("已暂停") end
    end)
    SL(tab,"建造间隔","每块之间的等待",0,0.2,S.buildDelay,0.01,function(v) S.buildDelay=math.clamp(v,0,0.2) end)
    T(tab,"材料不足自动补充","自动从商店购买缺料",S.autoBuy,function(v) S.autoBuy=v end)
    local statusPara = tab:Paragraph({ Title="当前状态", Desc="待机" })
    task.spawn(function()
        while Window do
            task.wait(0.5)
            pcall(function()
                statusPara:SetDesc(("状态：%s｜进度：%d/%d"):format(
                    tostring(S.status), S.built or 0, S.total or 0))
            end)
        end
    end)
end

do
    local tab=Window:Tab({Title="建筑库",Icon="folder",Desc="载入 · 导出 · 导入"})
    local names=buildNames()
    local sel=tab:Dropdown({
        Title="选择建筑", Desc="从已保存的建筑中载入",
        Values=names, Value=names[1],
        Callback=function(v)
            pcall(function()
                for _,path in ipairs(listBuilds()) do
                    local nm=path:match("([^/\\]+)%.json$") or path
                    if nm==v then loadBuildFile(path,nm) break end
                end
            end)
        end
    })
    tab:Button({ Title="刷新建筑列表", Desc="重新读取本地建筑文件", Callback=function()
        sel:SetValues(buildNames())
    end})
end

do
    local tab=Window:Tab({Title="飞行",Icon="plane",Desc="一键通关"})
    T(tab,"开启飞行","拉升到水面上方并平移至终点",F.on,function(v)
        if v then
            endPos=nil endPosAt=-10 F.armed=false
            local target=findEnd()
            if not target then toast("本局未加载终点宝箱",false) F.on=false return end
            F.on=true
            toast(("起飞：保持水面上方 %d m"):format(math.floor(math.clamp(tonumber(F.height) or 40,10,200))),true)
        else F.on=false end
    end)
    SL(tab,"飞行速度","格/秒",100,1500,F.speed,50,function(v) F.speed=v end)
    SL(tab,"飞行高度","水面上方米数",10,200,F.height or 40,5,function(v) F.height=math.floor(v) end)
end

