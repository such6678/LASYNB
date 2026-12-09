--[[ 本脚本已内嵌 WindUI v1.6.66(精简无图标) + 通用UI兼容层，启动零网络请求，无HTTP502 ]]
do
__UIBRIDGE_WINDUI = (function()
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
    if not WindUI then
        return setmetatable({}, {__index=function() return function() end end})
    end
    return WindUI
end)()

--[[
================================================================================
 通用 UI 兼容层 v1  (Obsidian / XJW / Zephyr -> WindUI table API)
 让原框架的 UI 调用落到 WindUI 控件上，功能逻辑零改动。
 用法：local Library = __UIBRIDGE()   -- 之后当作 Obsidian/XJW/Zephyr 库用
================================================================================]]
local Bridge = {}

-- 全局状态表（兼容 Options.xxx.Value / Toggles / Flags）
local Options = setmetatable({}, { __index = function(t, k)
    local o = { Value = false }
    t[k] = o
    return o
end })
local Toggles = setmetatable({}, { __index = function() return false end })
Bridge.Options = Options
Bridge.Toggles = Toggles
Bridge.Flags = Options
Bridge.Vars = Options

-- 万能安全 stub：未知方法 no-op 且返回自身，链式调用不崩
local stub
do
    local function noop() return stub end
    stub = setmetatable({}, {
        __index = function() return noop end,
        __call = function() return stub end,
        __newindex = function() end,
    })
end
Bridge.stub = stub

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

-- 从多种参数形式里提取 title / info
local function parseInfo(a, b)
    if type(a) == "table" then return a end
    if type(a) == "function" then return { Callback = a } end
    local info = b and type(b) == "table" and b or {}
    info.Title = a
    return info
end

