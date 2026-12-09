--[[
=====================================================================
  LA HUB · 地下 (Underground) · WindUI 版
---------------------------------------------------------------------
  界面库：WindUI（Footagesus 官方）
  机制来源：实机探测
    · 交互：require(RS.Shared.Core.TEvent).FireRemote("Interactable", obj)
    · 数值：require(RS.Shared.Core.Value) → DungeonStats / Coin / Item / Hotbar
    · 开箱：服务端不校验距离（108 格实测有效）
    · 拾取：服务端校验距离（约 15 格），静默模式只发送范围内目标
    · 全图拾取：瞬移到每件战利品位置拾取，结束后回原位
    · 回电梯：瞬移进电梯 Check 区域（电梯舱内）
    · 移速：持续锁定，受击 / 状态变化后自动恢复
  功能：移速/跳跃/穿墙/飞行 · 全图静默开箱 · 范围拾取 · 全图拾取
        捡金币 · 收武器 · 收绷带 · 全部物品 · 杀戮光环
        怪物 ESP · 物品 ESP（全部/多选） · 倒计时瞬移回电梯
=====================================================================
]]

--// ============================================================
--// 0. 加载 WindUI
--// ============================================================
local WindUI
do
    local urls = {
        "https://raw.githubusercontent.com/Footagesus/WindUI/refs/heads/main/dist/main.lua",
        "https://raw.githubusercontent.com/Footagesus/WindUI/refs/heads/main/dist/main.lua",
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
        warn("[LA HUB] WindUI 加载失败：请确认执行器支持 HttpGet / loadstring")
        return
    end
end

--// ============================================================
--// 1. 内核
--// ============================================================
local CORE = {}
do
    local Players = game:GetService("Players")
    local RS = game:GetService("ReplicatedStorage")
    local WS = game:GetService("Workspace")
    local CS = game:GetService("CollectionService")
    local RUN = game:GetService("RunService")
    local me = Players.LocalPlayer

    -- 防止重复执行时旧实例继续跑循环
    getgenv().LA_UG_GEN = (getgenv().LA_UG_GEN or 0) + 1
    local GEN = getgenv().LA_UG_GEN
    pcall(function()
        local cg = game:GetService("CoreGui")
        local a = cg:FindFirstChild("LAHUB_ESP")
        if a then a:Destroy() end
        local b = cg:FindFirstChild("LAHUB_ITEMESP")
        if b then b:Destroy() end
    end)

    local okT, TEvent = pcall(function() return require(RS.Shared.Core.TEvent) end)
    local okV, V = pcall(function() return require(RS.Shared.Core.Value) end)
    local okC, CFG = pcall(function() return require(RS.Config) end)
    if not okT or not okV then
        warn("[LA HUB] 关键模块加载失败，可能不在「地下」对局内")
        return
    end

    local function fire(name, ...)
        local n = select("#", ...)
        local args = table.pack(...)
        local ok, err = pcall(function()
            TEvent.FireRemote(name, table.unpack(args, 1, n))
        end)
        return ok, err
    end

    local function char()
        local c = me.Character
        if c and c.Parent and c:FindFirstChildOfClass("Humanoid") then return c end
        return nil
    end
    local function hrp()
        local c = char()
        return c and (c:FindFirstChild("HumanoidRootPart") or c.PrimaryPart) or nil
    end
    local function hum()
        local c = char()
        return c and c:FindFirstChildOfClass("Humanoid") or nil
    end
    local function alive()
        local h = hum()
        return h and h.Health > 0
    end
    local function val(tbl)
        if type(tbl) ~= "table" then return nil end
        local ok, v = pcall(function() return tbl._value end)
        if ok then return v end
        return nil
    end

    --// ---------- 状态 ----------
    local S = {
        speed = { on = false, value = 40 },
        jump  = { on = false, value = 70 },
        noclip = false,
        fly = { on = false, speed = 55, bv = nil, bg = nil },

        open = { on = false, range = 9999, cd = {}, done = 0, fail = 0, skip = 0, status = "待机" },

        pick = {
            on = false, range = 100, cd = {}, got = 0, skip = 0, status = "待机",
            coin = true, weapon = true, bandage = true, food = false, all = true,
            allMap = false, picking = false, abort = false, origin = nil, done = {},
            autoElev = true, bagWait = false, bagT = 0, bagCnt = 0, bagCap = 0,
            ban = {}, banCount = 0,
        },

        aura = { on = false, range = 12, aps = 3, target = nil, hits = 0, status = "待机", last = 0 },
        esp = { on = false, folder = nil, items = {}, showHp = true },

        iesp = { on = false, all = true, sel = {}, selCount = 0, folder = nil, items = {}, status = "待机" },

        ret = { on = false, lead = 15, status = "待机", busy = false, lastY = nil, lastT = 0, lastTele = 0 },
    }

    local LOG = {}
    local function log(msg)
        LOG[#LOG + 1] = string.format("[%s] %s", os.date("%H:%M:%S"), tostring(msg))
        if #LOG > 60 then table.remove(LOG, 1) end
    end

    --// ============================================================
    --// 2. 物品配置
    --// ============================================================
    local ITEM_DEFS = {}
    local ITEM_LIST = {}
    local BANDAGE_ID = 10221
    pcall(function()
        local defs = CFG.Item.Loot._def or CFG.Item.Loot
        for id, d in pairs(defs) do
            if type(d) == "table" then
                local nid = tonumber(id) or id
                ITEM_DEFS[nid] = d
                ITEM_LIST[#ITEM_LIST + 1] = {
                    id = nid,
                    name = tostring(d.name or id),
                    type = tostring(d.type or ""),
                }
            end
        end
    end)
    table.sort(ITEM_LIST, function(a, b)
        if a.type == b.type then return a.name < b.name end
        return a.type < b.type
    end)
    CORE.itemList = ITEM_LIST

    --// ---------- 中文名 / 类型名（列表显示用） ----------
    local TYPE_CN = {
        Food = "食物", Tool = "工具", Money = "金钱", MoneyGoldBar = "金条",
        MoneyMiniCoin = "迷你币", Egg = "蛋", Recipe = "配方", Material = "材料",
    }
    local NAME_CN = {
        -- 货币
        ["Cash"] = "现金", ["Golden Bar"] = "金条", ["MiniCoin"] = "迷你币",
        -- 工具 / 道具
        ["Bandage"] = "绷带", ["Baseball Bat"] = "棒球棍", ["Battery"] = "电池",
        ["Bio-Scanner"] = "生物扫描仪", ["Bloxy Cola"] = "布洛克斯可乐", ["Box"] = "纸箱",
        ["Briefcase"] = "公文包", ["Chalk Box"] = "粉笔盒", ["Chest"] = "宝箱",
        ["Chest Key"] = "宝箱钥匙", ["Cupid's Bow"] = "丘比特之弓", ["Double Barrel"] = "双管猎枪",
        ["Faded Watch"] = "旧怀表", ["Flamethrower"] = "火焰喷射器", ["Flashlight"] = "手电筒",
        ["Frequency Generator"] = "频率发生器", ["Gift Box"] = "礼盒", ["Graffitied Box"] = "涂鸦纸箱",
        ["Headlamp"] = "头灯", ["Hourglass"] = "沙漏", ["Invitation Letter"] = "邀请函",
        ["Lucky Coin"] = "幸运硬币", ["Lucky Token"] = "幸运代币", ["Molotov"] = "燃烧瓶",
        ["Notebook"] = "笔记本", ["Photo"] = "照片", ["Punch"] = "拳套",
        ["Random Teleporter"] = "随机传送器", ["Revive Syringe"] = "复活针剂", ["Shell"] = "贝壳",
        ["Stun Grenade"] = "眩晕手雷", ["Teleporter"] = "传送器", ["The Trap"] = "陷阱",
        ["V-Extract Syringe"] = "V 萃取针剂", ["Z-Ray Gun"] = "Z 射线枪",
        -- 食物
        ["Almond Water"] = "杏仁水", ["Babel Strawberry"] = "巴别草莓", ["Banana"] = "香蕉",
        ["Bloom Heart"] = "花之心", ["Bloomaw's Eye"] = "花喉之眼", ["Bouillon Cube"] = "高汤块",
        ["Bread"] = "面包", ["Broken Tooth"] = "断牙", ["Buck teeth"] = "龅牙",
        ["Burnt Turkey"] = "焦火鸡", ["Butter"] = "黄油", ["Candied Hawthorn Skewer"] = "冰糖葫芦",
        ["Canned Pudding"] = "罐装布丁", ["Canned Stewed Beef"] = "罐装炖牛肉", ["Carrot"] = "胡萝卜",
        ["Cheap Soda"] = "廉价汽水", ["Cheese"] = "奶酪", ["Cherry"] = "樱桃",
        ["Chocolate"] = "巧克力", ["Christmas Cookie"] = "圣诞饼干", ["Cinnamon Roll"] = "肉桂卷",
        ["Coffee Beans"] = "咖啡豆", ["Condensed milk"] = "炼乳", ["Corn"] = "玉米",
        ["Cotton Candy"] = "棉花糖", ["Crab"] = "蟹", ["Crate of Eggs"] = "一箱鸡蛋",
        ["Cream Powder"] = "奶油粉", ["Crocodile Egg"] = "鳄鱼蛋", ["Crocodile Tail"] = "鳄鱼尾",
        ["D20 Jelly"] = "D20 果冻", ["Dark Vine"] = "暗藤", ["Dealer Head"] = "庄家头颅",
        ["Dreamcore"] = "梦核", ["Dumb Gum"] = "呆呆口香糖", ["Durian"] = "榴莲",
        ["Eclipse Crystal"] = "蚀晶", ["Eye Star"] = "眼形星", ["Family Size Cereal"] = "家庭装麦片",
        ["Fish Bone"] = "鱼骨", ["Fresh Meat"] = "鲜肉", ["Gallon of Water"] = "一加仑水",
        ["Giant Gummy Bear"] = "巨型软糖熊", ["Giant Squid"] = "巨型鱿鱼", ["Gingerbread House"] = "姜饼屋",
        ["Gingerbread Man"] = "姜饼人", ["Glimmer Salt"] = "微光盐", ["Glitter Dust"] = "闪粉",
        ["Glucose IV Pack"] = "葡萄糖输液袋", ["Grape Lollipop"] = "葡萄棒棒糖", ["Grapes"] = "葡萄",
        ["Greasy Marshmallows"] = "油腻棉花糖", ["Half Watermelon"] = "半个西瓜",
        ["Halloween pumpkin"] = "万圣南瓜", ["Heart of Stone"] = "石之心", ["Honey"] = "蜂蜜",
        ["Hot Sauce"] = "辣酱", ["Ice Bag"] = "冰袋", ["Imported Caviar"] = "进口鱼子酱",
        ["Jelly Beans"] = "软糖豆", ["Left Face Cookie"] = "左脸饼干", ["Leg Meat"] = "腿肉",
        ["Lemon"] = "柠檬", ["Lobster"] = "龙虾", ["Luminescent Berries"] = "发光浆果",
        ["MRE"] = "军用口粮", ["Macaron"] = "马卡龙", ["Marrow Preserve"] = "骨髓酱",
        ["Milk"] = "牛奶", ["Mini Worm"] = "小虫", ["Mint Leaf"] = "薄荷叶",
        ["Nutrient Paste"] = "营养膏", ["Oat Bar"] = "燕麦棒", ["Olive Oil"] = "橄榄油",
        ["Pale Fruit"] = "苍白果实", ["Party Lollipop"] = "派对棒棒糖", ["Peppermint Candy"] = "薄荷糖",
        ["Pizza Crust End"] = "披萨边", ["Potato"] = "土豆", ["Pufferfish"] = "河豚",
        ["Pumpkin"] = "南瓜", ["Purple Sweet Potato"] = "紫薯", ["Rabbit Haunch"] = "兔腿",
        ["Rainbow Swirl Lollipop"] = "彩虹棒棒糖", ["Red Mushroom"] = "红蘑菇",
        ["Right Face Cookie"] = "右脸饼干", ["Roast Piglet"] = "烤乳猪", ["Royal Rations"] = "皇家口粮",
        ["Rye Bread"] = "黑麦面包", ["Salted Fish"] = "咸鱼", ["Shrimp"] = "虾",
        ["Smoked Sausage"] = "熏香肠", ["Soul Stone"] = "灵魂石", ["Sour Gummy Worm"] = "酸软糖虫",
        ["Strange Meat"] = "怪肉", ["Strawberry"] = "草莓", ["Strawberry Lollipop"] = "草莓棒棒糖",
        ["Sugar Cube"] = "方糖", ["Sugarcane Stalk"] = "甘蔗", ["Syrup"] = "糖浆",
        ["Tomato soup"] = "番茄汤", ["Truffle"] = "松露", ["Turkey"] = "火鸡",
        ["Valentine Chocolate"] = "情人巧克力", ["Vanilla Pod Bundle"] = "香草荚",
        ["Vitamin Tablet"] = "维生素片", ["Void Slime"] = "虚空黏液", ["Waffle"] = "华夫饼",
        ["Watermelon"] = "西瓜", ["Whole Coconut"] = "整颗椰子", ["Yellowfin Tuna"] = "黄鳍金枪鱼",
        ["Yogurt"] = "酸奶", ["Zero Bloom"] = "零式花",
        -- 蛋（怪物）
        ["Bloomaw"] = "花喉兽", ["The Forsaken"] = "被遗弃者", ["Pit Worm"] = "坑虫",
        ["Flame Turkey"] = "烈焰火鸡", ["Meat Fridge"] = "肉冰箱", ["Inferno Turkey"] = "炼狱火鸡",
        ["Crocodile Mama"] = "鳄鱼妈妈", ["Mimic"] = "拟态怪", ["Legged Food"] = "长腿食物",
        ["Guest 666"] = "访客 666", ["Sneakrat"] = "潜行鼠", ["Crocodile Papa"] = "鳄鱼爸爸",
        ["Santa MK-II"] = "圣诞机甲 MK-II", ["Umbra"] = "暗影", ["The Burden"] = "重负",
        ["The Faceless"] = "无面者", ["Vecna"] = "维克那", ["will-o'-the-wisp"] = "鬼火",
        ["Gubby"] = "咕比", ["Void Gubby"] = "虚空咕比", ["Ghost"] = "幽灵",
        ["Jörmungandr"] = "耶梦加得", ["Baldi"] = "巴尔迪", ["Smiler"] = "微笑者",
        ["Partygoer"] = "派对客", ["Partypooper"] = "派对破坏者", ["The Anatomist"] = "解剖师",
        -- 配方
        ["Apollo's Cookie recipe"] = "阿波罗饼干配方", ["Borscht recipe"] = "罗宋汤配方",
        ["Caramel Pudding recipe"] = "焦糖布丁配方", ["Cherry Ice Cream recipe"] = "樱桃冰淇淋配方",
        ["Chips recipe"] = "薯片配方", ["Chocolate Cereal recipe"] = "巧克力麦片配方",
        ["Crocodile Feast recipe"] = "鳄鱼盛宴配方", ["Donut recipe"] = "甜甜圈配方",
        ["Energy Fruit Bowl recipe"] = "能量水果碗配方", ["Glowing Steak recipe"] = "发光牛排配方",
        ["Gluff Burger recipe"] = "格拉夫汉堡配方", ["Gold Fries recipe"] = "黄金薯条配方",
        ["Golden Fried Rice recipe"] = "黄金炒饭配方", ["Grand Croc Banquet recipe"] = "鳄鱼大宴配方",
        ["Grand Jungle Açaí Breakfast Bowl recipe"] = "丛林阿萨伊早餐碗配方",
        ["Love-filled Chocolate Cake recipe"] = "爱心巧克力蛋糕配方",
        ["Melted Greasy Marshmallow recipe"] = "融化油腻棉花糖配方", ["Popcorn recipe"] = "爆米花配方",
        ["Prize Chip Cake Tower recipe"] = "奖券蛋糕塔配方", ["Puff recipe"] = "泡芙配方",
        ["Pumpkin Soup recipe"] = "南瓜汤配方", ["Revival Pizza recipe"] = "复活披萨配方",
        ["Royal Rations Milkshake recipe"] = "皇家口粮奶昔配方", ["Royal Roast Pig recipe"] = "皇家烤猪配方",
        ["The Cake recipe"] = "蛋糕配方", ["USS Butterscotch recipe"] = "USS 黄油糖配方",
    }
    local function cnType(t)
        return TYPE_CN[tostring(t)] or tostring(t)
    end
    local function cnName(n)
        return NAME_CN[tostring(n)] or tostring(n)
    end
    -- 统一列表项：中文名（中文类型）· ID
    CORE.itemLabel = function(it)
        local tcn = cnType(it.type)
        local nm = cnName(it.name)
        if tcn == "" then return string.format("%s · %s", nm, tostring(it.id)) end
        return string.format("%s（%s）· %s", nm, tcn, tostring(it.id))
    end
    CORE.cnName = cnName
    CORE.cnType = cnType

    local function itemInfo(id)
        local n = tonumber(id) or id
        local d = ITEM_DEFS[n]
        if type(d) == "table" then return d end
        local ok, dd = pcall(function() return CFG.Item.Loot[n] end)
        if ok and type(dd) == "table" then return dd end
        return nil
    end

    local function lootType(id)
        local d = itemInfo(id)
        if d then return tostring(d.type or ""), tostring(d.name or id), d.sellPrice end
        return nil
    end

    local ITEM_COLORS = {
        Money = Color3.fromRGB(255, 215, 0),
        MoneyGoldBar = Color3.fromRGB(255, 190, 0),
        MoneyMiniCoin = Color3.fromRGB(255, 235, 120),
        Tool = Color3.fromRGB(90, 200, 255),
        Food = Color3.fromRGB(120, 230, 120),
        Recipe = Color3.fromRGB(200, 140, 255),
        Egg = Color3.fromRGB(255, 150, 220),
        Other = Color3.fromRGB(230, 230, 230),
    }
    local function itemColor(t)
        return ITEM_COLORS[t] or Color3.fromRGB(255, 255, 255)
    end

    --// ============================================================
    --// 3. 移动（移速持续锁定，防受击 / 状态变化失效）
    --// ============================================================
    local speedLock = false

    local function applySpeed()
        local h = hum()
        if not h then return end
        speedLock = true
        h.WalkSpeed = S.speed.on and S.speed.value or 16
        speedLock = false
    end
    local function applyJump()
        local h = hum()
        if not h then return end
        h.UseJumpPower = true
        h.JumpPower = S.jump.on and S.jump.value or 50
    end

    local function watchHumanoid(h)
        if not h then return end
        pcall(function()
            h:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
                if not S.speed.on or speedLock then return end
                local target = S.speed.value
                if h.Health > 0 and math.abs(h.WalkSpeed - target) > 0.05 then
                    speedLock = true
                    h.WalkSpeed = target
                    speedLock = false
                end
            end)
            h.StateChanged:Connect(function()
                if not S.speed.on then return end
                task.defer(function()
                    if h.Parent and S.speed.on and h.Health > 0 and not speedLock then
                        if math.abs(h.WalkSpeed - S.speed.value) > 0.05 then
                            speedLock = true
                            h.WalkSpeed = S.speed.value
                            speedLock = false
                        end
                    end
                end)
            end)
        end)
    end

    local function setNoclip(on)
        S.noclip = on
        local c = char()
        if not c then return end
        for _, d in ipairs(c:GetDescendants()) do
            if d:IsA("BasePart") then
                pcall(function() d.CanCollide = not on end)
            end
        end
    end

    local function flyStop()
        local bv, bg = S.fly.bv, S.fly.bg
        if bv then pcall(function() bv:Destroy() end) end
        if bg then pcall(function() bg:Destroy() end) end
        S.fly.bv, S.fly.bg = nil, nil
        local h = hum()
        if h then h.PlatformStand = false end
    end

    local function flyTick()
        if not S.fly.on then return end
        local c, h, r = char(), hum(), hrp()
        if not c or not h or not r then return end
        if not S.fly.bv or not S.fly.bv.Parent then
            local bv = Instance.new("BodyVelocity")
            bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
            bv.Velocity = Vector3.zero
            bv.Parent = r
            S.fly.bv = bv
            local bg = Instance.new("BodyGyro")
            bg.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
            bg.P = 3000
            bg.D = 500
            bg.CFrame = r.CFrame
            bg.Parent = r
            S.fly.bg = bg
            h.PlatformStand = true
        end
        local cam = workspace.CurrentCamera
        local dir = Vector3.zero
        local look = cam.CFrame.LookVector
        dir = look
        local move = h.MoveDirection
        if move.Magnitude > 0.05 then dir = move end
        local up = Vector3.new(0, 1, 0)
        if game:GetService("UserInputService"):IsKeyDown(Enum.KeyCode.Space) then dir = dir + up end
        if game:GetService("UserInputService"):IsKeyDown(Enum.KeyCode.LeftShift) then dir = dir - up end
        S.fly.bv.Velocity = dir * S.fly.speed
        S.fly.bg.CFrame = CFrame.new(r.Position, r.Position + look)
    end

    --// ============================================================
    --// 4. 全图静默开箱
    --// ============================================================
    local CRATE_NAMES = { crate = true, cabinet = true, oilbucket = true, soilmound = true, box = true }

    local function crateList()
        local out = {}
        local gi = WS:FindFirstChild("GameSystem")
        local ii = gi and gi:FindFirstChild("InteractiveItem")
        local seen = {}
        local function add(o)
            if not o or seen[o] or not o.Parent then return end
            seen[o] = true
            if o:GetAttribute("en") ~= true then return end
            if o:GetAttribute("Open") == true then return end
            if o:GetAttribute("Looted") == true then return end
            local nm = string.lower(o.Name)
            local hit = false
            for k in pairs(CRATE_NAMES) do
                if string.find(nm, k, 1, true) then hit = true break end
            end
            if hit then out[#out + 1] = o end
        end
        if ii then
            for _, c in ipairs(ii:GetChildren()) do add(c) end
        end
        pcall(function()
            for _, t in ipairs({ "Crate", "Cabinet", "OilBucket", "SoilMound" }) do
                for _, o in ipairs(CS:GetTagged(t)) do add(o) end
            end
        end)
        return out
    end

    local function openTick()
        if not S.open.on then return end
        local list = crateList()
        local now = os.clock()
        local n, skip = 0, 0
        for _, o in ipairs(list) do
            local cd = S.open.cd[o]
            if cd and now < cd then
                skip = skip + 1
            else
                local before = o:GetAttribute("Open")
                fire("Interactable", o)
                S.open.cd[o] = now + math.max(0.3, tonumber(o:GetAttribute("db")) or 1.5)
                n = n + 1
                task.delay(0.25, function()
                    if o.Parent and o:GetAttribute("Open") == true and before ~= true then
                        S.open.done = S.open.done + 1
                    end
                end)
            end
        end
        S.open.skip = skip
        S.open.status = string.format("待开 %d · 本轮 %d · 冷却 %d · 已开 %d", #list, n, skip, S.open.done)
        if #list == 0 then
            S.open.status = string.format("本层箱子已清空 · 累计 %d", S.open.done)
        end
    end

    --// ============================================================
    --// 5. 拾取（静默范围 / 全图瞬移）
    --// ============================================================
    local function lootListAll()
        local out = {}
        local r = hrp()
        if not r then return out end
        for _, l in ipairs(CS:GetTagged("Loots")) do
            if l.Parent and l.Parent.Name == "World" then
                local p = l:FindFirstChild("Interactable") or l:FindFirstChildWhichIsA("BasePart")
                if p then
                    local id = tonumber(l:GetAttribute("id")) or l:GetAttribute("id")
                    local t, nm = lootType(id)
                    out[#out + 1] = {
                        l = l, p = p, id = id, t = t, nm = nm,
                        uid = l:GetAttribute("uid"),
                        d = (p.Position - r.Position).Magnitude,
                    }
                end
            end
        end
        table.sort(out, function(a, b) return a.d < b.d end)
        return out
    end

    local function pickWanted(t, id)
        local nid = tonumber(id)
        if nid and S.pick.ban[nid] then return false end
        if nid == BANDAGE_ID then return S.pick.bandage end
        if S.pick.all then return true end
        if t and string.find(t, "Money", 1, true) then return S.pick.coin end
        if t == "Tool" then return S.pick.weapon end
        if t == "Food" then return S.pick.food end
        return false
    end

    local function lootListInRange()
        local out = {}
        local now = os.clock()
        for _, e in ipairs(lootListAll()) do
            if e.d <= S.pick.range and pickWanted(e.t, e.id) then
                if not (S.pick.cd[e.l] and now < S.pick.cd[e.l]) then
                    out[#out + 1] = e
                end
            end
        end
        return out
    end

    --// ---------- 背包容量（Hotbar：count 已占用 / size 总容量） ----------
    local function bagState()
        local hb = val(V.Hotbar)
        if type(hb) ~= "table" then return nil end
        local cap = tonumber(hb.size)
        local cnt = tonumber(hb.count)
        if not cnt and type(hb.Items) == "table" then cnt = #hb.Items end
        if not cnt or not cap or cap <= 0 then return nil end
        S.pick.bagCnt, S.pick.bagCap = cnt, cap
        return cnt, cap
    end

    local function bagFull()
        local cnt, cap = bagState()
        if not cnt then return false, 0, 0 end
        return cnt >= cap, cnt, cap
    end

    local function pickTick()
        if not S.pick.on then return end
        if S.pick.allMap then return end
        -- 满包时静默暂停（不回电梯，避免无效请求堆积）
        local full, fcnt, fcap = bagFull()
        if full then
            S.pick.status = string.format("背包已满 %d/%d · 范围内拾取暂停", fcnt, fcap)
            return
        end
        local list = lootListInRange()
        if #list == 0 then
            S.pick.status = string.format("范围内没有目标 · 已拾取 %d", S.pick.got)
            return
        end
        local now = os.clock()
        local got = 0
        for _, e in ipairs(list) do
            fire("Interactable", e.l)
            S.pick.cd[e.l] = now + 0.7
            got = got + 1
            task.delay(0.4, function()
                if not e.l.Parent then S.pick.got = S.pick.got + 1 end
            end)
        end
        S.pick.status = string.format("范围 %d 内 %d 件 · 发出 %d · 已拾 %d",
            math.floor(S.pick.range), #list, got, S.pick.got)
    end

    -- 前向声明：电梯瞬移（实体定义见第 9 节）
    local teleportIntoElevator

    local function allPickTick()
        if not S.pick.on or not S.pick.allMap then
            if S.pick.picking then S.pick.abort = true end
            return
        end
        if S.pick.picking or S.ret.busy then return end
        if not alive() then return end

        -- 背包满等待中：有空格才重新开始
        if S.pick.bagWait then
            local full, cnt, cap = bagFull()
            if full then
                S.pick.status = string.format("背包已满 %d/%d · 电梯内等待空位 %ds",
                    cnt, cap, math.floor(os.clock() - S.pick.bagT))
                return
            end
            S.pick.bagWait = false
            S.pick.status = string.format("背包有空位 %d/%d · 继续全图拾取", cnt, cap)
        end

        S.pick.picking = true
        S.pick.abort = false
        local doneCount = 0
        for _ in pairs(S.pick.done) do doneCount = doneCount + 1 end
        if doneCount > 400 then S.pick.done = {} end

        local origin = hrp() and hrp().CFrame or nil
        S.pick.origin = origin
        table.clear(S.pick.cd)
        local ds0 = val(V.DungeonStats)
        local startLevel = ds0 and tonumber(ds0.level)

        task.spawn(function()
            local n = 0
            local goElev = false
            while S.pick.on and S.pick.allMap and not S.pick.abort do
                if S.ret.busy or not alive() then break end

                --// 换层：清空已拾记录、重置返回点（旧层坐标已失效）
                local dsN = val(V.DungeonStats)
                local lvNow = dsN and tonumber(dsN.level)
                if lvNow and startLevel and lvNow ~= startLevel then
                    startLevel = lvNow
                    S.pick.done = {}
                    origin = hrp() and hrp().CFrame or origin
                    S.pick.origin = origin
                end

                --// 背包满 → 瞬移回电梯，等空格后继续
                local full, bcnt, bcap = bagFull()
                if full then
                    if not S.pick.autoElev then
                        S.pick.status = string.format("背包已满 %d/%d · 已暂停（未开背包满回电梯）", bcnt, bcap)
                        break
                    end
                    goElev = true
                    S.pick.bagWait = true
                    S.pick.bagT = os.clock()
                    S.pick.status = string.format("背包已满 %d/%d · 瞬移回电梯等待空位", bcnt, bcap)
                    teleportIntoElevator()
                    task.wait(0.45)
                    if val(V.InElevator) ~= true then teleportIntoElevator() end

                    local waited = 0
                    while S.pick.on and S.pick.allMap and not S.pick.abort and alive() do
                        local f2, c2, cap2 = bagFull()
                        if not f2 then break end
                        S.pick.status = string.format("背包已满 %d/%d · 电梯内等待空位 %ds", c2, cap2, math.floor(waited))
                        task.wait(0.5)
                        waited = waited + 0.5
                        if waited >= 300 then break end
                    end
                    S.pick.bagWait = false

                    local f3, c3, cap3 = bagFull()
                    if f3 then
                        if S.pick.on and S.pick.allMap and not S.pick.abort then
                            S.pick.status = string.format("背包仍满 %d/%d · 全图拾取已暂停，请出售或丢弃", c3, cap3)
                        end
                        break
                    end
                    S.pick.status = string.format("背包有空位 %d/%d · 继续全图拾取", c3, cap3)
                    task.wait(0.2)
                end

                local list = {}
                for _, e in ipairs(lootListAll()) do
                    if not S.pick.done[e.l] and pickWanted(e.t, e.id) then list[#list + 1] = e end
                end
                if #list == 0 then break end
                local e = list[1]
                local c = char()
                if not c then break end
                pcall(function()
                    c:PivotTo(CFrame.new(e.p.Position + Vector3.new(0, 3, 0)))
                end)
                local r = hrp()
                if r then
                    pcall(function()
                        r.AssemblyLinearVelocity = Vector3.zero
                        r.AssemblyAngularVelocity = Vector3.zero
                    end)
                end
                task.wait(0.18)
                if S.ret.busy or not alive() then break end
                -- 瞬移途中可能刚好满，下一轮会走回电梯逻辑
                if bagFull() then
                    task.wait(0.05)
                    continue
                end
                fire("Interactable", e.l)
                S.pick.done[e.l] = true
                n = n + 1
                S.pick.got = S.pick.got + 1
                S.pick.status = string.format("全图拾取中 · 已拾 %d · 剩余 %d", n, math.max(0, #list - 1))
                task.wait(0.12)
            end

            if not S.ret.busy and alive() then
                if goElev and S.pick.on and S.pick.allMap then
                    teleportIntoElevator()
                elseif origin then
                    local c = char()
                    if c then pcall(function() c:PivotTo(origin) end) end
                end
            end
            S.pick.origin = nil
            S.pick.picking = false
            if S.pick.bagWait then return end
            if S.pick.allMap and S.pick.on then
                S.pick.status = string.format("全图拾取完成 · 本次 %d 件", n)
            end
        end)
    end

    --// ============================================================
    --// 6. 杀戮光环
    --// ============================================================
    local function monsterModels()
        local out = {}
        local gi = WS:FindFirstChild("GameSystem")
        local mf = gi and gi:FindFirstChild("Monsters")
        if mf then
            for _, m in ipairs(mf:GetChildren()) do
                if m:IsA("Model") then out[#out + 1] = m end
            end
        end
        pcall(function()
            for _, tagObj in ipairs(CS:GetTagged("Monster")) do
                local m = tagObj:FindFirstAncestorOfClass("Model")
                if m and m.Parent and not table.find(out, m) then out[#out + 1] = m end
            end
        end)
        return out
    end

    local function partOf(m)
        if not m then return nil end
        if m:IsA("BasePart") then return m end
        return m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Root")
            or m:FindFirstChild("Hitbox") or m:FindFirstChildWhichIsA("BasePart")
    end

    local function monHp(m)
        local h = m and m:FindFirstChildOfClass("Humanoid")
        if h then return h.Health, h.MaxHealth, true end
        return nil, nil, false
    end

    local function equippedWeapon()
        local hb = val(V.Hotbar)
        if type(hb) ~= "table" then return nil end
        local items = hb.Items
        local cur = hb.cur
        if type(items) ~= "table" or not cur then return nil end
        local it = items[cur]
        if type(it) ~= "table" then return nil end
        return it
    end

    local function auraTick()
        if not S.aura.on then return end
        local r = hrp()
        if not r or not alive() then S.aura.status = "角色不可用" return end
        local best, bd = nil, S.aura.range
        for _, m in ipairs(monsterModels()) do
            local p = partOf(m)
            if p then
                local d = (p.Position - r.Position).Magnitude
                if d <= bd then bd = d best = m end
            end
        end
        S.aura.target = best
        if not best then
            S.aura.status = "范围内无怪物"
            return
        end
        local hp, maxhp, killable = monHp(best)
        local name = best.Name
        local cfgId = best:GetAttribute("ConfigId")
        local label = name
        if okC and cfgId then
            local ok, d = pcall(function() return CFG.Enemy.Monster[cfgId] end)
            if ok and type(d) == "table" and d.name then label = d.name end
        end
        local hpTxt = killable and string.format("%.0f/%.0f", hp, maxhp) or "不可击杀"
        local now = os.clock()
        local interval = 1 / math.max(1, S.aura.aps)
        if now - S.aura.last >= interval then
            local w = equippedWeapon()
            if w and w.uid then
                local t = DateTime.now().UnixTimestampMillis / 1000
                fire("UseTool", w.uid, t)
                S.aura.last = now
                S.aura.hits = S.aura.hits + 1
                S.aura.status = string.format("%s %.0f 格 · HP %s · 已挥 %d", label, bd, hpTxt, S.aura.hits)
            else
                S.aura.status = string.format("%s %.0f 格 · HP %s · 需先装备武器", label, bd, hpTxt)
            end
        end
    end

    --// ============================================================
    --// 7. 怪物绘制 ESP
    --// ============================================================
    local function clearEsp()
        if S.esp.folder then pcall(function() S.esp.folder:Destroy() end) end
        S.esp.folder = nil
        S.esp.items = {}
    end

    local function espTick()
        if not S.esp.on then return end
        local r = hrp()
        if not r then return end
        if not S.esp.folder or not S.esp.folder.Parent then
            local f = Instance.new("Folder")
            f.Name = "LAHUB_ESP"
            f.Parent = game:GetService("CoreGui")
            S.esp.folder = f
        end
        local seen = {}
        for _, m in ipairs(monsterModels()) do
            local p = partOf(m)
            if p then
                seen[m] = true
                local rec = S.esp.items[m]
                if not rec then
                    local hl = Instance.new("Highlight")
                    hl.FillColor = Color3.fromRGB(255, 60, 60)
                    hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                    hl.FillTransparency = 0.6
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.Adornee = m
                    hl.Parent = S.esp.folder

                    local bg = Instance.new("BillboardGui")
                    bg.Name = "LAHUB_TAG"
                    bg.Size = UDim2.fromOffset(180, 44)
                    bg.StudsOffset = Vector3.new(0, 3.2, 0)
                    bg.AlwaysOnTop = true
                    bg.MaxDistance = 500
                    bg.Adornee = p
                    bg.Parent = S.esp.folder

                    local tl = Instance.new("TextLabel")
                    tl.BackgroundTransparency = 1
                    tl.Size = UDim2.fromScale(1, 1)
                    tl.Font = Enum.Font.GothamBold
                    tl.TextSize = 13
                    tl.TextColor3 = Color3.fromRGB(255, 230, 120)
                    tl.TextStrokeTransparency = 0.3
                    tl.Text = ""
                    tl.Parent = bg

                    rec = { hl = hl, bg = bg, tl = tl }
                    S.esp.items[m] = rec
                end
                local d = (p.Position - r.Position).Magnitude
                local hp, maxhp, killable = monHp(m)
                local nm = m.Name
                local cfgId = m:GetAttribute("ConfigId")
                if okC and cfgId then
                    local ok, dd = pcall(function() return CFG.Enemy.Monster[cfgId] end)
                    if ok and type(dd) == "table" and dd.name then nm = dd.name end
                end
                local txt
                if killable then
                    txt = string.format("%s\n%.0f 格 · HP %.0f/%.0f", nm, d, hp, maxhp)
                else
                    txt = string.format("%s\n%.0f 格 · 不可击杀", nm, d)
                end
                rec.tl.Text = txt
                rec.hl.Enabled = true
            end
        end
        for m, rec in pairs(S.esp.items) do
            if not seen[m] or not m.Parent then
                pcall(function() rec.hl:Destroy() end)
                pcall(function() rec.bg:Destroy() end)
                S.esp.items[m] = nil
            end
        end
    end

    --// ============================================================
    --// 8. 物品绘制 ESP（全部 / 多选列表）
    --// ============================================================
    local function clearItemEsp()
        if S.iesp.folder then pcall(function() S.iesp.folder:Destroy() end) end
        S.iesp.folder = nil
        S.iesp.items = {}
    end

    local function itemEspTick()
        if not S.iesp.on then
            if S.iesp.folder then clearItemEsp() end
            return
        end
        if not S.iesp.all and next(S.iesp.sel) == nil then
            S.iesp.status = "请选择要绘制的物品"
            if S.iesp.folder then clearItemEsp() end
            return
        end
        local r = hrp()
        if not r then return end
        if not S.iesp.folder or not S.iesp.folder.Parent then
            local f = Instance.new("Folder")
            f.Name = "LAHUB_ITEMESP"
            f.Parent = game:GetService("CoreGui")
            S.iesp.folder = f
        end

        local ds = val(V.DungeonStats)
        local loots = ds and ds.loots
        local seen = {}
        local shown = 0

        for _, e in ipairs(lootListAll()) do
            local id = tonumber(e.id) or e.id
            if shown < 220 and (S.iesp.all or S.iesp.sel[id]) then
                shown = shown + 1
                local l = e.l
                seen[l] = true
                local rec = S.iesp.items[l]
                local info = itemInfo(e.id)
                local nm = e.nm or (info and info.name) or tostring(e.id)
                local t = e.t or (info and info.type) or ""
                if not rec then
                    local col = itemColor(t)
                    local hl = Instance.new("Highlight")
                    hl.FillColor = col
                    hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                    hl.FillTransparency = 0.55
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.Adornee = l
                    hl.Parent = S.iesp.folder

                    local bg = Instance.new("BillboardGui")
                    bg.Name = "LAHUB_ITEMTAG"
                    bg.Size = UDim2.fromOffset(200, 48)
                    bg.StudsOffset = Vector3.new(0, 2.8, 0)
                    bg.AlwaysOnTop = true
                    bg.MaxDistance = 500
                    bg.Adornee = e.p
                    bg.Parent = S.iesp.folder

                    local tl = Instance.new("TextLabel")
                    tl.BackgroundTransparency = 1
                    tl.Size = UDim2.fromScale(1, 1)
                    tl.Font = Enum.Font.GothamBold
                    tl.TextSize = 12
                    tl.TextColor3 = col
                    tl.TextStrokeTransparency = 0.25
                    tl.Text = ""
                    tl.Parent = bg

                    rec = { hl = hl, bg = bg, tl = tl }
                    S.iesp.items[l] = rec
                end
                local sell = 0
                if loots and e.uid then
                    local ld = loots[e.uid] or loots[tostring(e.uid)]
                    if type(ld) == "table" then sell = tonumber(ld.sell) or 0 end
                end
                local line2 = string.format("%.0f 格 · %s", e.d, (t ~= "" and t or "Item"))
                if sell > 0 then line2 = line2 .. string.format(" · $%d", sell) end
                rec.tl.Text = nm .. "\n" .. line2
                rec.tl.TextColor3 = itemColor(t)
                rec.hl.Enabled = true
            end
        end

        for l, rec in pairs(S.iesp.items) do
            if not seen[l] or not l.Parent then
                pcall(function() rec.hl:Destroy() end)
                pcall(function() rec.bg:Destroy() end)
                S.iesp.items[l] = nil
            end
        end

        S.iesp.status = string.format("已绘制 %d 件 · %s", shown,
            S.iesp.all and "全部物品" or ("已选 " .. tostring(S.iesp.selCount) .. " 类"))
    end

    --// ============================================================
    --// 9. 倒计时 / 电梯移动 → 瞬移回电梯舱内
    --// ============================================================
    local function elevatorCheck()
        local ok, tagged = pcall(function() return CS:GetTagged("Elevator") end)
        if not ok then return nil end
        local r = hrp()
        local best, bd
        for _, o in ipairs(tagged) do
            local chk = o:FindFirstChild("Check")
            if chk and chk:IsA("BasePart") then
                if not r then return chk end
                local d = (chk.Position - r.Position).Magnitude
                if not bd or d < bd then bd = d best = chk end
            end
        end
        return best
    end

    function teleportIntoElevator()
        local chk = elevatorCheck()
        local c = char()
        if not chk or not c then return false end
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = { c }
        local hit = WS:Raycast(chk.Position, Vector3.new(0, -(chk.Size.Y / 2 + 12), 0), rp)
        local pos = hit and (hit.Position + Vector3.new(0, 3.6, 0)) or chk.Position
        local ok = pcall(function() c:PivotTo(CFrame.new(pos)) end)
        local r = hrp()
        if r then
            pcall(function()
                r.AssemblyLinearVelocity = Vector3.zero
                r.AssemblyAngularVelocity = Vector3.zero
            end)
        end
        return ok
    end

    local function retTick()
        if not S.ret.on then return end
        local inEl = val(V.InElevator)
        if inEl == true then
            S.ret.status = "已在电梯内"
            S.ret.lastY = nil
            return
        end

        local need, why = false, ""
        local ds = val(V.DungeonStats)
        local cd = ds and ds.countdown
        if type(cd) == "table" then
            local tm = tonumber(cd.time) or 999
            local ctype = string.lower(tostring(cd.type or ""))
            local evac = string.find(ctype, "evac", 1, true) or string.find(ctype, "retreat", 1, true)
            if cd.isActive == true and (evac or tm <= S.ret.lead) then
                need = true
                why = string.format("撤离倒计时 %ds", math.floor(tm))
            end
        end
        if ds and ds.state then
            local st = tostring(ds.state)
            if string.find(st, "Evac", 1, true) or string.find(st, "End", 1, true)
                or string.find(st, "Return", 1, true) or string.find(st, "Elevator", 1, true) then
                need = true
                why = "撤离阶段"
            end
        end

        -- 电梯升降检测
        local chk = elevatorCheck()
        if chk then
            local now = os.clock()
            local y = chk.Position.Y
            if S.ret.lastY == nil then
                S.ret.lastY, S.ret.lastT = y, now
            elseif now - S.ret.lastT >= 1 then
                if math.abs(y - S.ret.lastY) > 5 then
                    need = true
                    why = "电梯移动中"
                end
                S.ret.lastY, S.ret.lastT = y, now
            end
        end

        if not need then
            S.ret.status = "无需返回"
            return
        end
        if S.ret.busy then
            S.ret.status = "瞬移中…"
            return
        end
        local now = os.clock()
        if now - S.ret.lastTele < 2 then return end
        S.ret.lastTele = now
        S.ret.busy = true
        S.ret.status = why .. " · 瞬移回电梯"
        S.pick.abort = true

        task.spawn(function()
            local ok = false
            for _ = 1, 3 do
                teleportIntoElevator()
                task.wait(0.55)
                if val(V.InElevator) == true then ok = true break end
            end
            S.ret.status = ok and "已瞬移回电梯舱内" or "瞬移未确认，稍后重试"
            S.ret.lastY = nil
            task.wait(0.4)
            S.ret.busy = false
        end)
    end

    --// ============================================================
    --// 10. 主循环
    --// ============================================================
    local acc = { open = 0, pick = 0, allpick = 0, aura = 0, esp = 0, iesp = 0, ret = 0, speed = 0 }
    RUN.Heartbeat:Connect(function(dt)
        if getgenv().LA_UG_GEN ~= GEN then return end
        local now = os.clock()

        -- 移速锁定：受击 / 状态变化后立刻补回
        if now - acc.speed >= 0.12 then
            acc.speed = now
            if S.speed.on then
                local h = hum()
                if h and h.Health > 0 and not speedLock and math.abs(h.WalkSpeed - S.speed.value) > 0.05 then
                    speedLock = true
                    h.WalkSpeed = S.speed.value
                    speedLock = false
                end
            end
        end

        if now - acc.open >= 0.35 then acc.open = now pcall(openTick) end
        if now - acc.pick >= 0.30 then acc.pick = now pcall(pickTick) end
        if now - acc.allpick >= 0.50 then acc.allpick = now pcall(allPickTick) end
        if now - acc.aura >= 0.08 then acc.aura = now pcall(auraTick) end
        if now - acc.esp >= 0.45 then acc.esp = now pcall(espTick) end
        if now - acc.iesp >= 0.50 then acc.iesp = now pcall(itemEspTick) end
        if now - acc.ret >= 0.35 then acc.ret = now pcall(retTick) end
        if S.fly.on then pcall(flyTick) end
        if S.noclip then
            local c = char()
            if c then
                for _, d in ipairs(c:GetDescendants()) do
                    if d:IsA("BasePart") and d.CanCollide then pcall(function() d.CanCollide = false end) end
                end
            end
        end
    end)

    me.CharacterAdded:Connect(function(c)
        task.wait(0.6)
        applySpeed()
        applyJump()
        watchHumanoid(c:FindFirstChildOfClass("Humanoid"))
        S.ret.lastY = nil
    end)
    watchHumanoid(hum())

    --// ---------- 对外接口 ----------
    CORE.setSpeed = function(on, v)
        if v then S.speed.value = v end
        if on ~= nil then S.speed.on = on end
        applySpeed()
        return S.speed.on
    end
    CORE.setJump = function(on, v)
        if v then S.jump.value = v end
        if on ~= nil then S.jump.on = on end
        applyJump()
        return S.jump.on
    end
    CORE.setNoclip = function(on)
        setNoclip(on and true or false)
        return S.noclip
    end
    CORE.setFly = function(on, v)
        if v then S.fly.speed = v end
        if on ~= nil then
            S.fly.on = on and true or false
            if not S.fly.on then flyStop() end
        end
        return S.fly.on
    end

    CORE.openToggle = function(on)
        S.open.on = on and true or false
        S.open.status = S.open.on and "启动" or "已关闭"
        if S.open.on then log("自动开箱启动") end
        return S.open.on
    end
    CORE.openCfg = function(range)
        if range then S.open.range = range end
        return S.open.range
    end

    CORE.pickToggle = function(on, kind)
        if kind then
            S.pick[kind] = on and true or false
        else
            S.pick.on = on and true or false
            if not S.pick.on then S.pick.abort = true end
        end
        S.pick.status = S.pick.on and "启动" or "已关闭"
        return S.pick.on
    end
    CORE.pickCfg = function(range)
        if range then S.pick.range = range end
        return S.pick.range
    end
    CORE.pickAllMap = function(on)
        S.pick.allMap = on and true or false
        if S.pick.allMap then
            S.pick.done = {}
            S.pick.abort = false
            S.pick.bagWait = false
            S.pick.status = "全图拾取启动"
        else
            S.pick.abort = true
            S.pick.bagWait = false
            S.pick.status = "全图拾取关闭"
        end
        return S.pick.allMap
    end
    CORE.pickBagElev = function(on)
        S.pick.autoElev = on and true or false
        return S.pick.autoElev
    end
    CORE.pickBan = function(set, count)
        S.pick.ban = set or {}
        S.pick.banCount = count or 0
        return S.pick.banCount
    end

    CORE.auraToggle = function(on)
        S.aura.on = on and true or false
        S.aura.status = S.aura.on and "启动" or "已关闭"
        return S.aura.on
    end
    CORE.auraCfg = function(range, aps)
        if range then S.aura.range = range end
        if aps then S.aura.aps = aps end
        return S.aura.range, S.aura.aps
    end
    CORE.espToggle = function(on)
        S.esp.on = on and true or false
        if not S.esp.on then clearEsp() end
        return S.esp.on
    end
    CORE.itemEspToggle = function(on)
        S.iesp.on = on and true or false
        if not S.iesp.on then clearItemEsp() end
        return S.iesp.on
    end
    CORE.itemEspAll = function(on)
        S.iesp.all = on and true or false
        return S.iesp.all
    end
    CORE.itemEspSel = function(set, count)
        S.iesp.sel = set or {}
        S.iesp.selCount = count or 0
        return S.iesp.selCount
    end
    CORE.retToggle = function(on)
        S.ret.on = on and true or false
        S.ret.status = S.ret.on and "启动" or "已关闭"
        return S.ret.on
    end
    CORE.retCfg = function(lead)
        if lead then S.ret.lead = lead end
        return S.ret.lead
    end

    CORE.state = function()
        local ds = val(V.DungeonStats) or {}
        local coin = val(V.Coin) or {}
        local uid = me.UserId
        local c = tonumber(coin[uid]) or 0
        local item = val(V.Item)
        local cnt = 0
        if type(item) == "table" then
            for _ in pairs(item) do cnt = cnt + 1 end
        end
        bagState()
        return {
            level = ds.level, state = ds.state, goal = ds.goal, cash = ds.cash,
            time = ds.countdown and ds.countdown.time, cdActive = ds.countdown and ds.countdown.isActive,
            coin = c, itemKinds = cnt, inEl = val(V.InElevator),
            bagCnt = S.pick.bagCnt, bagCap = S.pick.bagCap, banCount = S.pick.banCount,
            bagWait = S.pick.bagWait,
            open = S.open.status, pick = S.pick.status, aura = S.aura.status,
            ret = S.ret.status, iesp = S.iesp.status, mon = #monsterModels(),
        }
    end
    CORE.logs = function()
        local t = {}
        for i = math.max(1, #LOG - 12), #LOG do t[#t + 1] = LOG[i] end
        return table.concat(t, "\n")
    end
    CORE.stopAll = function()
        S.open.on = false
        S.pick.on = false
        S.pick.allMap = false
        S.pick.abort = true
        S.pick.bagWait = false
        S.aura.on = false
        S.esp.on = false
        S.iesp.on = false
        S.ret.on = false
        S.fly.on = false
        flyStop()
        setNoclip(false)
        S.speed.on = false
        applySpeed()
        clearEsp()
        clearItemEsp()
        log("全部功能已停止")
    end
end

if type(CORE) ~= "table" or not CORE.state then
    warn("[LA HUB] 内核初始化失败（可能不在「地下」对局内）")
    return
end

getgenv().LA_UG = CORE

--// ============================================================
--// 11. 界面
--// ============================================================
local safe = function(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then warn("[LA HUB] " .. tostring(err)) end
    end
end

local WindowCfg = {
    Title = "LA HUB · 地下",
    Icon = "pickaxe",
    Author = "LA HUB",
    Folder = "LA_HUB_Underground",
    Size = UDim2.fromOffset(620, 470),
    Transparent = true,
    AutoScale = true,
    Resizable = false,
    SideBarWidth = 172,
    HideSearchBar = true,
    ScrollBarEnabled = true,
    ToggleKey = Enum.KeyCode.RightShift,
    OpenButton = {
        Title = "LA HUB",
        Icon = "sparkles",
        CornerRadius = UDim.new(0, 10),
        StrokeThickness = 3,
        Color = ColorSequence.new(Color3.fromHex("00C2FF"), Color3.fromHex("7A5CFF")),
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
            Title = WindowCfg.Title, Icon = WindowCfg.Icon, Author = WindowCfg.Author,
            Folder = WindowCfg.Folder, Size = WindowCfg.Size, Transparent = true,
            AutoScale = true, ToggleKey = WindowCfg.ToggleKey,
            HideSearchBar = true, ScrollBarEnabled = true,
        }
        local ok2, w2 = pcall(function() return WindUI:CreateWindow(fallback) end)
        if ok2 and type(w2) == "table" then Window = w2 end
    end
end

if not Window then
    warn("[LA HUB] WindUI 窗口创建失败")
    return
end

local TabMove = Window:Tab({ Title = "移动", Icon = "move", Desc = "速度 · 跳跃 · 穿墙 · 飞行" })
local TabLoot = Window:Tab({ Title = "搜刮", Icon = "package", Desc = "开箱 · 拾取 · 金币 · 绷带" })
local TabFight = Window:Tab({ Title = "战斗", Icon = "sword", Desc = "光环 · 怪物/物品绘制" })
local TabInfo = Window:Tab({ Title = "状态", Icon = "activity", Desc = "回电梯 · 对局信息" })

--// ---------- 移动 ----------

local tgSpeed
tgSpeed = SecMove:Toggle({
    Title = "移速增强",
    Desc = "持续锁定移速，受击/状态变化后自动补回",
    Value = false,
    Callback = safe(function(on)
        CORE.setSpeed(on, nil)
    end),
})

SecMove:Slider({
    Title = "移动速度",
    Value = { Min = 16, Max = 120, Default = 40 },
    Step = 1,
    Callback = safe(function(v)
        CORE.setSpeed(nil, v)
    end),
})

local tgJump
tgJump = SecMove:Toggle({
    Title = "跳跃增强",
    Value = false,
    Callback = safe(function(on)
        CORE.setJump(on, nil)
    end),
})

SecMove:Slider({
    Title = "跳跃力",
    Value = { Min = 50, Max = 200, Default = 80 },
    Step = 5,
    Callback = safe(function(v)
        CORE.setJump(nil, v)
    end),
})

SecMove:Toggle({
    Title = "穿墙",
    Desc = "关闭角色所有部件碰撞",
    Value = false,
    Callback = safe(function(on)
        CORE.setNoclip(on)
    end),
})

SecMove:Toggle({
    Title = "飞行",
    Desc = "空格上升 / 左Shift下降，朝镜头方向飞",
    Value = false,
    Callback = safe(function(on)
        CORE.setFly(on, nil)
    end),
})

SecMove:Slider({
    Title = "飞行速度",
    Value = { Min = 20, Max = 160, Default = 55 },
    Step = 5,
    Callback = safe(function(v)
        CORE.setFly(nil, v)
    end),
})

--// ---------- 搜刮 ----------

SecLoot:Paragraph({
    Title = "自动开箱",
    Desc = "覆盖箱子 / 柜子 / 油桶 / 土堆，不移动角色",
})

local tgOpen
tgOpen = SecLoot:Toggle({
    Title = "全图静默开箱",
    Desc = "远程直接开箱（服务端不校验距离）",
    Value = false,
    Callback = safe(function(on)
        CORE.openToggle(on)
    end),
})

SecLoot:Divider()

SecLoot:Paragraph({
    Title = "自动拾取",
    Desc = "静默拾取只发送范围内目标，不移动角色",
})

local tgPick
tgPick = SecLoot:Toggle({
    Title = "自动拾取",
    Desc = "范围内静默拾取，受服务端约 15 格限制",
    Value = false,
    Callback = safe(function(on)
        CORE.pickToggle(on, nil)
    end),
})

SecLoot:Slider({
    Title = "拾取范围",
    Desc = "静默模式超过约 15 格会被服务端拒绝；全图请开「全图拾取」",
    Value = { Min = 8, Max = 100, Default = 100 },
    Step = 1,
    Callback = safe(function(v)
        CORE.pickCfg(v)
    end),
})

local tgAllMap
tgAllMap = SecLoot:Toggle({
    Title = "全图拾取",
    Desc = "瞬移到每件战利品位置拾取，结束后返回原位",
    Value = false,
    Callback = safe(function(on)
        if on then
            CORE.pickToggle(true, nil)
            pcall(function() tgPick:Set(true) end)
        end
        CORE.pickAllMap(on)
    end),
})

local tgAllItems
tgAllItems = SecLoot:Toggle({
    Title = "收集全部物品",
    Desc = "忽略分类，拾取所有类型（含配方 / 蛋）",
    Value = true,
    Callback = safe(function(on)
        CORE.pickToggle(on, "all")
    end),
})

local tgBagElev
tgBagElev = SecLoot:Toggle({
    Title = "背包满回电梯",
    Desc = "全图拾取时背包满 → 瞬移回电梯舱内，腾出空格后自动继续",
    Value = true,
    Callback = safe(function(on)
        CORE.pickBagElev(on)
    end),
})

--// 不捡物品（多选黑名单，中文名）
do
    local vals, l2i = {}, {}
    for _, it in ipairs(CORE.itemList or {}) do
        local lab = CORE.itemLabel(it)
        if l2i[lab] then lab = lab .. " #" .. tostring(it.id) end
        vals[#vals + 1] = lab
        l2i[lab] = it.id
    end
    if #vals > 0 then
        SecLoot:Dropdown({
            Title = "不捡物品",
            Desc = "多选：选中的物品不会被自动拾取 / 全图拾取",
            Values = vals,
            Multi = true,
            SearchBarEnabled = true,
            MenuWidth = 260,
            Callback = safe(function(sel)
                local set, n = {}, 0
                local function add(s)
                    local id = l2i[tostring(s)]
                    if not id then
                        id = tonumber(string.match(tostring(s), "(%d+)%s*$"))
                    end
                    if id and not set[id] then set[id] = true n = n + 1 end
                end
                if type(sel) == "table" then
                    for _, s in ipairs(sel) do add(s) end
                elseif sel ~= nil then
                    add(sel)
                end
                CORE.pickBan(set, n)
            end),
        })
    end
end

SecLoot:Toggle({
    Title = "捡金币",
    Desc = "Cash / 金条 / MiniCoin",
    Value = true,
    Callback = safe(function(on)
        CORE.pickToggle(on, "coin")
    end),
})

SecLoot:Toggle({
    Title = "收武器",
    Desc = "Tool 类战利品（球棒、枪械等）",
    Value = true,
    Callback = safe(function(on)
        CORE.pickToggle(on, "weapon")
    end),
})

local tgBandage
tgBandage = SecLoot:Toggle({
    Title = "收集绷带",
    Desc = "Bandage（ID 10221），关掉收武器也会单独拾取",
    Value = true,
    Callback = safe(function(on)
        CORE.pickToggle(on, "bandage")
    end),
})

SecLoot:Toggle({
    Title = "收食物",
    Desc = "Food 类战利品（可卖钱）",
    Value = false,
    Callback = safe(function(on)
        CORE.pickToggle(on, "food")
    end),
})

--// ---------- 战斗 ----------

SecFight:Paragraph({
    Title = "杀戮光环",
    Desc = "自动对范围内怪物挥击（需手持武器，服务端判定命中）",
})

local tgAura
tgAura = SecFight:Toggle({
    Title = "杀戮光环",
    Desc = "按每秒次数自动挥击最近怪物",
    Value = false,
    Callback = safe(function(on)
        CORE.auraToggle(on)
    end),
})

SecFight:Slider({
    Title = "光环范围",
    Value = { Min = 6, Max = 40, Default = 12 },
    Step = 1,
    Callback = safe(function(v)
        CORE.auraCfg(v, nil)
    end),
})

SecFight:Slider({
    Title = "每秒攻击次数",
    Value = { Min = 1, Max = 20, Default = 3 },
    Step = 1,
    Callback = safe(function(v)
        CORE.auraCfg(nil, v)
    end),
})

local paraAura = SecFight:Paragraph({
    Title = "光环状态",
    Desc = "等待启动",
})

SecFight:Divider()

SecFight:Paragraph({
    Title = "怪物绘制",
    Desc = "高亮 + 名称 / 距离 / 血量",
})

local tgEsp
tgEsp = SecFight:Toggle({
    Title = "绘制怪物",
    Desc = "标记全部怪物",
    Value = false,
    Callback = safe(function(on)
        CORE.espToggle(on)
    end),
})

SecFight:Divider()

SecFight:Paragraph({
    Title = "物品绘制",
    Desc = "绘制地面战利品；可全部或按列表多选",
})

local tgItemEsp
tgItemEsp = SecFight:Toggle({
    Title = "绘制物品",
    Desc = "高亮 + 名称 / 距离 / 类型 / 售价",
    Value = false,
    Callback = safe(function(on)
        CORE.itemEspToggle(on)
    end),
})

local tgItemAll
tgItemAll = SecFight:Toggle({
    Title = "绘制全部物品",
    Desc = "开启后忽略下方列表，绘制全部战利品",
    Value = true,
    Callback = safe(function(on)
        CORE.itemEspAll(on)
    end),
})

local itemLabels, label2id = {}, {}
do
    local list = CORE.itemList or {}
    for _, it in ipairs(list) do
        local lab = CORE.itemLabel(it)
        itemLabels[#itemLabels + 1] = lab
        label2id[lab] = it.id
    end
    if #itemLabels == 0 then itemLabels[1] = "（无可用物品）" end
end

SecFight:Dropdown({
    Title = "物品列表（可多选）",
    Desc = "关闭「绘制全部物品」后生效，可搜索",
    Values = itemLabels,
    Value = {},
    Multi = true,
    AllowNone = true,
    SearchBarEnabled = true,
    MenuWidth = 300,
    Callback = safe(function(v)
        local set, n = {}, 0
        if type(v) == "table" then
            for _, lab in ipairs(v) do
                local id = label2id[lab]
                if id then
                    set[id] = true
                    n = n + 1
                end
            end
        end
        CORE.itemEspSel(set, n)
    end),
})

--// ---------- 状态 ----------

SecInfo:Paragraph({
    Title = "自动回电梯",
    Desc = "撤离倒计时 / 电梯移动时，瞬移进电梯舱内",
})

local tgRet
tgRet = SecInfo:Toggle({
    Title = "自动回电梯（瞬移）",
    Desc = "触发后直接瞬移进 Check 区域，不走路",
    Value = false,
    Callback = safe(function(on)
        CORE.retToggle(on)
    end),
})

SecInfo:Slider({
    Title = "提前秒数",
    Value = { Min = 5, Max = 60, Default = 15 },
    Step = 5,
    Callback = safe(function(v)
        CORE.retCfg(v)
    end),
})

SecInfo:Divider()

SecInfo:Paragraph({
    Title = "对局信息",
    Desc = "实时状态",
})


SecInfo:Divider()

SecInfo:Button({
    Title = "全部停止",
    Callback = safe(function()
        CORE.stopAll()
        pcall(function() tgOpen:Set(false) end)
        pcall(function() tgPick:Set(false) end)
        pcall(function() tgAllMap:Set(false) end)
        pcall(function() tgAllItems:Set(false) end)
        pcall(function() tgBandage:Set(false) end)
        pcall(function() tgAura:Set(false) end)
        pcall(function() tgEsp:Set(false) end)
        pcall(function() tgItemEsp:Set(false) end)
        pcall(function() tgItemAll:Set(false) end)
        pcall(function() tgRet:Set(false) end)
        pcall(function() tgSpeed:Set(false) end)
        pcall(function() tgJump:Set(false) end)
    end),
})

--// ---------- 刷新 ----------
task.spawn(function()
    while task.wait(0.5) do
        local ok, st = pcall(CORE.state)
        if ok and st then
            pcall(function()
                paraInfo:SetDesc(string.format(
                    "层数 %s · 状态 %s · 目标 %s · 现金 %s\n剩余 %ss · 金币 %s · 物品种类 %s · 怪物 %d\n背包 %s/%s%s",
                    tostring(st.level), tostring(st.state), tostring(st.goal), tostring(st.cash),
                    tostring(st.time), tostring(st.coin), tostring(st.itemKinds), st.mon,
                    tostring(st.bagCnt), tostring(st.bagCap),
                    st.bagWait and " · 等空位" or ""))
            end)
            pcall(function() paraOpen:SetDesc(st.open) end)
            pcall(function() paraPick:SetDesc(st.pick) end)
            pcall(function() paraAuraInfo:SetDesc(st.aura) end)
            pcall(function() paraRet:SetDesc(st.ret) end)
            pcall(function() paraItemEsp:SetDesc(st.iesp) end)
            pcall(function() paraAura:SetDesc(st.aura) end)
        end
    end
end)