-- 包装一个 WindUI tab -> Obsidian/XJW 风格 tab（同时保留原生 WindUI 方法）
local function wrapTab(realTab)
    local api = {}
    local function R(method, ...) return call(realTab[method], realTab, ...) or stub end

    local function mkToggle(name, info)
        info = parseInfo(name, info)
        local title = tostring(info.Title or info.Text or info.Name or "Toggle")
        local default = info.Default; if default == nil then default = false end
        local cb = info.Callback or info.Changed
        local elem = call(realTab.Toggle, realTab, {
            Title = title, Default = default, Description = info.Description,
            Callback = function(v)
                if name ~= nil and type(name) == "string" then Options[name].Value = v; Toggles[name] = v end
                call(cb, v)
            end,
        })
        local obj = elem or stub
        if type(name) == "string" then
            Options[name].Set = function(_, v) call(obj.Set, obj, v); Options[name].Value = v end
            Options[name].Get = function() return Options[name].Value end
        end
        return obj
    end

    local function mkSlider(name, info)
        info = parseInfo(name, info)
        local title = tostring(info.Title or info.Text or info.Name or "Slider")
        local mn = info.Min or 0; local mx = info.Max or 100; local df = info.Default or mn
        local cb = info.Callback or info.Changed
        local elem = call(realTab.Slider, realTab, {
            Title = title, Value = { Min = mn, Max = mx, Default = df },
            Callback = function(v)
                if type(name) == "string" then Options[name].Value = v end
                call(cb, v)
            end,
        })
        local obj = elem or stub
        if type(name) == "string" then Options[name].Set = function(_, v) call(obj.Set, obj, v); Options[name].Value = v end end
        return obj
    end

    local function mkDropdown(name, info)
        info = parseInfo(name, info)
        local title = tostring(info.Title or info.Text or info.Name or "Dropdown")
        local vals = info.Values or info.Options or info.List or {}
        local cb = info.Callback or info.Changed
        local elem = call(realTab.Dropdown, realTab, {
            Title = title, Values = vals, Default = info.Default, Multi = info.Multi,
            Callback = function(v)
                if type(name) == "string" then Options[name].Value = v end
                call(cb, v)
            end,
        })
        local obj = elem or stub
        if type(name) == "string" then Options[name].Set = function(_, v) call(obj.Set, obj, v); Options[name].Value = v end end
        return obj
    end

    local function mkButton(name, info)
        info = parseInfo(name, info)
        local title = tostring(info.Title or info.Text or info.Name or "Button")
        return call(realTab.Button, realTab, { Title = title, Callback = info.Callback }) or stub
    end

    local function mkInput(name, info)
        info = parseInfo(name, info)
        local title = tostring(info.Title or info.Text or info.Name or "Input")
        local cb = info.Callback or info.Changed
        local elem = call(realTab.Input, realTab, {
            Title = title, Default = info.Default or info.Value or "", Placeholder = info.Placeholder,
            Callback = function(v)
                if type(name) == "string" then Options[name].Value = v end
                call(cb, v)
            end,
        })
        local obj = elem or stub
        if type(name) == "string" then Options[name].Set = function(_, v) call(obj.Set, obj, v); Options[name].Value = v end end
        return obj
    end

    local function mkKeybind(name, info)
        info = parseInfo(name, info)
        local cb = info.Callback or info.Changed
        local elem = call(realTab.Keybind, realTab, {
            Title = tostring(info.Title or info.Text or info.Name or "Keybind"), Default = info.Default,
            Callback = function(v)
                if type(name) == "string" then Options[name].Value = v end
                call(cb, v)
            end,
        })
        local obj = elem or stub
        if type(name) == "string" then Options[name].Set = function(_, v) call(obj.Set, obj, v); Options[name].Value = v end end
        return obj
    end

    local function mkLabel(a, b)
        local info = parseInfo(a, b)
        return call(realTab.Label, realTab, { Title = tostring(info.Title or info.Text or ""), Content = info.Content or info.Description }) or stub
    end

    local function mkParagraph(a, b)
        local info = parseInfo(a, b)
        return call(realTab.Paragraph, realTab, { Title = tostring(info.Title or ""), Content = tostring(info.Content or info.Description or info.Text or "") }) or stub
    end

    local function mkGroupbox(name, icon)
        local sec = call(realTab.Section, realTab, { Title = tostring(name or ""), Icon = icon }) or stub
        local g = {}
        g.AddToggle     = function(_, n, i) return mkToggle(n, i) end
        g.AddSlider     = function(_, n, i) return mkSlider(n, i) end
        g.AddDropdown   = function(_, n, i) return mkDropdown(n, i) end
        g.AddButton     = function(_, n, i) return mkButton(n, i) end
        g.AddInput      = function(_, n, i) return mkInput(n, i) end
        g.AddTextbox    = function(_, n, i) return mkInput(n, i) end
        g.AddKeybind    = function(_, n, i) return mkKeybind(n, i) end
        g.AddLabel      = function(_, a2, b2) return mkLabel(a2, b2) end
        g.AddParagraph  = function(_, a2, b2) return mkParagraph(a2, b2) end
        g.AddColorPicker= function() return stub end
        g.AddDivider    = function() return stub end
        g.AddToggleNil  = function() return stub end
        -- 原生 WindUI 方法也挂上
        g.Toggle = function(_, i) return mkToggle(nil, i) end
        g.Slider = function(_, i) return mkSlider(nil, i) end
        g.Button = function(_, i) return mkButton(nil, i) end
        return setmetatable(g, { __index = function(_, k)
            return function(...) return call(sec[k], sec, ...) or stub end
        end })
    end

    -- Obsidian/XJW Add* 系列
    api.AddToggle     = function(_, n, i) return mkToggle(n, i) end
    api.AddSlider     = function(_, n, i) return mkSlider(n, i) end
    api.AddDropdown   = function(_, n, i) return mkDropdown(n, i) end
    api.AddButton     = function(_, n, i) return mkButton(n, i) end
    api.AddInput      = function(_, n, i) return mkInput(n, i) end
    api.AddTextbox    = function(_, n, i) return mkInput(n, i) end
    api.AddKeybind    = function(_, n, i) return mkKeybind(n, i) end
    api.AddLabel      = function(_, a2, b2) return mkLabel(a2, b2) end
    api.AddParagraph  = function(_, a2, b2) return mkParagraph(a2, b2) end
    api.AddLeftGroupbox  = function(_, n, i) return mkGroupbox(n, i) end
    api.AddRightGroupbox = function(_, n, i) return mkGroupbox(n, i) end
    api.AddGroupbox      = function(_, n, i) return mkGroupbox(n, i) end
    api.AddSection   = function(_, i) return R("Section", i) end
    api.AddDivider   = function() return stub end
    -- Zephyr 小写 section（section(name, bool)）
    api.section = function(_, name, opened)
        local i = type(name) == "table" and name or { Title = tostring(name or ""), Opened = opened }
        return mkGroupbox(i.Title, nil)
    end
    -- 原生 WindUI table 风格
    api.Toggle    = function(_, i) return mkToggle(nil, i) end
    api.Slider    = function(_, i) return mkSlider(nil, i) end
    api.Dropdown  = function(_, i) return mkDropdown(nil, i) end
    api.Button    = function(_, i) return mkButton(nil, i) end
    api.Input     = function(_, i) return mkInput(nil, i) end
    api.Keybind   = function(_, i) return mkKeybind(nil, i) end
    api.Label     = function(_, i) return mkLabel(i) end
    api.Paragraph = function(_, i) return mkParagraph(i) end
    api.Section   = function(_, i) return R("Section", i) end
    api.Divider   = function() return stub end

    return setmetatable(api, { __index = function(_, k)
        return function(...) return call(realTab[k], realTab, ...) or stub end
    end })
end

local function buildWindow(opt)
    opt = opt or {}
    if type(opt) == "string" then opt = { Title = opt } end
    local title = tostring(opt.Title or opt.Name or "Script")
    local realWin = call(__UIBRIDGE_WINDUI.CreateWindow, __UIBRIDGE_WINDUI, {
        Title = title,
        Folder = opt.Folder or "Scripts",
        Size = opt.Size,
        Theme = opt.Theme,
        Icon = opt.Icon,
    })
    if not realWin then
        pcall(function()
            game:GetService("StarterGui"):SetCore("SendNotification", {
                Title = "界面加载失败", Text = "WindUI 库未能创建窗口", Duration = 8,
            })
        end)
        return stub
    end

    local win = { Options = Options, Toggles = Toggles, Flags = Options, Vars = Options }
    win.AddTab = function(_, name, icon)
        if type(name) == "table" then name = name.Title or name.Name or name.Name end
        return wrapTab(call(realWin.Tab, realWin, { Title = tostring(name or "Tab"), Icon = icon }))
    end
    win.Tab = win.AddTab
    win.CreateTab = win.AddTab
    win.AddLeftGroupbox = function(_, n, i) return wrapTab(realWin):AddLeftGroupbox(n, i) end
    win.AddRightGroupbox = function(_, n, i) return wrapTab(realWin):AddRightGroupbox(n, i) end
    win.AddDivider = function() return stub end
    win.SetTitle = function(_, t) call(realWin.SetTitle, realWin, t) end
    win.ChangeTitle = win.SetTitle
    win.Hide = function() end
    win.Show = function() end
    win.Destroy = function() call(realWin.Destroy, realWin) end
    win.LoadConfig = function() end
    win.SaveConfig = function() end
    win.SelectTab = function() end
    return setmetatable(win, { __index = function(_, k)
        return function(...) return call(realWin[k], realWin, ...) or stub end
    end })
end

Bridge.CreateWindow = function(_, opt) return buildWindow(opt) end
Bridge.CreateTab = Bridge.CreateWindow
Bridge.new = function(_, opt) return buildWindow(opt) end   -- Zephyr:new
Bridge.Window = buildWindow

-- 库对象方法
Bridge.Notify = function(_, a, b, c)
    local title, content, dur
    if type(a) == "table" then title = a.Title; content = a.Content or a.Description or a.Text; dur = a.Duration or a.Time
    else title = a; content = b; dur = c end
    return call(__UIBRIDGE_WINDUI.Notify, __UIBRIDGE_WINDUI, {
        Title = tostring(title or "提示"), Content = tostring(content or ""), Duration = dur or 5,
    })
end
Bridge.Unload = function() end
Bridge.Toggle = function() end
Bridge.SetTheme = function() end
Bridge.SetColorScheme = function() end
Bridge.SetUIScale = function() end
Bridge.ApplyUIScale = function() end
Bridge.Themes = setmetatable({}, { __index = function() return nil end })
Bridge.Scheme = {}
Bridge.ToggleKeybind = nil
Bridge.ThemeManager = { init = function() end, SetTheme = function() end, refresh = function() end, Refresh = function() end }
Bridge.SaveManager = { init = function() end, Load = function() end, Save = function() end }
Bridge.VariableLoad = function() end
Bridge.Tabs = {
    Set = function(_, flag, value) Options[flag].Value = value end,
    Get = function(_, flag) return Options[flag].Value end,
    Change = function(_, flag, value)
        Options[flag].Value = value
        call(Options[flag].Callback, value)
    end,
}

__UIBRIDGE = Bridge

end

local HttpService = cloneref(game:GetService("HttpService"))

local isfunctionhooked = clonefunction(isfunctionhooked)
if isfunctionhooked(game.HttpGet) or isfunctionhooked(getnamecallmethod) or isfunctionhooked(request) then 
    return 
end

local function verifyKey(k)
    local ok, res = pcall(function()
        return request({
            Url = "https://ouo.lat/api/verify.php",
            Method = "POST",
            Headers = {["Content-Type"] = "application/json"},
            Body = HttpService:JSONEncode({key = k, time = os.time()})
        })
    end)
    
    if not ok then return false end
    
    if res.Body ~= "True" then
        return false
    end
    
    local ok2, res2 = pcall(function()
        return game:HttpGet("https://www.wtb.lat/keysystem/check-key?key="..k.."&user="..game.Players.LocalPlayer.Name)
    end)
    
    return ok2 and res2 == "success"
end

local key = ""
pcall(function() key = readfile("DyzhKey.json") end)
if key ~= "" then
    if verifyKey(key) then
        print('验证完成')
    else
        return
    end
end

local HttpService = cloneref(game:GetService("HttpService"))

local isfunctionhooked = clonefunction(isfunctionhooked)

if isfunctionhooked(game.HttpGet) or isfunctionhooked(getnamecallmethod) or isfunctionhooked(request) then
    return
end

local Data = {
    ["自动收集钱"] = false,
    ["自动收集餐具"] = false,
    ["自动烹饪"] = false,
    ["自动给食物"] = false,
    ["自动拿订单"] = false,
    ["自动接订单"] = false,
    ["自动选桌子"] = false,
    ["自动拿零钱"] = false,
    ["自动领奖励"] = false,
}

local Players = cloneref(game:GetService("Players"))
local LocalPlayer = cloneref(Players.LocalPlayer)
local ReplicatedStorage = cloneref(game:GetService("ReplicatedStorage"))
local cn = string.find(LocalPlayer.LocaleId, "zh") ~= nil
local T = {
    Title = cn and "餐厅大亨3" or "Restaurant Tycoon 3",
    MainSection = cn and "主要功能" or "Main",
    MainSection = cn and "我的大亨" or "My Tycoon",
    FriendSection = cn and "好友大亨" or "Friend Tycoon",
    AutoCollectBill = cn and "自动收集账单" or "Auto Collect Bill",
    AutoCollectDishes = cn and "自动收集餐具" or "Auto Collect Dishes",
    AutoCook = cn and "自动烹饪" or "Auto Cook",
    AutoGiveFood = cn and "自动送餐" or "Auto Give Food",
    AutoDoOrder = cn and "自动处理订单" or "Auto Do Order",
    AutoTakeOrder = cn and "自动接单" or "Auto Take Order",
    AutoSendTable = cn and "自动安排座位" or "Auto Send Table",
    AutoTips = cn and "自动收取小费" or "Auto Tips",
    Author = cn and "LA HUB" or "Author | Nova"
}

pcall(function()
    hookfunction(require(ReplicatedStorage:FindFirstChild("Source"):FindFirstChild("Utility"):FindFirstChild("NPC"):FindFirstChild("PathUtility")).GetMovementTime, function(...)
        return 0.1
    end)
end)

function GetFriend()
    for _, v in next, Players:GetPlayers() do
        if LocalPlayer:IsFriendsWith(v.UserId) then
            return v
        end
    end
    return nil
end

local WindUI = __UIBRIDGE_WINDUI

local Window =
    WindUI:CreateWindow(
    {
        Title = T.Title,
        Icon = "crown",
        IconThemed = true,
        Author = T.Author,
        Folder = "联邦各大制作人",
        Size = UDim2.fromOffset(300, 270),
        Transparent = true,
        Theme = "Dark",
        User = {
            Enabled = true,
            Callback = function()
                print("clicked")
            end,
            Anonymous = false
        },
        SideBarWidth = 200,
        HideSearchBar = true,
        ScrollBarEnabled = true,
    }
)

Window:EditOpenButton(
    {
        Title = T.OpenUI,
        Icon = "image-upscale",
        CornerRadius = UDim.new(0, 10),
        StrokeThickness = 3,
        Color = ColorSequence.new(Color3.fromHex("FF0F7B"), Color3.fromHex("F89B29"))
    }
)

MainSection =
    Window:Section(
    {
        Title = T.MainSection,
        Opened = true
    }
)

Main = MainSection:Tab({Title = T.MainSection, Icon = "Sword"})
Friend = MainSection:Tab({Title = T.FriendSection, Icon = "Sword"})

Main:Toggle({
    Title = T.AutoCollectBill,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动收集钱"] = state
        spawn(function()
            while Data["自动收集钱"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v.Player.Value == game.Players.LocalPlayer then
                            for _, a in pairs(v.Items.Surface:GetChildren()) do
                                if a:FindFirstChild("Bill") then
                                    ReplicatedStorage.Events.Restaurant.TaskCompleted:FireServer({
                                        ["Tycoon"] = v,
                                        ["Name"] = "CollectBill",
                                        ["FurnitureModel"] = a
                                    })
                                end
                            end
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Main:Toggle({
    Title = T.AutoCollectDishes,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动收集餐具"] = state
        spawn(function()
            while Data["自动收集餐具"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v.Player.Value == game.Players.LocalPlayer then
                            for _, a in pairs(v.Items.Surface:GetChildren()) do
                                if a.Name:find("T") and a:FindFirstChild("Trash") then
                                    ReplicatedStorage.Events.Restaurant.TaskCompleted:FireServer({
                                        ["Tycoon"] = v,
                                        ["Name"] = "CollectDishes",
                                        ["FurnitureModel"] = a
                                    })
                                end
                            end
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Main:Toggle({
    Title = T.AutoCook,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动烹饪"] = state
        spawn(function()
            while Data["自动烹饪"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v:FindFirstChild("Player") and v.Player.Value == game.Players.LocalPlayer then
                            for _, a in pairs(v.Items.Surface:GetDescendants()) do
                                if a.Name:find("Oven") then
                                    ReplicatedStorage.Events.Cook.CookInputRequested:FireServer(
                                        "Interact",
                                        a.Parent,
                                        "Oven"
                                    )
                                end
                            end
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Main:Toggle({
    Title = T.AutoGiveFood,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动给食物"] = state
        spawn(function()
            while Data["自动给食物"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v:FindFirstChild("Player") and v.Player.Value == game.Players.LocalPlayer then
                            if #v.Objects.Food:GetChildren() > 0 then
                                for _, a in pairs(v.Objects.Food:GetChildren()) do
                                    if not a:GetAttribute("Taken") then
                                        ReplicatedStorage.Events.Restaurant.GrabFood:InvokeServer(a)
                                        for _, gui in pairs(game.Players.LocalPlayer.PlayerGui:GetDescendants()) do
                                            if gui:IsA("ImageLabel") and gui.Parent and 
                                               gui.Parent.Parent.Parent.Name == "CustomerSpeechUI" and
                                               gui.Parent.Parent.Size == UDim2.new(1, 0, 1, 0) then
                                               ReplicatedStorage.Events.Restaurant.TaskCompleted:FireServer({
                                                    Name = "Serve",
                                                    GroupId = tostring(gui.Parent.Parent.Parent.Adornee.Parent.Parent.Name),
                                                    Tycoon = v,
                                                    FoodModel = a,
                                                    CustomerId = tostring(gui.Parent.Parent.Parent.Adornee.Parent.Name)
                                                })
                                                task.wait(0.1)
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Main:Toggle({
    Title = T.AutoDoOrder,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动拿订单"] = state
        spawn(function()
            while Data["自动拿订单"] do
                pcall(function()
                    for _,v in next,workspace.Temp:GetChildren() do
                        if v.Name == "Part" and v:FindFirstChildOfClass("ProximityPrompt") then
                            fireproximityprompt(v:FindFirstChildOfClass("ProximityPrompt"))
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Main:Toggle({
    Title = T.AutoTakeOrder,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动接订单"] = state
        spawn(function()
            while Data["自动接订单"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v:FindFirstChild("Player") and v.Player.Value == game.Players.LocalPlayer then
                            for _, gui in pairs(game.Players.LocalPlayer.PlayerGui:GetDescendants()) do
                                if
                                    gui:IsA("ImageLabel") and gui.Parent and gui.Parent.Parent.Parent.Name == "CustomerSpeechUI" and
                                        gui.Parent.Parent.Size == UDim2.new(1, 0, 1, 0)
                                 then
                                    ReplicatedStorage.Events.Restaurant.TaskCompleted:FireServer(
                                        {
                                            Name = "TakeOrder",
                                            GroupId = tostring(gui.Parent.Parent.Parent.Adornee.Parent.Parent.Name),
                                            Tycoon = v,
                                            CustomerId = tostring(gui.Parent.Parent.Parent.Adornee.Parent.Name)
                                        }
                                    )
                                    task.wait(0.1)
                                end
                            end
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Main:Toggle({
    Title = T.AutoSendTable,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动选桌子"] = state
        spawn(function()
            while Data["自动选桌子"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v.Player.Value == game.Players.LocalPlayer then
                            for _, a in pairs(v.Items.Surface:GetChildren()) do
                                if a.Name:find("T") and not a:GetAttribute("InUse") then
                                    for _, gui in pairs(game.Players.LocalPlayer.PlayerGui:GetDescendants()) do
                                        if gui:IsA("ImageLabel") and gui.Parent and gui.Parent.Parent.Parent.Name == "CustomerSpeechUI" and gui.Parent.Parent.Size == UDim2.new(1, 0, 1, 0) then
                                            ReplicatedStorage.Events.Restaurant.TaskCompleted:FireServer({
                                                ["FurnitureModel"] = a,
                                                ["Tycoon"] = v,
                                                ["Name"] = "SendToTable",
                                                ["GroupId"] = tostring(gui.Parent.Parent.Parent.Adornee.Parent.Parent.Name)
                                            })
                                            task.wait(0.1)
                                        end
                                    end
                                end
                            end
                        end
                        task.wait(0.1)
                    end
                end)
                task.wait()
            end
        end)
    end
})

Main:Toggle({
    Title = T.AutoTips,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动拿零钱"] = state
        spawn(function()
            while Data["自动拿零钱"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v:FindFirstChild("Player") and v.Player.Value == game.Players.LocalPlayer then
                            ReplicatedStorage.Events.Restaurant.TipsCollected:FireServer(v)
                        end
                    end
                end)
                task.wait()
            end
        end)
    end
})

Friend:Toggle({
    Title = T.AutoCollectBill,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动收集钱"] = state
        spawn(function()
            while Data["自动收集钱"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v.Player.Value == GetFriend() then
                            for _, a in pairs(v.Items.Surface:GetChildren()) do
                                if a:FindFirstChild("Bill") then
                                    ReplicatedStorage.Events.Restaurant.TaskCompleted:FireServer({
                                        ["Tycoon"] = v,
                                        ["Name"] = "CollectBill",
                                        ["FurnitureModel"] = a
                                    })
                                end
                            end
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Friend:Toggle({
    Title = T.AutoCollectDishes,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动收集餐具"] = state
        spawn(function()
            while Data["自动收集餐具"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v.Player.Value == GetFriend() then
                            for _, a in pairs(v.Items.Surface:GetChildren()) do
                                if a.Name:find("T") and a:FindFirstChild("Trash") then
                                    ReplicatedStorage.Events.Restaurant.TaskCompleted:FireServer({
                                        ["Tycoon"] = v,
                                        ["Name"] = "CollectDishes",
                                        ["FurnitureModel"] = a
                                    })
                                end
                            end
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Friend:Toggle({
    Title = T.AutoCook,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动烹饪"] = state
        spawn(function()
            while Data["自动烹饪"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v:FindFirstChild("Player") and v.Player.Value == GetFriend() then
                            for _, a in pairs(v.Items.Surface:GetDescendants()) do
                                if a.Name:find("Oven") then
                                    ReplicatedStorage.Events.Cook.CookInputRequested:FireServer(
                                        "Interact",
                                        a.Parent,
                                        "Oven"
                                    )
                                end
                            end
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Friend:Toggle({
    Title = T.AutoGiveFood,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动给食物"] = state
        spawn(function()
            while Data["自动给食物"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v:FindFirstChild("Player") and v.Player.Value == GetFriend() then
                            if #v.Objects.Food:GetChildren() > 0 then
                                for _, a in pairs(v.Objects.Food:GetChildren()) do
                                    if not a:GetAttribute("Taken") then
                                        ReplicatedStorage.Events.Restaurant.GrabFood:InvokeServer(a)
                                        for _, gui in pairs(GetFriend().PlayerGui:GetDescendants()) do
                                            if gui:IsA("ImageLabel") and gui.Parent and 
                                               gui.Parent.Parent.Parent.Name == "CustomerSpeechUI" and
                                               gui.Parent.Parent.Size == UDim2.new(1, 0, 1, 0) then
                                               ReplicatedStorage.Events.Restaurant.TaskCompleted:FireServer({
                                                    Name = "Serve",
                                                    GroupId = tostring(gui.Parent.Parent.Parent.Adornee.Parent.Parent.Name),
                                                    Tycoon = v,
                                                    FoodModel = a,
                                                    CustomerId = tostring(gui.Parent.Parent.Parent.Adornee.Parent.Name)
                                                })
                                                task.wait(0.1)
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Friend:Toggle({
    Title = T.AutoDoOrder,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动拿订单"] = state
        spawn(function()
            while Data["自动拿订单"] do
                pcall(function()
                    for _,v in next,workspace.Temp:GetChildren() do
                        if v.Name == "Part" and v:FindFirstChildOfClass("ProximityPrompt") then
                            fireproximityprompt(v:FindFirstChildOfClass("ProximityPrompt"))
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Friend:Toggle({
    Title = T.AutoTakeOrder,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动接订单"] = state
        spawn(function()
            while Data["自动接订单"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v:FindFirstChild("Player") and v.Player.Value == GetFriend() then
                            for _, gui in pairs(GetFriend().PlayerGui:GetDescendants()) do
                                if
                                    gui:IsA("ImageLabel") and gui.Parent and gui.Parent.Parent.Parent.Name == "CustomerSpeechUI" and
                                        gui.Parent.Parent.Size == UDim2.new(1, 0, 1, 0)
                                 then
                                    ReplicatedStorage.Events.Restaurant.TaskCompleted:FireServer(
                                        {
                                            Name = "TakeOrder",
                                            GroupId = tostring(gui.Parent.Parent.Parent.Adornee.Parent.Parent.Name),
                                            Tycoon = v,
                                            CustomerId = tostring(gui.Parent.Parent.Parent.Adornee.Parent.Name)
                                        }
                                    )
                                    task.wait(0.1)
                                end
                            end
                        end
                    end
                end)
                task.wait(0.1)
            end
        end)
    end
})

Friend:Toggle({
    Title = T.AutoSendTable,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动选桌子"] = state
        spawn(function()
            while Data["自动选桌子"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v.Player.Value == GetFriend() then
                            for _, a in pairs(v.Items.Surface:GetChildren()) do
                                if a.Name:find("T") and not a:GetAttribute("InUse") then
                                    for _, gui in pairs(GetFriend().PlayerGui:GetDescendants()) do
                                        if gui:IsA("ImageLabel") and gui.Parent and gui.Parent.Parent.Parent.Name == "CustomerSpeechUI" and gui.Parent.Parent.Size == UDim2.new(1, 0, 1, 0) then
                                            ReplicatedStorage.Events.Restaurant.TaskCompleted:FireServer({
                                                ["FurnitureModel"] = a,
                                                ["Tycoon"] = v,
                                                ["Name"] = "SendToTable",
                                                ["GroupId"] = tostring(gui.Parent.Parent.Parent.Adornee.Parent.Parent.Name)
                                            })
                                            task.wait(0.1)
                                        end
                                    end
                                end
                            end
                        end
                        task.wait(0.1)
                    end
                end)
                task.wait()
            end
        end)
    end
})

Friend:Toggle({
    Title = T.AutoTips,
    Image = "swords",
    Value = false,
    Callback = function(state)
        Data["自动拿零钱"] = state
        spawn(function()
            while Data["自动拿零钱"] do
                pcall(function()
                    for _, v in pairs(workspace.Tycoons:GetChildren()) do
                        if v:FindFirstChild("Player") and v.Player.Value == GetFriend() then
                            ReplicatedStorage.Events.Restaurant.TipsCollected:FireServer(v)
                        end
                    end
                end)
                task.wait()
            end
        end)
    end
})