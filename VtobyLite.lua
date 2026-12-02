--[[ Vtoby Lite: Start Path / Stop Path farm. Saved routes live in "VtobyData". ]]
pcall(function()
    local LEGACY_DIR, DATA_DIR = "ASTERTween", "VtobyData"
    if not (isfolder and makefolder and listfiles and readfile and writefile and isfile) then return end
    if not isfolder(LEGACY_DIR) then return end
    local function copyDir(src, dst)
        if not isfolder(dst) then makefolder(dst) end
        for _, path in ipairs(listfiles(src)) do
            local name = path:match("([^/\\]+)$")
            if name then
                if isfolder(path) then
                    copyDir(path, dst .. "/" .. name)
                elseif not isfile(dst .. "/" .. name) then
                    writefile(dst .. "/" .. name, readfile(path))
                end
            end
        end
    end
    copyDir(LEGACY_DIR, DATA_DIR)
end)

local Hub = (function()
    local Players = game:GetService("Players")
    local LocalPlayer = Players.LocalPlayer

    local Hub = { TabList = {}, OnClose = {} }

    local Theme = {
        bg       = Color3.fromRGB(17, 18, 22),
        surface  = Color3.fromRGB(26, 28, 34),
        surface2 = Color3.fromRGB(38, 41, 50),
        stroke   = Color3.fromRGB(52, 56, 68),
        text     = Color3.fromRGB(236, 238, 244),
        muted    = Color3.fromRGB(150, 156, 170),
        accent   = Color3.fromRGB(94, 140, 255),
        on       = Color3.fromRGB(46, 160, 100),
        off      = Color3.fromRGB(72, 76, 90),
        danger   = Color3.fromRGB(226, 85, 85),
    }
    Hub.Theme = Theme

    function Hub.Corner(object, radius)
        local c = object:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, radius)
        c.Parent = object
        return c
    end

    function Hub.Outline(object, color, thickness)
        local s = object:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
        s.Color = color or Theme.stroke
        s.Thickness = thickness or 1
        s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        s.Parent = object
        return s
    end

    local TAP_MAX_MOVE = 12
    local TAP_MAX_TIME = 0.7
    Hub.DRAG_THRESHOLD = 10

    function Hub.OnTap(object, callback)
        object.InputBegan:Connect(function(input)
            if input.UserInputType ~= Enum.UserInputType.Touch
                    and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
                return
            end
            local startPosition, startTime = input.Position, tick()
            local connection
            connection = input.Changed:Connect(function()
                if input.UserInputState ~= Enum.UserInputState.End then return end
                connection:Disconnect()
                local moved = (input.Position - startPosition).Magnitude
                if moved <= TAP_MAX_MOVE and tick() - startTime <= TAP_MAX_TIME then
                    callback()
                end
            end)
        end)
    end

    local function guiParent()
        local ok, ui = pcall(function() return gethui and gethui() end)
        if ok and ui then return ui end
        local ok2, core = pcall(function() return game:GetService("CoreGui") end)
        if ok2 and core then
            local probe = Instance.new("Folder")
            local okp = pcall(function() probe.Parent = core end)
            probe:Destroy()
            if okp then return core end
        end
        return LocalPlayer:WaitForChild("PlayerGui")
    end

    local parent = guiParent()
    local previous = parent:FindFirstChild("VtobyHubGui")
    if previous then previous:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "VtobyHubGui"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999
    gui.Parent = parent
    Hub.Gui = gui

    local main = Instance.new("Frame")
    main.Name = "Main"
    main.Size = UDim2.new()
    main.BackgroundTransparency = 1
    main.Visible = false
    main.Parent = gui
    Hub.Main = main

    function Hub:Close()
        for _, callback in ipairs(Hub.OnClose) do pcall(callback) end
        gui:Destroy()
    end

    function Hub.MakeSwitch(_, initial)
        local state = initial and true or false
        return {
            Set = function(value) state = value and true or false end,
            Get = function() return state end,
        }
    end

    function Hub:CreateTab(name)
        local Tab = { Options = {}, Registry = {}, Gui = gui, Name = name, Theme = Theme }
        Tab.Scroll = Instance.new("ScrollingFrame")

        local order = 0
        function Tab:NextOrder()
            order = order + 1
            return order
        end

        function Tab:AddLabel(text)
            local row = Instance.new("Frame")
            local label = Instance.new("TextLabel")
            label.Text = tostring(text)
            label.Parent = row
            return label
        end

        function Tab:AddToggle(toggleName, default)
            local state = default and true or false
            Tab.Registry[toggleName] = {
                SetValue = function(a, b)
                    local value = a
                    if type(a) == "table" then value = b end
                    state = value and true or false
                end,
                GetValue = function() return state end,
            }
            return Tab.Registry[toggleName]
        end

        function Tab:AddSlider(sliderName, min, _, default)
            local current = tonumber(default) or min
            local object = {}
            function object:GetValue() return current end
            Tab.Registry[sliderName] = object
            return object
        end

        function Tab:AddButton() end

        function Tab:AddInput(inputName, default)
            local current = default or ""
            local object = {}
            function object:GetValue() return current end
            Tab.Registry[inputName] = object
            return object
        end

        function Tab:AddDropdown(dropdownName, values, default, callback)
            local items, current = values or {}, default
            local object = {}
            function object:SetValues(newValues) items = newValues or {} end
            function object:SetValue(value)
                current = value
                if callback then
                    local ok, err = pcall(callback, value)
                    if not ok then warn("[Hub:" .. name .. "] " .. tostring(err)) end
                end
            end
            function object:GetValue() return current end
            Tab.Registry[dropdownName] = object
            return object
        end

        table.insert(Hub.TabList, Tab)
        return Tab
    end

    return Hub
end)()

local StatsActions = {}
local CoinPress = {
    status = "Starting", working = false, active = 0, found = 0,
    goldUsed = 0, made = 0, startTime = tick(),
}

task.spawn(function()
    local RunService = game:GetService("RunService")
    local TweenService = game:GetService("TweenService")
    local Theme = Hub.Theme
    local env = (getgenv and getgenv()) or _G
    local startTime = tick()

    local Palette = {
        gold  = Color3.fromRGB(255, 196, 61),
        fruit = Color3.fromRGB(96, 165, 250),
        good  = Color3.fromRGB(52, 211, 153),
        warn  = Color3.fromRGB(245, 180, 60),
        bad   = Color3.fromRGB(239, 90, 90),
        time  = Color3.fromRGB(167, 139, 250),
    }

    local old = Hub.Gui.Parent:FindFirstChild("VtobyStatsGui")
    if old then old:Destroy() end

    local sg = Instance.new("ScreenGui")
    sg.Name = "VtobyStatsGui"
    sg.ResetOnSpawn = false
    sg.IgnoreGuiInset = true
    sg.DisplayOrder = 998
    sg.Parent = Hub.Gui.Parent

    local function newLabel(parent, text, size, font, color, alignment)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Text = text
        l.TextSize = size
        l.Font = font
        l.TextColor3 = color
        l.TextXAlignment = alignment or Enum.TextXAlignment.Left
        l.TextTruncate = Enum.TextTruncate.AtEnd
        l.Parent = parent
        return l
    end

    local function newFrame(parent, height, order, color)
        local f = Instance.new("Frame")
        f.Size = UDim2.new(1, 0, 0, height)
        f.BackgroundTransparency = color and 0 or 1
        if color then f.BackgroundColor3 = color end
        f.BorderSizePixel = 0
        f.LayoutOrder = order
        f.Parent = parent
        return f
    end

    local lastColor = setmetatable({}, { __mode = "k" })
    local function tint(object, property, color)
        local key = tostring(property)
        lastColor[object] = lastColor[object] or {}
        if lastColor[object][key] == color then return end
        lastColor[object][key] = color
        TweenService:Create(object, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { [property] = color }):Play()
    end

    local frame = Instance.new("Frame")
    frame.Name = "Stats"
    frame.Size = UDim2.fromOffset(256, 0)
    frame.AutomaticSize = Enum.AutomaticSize.Y
    frame.Position = UDim2.fromOffset(80, 56)
    frame.BackgroundColor3 = Theme.bg
    frame.BackgroundTransparency = 0.03
    frame.BorderSizePixel = 0
    frame.Active = true
    frame.Parent = sg
    Hub.Corner(frame, 12)
    Hub.Outline(frame, Theme.stroke, 1)

    local gradient = Instance.new("UIGradient", frame)
    gradient.Rotation = 90
    gradient.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(205, 208, 220))

    local padding = Instance.new("UIPadding", frame)
    padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
    padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
    local layout = Instance.new("UIListLayout", frame)
    layout.Padding = UDim.new(0, 6)
    layout.SortOrder = Enum.SortOrder.LayoutOrder

    local header = newFrame(frame, 28, 1)

    local logo = Instance.new("Frame", header)
    logo.Size = UDim2.fromOffset(24, 24)
    logo.Position = UDim2.new(0, 0, 0.5, -12)
    logo.BackgroundColor3 = Theme.accent
    logo.BorderSizePixel = 0
    Hub.Corner(logo, 7)
    local logoGradient = Instance.new("UIGradient", logo)
    logoGradient.Rotation = 45
    logoGradient.Color = ColorSequence.new(Color3.fromRGB(130, 170, 255), Color3.fromRGB(80, 110, 235))
    local logoText = newLabel(logo, "V", 14, Enum.Font.GothamBlack, Color3.new(1, 1, 1), Enum.TextXAlignment.Center)
    logoText.Size = UDim2.fromScale(1, 1)

    local title = newLabel(header, "Vtoby", 14, Enum.Font.GothamBold, Theme.text)
    title.Position = UDim2.fromOffset(32, 2)
    title.Size = UDim2.new(0, 90, 0, 14)
    local subtitle = newLabel(header, "GOLD FARM", 9, Enum.Font.GothamMedium, Theme.muted)
    subtitle.Position = UDim2.fromOffset(32, 16)
    subtitle.Size = UDim2.new(0, 90, 0, 10)

    local pill = Instance.new("Frame", header)
    pill.Size = UDim2.fromOffset(78, 20)
    pill.Position = UDim2.new(1, -110, 0.5, -10)
    pill.BackgroundColor3 = Theme.surface
    pill.BorderSizePixel = 0
    Hub.Corner(pill, 10)
    local pillStroke = Hub.Outline(pill, Theme.stroke, 1)
    local pillDot = Instance.new("Frame", pill)
    pillDot.Size = UDim2.fromOffset(7, 7)
    pillDot.Position = UDim2.new(0, 8, 0.5, -3)
    pillDot.BackgroundColor3 = Theme.off
    pillDot.BorderSizePixel = 0
    Hub.Corner(pillDot, 4)
    local pillText = newLabel(pill, "IDLE", 10, Enum.Font.GothamBold, Theme.muted, Enum.TextXAlignment.Left)
    pillText.Position = UDim2.fromOffset(20, 0)
    pillText.Size = UDim2.new(1, -24, 1, 0)

    local closeButton = Instance.new("TextButton", header)
    closeButton.Size = UDim2.fromOffset(28, 24)
    closeButton.Position = UDim2.new(1, -28, 0.5, -12)
    closeButton.BackgroundColor3 = Theme.danger
    closeButton.BackgroundTransparency = 1
    closeButton.BorderSizePixel = 0
    closeButton.AutoButtonColor = false
    closeButton.Text = "×"
    closeButton.TextColor3 = Theme.muted
    closeButton.Font = Enum.Font.GothamBold
    closeButton.TextSize = 18
    Hub.Corner(closeButton, 7)
    local closeArmed = false
    Hub.OnTap(closeButton, function()
        if closeArmed then Hub:Close() return end
        closeArmed = true
        closeButton.Text = "?"
        closeButton.BackgroundTransparency = 0
        closeButton.TextColor3 = Theme.text
        task.delay(2.5, function()
            if not closeArmed or not closeButton.Parent then return end
            closeArmed = false
            closeButton.Text = "×"
            closeButton.BackgroundTransparency = 1
            closeButton.TextColor3 = Theme.muted
        end)
    end)

    local divider = newFrame(frame, 1, 2, Theme.stroke)

    local tiles = newFrame(frame, 64, 3)
    local tileGrid = Instance.new("UIGridLayout", tiles)
    tileGrid.CellSize = UDim2.new(0.5, -3, 0, 29)
    tileGrid.CellPadding = UDim2.fromOffset(6, 6)
    tileGrid.SortOrder = Enum.SortOrder.LayoutOrder

    local function tile(caption, accent, order)
        local t = Instance.new("Frame", tiles)
        t.BackgroundColor3 = Theme.surface
        t.BorderSizePixel = 0
        t.LayoutOrder = order
        t.ClipsDescendants = true
        Hub.Corner(t, 8)
        local edge = Instance.new("Frame", t)
        edge.Size = UDim2.new(0, 3, 1, 0)
        edge.BackgroundColor3 = accent
        edge.BorderSizePixel = 0
        local cap = newLabel(t, caption, 9, Enum.Font.GothamMedium, Theme.muted)
        cap.Position = UDim2.fromOffset(10, 3)
        cap.Size = UDim2.new(1, -14, 0, 10)
        local value = newLabel(t, "-", 14, Enum.Font.GothamBold, Theme.text)
        value.Position = UDim2.fromOffset(10, 13)
        value.Size = UDim2.new(1, -14, 0, 15)
        return value, edge
    end
    local fpsValue, fpsEdge = tile("FPS", Palette.good, 1)
    local timeValue = tile("SESSION", Palette.time, 2)
    local goldValue = tile("GOLD", Palette.gold, 3)
    local fruitValue = tile("BLUEFRUIT", Palette.fruit, 4)

    local info = newFrame(frame, 116, 4, Theme.surface)
    Hub.Corner(info, 8)
    local function infoRow(caption, y)
        local cap = newLabel(info, caption, 10, Enum.Font.GothamMedium, Theme.muted)
        cap.Position = UDim2.fromOffset(10, y)
        cap.Size = UDim2.new(0.28, 0, 0, 14)
        local value = newLabel(info, "-", 11, Enum.Font.GothamSemibold, Theme.text, Enum.TextXAlignment.Right)
        value.Position = UDim2.new(0.28, 0, 0, y)
        value.Size = UDim2.new(0.72, -10, 0, 14)
        return value
    end
    local routeValue = infoRow("Route", 5)
    local chestValue = infoRow("Chest", 21)
    local rateValue = infoRow("Gold gain", 37)
    local pressValue = infoRow("Coin Press", 53)
    local goldUsedValue = infoRow("Gold used", 69)
    local coinsValue = infoRow("Coins made", 85)

    local track = Instance.new("Frame", info)
    track.Size = UDim2.new(1, -20, 0, 4)
    track.Position = UDim2.new(0, 10, 1, -10)
    track.BackgroundColor3 = Theme.surface2
    track.BorderSizePixel = 0
    Hub.Corner(track, 2)
    local fill = Instance.new("Frame", track)
    fill.Size = UDim2.fromScale(0, 1)
    fill.BackgroundColor3 = Theme.accent
    fill.BorderSizePixel = 0
    Hub.Corner(fill, 2)

    local modulesHeader = Instance.new("TextButton")
    modulesHeader.Size = UDim2.new(1, 0, 0, 16)
    modulesHeader.BackgroundTransparency = 1
    modulesHeader.Text = ""
    modulesHeader.LayoutOrder = 5
    modulesHeader.Parent = frame
    local modulesTitle = newLabel(modulesHeader, "MODULES", 9, Enum.Font.GothamBold, Theme.muted)
    modulesTitle.Position = UDim2.fromOffset(2, 0)
    modulesTitle.Size = UDim2.new(0.5, 0, 1, 0)
    local modulesCount = newLabel(modulesHeader, "0/12", 9, Enum.Font.GothamMedium, Theme.muted, Enum.TextXAlignment.Right)
    modulesCount.Position = UDim2.new(0.5, 0, 0, 0)
    modulesCount.Size = UDim2.new(0.5, -18, 1, 0)
    local chevron = newLabel(modulesHeader, "›", 16, Enum.Font.GothamBold, Theme.muted, Enum.TextXAlignment.Center)
    chevron.Position = UDim2.new(1, -14, 0, 0)
    chevron.Size = UDim2.fromOffset(14, 16)

    local chips = newFrame(frame, 88, 6)
    local chipGrid = Instance.new("UIGridLayout", chips)
    chipGrid.CellSize = UDim2.new(1 / 3, -4, 0, 16)
    chipGrid.CellPadding = UDim2.fromOffset(6, 2)
    chipGrid.SortOrder = Enum.SortOrder.LayoutOrder

    local function farmFlag(key)
        local f2 = env.V_F2
        return (f2 and f2.flags and f2.flags[key]) and true or false
    end
    local function booFlag(key)
        local boo = env.BooLite
        return (boo and boo.flags and boo.flags[key]) and true or false
    end
    local function action(name)
        local fn = StatsActions[name]
        if not fn then return false end
        local ok, value = pcall(fn)
        return (ok and value) and true or false
    end

    local modules = {
        { "Route",      function() return (Settings and Settings.GoldCircuitEnabled) and true or false end },
        { "Chest TP",   function() return farmFlag("tp") end },
        { "Chest Pick", function() return farmFlag("chestPick") end },
        { "Delete",     function() return farmFlag("delete") end },
        { "Waste",      function() return farmFlag("waste") end },
        { "Anti-AFK",   function() return farmFlag("antiAfk") end },
        { "Noclip",     function() return action("isNoclip") end },
        { "Equip",      function() return action("isEquip") end },
        { "Mine Aura",  function() return booFlag("resourceaura") end },
        { "Auto Eat",   function() return booFlag("autoeat") end },
        { "Autofarm",   function() return booFlag("autofarm") end },
        { "Campfire",   function() return booFlag("autocampfire") end },
        { "Coin Press", function() return CoinPress.working end },
    }
    for index, module in ipairs(modules) do
        local chip = Instance.new("Frame", chips)
        chip.BackgroundTransparency = 1
        chip.LayoutOrder = index
        local dot = Instance.new("Frame", chip)
        dot.Size = UDim2.fromOffset(6, 6)
        dot.Position = UDim2.new(0, 2, 0.5, -3)
        dot.BackgroundColor3 = Theme.off
        dot.BorderSizePixel = 0
        Hub.Corner(dot, 3)
        local text = newLabel(chip, module[1], 10, Enum.Font.GothamMedium, Theme.muted)
        text.Position = UDim2.fromOffset(13, 0)
        text.Size = UDim2.new(1, -13, 1, 0)
        module.dot, module.text = dot, text
    end

    local modulesOpen = false
    local function paintModules()
        chips.Visible = modulesOpen
        chevron.Rotation = modulesOpen and 90 or 0
    end
    paintModules()
    Hub.OnTap(modulesHeader, function()
        modulesOpen = not modulesOpen
        paintModules()
    end)

    local actions = newFrame(frame, 34, 7)
    local function actionButton(text, xScale, xOffset, color, callback)
        local button = Instance.new("TextButton", actions)
        button.Size = UDim2.new(0.5, -3, 1, 0)
        button.Position = UDim2.new(xScale, xOffset, 0, 0)
        button.BackgroundColor3 = color
        button.BorderSizePixel = 0
        button.AutoButtonColor = false
        button.Text = text
        button.TextColor3 = Theme.text
        button.Font = Enum.Font.GothamSemibold
        button.TextSize = 13
        Hub.Corner(button, 9)
        Hub.Outline(button, Theme.stroke, 1)
        Hub.OnTap(button, function() pcall(callback) end)

        button.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
                button.TextTransparency = 0.35
                input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then button.TextTransparency = 0 end
                end)
            end
        end)
        return button
    end
    local startButton = actionButton("Start Path", 0, 0, Theme.accent, function()
        if StatsActions.toggleRoute then StatsActions.toggleRoute() end
    end)
    actionButton("Select Chest", 0.5, 3, Theme.surface2, function()
        if StatsActions.selectChest then StatsActions.selectChest() end
    end)

    local frames, fps = 0, 0
    local fpsConn = RunService.RenderStepped:Connect(function() frames = frames + 1 end)

    local alive = true
    table.insert(Hub.OnClose, function()
        alive = false
        if fpsConn then fpsConn:Disconnect() end
        sg:Destroy()
    end)

    local function qty(name)
        local b = getgenv and getgenv().BooLite
        if not b or not b.getQuantity then return nil end
        local ok, v = pcall(b.getQuantity, name)
        if ok and v ~= nil then return tonumber(v) end
        return nil
    end
    local function short(n)
        if not n then return "-" end
        if n >= 1e6 then return string.format("%.1fM", n / 1e6) end
        if n >= 1e4 then return string.format("%.1fK", n / 1e3) end
        return tostring(math.floor(n))
    end

    local wasRunning, goldBase, goldStart, goldEnd = false, nil, 0, 0

    local lastT = tick()
    while alive do
        task.wait(0.5)
        local now = tick()
        fps = math.floor(frames / math.max(now - lastT, 0.001) + 0.5)
        frames, lastT = 0, now

        local running = (Settings and Settings.GoldCircuitEnabled) and true or false
        local gold, fruit = qty("Gold"), qty("Bluefruit")

        if running and not wasRunning then goldBase, goldStart = gold, now end
        if not running and wasRunning then goldEnd = now end
        wasRunning = running

        local elapsed = math.floor(now - startTime)
        fpsValue.Text = tostring(fps)
        tint(fpsEdge, "BackgroundColor3", fps >= 45 and Palette.good or (fps >= 25 and Palette.warn or Palette.bad))
        timeValue.Text = string.format("%02d:%02d:%02d", math.floor(elapsed / 3600), math.floor(elapsed / 60) % 60, elapsed % 60)
        goldValue.Text = short(gold)
        fruitValue.Text = short(fruit)

        local total = (Settings and Settings.recordedPositions) and #Settings.recordedPositions or 0
        local current = math.clamp(tonumber(currentWaypoint) or 0, 0, math.max(total, 1))
        routeValue.Text = running and string.format("Waypoint %d / %d", current, total) or string.format("Stopped  ·  %d waypoints", total)
        TweenService:Create(fill, TweenInfo.new(0.4, Enum.EasingStyle.Quad), {
            Size = UDim2.fromScale(running and total > 0 and current / total or 0, 1),
        }):Play()

        local f2 = env.V_F2
        local chest = f2 and f2.chestName and f2.chestName() or nil
        chestValue.Text = chest or "none selected"

        if goldBase and gold then
            local gained = gold - goldBase
            local hours = math.max(((running and now or goldEnd) - goldStart) / 3600, 1 / 3600)
            rateValue.Text = string.format("%+d  ·  %s/h", gained, short(math.floor(gained / hours)))
        else
            rateValue.Text = "-"
        end

        pressValue.Text = CoinPress.status .. (CoinPress.active > 0 and string.format("  ·  %d presses", CoinPress.active) or "")
        goldUsedValue.Text = short(math.floor(CoinPress.goldUsed))
        local coinHours = math.max((now - CoinPress.startTime) / 3600, 1 / 3600)
        coinsValue.Text = string.format("%+d  ·  %s/h", math.floor(CoinPress.made), short(math.floor(CoinPress.made / coinHours)))

        pillText.Text = running and "RUNNING" or "IDLE"
        tint(pillText, "TextColor3", running and Palette.good or Theme.muted)
        tint(pillDot, "BackgroundColor3", running and Palette.good or Theme.off)
        tint(pillStroke, "Color", running and Palette.good or Theme.stroke)
        startButton.Text = running and "Stop Path" or "Start Path"
        tint(startButton, "BackgroundColor3", running and Theme.danger or Theme.accent)

        local active = 0
        for _, module in ipairs(modules) do
            local isOn = module[2]()
            if isOn then active = active + 1 end
            tint(module.dot, "BackgroundColor3", isOn and Palette.good or Theme.off)
            tint(module.text, "TextColor3", isOn and Theme.text or Theme.muted)
        end
        modulesCount.Text = string.format("%d/%d active", active, #modules)
    end
end)

local TabWaypoints = Hub:CreateTab("Waypoints")
local TabBoo = Hub:CreateTab("Boo Lite")
local TabFarm = Hub:CreateTab("Farm2")
local TabEquip = Hub:CreateTab("AutoEquip")
local TabRoute = Hub:CreateTab("Route")
local TabPlayer = Hub:CreateTab("Player")
local HomeSync = function() end

local Disc = (function()
    local RS = game:GetService("ReplicatedStorage")
    local D = { cache = {}, where = {}, lastScan = 0 }

    local function modules()
        local list, seen = {}, {}
        local function add(m)
            if typeof(m) == "Instance" and m:IsA("ModuleScript") and not seen[m] then
                seen[m] = true
                list[#list + 1] = m
            end
        end
        if getloadedmodules then
            pcall(function() for _, m in ipairs(getloadedmodules()) do add(m) end end)
        end
        for _, d in ipairs(RS:GetDescendants()) do add(d) end
        return list
    end
    D.modules = modules

    local sigs = {
        Packets = function(t)
            return type(t) == "table" and type(t.EquipTool) == "table" and type(t.EquipTool.send) == "function"
        end,
        GameUtil = function(t)
            return type(t) == "table" and type(t.Data) == "table"
                and (type(t.canCraftItem) == "function" or t.Data.toolbar ~= nil or t.Data.inventory ~= nil)
        end,
        ItemIDS = function(t)
            return type(t) == "table" and (type(t.Gold) == "number" or type(t.Wood) == "number")
        end,
        ItemData = function(t)
            return type(t) == "table" and (type(t["God Pick"]) == "table" or type(t.Wood) == "table" or type(t.Gold) == "table")
        end,
        Clock = function(t)
            return type(t) == "table" and type(t.getServerTime) == "function"
        end,
    }

    function D.scan(force)
        if not force and tick() - D.lastScan < 2 then return end
        D.lastScan = tick()
        for _, mod in ipairs(modules()) do
            local pending = false
            for k in pairs(sigs) do if not D.cache[k] then pending = true break end end
            if not pending then break end
            local ok, t = pcall(require, mod)
            if ok and type(t) == "table" then
                for k, sig in pairs(sigs) do
                    if not D.cache[k] then
                        local okS, res = pcall(sig, t)
                        if okS and res then
                            D.cache[k] = t
                            D.where[k] = mod:GetFullName()
                        end
                    end
                end
            end
        end
    end

    function D.get(kind, force)
        if D.cache[kind] then return D.cache[kind] end
        D.scan(force)
        return D.cache[kind]
    end

    local function ci(parent, name)
        if not parent then return nil end
        local c = parent:FindFirstChild(name)
        if c then return c end
        local low = name:lower()
        for _, k in ipairs(parent:GetChildren()) do
            if k.Name:lower() == low then return k end
        end
    end
    D.ci = ci

    function D.byName(name, hint)
        if hint then
            local cur = RS
            for seg in hint:gmatch("[^%.]+") do cur = ci(cur, seg) end
            if cur and cur:IsA("ModuleScript") then return cur end
        end
        local low = name:lower()
        for _, m in ipairs(modules()) do
            if m.Name:lower() == low then return m end
        end
    end
    function D.req(name, hint)
        local inst = D.byName(name, hint)
        if not inst then error("module not found: '" .. name .. "'") end
        local ok, v = pcall(require, inst)
        if not ok then error("require failed for '" .. name .. "': " .. tostring(v)) end
        return v
    end

    D.spyLog = {}
    local function ser(v, depth)
        depth = depth or 0
        local t = typeof(v)
        if t == "table" then
            if depth >= 5 then return "{..}" end
            local parts, n = {}, 0
            for k, x in pairs(v) do
                n = n + 1
                if n > 8 then parts[#parts + 1] = ".." break end
                parts[#parts + 1] = tostring(k) .. "=" .. ser(x, depth + 1)
            end
            return "{" .. table.concat(parts, ",") .. "}"
        elseif t == "string" then
            return '"' .. v .. '"'
        elseif t == "number" or t == "boolean" or t == "nil" then
            return tostring(v)
        elseif t == "Vector3" or t == "CFrame" then
            local str = tostring(v)
            return t .. "(" .. (#str > 24 and str:sub(1, 24) or str) .. ")"
        end
        return t
    end
    local WATCH = { EquipTool = true, SwingTool = true, Pickup = true, UseBagItem = true }
    function D.installSpy()
        if D.spied then return end
        local P = D.cache.Packets
        if not P then return end
        D.spied = true
        for name, pk in pairs(P) do
            if type(name) == "string" and type(pk) == "table" and type(pk.send) == "function" then
                local orig = pk.send
                pcall(function()
                    pk.send = function(...)
                        local isOurs = D.ours and true or false
                        local entry
                        if WATCH[name] or D.capturing then
                            entry = { ours = isOurs, args = ser({ ... }) }
                            if WATCH[name] then
                                local lst = D.spyLog[name] or {}
                                D.spyLog[name] = lst
                                table.insert(lst, entry)
                                while #lst > 6 do table.remove(lst, 1) end
                            end
                            if D.capturing and not isOurs then
                                local c = D.capturing[name]
                                if not c then c = { count = 0, first = entry.args } D.capturing[name] = c end
                                c.count = c.count + 1
                            end
                        end
                        local ok, err = pcall(orig, ...)
                        if not ok then
                            if entry then entry.err = tostring(err) end
                            error(err, 0)
                        end
                    end
                end)
            end
        end
    end

    function D.capture(sec)
        D.installSpy()
        if not D.spied then return "Packets not found yet" end
        D.capturing = {}
        task.wait(sec or 6)
        local c = D.capturing or {}
        D.capturing = nil
        local names = {}
        for n in pairs(c) do names[#names + 1] = n end
        table.sort(names, function(x, y) return c[x].count > c[y].count end)
        local out = {}
        for i = 1, math.min(#names, 10) do
            local n = names[i]
            local f = c[n].first
            if #f > 320 then f = f:sub(1, 320) .. ".." end
            out[#out + 1] = n .. " x" .. c[n].count .. " | " .. f
        end
        if #out == 0 then return "No game packets captured during that window" end
        local text = table.concat(out, "\n")
        pcall(function() if setclipboard then setclipboard(text) end end)
        return text
    end
    function D.spyReport()
        local out = {}
        for _, name in ipairs({ "EquipTool", "SwingTool", "Pickup", "UseBagItem" }) do
            local lst = D.spyLog[name]
            local game_, ours
            if lst then
                for i = #lst, 1, -1 do
                    if lst[i].ours then
                        ours = ours or (lst[i].args .. (lst[i].err and (" ERROR: " .. lst[i].err) or ""))
                    else
                        game_ = game_ or lst[i].args
                    end
                end
            end
            local function cut(x) x = x or "-" return #x > 420 and x:sub(1, 420) .. ".." or x end
            out[#out + 1] = name .. " | game: " .. cut(game_) .. " | ours: " .. cut(ours)
        end
        return table.concat(out, "\n")
    end

    function D.dump()
        local out = {}
        local function kids(inst, label)
            if not inst then out[#out + 1] = label .. ": MISSING" return end
            local t = {}
            for _, c in ipairs(inst:GetChildren()) do t[#t + 1] = c.Name .. "(" .. c.ClassName:sub(1, 3) .. ")" end
            table.sort(t)
            local text = table.concat(t, ", ")
            if #text > 700 then text = text:sub(1, 700) .. "..." end
            out[#out + 1] = label .. " [" .. #t .. "]: " .. text
        end
        local plr = game:GetService("Players").LocalPlayer
        kids(workspace, "Workspace")
        kids(plr and plr:FindFirstChild("PlayerGui"), "PlayerGui")
        kids(plr and plr:FindFirstChild("PlayerGui") and plr.PlayerGui:FindFirstChild("MainGui"), "MainGui")
        D.scan(true)
        for _, k in ipairs({ "Packets", "GameUtil", "ItemIDS", "ItemData", "Clock" }) do
            out[#out + 1] = k .. ": " .. (D.cache[k] and (D.where[k] or "?") or "NOT FOUND")
        end
        local gu = D.cache.GameUtil
        if gu and type(gu.Data) == "table" then
            local function slots(tb, label)
                if type(tb) ~= "table" then out[#out + 1] = label .. ": " .. tostring(tb) return end
                local names = {}
                for i = 1, 12 do
                    local e = tb[i]
                    if e ~= nil then
                        names[#names + 1] = i .. "=" .. (type(e) == "table" and tostring(e.name or ("{" .. (function()
                        local ks = {} for k in pairs(e) do ks[#ks + 1] = tostring(k) end table.sort(ks) return table.concat(ks, "/") end)() .. "}")) or tostring(e))
                    end
                end
                out[#out + 1] = label .. ": " .. (#names > 0 and table.concat(names, ", ") or "(empty)")
            end
            slots(gu.Data.toolbar, "toolbar")
            slots(gu.Data.inventory, "inventory")
            out[#out + 1] = "equipped=" .. tostring(gu.Data.equipped)
        end
        out[#out + 1] = "--- packets (game vs ours) ---"
        out[#out + 1] = D.spyReport()
        local text = table.concat(out, "\n")
        pcall(function() if setclipboard then setclipboard(text) end end)
        return text
    end
    return D
end)()

do
    local RunService = game:GetService("RunService")
    local Players = game:GetService("Players")
    local plr = Players.LocalPlayer

    local CFG = { onlyMine = false, maxDistance = 0, rate = 40, maxPresses = 10, needGold = true }
    local MAX_BURST_PER_FRAME = 8
    local PROBE_RATE = 2
    local FALLBACK_GOLD_ID = 597

    local running, conns = true, {}
    local function connect(signal, callback)
        local connection = signal:Connect(callback)
        conns[#conns + 1] = connection
        return connection
    end
    table.insert(Hub.OnClose, function()
        running = false
        for _, connection in ipairs(conns) do pcall(function() connection:Disconnect() end) end
        conns = {}
    end)

    local packets, goldId = nil, FALLBACK_GOLD_ID
    local checkedAt = 0
    local function ensureModules()
        if packets or tick() - checkedAt < 1 then return end
        checkedAt = tick()
        local found = Disc.get("Packets")
        if found and type(found.InteractStructure) == "table" and type(found.InteractStructure.send) == "function" then
            packets = found
            local ids = Disc.get("ItemIDS")
            if ids and type(ids.Gold) == "number" then goldId = ids.Gold end
        end
    end

    local function goldInBag()
        local util = Disc.get("GameUtil")
        local inventory = util and util.Data and util.Data.inventory
        if type(inventory) ~= "table" then return nil end
        local total = 0
        for _, item in pairs(inventory) do
            if type(item) == "table" and (item.itemID == goldId or item.name == "Gold") then
                total = total + (tonumber(item.quantity) or 0)
            end
        end
        return total
    end

    local known = {}
    local presses, totalFound = {}, 0

    local function isCoinPress(instance)
        return instance:IsA("Model") and instance.Name:lower():find("coin press", 1, true) ~= nil
    end

    local function isMine(model)
        for key, value in pairs(model:GetAttributes()) do
            if tostring(key):lower():find("owner") then return tostring(value) == tostring(plr.UserId) end
        end
        return true
    end

    task.spawn(function()
        local folder = workspace:WaitForChild("Deployables", 30)
        if not folder or not running then return end
        for _, descendant in ipairs(folder:GetDescendants()) do
            if isCoinPress(descendant) then known[descendant] = true end
        end
        connect(folder.DescendantAdded, function(descendant)
            if isCoinPress(descendant) then known[descendant] = true end
        end)
        connect(folder.DescendantRemoving, function(descendant) known[descendant] = nil end)
    end)

    local function refreshPresses()
        local list, found = {}, 0
        local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        for model in pairs(known) do
            local entityId = model.Parent and model:GetAttribute("EntityID")
            if entityId and (not CFG.onlyMine or isMine(model)) then
                found = found + 1
                local inRange = true
                if CFG.maxDistance > 0 then
                    inRange = root and (model:GetPivot().Position - root.Position).Magnitude <= CFG.maxDistance
                end
                if inRange then list[#list + 1] = { model = model, entityId = entityId } end
            end
        end
        table.sort(list, function(x, y) return x.entityId < y.entityId end)
        presses, totalFound = list, found
        CoinPress.found = found
        CoinPress.active = math.min(#list, CFG.maxPresses)
    end

    task.spawn(function()
        while running do
            pcall(refreshPresses)
            task.wait(1)
        end
    end)

    local accumulator, goldCache, goldCheckedAt = 0, nil, 0

    connect(RunService.Heartbeat, function(dt)
        ensureModules()
        CoinPress.working = false
        if not packets then CoinPress.status = "Waiting for modules" return end
        if #presses == 0 then
            accumulator = 0
            CoinPress.status = totalFound == 0 and "No Coin Press found" or "No press in range"
            return
        end

        if tick() - goldCheckedAt > 0.25 then
            goldCache, goldCheckedAt = goldInBag(), tick()
        end

        local rate = CFG.rate
        if CFG.needGold and goldCache ~= nil and goldCache <= 0 then
            rate = PROBE_RATE
            CoinPress.status = "Out of Gold"
        else
            CoinPress.status = "Pressing"
            CoinPress.working = true
        end

        accumulator = math.min(accumulator + dt * rate, MAX_BURST_PER_FRAME)
        local count = math.floor(accumulator)
        if count < 1 then return end
        accumulator = accumulator - count

        for index = 1, math.min(#presses, CFG.maxPresses) do
            local press = presses[index]
            if press.model.Parent then
                for _ = 1, count do
                    pcall(packets.InteractStructure.send, { entityID = press.entityId, itemID = goldId })
                end
            end
        end
    end)

    local COINS_PER_GOLD = 5

    task.spawn(function()
        local last
        while running do
            local gold = goldInBag()
            if gold then
                if last and gold < last and CoinPress.working then
                    CoinPress.goldUsed = CoinPress.goldUsed + (last - gold)
                    CoinPress.made = CoinPress.goldUsed * COINS_PER_GOLD
                end
                last = gold
            end
            task.wait(0.1)
        end
    end)
end

local function loadWaypoints()
    WaypointUI = TabWaypoints

    local Players = game:GetService("Players")
    local UserInputService = game:GetService("UserInputService")
    TweenService = game:GetService("TweenService")
    local plr = Players.LocalPlayer
    runs = game:GetService("RunService")
    httpservice = game:GetService("HttpService")

    if type(isRuntimeSessionActive) ~= "function" then
        function getVEnv()
            if type(getgenv) == "function" then
                local ok, env = pcall(getgenv)
                if ok and type(env) == "table" then
                    return env
                end
            end
            error("[Vtoby] getgenv() is required")
        end

        __V_RUNTIME = getVEnv().__V_RUNTIME
        if type(__V_RUNTIME) ~= "table" then
            __V_RUNTIME = { connections = {} }
            getVEnv().__V_RUNTIME = __V_RUNTIME
        elseif type(__V_RUNTIME.connections) ~= "table" then
            __V_RUNTIME.connections = {}
        end

        __V_RUNTIME.sessionId = (__V_RUNTIME.sessionId or 0) + 1
        CURRENT_SESSION = __V_RUNTIME.sessionId
        __V_RUNTIME.waypointDropdownLoopStarted = false

        function isRuntimeSessionActive(session)
            local rt = getVEnv().__V_RUNTIME
            if type(rt) ~= "table" then return false end
            return session == rt.sessionId
        end

        function trackConnection(key, conn)
            local rt = getVEnv().__V_RUNTIME
            if type(rt) ~= "table" then
                return conn
            end
            if type(rt.connections) ~= "table" then
                rt.connections = {}
            end
            local old = rt.connections[key]
            if old and old.Disconnect then
                pcall(function() old:Disconnect() end)
            end
            rt.connections[key] = conn
            return conn
        end

        function getWorkspaceResources()
            local f = workspace:FindFirstChild("Resources")
            if f then return f end
            return nil
        end
        function getWorkspaceDeployables()
            local f = workspace:FindFirstChild("Deployables")
            if f then return f end
            return nil
        end

        originalCollision = originalCollision or {}
        function captureCollisionState()
            originalCollision = {}
            if plr.Character then
                for _, part in pairs(plr.Character:GetDescendants()) do
                    if part:IsA("BasePart") then
                        originalCollision[part] = part.CanCollide
                    end
                end
            end
        end
        if plr.Character then captureCollisionState() end
        plr.CharacterAdded:Connect(function() task.wait(1) captureCollisionState() end)

        Settings = Settings or {}
        Settings.GoldCircuitEnabled = Settings.GoldCircuitEnabled or false
        Settings.recordedPositions = Settings.recordedPositions or {}
        Settings.recordingPath = Settings.recordingPath or false
        Settings.recordInterval = Settings.recordInterval or 1.0
        Settings.GoldNoclip = Settings.GoldNoclip or false
        Settings.GoldVisual = Settings.GoldVisual or false
        Settings.GoldSpeed = Settings.GoldSpeed or 32
        if Settings.GoldDelay == nil then Settings.GoldDelay = 0 end
        if Settings.GoldWaitUntilMined == nil then Settings.GoldWaitUntilMined = true end
        Settings.GoldMaxWait = Settings.GoldMaxWait or 20
        Settings.WaterTweenEnabled = Settings.WaterTweenEnabled or false
    end

    Settings = Settings or {}
    Settings.GoldDetectRange = tonumber(Settings.GoldDetectRange) or 14
    if Settings.GoldWaitUntilMined == nil then Settings.GoldWaitUntilMined = true end
    Settings.GoldMaxWait = tonumber(Settings.GoldMaxWait) or 20
    Settings.InsertAt = tonumber(Settings.InsertAt) or 0

    function vAddPoint(x, y, z)
        local t = Settings.recordedPositions
        if not t then t = {} Settings.recordedPositions = t end
        local p = { X = x, Y = y, Z = z }
        local at = math.floor(tonumber(Settings.InsertAt) or 0)
        local idx
        if at >= 1 and at <= #t then
            table.insert(t, at, p)
            idx = at
            Settings.InsertAt = at + 1
            if currentWaypoint and currentWaypoint >= at then currentWaypoint = currentWaypoint + 1 end
        else
            table.insert(t, p)
            idx = #t
            if at > #t then Settings.InsertAt = 0 end
        end
        if vInsertRepaint then pcall(vInsertRepaint) end
        return idx
    end

    function vRefPoint()
        local t = Settings.recordedPositions
        if not t then return nil end
        local at = math.floor(tonumber(Settings.InsertAt) or 0)
        if at >= 1 and at <= #t then return t[at - 1] end
        return t[#t]
    end

    function getGoldPathList()
        local list = {"None"}
        local folder = "VtobyData"
        if not isfolder(folder) then makefolder(folder) end
        for _, file in ipairs(listfiles(folder)) do
            if file:find(".json") then

                table.insert(list, file:match("([^/\\]+)%.json$"))
            end
        end
        return list
    end

    function saveCurrentPath(name)
        if #Settings.recordedPositions == 0 then return false end
        local folder = "VtobyData"
        if not isfolder(folder) then makefolder(folder) end
        writefile(folder .. "/" .. name .. ".json", httpservice:JSONEncode({positions=Settings.recordedPositions}))
        return true
    end

    function vNormalizePositions(data)
        local list = data
        if type(data) == "table" and type(data.positions) == "table" then list = data.positions end
        if type(list) ~= "table" then return nil end
        local clean = {}
        for _, p in ipairs(list) do
            if type(p) == "table" then
                local x = tonumber(p.X or p.x or p[1])
                local y = tonumber(p.Y or p.y or p[2])
                local z = tonumber(p.Z or p.z or p[3])
                if x and y and z then
                    local e = { X = x, Y = y, Z = z }
                    local wt = tonumber(p.waitTime)
                    if wt then e.waitTime = wt end
                    clean[#clean + 1] = e
                end
            end
        end
        if #clean == 0 then return nil end
        return clean
    end

    function loadPath(name)
        if not name or name == "None" then return false end
        local path = "VtobyData/" .. name .. ".json"
        if not isfile(path) then
            warn("[Vtoby] loadPath: file not found: " .. path)
            return false
        end
        local success, data = pcall(function() return httpservice:JSONDecode(readfile(path)) end)
        if not success then warn("[Vtoby] loadPath: invalid JSON in " .. path) return false end
        local clean = vNormalizePositions(data)
        if not clean then warn("[Vtoby] loadPath: route has no valid waypoints: " .. path) return false end
        Settings.recordedPositions = clean

        currentWaypoint = 1
        if routeDir ~= nil then routeDir = 1 end
        Settings.GoldVisual = true
        pcall(function() if updateVisualNodes then updateVisualNodes() end end)
        print(string.format("[Vtoby] route '%s' loaded: %d waypoints", name, #clean))
        return true
    end

    V_EMBEDDED_PATH_NAME = "mmmmmmmm"
    do
        local raw = [==[
  -17.879  -36.098  -69.692  -28.111  -35.062  -79.335  -62.527  -35.717  -111.123  -78.441  -35.180  -126.592  -109.950  -35.001  -151.150  -140.976  -34.513  -172.317
  -143.943  -33.513  -179.905  -146.249  -26.047  -185.533  -145.854  -17.298  -191.347  -137.479  -33.307  -187.933  -123.041  -35.000  -184.027  -115.405  -28.590  -181.652
  -112.403  -34.763  -172.697  -102.243  -35.000  -155.577  -58.514  -35.719  -114.053  -36.702  -35.000  -93.553  -25.063  -34.923  -88.257  -15.558  -36.590  -84.418
  0.981  -35.239  -77.469  42.662  -35.545  -61.126  49.338  -36.416  -59.375  52.520  -39.166  -58.217  55.606  -40.747  -57.113  61.389  -44.672  -56.688
  67.190  -48.530  -63.016  71.720  -52.897  -70.349  74.410  -56.657  -78.064  75.590  -59.768  -87.415  76.458  -63.793  -95.559  75.756  -68.423  -104.649
  71.539  -72.809  -121.322  68.391  -73.772  -126.520  63.914  -75.222  -129.994  45.853  -75.030  -132.125  29.210  -74.535  -115.624  21.021  -71.066  -108.122
  16.375  -74.806  -104.530  11.101  -76.826  -98.312  8.299  -79.390  -93.805  1.701  -82.999  -84.388  3.867  -79.983  -69.810  5.722  -76.743  -62.838
  7.920  -75.761  -56.747  9.579  -75.032  -42.715  3.102  -75.004  -36.630  -15.877  -75.314  -39.816  -25.385  -75.675  -43.171  -30.527  -75.009  -52.405
  -37.755  -75.000  -64.808  -48.781  -75.000  -70.680  -56.189  -75.790  -72.595  -60.139  -76.988  -71.524  -63.805  -83.010  -68.233  -66.265  -87.460  -62.358
  -60.143  -91.198  -51.683  -57.512  -90.090  -46.465  -54.990  -90.402  -42.857  -54.178  -92.567  -40.331  -47.834  -95.678  -29.187  -44.504  -94.498  -23.035
  -39.321  -95.116  -15.710  -33.140  -95.311  -9.770  -27.178  -93.091  -6.588  -32.014  -94.798  -9.018  -38.617  -95.262  -12.727  -45.159  -93.841  -18.667
  -49.784  -94.403  -20.518  -72.302  -95.219  -28.392  -107.116  -95.145  -42.611  -133.890  -95.790  -54.370  -186.228  -95.390  -91.079  -206.885  -95.049  -100.278
  -213.450  -95.020  -102.272  -217.748  -92.151  -103.165  -219.481  -89.340  -100.452  -222.968  -87.658  -97.529  -227.259  -87.256  -96.830  -233.334  -86.147  -96.398
  -234.911  -86.209  -96.364  -236.723  -87.550  -95.722  -240.016  -90.589  -95.675  -243.136  -92.673  -94.974  -246.580  -95.439  -93.224  -260.798  -95.854  -87.194
  -275.305  -99.033  -78.137  -284.615  -98.190  -76.172  -287.861  -96.213  -75.080  -296.670  -95.064  -72.203  -308.941  -95.133  -68.034  -319.599  -93.745  -62.044
  -325.048  -91.990  -57.938  -332.081  -91.056  -51.685  -326.355  -91.800  -58.251  -320.628  -92.627  -63.447  -316.760  -94.878  -66.392  -310.583  -95.870  -71.183
  -300.848  -95.150  -79.746  -290.081  -95.090  -93.761  -282.216  -94.682  -105.372  -278.553  -93.673  -109.211  -275.827  -94.976  -112.896  -270.977  -95.228  -118.805
  -235.693  -95.210  -159.143  -226.548  -95.300  -166.994  -223.954  -94.960  -169.757  -221.455  -95.491  -174.293  -220.532  -95.516  -178.195  -223.801  -95.646  -184.452
  -230.702  -95.648  -194.288  -237.291  -95.680  -207.345  -242.185  -95.117  -218.360  -241.787  -95.819  -225.207  -244.773  -87.847  -229.853  -246.535  -84.413  -235.067
  -242.149  -83.074  -244.623  -232.120  -83.007  -255.237  -229.692  -83.015  -260.978  -229.381  -82.556  -265.145  -230.743  -80.413  -270.650  -234.923  -79.112  -295.659
  -236.699  -78.798  -299.218  -237.941  -78.994  -302.644  -241.611  -79.086  -319.533  -241.925  -77.456  -325.424  -241.633  -76.434  -329.890  -240.272  -76.981  -333.352
  -237.295  -79.000  -338.540  -232.325  -78.178  -345.269  -228.580  -76.110  -349.491  -223.653  -75.369  -354.872  -219.132  -75.049  -360.176  -213.714  -74.007  -366.339
  -210.289  -72.245  -370.823  -206.950  -71.488  -377.530  -203.585  -71.270  -385.410  -201.474  -70.582  -391.983  -199.815  -69.342  -396.277  -198.342  -68.305  -399.189
  -196.206  -67.148  -405.960  -193.599  -67.275  -413.324  -192.545  -66.674  -417.911  -191.642  -66.749  -427.582  -189.952  -67.294  -437.846  -189.292  -67.021  -464.795
  -190.549  -64.722  -471.306  -193.305  -63.723  -478.324  -195.348  -63.055  -484.844  -197.626  -62.891  -492.974  -200.114  -60.926  -501.982  -201.307  -59.843  -506.678
  -204.210  -59.117  -511.799  -206.433  -59.000  -517.242  -207.371  -59.008  -530.538  -206.408  -59.436  -533.510  -203.906  -60.481  -537.223  -198.301  -61.284  -541.963
  -192.795  -62.689  -546.874  -188.218  -62.540  -551.212  -183.966  -63.674  -555.590  -180.241  -63.662  -559.814  -178.342  -63.511  -563.845  -177.013  -63.217  -569.046
  -176.377  -64.166  -574.556  -176.432  -63.631  -581.855  -176.700  -63.007  -587.667  -177.085  -62.933  -594.078  -179.368  -63.291  -600.024  -183.580  -63.782  -605.274
  -186.903  -64.007  -608.864  -191.777  -63.061  -612.372  -197.170  -61.771  -616.054  -202.643  -61.760  -619.358  -207.991  -61.562  -622.885  -202.583  -61.642  -619.978
  -198.483  -61.565  -617.717  -193.938  -63.203  -614.280  -188.665  -63.392  -609.929  -184.144  -63.568  -606.827  -180.029  -63.624  -602.059  -177.295  -63.326  -596.109
  -176.691  -62.875  -590.201  -175.414  -63.387  -582.832  -175.261  -64.512  -576.842  -175.951  -63.428  -570.271  -178.256  -63.398  -565.199  -180.119  -63.763  -559.640
  -182.774  -64.014  -555.776  -186.244  -63.054  -551.982  -191.232  -62.861  -547.411  -195.633  -62.381  -543.869  -199.671  -60.261  -542.506  -207.368  -59.832  -542.310
  -214.229  -59.282  -542.929  -221.306  -59.038  -543.834  -226.550  -59.081  -544.591  -241.402  -59.334  -546.769  -244.829  -58.867  -548.169  -250.634  -57.110  -549.652
  -259.032  -55.697  -552.695  -264.018  -56.581  -554.909  -269.081  -55.970  -556.743  -275.626  -57.813  -558.375  -280.854  -56.875  -560.589  -288.228  -56.782  -562.415
  -296.943  -56.153  -564.737  -301.845  -55.063  -566.163  -305.910  -53.834  -566.357  -312.723  -49.619  -566.796  -316.551  -48.396  -566.601  -326.113  -47.834  -566.349
  -336.410  -47.285  -565.880  -346.479  -47.016  -565.087  -355.828  -46.996  -563.533  -361.525  -45.376  -562.732  -366.680  -44.304  -561.882  -369.083  -44.018  -561.740
  -363.772  -44.986  -562.974  -358.521  -46.643  -563.594  -350.833  -47.000  -564.637  -342.350  -47.144  -565.259  -331.866  -47.338  -566.736  -322.701  -48.270  -567.355
  -316.896  -48.381  -567.059  -313.171  -49.521  -566.913  -308.206  -54.885  -568.258  -305.081  -55.718  -568.922  -305.770  -56.829  -573.662  -306.145  -56.448  -580.068
  -304.158  -55.177  -590.021  -303.917  -53.010  -596.699  -302.742  -51.444  -604.092  -301.722  -49.070  -610.442  -302.475  -47.040  -616.595  -301.008  -44.471  -622.427
  -296.457  -43.152  -626.244  -293.350  -42.732  -632.367  -290.837  -40.418  -635.991  -286.754  -38.754  -636.793  -283.445  -35.652  -636.299  -279.382  -34.868  -635.593
  -274.245  -33.856  -634.183  -269.543  -31.085  -633.681  -265.978  -26.987  -633.536  -262.870  -22.049  -633.191  -261.580  -17.082  -632.908  -260.398  -13.746  -633.453
  -257.348  -10.137  -632.941  -253.848  -6.032  -632.412  -248.678  -3.981  -631.547  -243.265  -2.955  -630.256  -235.594  -1.936  -628.404  -230.712  -0.373  -627.788
  -228.271  5.127  -626.630  -224.382  5.848  -625.618  -221.361  7.894  -624.014  -220.189  14.303  -626.706  -221.175  7.245  -625.685  -224.302  5.597  -625.968
  -227.976  2.527  -626.753  -230.765  -0.355  -627.492  -235.351  -1.876  -628.958  -237.350  -2.191  -629.278  -239.267  -2.419  -629.350  -241.239  -2.639  -629.579
  -243.394  -2.912  -629.917  -245.118  -3.251  -630.309  -247.223  -3.573  -630.854  -248.215  -3.780  -631.188  -252.573  -5.245  -632.000  -254.803  -6.774  -632.369
  -259.229  -13.443  -634.072  -260.830  -13.526  -634.918  -261.934  -17.922  -635.238  -263.157  -21.710  -634.275  -265.261  -22.338  -634.284  -265.936  -27.745  -634.388
  -267.816  -28.054  -634.463  -270.527  -29.775  -635.436  -274.290  -34.311  -634.859  -277.884  -34.618  -635.825  -281.789  -35.377  -636.138  -286.112  -38.384  -637.054
  -288.105  -39.270  -637.088  -291.604  -40.740  -636.281  -294.356  -43.136  -632.195  -296.769  -43.167  -628.084  -299.351  -43.536  -623.885  -301.054  -44.692  -621.402
  -301.993  -46.615  -617.862  -302.264  -47.332  -613.714  -302.019  -48.418  -611.246  -301.896  -48.655  -611.007  -301.605  -50.141  -608.821  -302.223  -51.471  -604.291
  -300.031  -52.859  -600.804  -298.457  -54.215  -597.031  -292.646  -55.181  -593.010  -285.677  -56.348  -587.179  -280.429  -57.807  -582.693  -274.790  -57.799  -577.263
  -273.914  -56.367  -572.597  -273.307  -55.581  -568.693  -271.361  -57.802  -559.901  -268.253  -56.772  -558.374  -263.736  -56.461  -556.879  -260.021  -55.872  -555.171
  -256.238  -56.313  -553.757  -251.253  -57.149  -551.766  -245.721  -57.801  -549.525  -239.494  -59.588  -546.036  -231.014  -59.076  -540.790  -223.980  -59.858  -536.694
  -218.527  -59.324  -532.550  -214.471  -59.319  -528.691  -205.774  -59.000  -514.825  -201.669  -59.636  -507.802  -199.633  -60.666  -503.524  -195.996  -63.018  -496.314
  -194.011  -63.471  -490.272  -192.336  -63.151  -484.307  -190.150  -63.446  -480.245  -187.790  -64.374  -475.117  -184.703  -66.394  -470.701  -180.101  -67.047  -464.006
  -174.040  -68.445  -459.134  -170.784  -69.001  -458.505  -170.851  -78.593  -456.007  -171.710  -88.741  -458.273  -168.589  -96.187  -460.811  -165.918  -100.513  -466.101
  -167.103  -99.716  -473.571  -167.195  -98.819  -477.074  -165.970  -99.604  -481.634  -162.994  -99.956  -486.550  -162.021  -98.207  -491.132  -161.226  -98.452  -494.908
  -162.774  -100.043  -499.819  -166.968  -99.052  -502.569  -170.273  -99.725  -504.033  -175.064  -101.552  -504.693  -181.425  -102.845  -504.275  -186.829  -103.385  -503.162
  -189.796  -103.612  -500.062  -192.643  -103.223  -495.923  -193.463  -103.208  -491.508  -192.664  -103.000  -485.934  -191.297  -103.148  -477.203  -190.276  -103.463  -466.249
  -189.681  -103.600  -462.776  -190.934  -103.086  -478.024  -195.161  -103.297  -495.360  -190.911  -103.844  -500.324  -187.011  -103.268  -504.135  -182.215  -103.000  -505.605
  -177.066  -103.430  -506.196  -173.153  -101.237  -505.190  -169.674  -99.370  -503.920  -166.005  -99.184  -502.038  -162.431  -100.138  -499.905  -160.146  -100.069  -498.298
  -158.646  -99.833  -497.623  -155.627  -102.755  -495.709  -151.472  -102.810  -492.894  -146.076  -102.419  -490.105  -144.650  -98.112  -490.225  -139.558  -96.055  -489.909
  -135.404  -102.759  -490.067  -128.997  -103.000  -486.800  -86.852  -103.000  -471.484  -78.469  -102.837  -466.970  -75.680  -101.960  -464.978  -69.990  -101.521  -461.575
  -67.623  -100.278  -460.178  -65.155  -102.234  -460.415  -41.907  -103.000  -447.038  -32.968  -103.007  -441.931  3.727  -103.000  -414.253  15.072  -100.882  -411.381
  16.626  -99.891  -407.868  17.921  -99.215  -403.773  22.046  -98.653  -391.638  25.052  -99.000  -385.710  29.445  -99.510  -378.482  35.028  -99.091  -373.446
  41.341  -99.000  -369.123  44.160  -99.000  -367.471  38.440  -99.058  -371.122  33.638  -99.013  -375.593  28.073  -99.697  -381.402  24.012  -98.998  -386.817
  22.334  -98.534  -391.818  20.765  -99.000  -397.435  18.370  -99.181  -403.407  15.530  -100.197  -408.368  12.023  -102.432  -412.197  2.956  -103.000  -410.475
  -8.491  -103.000  -407.667  -34.452  -103.000  -395.263  -41.778  -103.253  -392.802  -45.727  -104.770  -389.730  -48.524  -107.132  -385.353  -49.988  -107.391  -378.571
  -48.995  -106.999  -374.842  -47.123  -101.332  -371.840  -45.060  -94.518  -370.233  -43.685  -93.106  -369.883  -40.859  -91.432  -367.459  -33.057  -91.607  -362.632
  12.012  -91.002  -337.314  20.849  -87.855  -333.226  24.741  -86.755  -331.861  29.523  -84.500  -330.128  35.026  -83.821  -328.830  44.255  -85.125  -325.232
  52.483  -85.483  -322.912  60.286  -85.118  -323.242  74.688  -87.454  -323.991  88.113  -88.296  -325.364  101.857  -88.721  -326.295  116.004  -90.985  -327.495
  128.302  -91.066  -328.777  141.613  -91.069  -335.665  149.557  -91.278  -338.409  160.460  -91.550  -341.179  172.702  -91.989  -346.021  175.388  -91.547  -347.122
  181.120  -91.111  -349.699  190.615  -87.950  -355.061  198.415  -87.087  -359.568  207.283  -86.614  -363.965  213.358  -83.550  -367.421  219.668  -82.612  -370.990
  225.849  -80.190  -374.774  228.835  -77.989  -376.850  232.802  -76.353  -379.579  238.997  -75.417  -383.802  244.987  -75.367  -388.025  249.467  -72.515  -390.227
  255.100  -71.295  -392.751  267.403  -71.443  -399.122  274.349  -71.586  -401.682  283.390  -71.318  -406.603  293.126  -71.663  -412.349  301.658  -71.612  -416.866
  317.300  -73.137  -425.432  323.391  -71.248  -429.274  328.587  -71.031  -432.668  332.322  -70.955  -436.556  338.458  -71.000  -443.421  344.965  -71.337  -453.165
  352.750  -71.438  -464.879  359.819  -70.895  -476.358  364.324  -68.610  -484.847  371.384  -67.564  -493.788  376.272  -66.025  -501.386  381.237  -65.526  -509.553
  387.540  -63.469  -518.503  392.786  -63.695  -525.287  398.084  -64.397  -532.394  403.207  -63.504  -539.464  407.659  -63.141  -545.712  413.174  -63.141  -553.541
  418.069  -62.451  -560.493  423.037  -60.042  -567.429  426.393  -59.212  -570.985  431.395  -58.392  -574.562  438.163  -58.539  -579.629  441.936  -55.799  -583.512
  445.908  -54.707  -589.206  449.616  -54.504  -596.202  450.580  -53.393  -601.468  451.500  -53.720  -613.627  452.084  -51.727  -634.392  451.813  -52.336  -642.115
  452.886  -51.660  -651.918  454.216  -51.431  -659.613  465.120  -53.139  -671.152  471.916  -52.214  -676.206  476.914  -51.884  -682.430  480.238  -51.476  -688.460
  485.444  -50.841  -696.194  489.853  -47.668  -703.041  494.147  -44.844  -708.502  500.214  -42.402  -715.479  504.263  -39.907  -720.998  511.540  -37.426  -723.741
  517.793  -34.887  -722.495  525.240  -35.786  -722.490  533.005  -35.098  -721.618  539.273  -34.776  -719.876  546.516  -35.012  -723.973  555.380  -35.245  -739.086
  558.069  -35.714  -745.234  557.775  -35.275  -752.259  554.816  -35.203  -755.644  545.145  -35.204  -760.069  529.858  -33.595  -762.514  526.469  -32.194  -763.178
  520.868  -31.417  -764.230  515.294  -35.049  -766.572  509.071  -34.771  -767.391  501.641  -34.331  -767.687  484.246  -32.046  -769.227  478.397  -30.864  -772.370
  470.464  -31.622  -773.413  465.738  -26.517  -774.541  460.821  -23.059  -779.295  456.391  -22.181  -780.468  458.296  -14.821  -780.174  455.332  -10.045  -779.896
  457.198  -5.064  -785.511  460.052  -3.171  -790.152  461.722  0.699  -792.247  470.447  -3.000  -805.115  480.091  -3.030  -820.168  485.507  -5.368  -827.787
  492.915  -10.286  -839.582  513.262  -11.141  -864.179  524.417  -10.748  -877.846  537.261  -11.405  -893.181  552.445  -11.142  -912.088  565.824  -12.009  -928.401
  579.627  -11.305  -944.499  597.220  -11.632  -964.990  613.484  -11.003  -984.364  628.700  -11.693  -1003.752  657.981  -11.272  -1043.349  674.064  -11.102  -1065.551
  695.352  -10.767  -1094.435  708.286  -11.812  -1112.457  723.005  -11.129  -1131.623  740.676  -11.932  -1156.921  755.237  -11.470  -1176.381  771.877  -11.222  -1198.914
  787.129  -11.226  -1219.239  799.891  -11.000  -1236.063  811.118  -8.079  -1250.851  820.911  -7.011  -1263.680  834.055  -7.000  -1280.902  845.741  -7.001  -1297.475
  863.511  -6.094  -1323.880  873.650  -3.584  -1339.087  883.442  -3.000  -1353.365  903.984  -3.000  -1388.251  915.247  -1.806  -1430.101  950.005  -2.729  -1431.774
  968.577  -2.949  -1407.776  957.731  -3.000  -1378.613  939.234  -3.077  -1327.069  934.774  -4.950  -1315.217  931.357  -5.282  -1307.155  898.272  -7.695  -1226.676
  831.370  -11.003  -1011.876  817.074  -11.056  -965.165  798.032  -11.276  -900.734  788.055  -11.161  -866.955  777.735  -11.462  -829.299  773.333  -11.121  -812.587
  768.063  -10.258  -791.364  763.034  -6.629  -773.132  760.099  -3.550  -761.481  743.009  -3.000  -724.670  694.465  -3.016  -652.630  682.608  -3.000  -636.360
  677.599  -3.000  -629.846  662.390  -3.305  -603.776  657.897  -6.776  -595.918  653.008  -8.475  -588.334  649.142  -10.241  -577.766  642.802  -8.376  -565.682
  634.549  -6.025  -548.252  629.525  -1.786  -539.073  628.284  0.689  -533.986  626.480  5.748  -529.592  624.688  8.202  -524.047  623.561  11.110  -520.610
  623.316  14.131  -513.298  623.609  18.671  -507.657  623.577  21.940  -500.064  624.318  24.367  -495.271  624.589  28.476  -486.868  625.311  32.146  -478.861
  624.664  34.518  -470.428  624.830  38.095  -460.666  624.942  40.797  -450.556  624.705  43.940  -442.253  627.562  49.030  -437.893  630.421  51.777  -435.110
  634.355  51.909  -431.248  641.065  52.366  -424.901  645.445  56.534  -421.098  649.813  62.046  -417.918  654.245  68.088  -414.144  656.826  73.247  -412.314
  662.007  78.908  -408.186  667.223  82.982  -402.845  669.499  81.593  -398.098  672.278  79.891  -389.166  668.228  78.607  -385.825  665.307  75.255  -382.846
  659.333  69.937  -380.614  658.009  67.148  -379.057  656.039  61.420  -376.834  651.275  52.505  -373.376  630.924  52.409  -375.000  614.147  53.091  -379.989
  606.072  51.135  -382.701  600.204  47.737  -383.491  595.276  45.215  -383.811  592.366  40.620  -382.509  589.023  38.135  -383.836  586.898  32.977  -386.814
  588.708  21.155  -390.829  588.067  -2.655  -381.695  603.702  -4.333  -384.657  626.271  -7.685  -379.625  610.354  -7.411  -355.832  599.407  -7.128  -354.035
  593.491  -4.211  -351.307  591.413  4.715  -353.057  591.333  6.002  -348.144  589.863  13.219  -348.313  586.096  14.621  -344.232  585.555  22.235  -336.239
  589.753  29.134  -334.725  594.561  32.416  -329.635  599.407  36.174  -323.523  603.885  37.346  -317.088  609.701  38.221  -309.547  619.678  39.614  -308.626
  627.027  39.186  -302.724  631.135  37.634  -293.875  635.516  41.569  -287.104  637.445  44.982  -280.602  640.508  48.226  -272.775  638.511  49.148  -264.916
  633.810  55.299  -254.405  631.028  57.482  -248.453  629.872  59.470  -241.977  629.298  59.103  -236.856  629.808  60.045  -229.050  629.241  57.957  -222.672
  630.652  55.027  -216.203  633.602  55.708  -210.083  640.560  55.849  -205.185  645.303  57.217  -202.960  650.502  57.015  -201.032  652.942  54.442  -197.869
  655.833  52.417  -195.151  657.377  48.348  -193.038  658.981  47.344  -191.669  659.184  41.477  -190.970  660.281  32.493  -189.698  659.175  31.827  -183.489
  657.791  32.338  -177.447  657.460  31.323  -173.512  657.021  28.153  -169.133  657.084  26.122  -166.223  656.527  25.416  -163.991  656.236  21.005  -162.586
  655.742  15.210  -161.824  655.169  11.908  -159.970  655.107  11.762  -157.582  654.085  9.336  -154.107  653.596  6.933  -151.455  653.337  5.681  -149.994
  652.832  2.775  -147.143  652.371  0.529  -144.863  651.642  -1.877  -142.278  650.734  -4.078  -138.868  650.102  -3.873  -136.189  649.058  -4.538  -127.780
  648.497  -4.140  -122.561  647.599  -5.736  -116.168  646.856  -8.788  -109.328  645.896  -9.261  -102.445  644.880  -10.222  -95.312  644.075  -11.613  -89.936
  642.869  -11.000  -79.727  642.125  -11.153  -73.718  640.971  -11.033  -64.885  639.225  -11.440  -53.695  638.016  -11.099  -47.229  636.755  -11.344  -39.024
  635.805  -11.077  -32.086  634.831  -11.536  -25.111  634.071  -11.198  -17.483  633.110  -11.818  -8.949  632.287  -11.092  -1.599  631.294  -11.024  7.270
  630.539  -11.179  14.004  629.615  -11.375  22.257  628.991  -11.070  27.828  629.053  -11.101  27.339  628.046  -10.966  34.408  626.793  -11.342  42.882
  625.575  -11.000  51.118  624.064  -11.473  64.143  623.554  -11.967  69.726  622.772  -11.633  78.290  621.991  -11.127  86.442  621.193  -11.546  94.760
  620.438  -11.044  102.647  619.682  -11.049  110.532  618.907  -10.998  118.604  618.426  -10.588  123.603  617.719  -9.031  130.956  616.939  -10.224  138.706
  616.164  -10.868  146.409  615.655  -9.990  151.478  613.136  -11.255  170.802  612.606  -11.002  177.429  611.840  -11.372  184.089  610.811  -11.357  191.323
  609.750  -11.952  199.917  608.979  -11.117  206.185  607.868  -10.156  215.228  606.727  -8.571  224.515  605.625  -11.002  233.488  604.715  -11.063  240.867
  603.737  -11.019  248.550  602.992  -11.296  254.409  601.989  -11.141  262.920  601.569  -11.124  266.746  600.893  -8.639  272.401  599.881  -7.214  278.708
  599.374  -4.632  281.396  598.309  -3.767  286.944  597.101  -4.054  292.103  596.343  -4.466  295.319  595.806  0.397  298.776  594.426  3.386  301.532
  593.234  8.760  302.743  591.773  13.054  308.929  590.713  12.111  315.769  590.411  13.298  327.503  590.096  13.561  333.694  589.687  14.430  340.462
  589.332  14.945  347.758  588.902  14.326  354.712  586.849  15.681  359.609  585.790  16.094  365.939  584.508  14.743  371.770  583.019  14.044  378.274
  581.727  12.424  384.160  580.132  11.583  391.193  588.559  11.529  394.268  594.778  12.387  396.074  598.038  12.669  397.245  598.460  12.234  397.509
  601.732  9.780  398.464  602.269  6.896  398.266  603.526  6.063  398.955  604.270  0.563  399.174  609.415  -2.984  400.740  615.713  -3.000  402.505
  624.381  -3.000  404.909  634.242  -3.000  407.733  644.989  -3.000  410.634  653.075  -3.000  412.650  661.970  -2.955  414.974  674.539  -3.000  418.286
  689.146  -3.000  418.785  699.986  -3.000  419.934  710.561  -3.000  421.298  722.684  -3.000  423.172  732.189  -3.000  424.526  742.859  -3.000  426.185
  753.978  -3.000  429.184  759.927  -3.000  429.792  767.142  -3.000  431.083  775.291  -3.000  431.999  777.402  -3.000  435.380  785.182  -3.000  436.005
  794.525  -3.000  436.916  803.555  -3.000  438.202  813.060  -3.000  439.542  822.900  -3.000  440.884  831.340  -3.000  442.145  838.214  -3.521  443.174
  841.445  -3.743  443.474  843.994  -5.508  444.063  848.979  -9.577  444.461  854.319  -11.360  445.019  865.044  -11.001  446.439  872.326  -11.015  447.648
  880.315  -11.901  449.020  888.162  -11.332  450.445  897.513  -11.922  452.076  906.260  -11.041  453.555  912.025  -11.483  454.843  917.200  -8.203  456.162
  921.382  -7.060  456.683  927.239  -7.009  457.578  934.678  -7.006  459.043  940.242  -4.370  459.691  945.429  -3.012  460.471  952.456  -2.668  461.515
  959.431  -1.597  462.569  965.257  -0.996  463.512  972.406  0.051  464.730  979.106  1.118  465.806  986.769  1.607  466.701  994.278  1.370  467.813
  1002.614  0.377  468.918  1010.203  -0.081  469.897  1019.864  -0.915  471.233  1031.377  -0.678  473.411  1043.426  -1.565  475.524  1050.851  -1.859  476.742
  1058.019  -1.892  477.913  1068.080  -1.851  479.556  1076.593  -1.706  481.186  1086.393  -1.634  483.156  1092.678  -0.570  485.405  1098.679  1.495  487.985
  1104.106  2.330  490.556  1110.797  3.386  494.539  1118.245  3.167  498.667  1125.229  2.464  502.895  1130.877  2.204  506.669  1139.966  1.044  512.589
  1146.439  -1.214  516.963  1153.799  -2.625  522.026  1161.511  -3.043  526.753  1168.663  -3.035  531.287  1173.490  -3.247  534.376  1181.479  -4.006  539.521
  1187.475  -4.154  543.246  1196.443  -2.152  548.828  1199.077  -2.657  551.357  1204.041  -3.117  551.858  1209.840  -3.190  549.350  1214.498  -3.594  547.163
  1222.494  -4.768  542.511  1232.198  -7.173  537.324  1239.425  -7.961  532.988  1244.584  -7.894  530.824  1249.386  -7.771  528.370  1253.591  -10.173  525.214
  1259.393  -11.280  524.458  1264.447  -12.012  524.076  1268.965  -11.759  526.528  1274.159  -11.267  531.069  1278.743  -12.137  536.810  1281.443  -12.735  541.820
  1284.966  -14.954  547.997  1291.255  -15.711  556.340  1294.569  -15.469  560.424  1299.334  -15.443  566.783  1304.494  -15.091  572.033  1308.290  -15.368  576.128
  1314.859  -15.554  583.570  1321.548  -15.439  591.526  1328.849  -15.760  600.002  1335.004  -16.159  607.743  1340.562  -16.532  614.939  1346.182  -16.534  622.185
  1351.083  -16.059  629.196  1352.616  -15.525  634.539  1353.539  -15.089  642.103  1350.437  -15.863  648.285  1347.082  -16.148  652.220  1335.682  -19.000  666.004
  1341.509  -18.991  661.259  1345.983  -17.559  656.057  1349.166  -16.362  651.458  1351.186  -15.699  647.338  1354.320  -15.172  642.312  1354.969  -15.227  638.761
  1353.242  -15.839  632.452  1350.978  -16.105  628.530  1346.393  -16.473  622.405  1344.921  -16.536  613.709  1343.137  -15.398  605.395  1345.501  -15.256  600.324
  1349.067  -15.672  596.729  1356.337  -17.721  590.102  1358.577  -18.787  587.945  1354.355  -17.773  588.826  1349.119  -16.336  590.369  1342.519  -15.532  591.770
  1336.309  -15.068  592.817  1329.814  -15.246  592.376  1324.744  -15.244  589.208  1320.657  -15.113  585.398  1313.577  -15.455  579.564  1306.567  -15.258  573.939
  1302.104  -15.326  570.245  1297.028  -15.579  565.055  1293.184  -15.655  559.393  1290.937  -15.566  553.625  1287.786  -15.131  545.352  1284.437  -13.946  538.512
  1280.840  -11.915  532.316  1277.303  -11.431  526.084  1273.834  -14.448  519.975  1270.796  -15.006  514.739  1267.464  -13.309  509.028  1263.411  -12.475  501.888
  1259.793  -14.347  495.161  1257.094  -15.001  490.165  1253.284  -15.000  483.207  1248.966  -15.002  475.384  1244.586  -15.192  467.448  1241.515  -15.438  461.181
  1236.671  -15.286  450.038  1238.804  -15.052  458.263  1241.523  -15.200  464.477  1244.299  -15.040  471.113  1246.264  -15.006  475.782  1250.005  -15.000  483.967
  1253.221  -15.000  490.631  1255.520  -15.000  496.244  1257.668  -14.067  501.593  1259.912  -12.111  507.183  1255.461  -11.212  511.857  1251.091  -10.994  516.873
  1246.558  -9.742  522.809  1241.977  -8.387  529.952  1238.347  -7.477  535.943  1235.266  -6.145  540.674  1230.776  -4.994  548.080  1226.585  -4.820  555.013
  1223.389  -4.240  560.284  1219.948  -3.039  566.646  1217.623  -1.826  571.807  1217.649  -0.901  575.758  1246.719  0.373  765.873  1268.858  0.501  914.246
  1269.848  -0.036  923.390  1271.188  -1.288  934.299  1272.060  -2.784  942.373  1273.130  -4.483  951.603  1274.481  -5.090  961.756  1275.598  -4.361  970.300
  1276.379  -2.377  979.100  1277.853  -0.989  987.075  1279.179  -0.791  994.687  1279.494  -0.852  999.103  1280.209  -0.934  1008.409  1281.170  -0.482  1015.784
  1281.679  -0.523  1028.234  1281.877  -0.536  1038.098  1282.099  -0.611  1049.162  1281.958  -1.062  1060.084  1281.531  -1.574  1068.187  1281.113  -0.884  1077.337
  1280.915  -0.359  1087.049  1280.977  -0.413  1096.646  1280.498  -1.690  1105.709  1278.572  -2.440  1111.435  1273.754  -1.521  1117.012  1267.474  -1.098  1121.647
  1261.426  -1.263  1126.632  1253.465  -2.064  1131.986  1244.780  -2.516  1133.230  1235.796  -6.098  1134.537  1227.420  -9.723  1134.737  1223.646  -11.620  1131.806
  1217.161  -13.911  1125.913  1212.479  -15.862  1121.240  1207.024  -20.239  1114.403  1201.914  -24.205  1107.483  1203.189  -30.581  1101.807  1203.190  -36.395  1098.473
  1203.429  -42.547  1099.088  1202.425  -44.361  1098.530  1201.875  -47.276  1098.260  1200.805  -51.747  1098.736  1200.522  -59.600  1099.638  1198.067  -61.934  1100.495
  1196.320  -63.118  1106.278  1195.064  -65.072  1119.733  1192.764  -62.987  1105.058  1192.782  -62.499  1103.112  1191.460  -63.009  1097.918  1189.938  -63.000  1093.799
  1185.141  -62.457  1091.745  1176.272  -62.987  1088.884  1169.786  -63.000  1084.743  1166.554  -53.980  1087.298  1166.601  -48.132  1088.139  1161.171  -44.838  1090.370
  1160.472  -40.316  1094.399  1163.832  -38.397  1099.139  1169.568  -35.392  1102.178  1176.516  -31.592  1105.953  1183.578  -28.578  1110.796  1190.844  -23.973  1115.382
  1196.456  -20.243  1119.880  1201.765  -17.182  1124.650  1204.967  -16.057  1131.403  1208.276  -14.587  1135.673  1208.608  -11.644  1138.932  1206.713  -9.762  1145.842
  1202.730  -10.455  1148.113  1195.741  -10.661  1147.594  1184.641  -12.024  1146.265  1175.918  -10.649  1145.305  1167.585  -10.213  1142.684  1157.574  -9.869  1137.638
  1148.187  -10.391  1133.046  1137.105  -10.299  1127.848  1129.879  -10.076  1124.427  1120.056  -10.156  1119.957  1110.033  -10.280  1115.271  1101.175  -9.772  1111.119
  1093.134  -8.516  1107.351  1085.960  -5.747  1103.990  1081.217  -4.703  1101.787  1071.818  -2.780  1097.503  1064.223  -3.736  1094.044  1059.499  -5.422  1091.883
  1056.020  -7.003  1090.364  1045.575  -7.089  1085.815  1037.375  -7.624  1081.927  1029.822  -7.591  1078.335  1021.558  -11.007  1074.400  1012.815  -11.345  1070.184
  1004.101  -11.261  1065.982  992.827  -11.377  1060.546  985.130  -11.032  1056.834  973.140  -11.079  1050.903  932.813  -11.291  1031.641  909.046  -11.532  1019.924
  898.569  -11.802  1014.901  884.447  -11.027  1008.061  871.816  -11.735  1001.426  860.576  -11.188  995.935  850.415  -11.000  990.774  839.851  -11.580  985.393
  833.617  -8.400  982.218  826.586  -7.059  978.664  819.103  -6.958  974.894  814.000  -4.866  971.749  808.911  -2.999  968.880  797.017  -3.000  964.300
  787.921  -3.000  961.232  783.155  -3.000  958.681  777.916  -2.837  956.442  774.665  -2.093  954.966  770.743  2.349  953.182  767.062  8.736  950.987
  762.701  10.301  948.132  759.647  10.870  946.353  748.042  13.202  946.072  743.480  14.570  947.719  740.864  13.972  948.891  737.810  11.880  950.644
  735.775  9.245  952.330  735.042  0.738  953.328  733.490  -1.375  954.470  728.085  -3.002  957.335  718.732  -3.000  961.228  713.365  -3.000  963.597
  708.299  -3.580  965.855  703.152  -5.178  967.926  698.584  -9.250  970.479  692.713  -11.332  972.983  686.769  -11.015  975.746  679.936  -11.688  978.788
  673.814  -11.186  981.250  668.403  -11.152  983.596  658.568  -11.049  988.054  651.200  -11.019  991.403  644.999  -11.108  994.126  634.740  -10.999  998.452
  543.105  -11.660  1039.733  436.056  -11.252  1087.594  403.841  -11.540  1103.003  384.712  -11.238  1111.440  374.553  -11.050  1115.987  373.739  -10.986  1116.355
  363.731  -8.270  1120.858  356.827  -7.173  1123.964  343.469  -7.470  1129.975  329.362  -7.380  1136.325  322.490  -7.054  1139.063  312.723  -7.328  1143.489
  306.440  -7.346  1145.646  302.624  -2.517  1147.326  290.178  2.188  1155.643  282.765  6.988  1160.739  278.340  11.468  1164.455  271.138  15.041  1169.908
  265.514  17.313  1174.902  260.584  17.642  1176.800  255.452  18.690  1177.814  246.522  19.853  1177.186  238.769  20.888  1175.027  231.363  20.453  1171.899
  226.840  20.575  1171.289  219.256  16.878  1172.352  217.762  15.689  1174.907  212.592  10.469  1179.035  209.893  8.557  1180.921  206.674  7.979  1186.195
  204.645  8.720  1189.384  203.126  8.292  1191.703  198.768  4.057  1196.886  196.092  1.261  1198.710  191.405  -0.580  1191.447  190.964  -1.611  1186.575
  189.749  -2.516  1179.814  188.443  -2.749  1172.018  187.760  -3.612  1166.875  186.251  -3.735  1159.493  185.401  -4.337  1153.288  184.601  -7.098  1148.506
  183.840  -7.073  1143.499  182.060  -7.170  1134.278  180.748  -7.011  1126.868  179.233  -4.491  1118.699  178.452  -1.996  1113.140  177.338  -2.187  1108.137
  176.489  -1.895  1100.803  175.745  -3.059  1095.684  174.973  -5.365  1090.451  174.662  -6.403  1088.536  173.495  -7.957  1081.814  172.680  -10.110  1077.047
  171.381  -10.781  1070.206  169.846  -11.036  1061.292  168.490  -11.027  1052.498  167.406  -11.733  1046.287  166.489  -11.966  1039.250  165.300  -11.019  1030.279
  163.884  -11.828  1021.491  162.337  -11.549  1012.632  160.548  -11.010  1002.206  157.637  -11.299  987.118  152.100  -11.078  955.940  148.127  -11.355  932.838
  144.340  -11.000  909.744  140.694  -11.154  887.694  137.951  -11.979  872.283  134.701  -11.496  853.633  131.716  -11.503  839.617  128.305  -11.035  823.603
  124.986  -11.217  808.022  121.847  -11.000  792.904  118.851  -11.023  778.452  115.225  -11.095  759.949  112.871  -11.246  747.001  109.775  -11.174  730.481
  107.440  -11.035  718.027  105.054  -10.285  705.282  103.137  -10.431  694.136  101.484  -10.685  684.365  99.200  -11.280  670.929  96.487  -11.000  657.293
  93.882  -11.161  644.549  90.936  -11.418  630.241  86.900  -11.068  612.765  85.334  -11.241  602.864  82.892  -12.029  592.254  80.139  -11.234  580.457
  77.769  -11.048  567.801  75.481  -11.087  554.052  72.982  -11.646  541.036  70.663  -11.402  528.886  68.481  -9.168  517.078  66.654  -6.066  506.781
  65.343  -3.395  499.204  63.347  -3.000  487.051  61.682  -3.820  475.100  60.458  -6.658  467.654  58.633  -9.174  456.647  56.628  -10.339  445.115
  54.481  -10.288  433.510  51.420  -8.667  418.501  49.038  -6.190  406.393  47.497  -6.029  398.508  45.570  -8.742  388.358  43.164  -11.052  376.128
  41.266  -11.515  365.493  39.436  -11.082  355.247  37.293  -11.509  344.536  35.003  -11.173  333.517  32.153  -11.965  319.723  29.755  -11.865  308.070
  27.126  -11.207  294.988  24.619  -11.927  281.550  22.559  -11.393  270.091  19.464  -11.075  257.881  19.721  -8.795  255.332  18.390  -7.317  247.997
  16.974  -7.028  240.546  15.426  -6.941  231.500  14.412  -4.279  221.813  13.137  -3.000  213.026  10.939  -3.000  203.484  8.869  -3.000  192.953
  5.945  -3.000  180.835  3.589  -3.000  170.090  0.741  -3.000  156.859  -1.578  -3.000  146.243  -3.917  -3.000  135.835  -6.754  -3.000  123.284
  -9.252  -3.000  112.230  -11.736  -3.000  101.241  -14.678  -3.003  88.168  -16.564  -5.363  79.085  -18.206  -7.760  70.770  -19.951  -8.012  61.941
  -21.450  -7.019  54.352  -22.212  -6.541  50.497  -23.399  -3.753  44.490  -25.204  -3.647  35.422  -27.200  -3.000  25.561  -28.605  -3.000  18.908
  -31.538  -3.000  6.313  -35.548  -3.120  2.514  -35.351  -5.204  -4.127  -35.151  -8.462  -9.212  -34.225  -13.377  -15.754  -31.645  -17.722  -20.373
  -29.284  -20.215  -26.648  -27.652  -21.745  -33.752  -25.887  -24.320  -40.561  -23.513  -28.514  -49.595  -21.173  -33.083  -58.714  -17.879  -36.098  -69.692
]==]
        local nums = {}
        for n in raw:gmatch("%-?%d+%.?%d*") do nums[#nums + 1] = tonumber(n) end
        local clean = {}
        for i = 1, #nums - 2, 3 do clean[#clean + 1] = { X = nums[i], Y = nums[i + 1], Z = nums[i + 2] } end
        if #clean > 0 then
            Settings = Settings or {}
            Settings.recordedPositions = clean

            pcall(function()
                if not isfolder("VtobyData") then makefolder("VtobyData") end
                local f = "VtobyData/" .. V_EMBEDDED_PATH_NAME .. ".json"
                local encoded = httpservice:JSONEncode({ positions = clean })
                if not isfile(f) or readfile(f) ~= encoded then writefile(f, encoded) end
            end)
            print(string.format("[Vtoby] path '%s' loaded: %d waypoints", V_EMBEDDED_PATH_NAME, #clean))
        end
    end

    function updateVisualNodes()
        local f = workspace:FindFirstChild("GoldNodes")
        if not Settings.GoldVisual then if f then f:Destroy() end return end
        if not f then f = Instance.new("Folder", workspace) f.Name = "GoldNodes" end
        f:ClearAllChildren()

        local RENDER_DISTANCE = 300

        local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        local playerPos = hrp and hrp.Position or Vector3.new(0,0,0)

        for i, pos in ipairs(Settings.recordedPositions) do

            if true then
                local p = Instance.new("Part", f)
                p.Size = Vector3.new(0.3, 0.3, 0.3)
                p.Position = Vector3.new(pos.X, pos.Y, pos.Z)
                p.Anchored = true
                p.CanCollide = false
                p.Color = Color3.fromRGB(255, 215, 0)
                p.Transparency = 0.5
                p.Material = Enum.Material.Neon

                local bg = Instance.new("BillboardGui", p)
                bg.Size = UDim2.new(0, 20, 0, 20)
                bg.StudsOffset = Vector3.new(0, 1.5, 0)
                bg.AlwaysOnTop = true

                local frame = Instance.new("Frame", bg)
                frame.Size = UDim2.new(1, 0, 1, 0)
                frame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
                frame.BackgroundTransparency = 0.3

                local corner = Instance.new("UICorner", frame)
                corner.CornerRadius = UDim.new(1, 0)

                local border = Instance.new("UIStroke", frame)
                border.Color = Color3.fromRGB(255, 215, 0)
                border.Thickness = 1.5
                border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

                local tl = Instance.new("TextLabel", frame)
                tl.Size = UDim2.new(1, 0, 1, 0)
                tl.BackgroundTransparency = 1
                tl.Text = tostring(i)
                tl.TextColor3 = Color3.new(1, 1, 1)
                tl.TextSize = 10
                tl.Font = Enum.Font.GothamBold
            end
        end
    end

    function initializeCircuit()
        local pathFolder = "VtobyData"
        local fileName = "GoldCircuit.json"
        local filePath = pathFolder .. "/" .. fileName

        if not isfolder(pathFolder) then

            makefolder(pathFolder)

            local rawData = [[

        ]]

            if rawData ~= " " and rawData ~= "" then
                local success, decoded = pcall(function()
                    return httpservice:JSONDecode(rawData)
                end)

                if success and decoded then
                    writefile(filePath, rawData)
                    Settings.recordedPositions = vNormalizePositions(decoded) or {}

                else

                end
            end
        else

            if isfile(filePath) then

                local success, data = pcall(function()
                    return httpservice:JSONDecode(readfile(filePath))
                end)
                if success and data then
                    Settings.recordedPositions = vNormalizePositions(data) or {}
                end
            end
        end
    end

    currentWaypoint = 1
    isTweening = false
    walkingToWaypoint = false
    isWaitingForWaypoint = false
    waypointWaitStartTime = 0
    alignPosition = nil
    alignAttachment0 = nil
    alignAttachment1 = nil
    restoreCollision = nil

    rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    function updateRayParams()
        if plr.Character then rayParams.FilterDescendantsInstances = {plr.Character} end
    end
    plr.CharacterAdded:Connect(updateRayParams)
    if plr.Character then updateRayParams() end

    GOLD_SPEED_MAX = 32
    WALK_SPEED = 16
    NEAR_GOLD_SPEED = 26
    SPEED_VARIANCE = 0.05
    SPEED_CHANGE_INTERVAL = 0.5
    lastSpeedChange = tick()
    currentSpeedMultiplier = 1

    function getRandomizedSpeed(baseSpeed)
        if tick() - lastSpeedChange > SPEED_CHANGE_INTERVAL then
            if baseSpeed <= 0 then return baseSpeed end
            local minSpeed = baseSpeed - 0.5
            local maxSpeed = baseSpeed
            local chosenSpeed = minSpeed + (math.random() * (maxSpeed - minSpeed))
            currentSpeedMultiplier = chosenSpeed / baseSpeed
            lastSpeedChange = tick()
        end
        return baseSpeed * currentSpeedMultiplier
    end

    function hasLineOfSight(startPos, endPos)
        local direction = (endPos - startPos)
        local distance = direction.Magnitude
        if distance < 1 then return true end
        local rayResult = workspace:Raycast(startPos + Vector3.new(0, 2, 0), direction, rayParams)
        if rayResult then
            local hitDist = (rayResult.Position - startPos).Magnitude
            if hitDist < (distance * 0.9) then return false end
        end
        return true
    end

    function wouldTweenHitTerrain(startPos, endPos)
        local sampleCount = 3
        local direction = (endPos - startPos)
        for i = 0, sampleCount do
            local t = i / sampleCount
            local samplePos = startPos + (direction * t)
            local ray = workspace:Raycast(samplePos, Vector3.new(0, -5, 0), rayParams)
            if not ray then continue end
            if ray and samplePos.Y < ray.Position.Y then return true, samplePos end
        end
        return false
    end

    function isPathClearToTarget(startPos, endPos)
        local direction = (endPos - startPos)
        local distance = direction.Magnitude
        if distance < 1 then return true end
        direction = direction.Unit
        local rayOrigin = startPos + Vector3.new(0, 2, 0)
        local rayDirection = (endPos + Vector3.new(0, 2, 0)) - rayOrigin
        local ray = workspace:Raycast(rayOrigin, rayDirection, rayParams)
        if ray then
            local hitDistance = (ray.Position - rayOrigin).Magnitude
            local targetDistance = (endPos - startPos).Magnitude
            if hitDistance < (targetDistance * 0.9) then return false, ray.Position end
        end
        return true
    end

    function hasGroundBeneath(position)
        local ray = workspace:Raycast(position, Vector3.new(0, -100, 0), rayParams)
        if ray then
            local hitPart = ray.Instance
            if hitPart and hitPart:IsA("BasePart") then
                local distance = (position - ray.Position).Magnitude
                return true, distance, ray.Position
            end
        end
        return false, 999, nil
    end

    function isAboveWater(position)
        if position.Y > 100 then return false end
        local ray = workspace:Raycast(position, Vector3.new(0, -200, 0), rayParams)
        if ray and ray.Instance and ray.Instance:IsA("Terrain") then
            local region = Region3.new(ray.Position - Vector3.new(4, 4, 4), ray.Position + Vector3.new(4, 4, 4))
            region = region:ExpandToGrid(4)
            local materials, sizes = workspace.Terrain:ReadVoxels(region, 4)
            local size = materials.Size
            for x = 1, size.X do
                for y = 1, size.Y do
                    for z = 1, size.Z do
                        if materials[x][y][z] == Enum.Material.Water then return true end
                    end
                end
            end
        end
        return false
    end

    function findNearestAccessibleWaypoint(currentPos)
        if Settings.recordedPositions and #Settings.recordedPositions > 0 then
            local biasCandidates = {}
            table.insert(biasCandidates, currentWaypoint)
            local prev = currentWaypoint - 1
            if prev < 1 then prev = #Settings.recordedPositions end
            if prev ~= currentWaypoint then table.insert(biasCandidates, prev) end

            for _, idx in ipairs(biasCandidates) do
                local pos = Settings.recordedPositions[idx]
                if pos then
                    local waypoint = Vector3.new(pos.X, pos.Y, pos.Z)
                    local dist = (waypoint - currentPos).Magnitude
                    if dist < 60 then
                        local hasLOS = hasLineOfSight(currentPos, waypoint)
                        local wouldHitTerrain = wouldTweenHitTerrain(currentPos, waypoint)
                        if hasLOS and not wouldHitTerrain then
                            return idx, dist, true
                        end
                    end
                end
            end
        end

        local closestIndex = currentWaypoint
        local closestDist = math.huge
        local foundAccessible = false
        if not Settings.recordedPositions or #Settings.recordedPositions == 0 then return currentWaypoint, math.huge, false end
        for idx, pos in ipairs(Settings.recordedPositions) do
            if pos and pos.X and pos.Y and pos.Z then
                local waypoint = Vector3.new(pos.X, pos.Y, pos.Z)
                local dist = (waypoint - currentPos).Magnitude
                if dist < closestDist then
                    if dist > 150 then continue end
                    local hasLOS = hasLineOfSight(currentPos, waypoint)
                    local wouldHitTerrain = wouldTweenHitTerrain(currentPos, waypoint)
                    if hasLOS and not wouldHitTerrain then
                        closestDist = dist
                        closestIndex = idx
                        foundAccessible = true
                    end
                end
            end
        end
        if not foundAccessible then
            closestDist = math.huge
            for idx, pos in ipairs(Settings.recordedPositions) do
                if pos and pos.X and pos.Y and pos.Z then
                    local waypoint = Vector3.new(pos.X, pos.Y, pos.Z)
                    local dist = (waypoint - currentPos).Magnitude
                    if dist < closestDist then closestDist = dist closestIndex = idx end
                end
            end
        end
        return closestIndex, closestDist, foundAccessible
    end

    function createAlignPosition(hrp)
        if alignPosition then alignPosition:Destroy() end
        if alignAttachment0 then alignAttachment0:Destroy() end
        if alignAttachment1 then alignAttachment1:Destroy() end
        alignAttachment0 = Instance.new("Attachment") alignAttachment0.Parent = hrp
        alignAttachment1 = Instance.new("Attachment") alignAttachment1.Parent = workspace.Terrain
        alignPosition = Instance.new("AlignPosition")
        alignPosition.Attachment0 = alignAttachment0
        alignPosition.Attachment1 = alignAttachment1
        alignPosition.MaxForce = 400000
        alignPosition.MaxVelocity = 100
        alignPosition.Responsiveness = 200
        alignPosition.ApplyAtCenterOfMass = true
        alignPosition.Parent = hrp
        return alignPosition, alignAttachment1
    end

    function removeAlignPosition()
        if alignPosition then alignPosition:Destroy() alignPosition = nil end
        if alignAttachment0 then alignAttachment0:Destroy() alignAttachment0 = nil end
        if alignAttachment1 then alignAttachment1:Destroy() alignAttachment1 = nil end
    end

    function removeBodyVelocity(hrp)
        local bv = hrp:FindFirstChild("CircuitBodyVelocity")
        if bv then bv:Destroy() end
        local bg = hrp:FindFirstChild("CircuitBodyGyro")
        if bg then bg:Destroy() end
    end

    function tweenToWaypoint(hrp, hum, target, speed)
        removeBodyVelocity(hrp)
        hum:ChangeState(Enum.HumanoidStateType.Freefall)
        if not alignPosition then createAlignPosition(hrp) end
        alignAttachment1.WorldPosition = target
        alignPosition.MaxVelocity = speed
        isTweening = true
    end

    function walkToWaypoint(hrp, hum, target, speed)
        local bv = hrp:FindFirstChild("CircuitBodyVelocity")
        local bg = hrp:FindFirstChild("CircuitBodyGyro")
        if not bv then bv = Instance.new("BodyVelocity") bv.Name = "CircuitBodyVelocity" bv.Parent = hrp end
        if not bg then bg = Instance.new("BodyGyro") bg.Name = "CircuitBodyGyro" bg.MaxTorque = Vector3.new(math.huge, math.huge, math.huge) bg.P = 9000 bg.Parent = hrp end
        local direction = (target - hrp.Position)
        local flatDirection = Vector3.new(direction.X, 0, direction.Z)
        if flatDirection.Magnitude > 0 then
            flatDirection = flatDirection.Unit
            bv.MaxForce = Vector3.new(math.huge, 0, math.huge)
            bv.Velocity = flatDirection * speed
            local lookDirection = Vector3.new(direction.X, 0, direction.Z)
            if lookDirection.Magnitude > 0 then
                lookDirection = lookDirection.Unit
                bg.CFrame = CFrame.new(hrp.Position, hrp.Position + lookDirection)
            end
        end
        if tick() % 0.5 < 0.05 then hum:MoveTo(target) end
    end

    antiFlipGyro = nil
    function enableAntiFlip(hrp)
        if not antiFlipGyro then
            antiFlipGyro = Instance.new("BodyGyro")
            antiFlipGyro.Name = "AntiFlipGyro"
            antiFlipGyro.MaxTorque = Vector3.new(math.huge, 0, math.huge)
            antiFlipGyro.P = 9000
            antiFlipGyro.CFrame = CFrame.new()
            antiFlipGyro.Parent = hrp
        end
    end
    function disableAntiFlip() if antiFlipGyro then antiFlipGyro:Destroy() antiFlipGyro = nil end end

    restoreCollision = function()
        if plr.Character then
            local character = plr.Character
            local hum = character:FindFirstChild("Humanoid")
            local hrp = character:FindFirstChild("HumanoidRootPart")
            for _, part in pairs(character:GetDescendants()) do
                if part:IsA("BasePart") then
                    local wanted = originalCollision[part]
                    if wanted ~= nil then part.CanCollide = wanted end
                end
            end
            if hum then hum:ChangeState(Enum.HumanoidStateType.Running) hum.PlatformStand = false hum.Sit = false hum.AutoRotate = true end
            if hrp then hrp.Velocity = Vector3.new(0, 0, 0) hrp.RotVelocity = Vector3.new(0, 0, 0) end
        end
    end

    movementConnection = nil
    walkAttemptTimer = 0
    maxWalkAttemptTime = 3
    stuckCheckWaypoint = nil
    stuckCheckStartDistance = nil
    stuckCheckTimer = 0
    STUCK_CHECK_INTERVAL = 3
    MINIMUM_PROGRESS = 2
    waterTweenActive = false
    positionHistory = {}
    maxHistorySize = 5

    noclipTimer = 0
    local noclipWorldParts = {}

    function disableWorldCollision(part)
        if not part or not part:IsA("BasePart") then return end
        if noclipWorldParts[part] ~= nil then return end
        noclipWorldParts[part] = part.CanCollide
        part.CanCollide = false
    end

    function restoreWorldNoclip()
        for part, wanted in pairs(noclipWorldParts) do
            if part and part.Parent then
                part.CanCollide = wanted
            end
        end
        noclipWorldParts = {}
    end

    function noclip()
        if not Settings.GoldNoclip and not isTweening then return end
        local waitTime = 0.15
        if Settings.GoldNoclip and UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
            waitTime = 0.3
        end
        if tick() - noclipTimer < waitTime then return end
        noclipTimer = tick()
        if plr.Character then
            local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
            for _, part in pairs(plr.Character:GetDescendants()) do
                if part:IsA("BasePart") and part.CanCollide then
                    if isTweening then
                        part.CanCollide = false
                    else
                        if not (part.Name:find("Leg") or part.Name:find("Foot")) then
                            part.CanCollide = false
                        end
                    end
                end
            end
            if Settings.GoldNoclip and hrp then
                pcall(function()
                    local hrpPos = hrp.Position
                    local radiusSq = 55 * 55
                    local resources = getWorkspaceResources()
                    if resources then
                        for _, model in ipairs(resources:GetChildren()) do
                            if model.Name == "Old Boards" then
                                local union = model:FindFirstChild("Union")
                                if union and union:IsA("BasePart") then
                                    local d = union.Position - hrpPos
                                    if d.X * d.X + d.Y * d.Y + d.Z * d.Z <= radiusSq then
                                        disableWorldCollision(union)
                                    end
                                end
                            end
                        end
                    end
                    local deployables = getWorkspaceDeployables()
                    if deployables then
                        for _, item in ipairs(deployables:GetChildren()) do
                            local pos
                            if item:IsA("BasePart") then
                                pos = item.Position
                            elseif item:IsA("Model") then
                                local ok, pivotPos = pcall(function() return item:GetPivot().Position end)
                                if ok then pos = pivotPos end
                            end
                            if pos then
                                local d = pos - hrpPos
                                if d.X * d.X + d.Y * d.Y + d.Z * d.Z <= 40 * 40 then
                                    if item:IsA("BasePart") then
                                        disableWorldCollision(item)
                                    else
                                        for _, p in ipairs(item:GetDescendants()) do
                                            if p:IsA("BasePart") then disableWorldCollision(p) end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end)
            end
        end
    end

    function startMovementEngine()
        if movementConnection then return end
        positionHistory = {}
        local lastFramePos = nil
        local isWaitingForDelay = false
        local delayStartTime = 0
        local goldWaitNode = nil

        local function isGoldNodeModel(m)
            if not m or not m:IsA("Model") then return false end
            local lname = m.Name:lower()
            if lname:find("gold node", 1, true) or m:GetAttribute("EntityID") == 422 then return true end
            if lname:find("gold", 1, true) and (m.Parent == workspace:FindFirstChild("Resources") or m.Parent == workspace:FindFirstChild("Mounds")) then
                return true
            end
            return false
        end

        local function findNearbyGoldNode(pos, radius)
            local ignore = { workspace.Terrain }
            local playersFolder = workspace:FindFirstChild("Players")
            if playersFolder then table.insert(ignore, playersFolder) end
            local itemsFolder = workspace:FindFirstChild("Items")
            if itemsFolder then table.insert(ignore, itemsFolder) end
            if plr.Character then table.insert(ignore, plr.Character) end
            for _, o in ipairs(game:GetService("CollectionService"):GetTagged("Contents")) do table.insert(ignore, o) end
            local params = OverlapParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = ignore
            local side = radius * 2 + 4
            local parts = workspace:GetPartBoundsInBox(CFrame.new(pos), Vector3.new(side, side, side), params)
            local best, bestDist, seen = nil, radius, {}
            for _, part in ipairs(parts) do
                local m = part
                while m and m ~= workspace do
                    if m:IsA("Model") and not seen[m] then
                        seen[m] = true
                        if isGoldNodeModel(m) then

                            local d
                            local okB, bcf, bsize = pcall(function() return m:GetBoundingBox() end)
                            if okB and bcf and bsize then
                                local lp = bcf:PointToObjectSpace(pos)
                                local h = bsize / 2
                                d = Vector3.new(math.max(math.abs(lp.X) - h.X, 0), math.max(math.abs(lp.Y) - h.Y, 0), math.max(math.abs(lp.Z) - h.Z, 0)).Magnitude
                            else
                                local okP, piv = pcall(function() return m:GetPivot().Position end)
                                if okP then d = (piv - pos).Magnitude end
                            end
                            if d and d <= bestDist then best, bestDist = m, d end
                        end
                    end
                    m = m.Parent
                end
            end
            return best, bestDist
        end

        local lastDiagTick = 0
        local goldLogAt = {}
        local function diagnoseGold(pos, radius)
            if tick() - lastDiagTick < 3 then return end
            lastDiagTick = tick()
            local ignore = { workspace.Terrain }
            if plr.Character then table.insert(ignore, plr.Character) end
            local playersFolder = workspace:FindFirstChild("Players")
            if playersFolder then table.insert(ignore, playersFolder) end
            local params = OverlapParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = ignore
            local okS, parts = pcall(function()
                return workspace:GetPartBoundsInBox(CFrame.new(pos), Vector3.new(120, 120, 120), params)
            end)
            if not okS then return end
            local best, bestD, bestPart = nil, math.huge, nil
            for _, part in ipairs(parts) do
                local m = part
                while m and m ~= workspace do
                    if m.Name:lower():find("gold", 1, true) then
                        local d = (part.Position - pos).Magnitude
                        if d < bestD then best, bestD, bestPart = m, d, part end
                        break
                    end
                    m = m.Parent
                end
            end
            if best then
                print(string.format("[GoldDelay] NOT detected (radius %d). Nearest 'gold': %s [%s] parent=%s at %.1f studs, height dy=%.1f",
                radius, best.Name, best.ClassName, best.Parent and best.Parent.Name or "?", bestD, bestPart.Position.Y - pos.Y))
            else
                print(string.format("[GoldDelay] NOT detected (radius %d). Nothing with 'gold' in its name within 60 studs", radius))
            end
        end
        local lastDecisionTick = 0
        local cachedShouldTween = false
        local cachedTweenReason = ""
        local cachedWalkSpeed = 20
        movementConnection = runs.Heartbeat:Connect(function(deltaTime)
            if not Settings.GoldCircuitEnabled then
                if movementConnection then movementConnection:Disconnect() movementConnection = nil end
                local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                if hrp then removeBodyVelocity(hrp) end
                local hum0 = plr.Character and plr.Character:FindFirstChild("Humanoid")
                if hum0 then hum0.WalkSpeed = Settings.WalkSpeed or 16 end
                if hrp and not isTweening then table.insert(positionHistory, hrp.Position) if #positionHistory > maxHistorySize then table.remove(positionHistory, 1) end end
                restoreCollision()
                isTweening = false walkingToWaypoint = false walkAttemptTimer = 0 stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0 isWaitingForWaypoint = false
                isWaitingForDelay = false delayStartTime = 0 goldWaitNode = nil
                lastFramePos = nil
                return
            end

            if #Settings.recordedPositions == 0 then return end
            local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            local hum = plr.Character and plr.Character:FindFirstChild("Humanoid")
            if not hrp or not hum then return end

            local currentPos = hrp.Position
            if lastFramePos then
                local distMoved = (currentPos - lastFramePos).Magnitude
                if distMoved > 10 then
                    local closestIndex, closestDist = findNearestAccessibleWaypoint(currentPos)
                    if closestIndex then
                        currentWaypoint = closestIndex
                        walkingToWaypoint = false
                        isTweening = false
                        if alignPosition then removeAlignPosition() end
                        if hum then hum:ChangeState(Enum.HumanoidStateType.Running) end
                        walkAttemptTimer = 0
                    end
                end
            end
            lastFramePos = currentPos

            enableAntiFlip(hrp)
            if (hum.PlatformStand or hum.Sit or hum:GetState() == Enum.HumanoidStateType.FallingDown or hum:GetState() == Enum.HumanoidStateType.Ragdoll) and not isTweening then
                hum.PlatformStand = false hum.Sit = false hum:ChangeState(Enum.HumanoidStateType.Running)
            end
            if currentWaypoint > #Settings.recordedPositions then currentWaypoint = 1 walkingToWaypoint = false walkAttemptTimer = 0 removeBodyVelocity(hrp) removeAlignPosition() isTweening = false if hum then hum:ChangeState(Enum.HumanoidStateType.Running) hum.PlatformStand = false end stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0 isWaitingForWaypoint = false return end
            local targetPos = Settings.recordedPositions[currentWaypoint]
            if not targetPos then currentWaypoint = 1 return end
            local target = Vector3.new(targetPos.X, targetPos.Y, targetPos.Z)
            local currentPos = hrp.Position
            local direction = (target - currentPos)
            local distance = direction.Magnitude
            if walkingToWaypoint and not isTweening then local velocity = hrp.Velocity.Magnitude if velocity < 0.5 and distance > 5 then walkAttemptTimer = walkAttemptTimer + deltaTime if walkAttemptTimer > 1.0 then shouldTween = true walkingToWaypoint = false walkAttemptTimer = 0 end else if velocity > 1 then walkAttemptTimer = 0 end end end
            if not isTweening then
                if stuckCheckWaypoint ~= currentWaypoint then stuckCheckWaypoint = currentWaypoint stuckCheckStartDistance = distance stuckCheckTimer = 0 else
                    stuckCheckTimer = stuckCheckTimer + deltaTime
                    if stuckCheckTimer >= STUCK_CHECK_INTERVAL then
                        local progressMade = stuckCheckStartDistance - distance
                        if progressMade < MINIMUM_PROGRESS then
                            local closestIndex, closestDist, foundAccessible = findNearestAccessibleWaypoint(hrp.Position)
                            if closestIndex and closestIndex ~= currentWaypoint and foundAccessible then currentWaypoint = closestIndex else currentWaypoint = currentWaypoint + 1 end
                            walkingToWaypoint = false walkAttemptTimer = 0 removeBodyVelocity(hrp) removeAlignPosition() positionHistory = {} stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0 task.wait(0.5) return
                        else stuckCheckStartDistance = distance stuckCheckTimer = 0 end
                    end
                end
            end
            if distance <= 3 then

                local currentWPData = Settings.recordedPositions[currentWaypoint]
                if currentWPData and currentWPData.waitTime and currentWPData.waitTime > 0 then
                    if not isWaitingForWaypoint then
                        isWaitingForWaypoint = true
                        waypointWaitStartTime = tick()
                        if isTweening then removeAlignPosition() isTweening = false hum:ChangeState(Enum.HumanoidStateType.Running) if not Settings.GoldNoclip then restoreCollision() end end
                        removeBodyVelocity(hrp)
                        hrp.Velocity = Vector3.new(0,0,0)
                        hum:MoveTo(hrp.Position)
                        return
                    else
                        if tick() - waypointWaitStartTime < currentWPData.waitTime then
                            return
                        else
                            isWaitingForWaypoint = false
                        end
                    end
                else
                    isWaitingForWaypoint = false
                end

                if not isWaitingForDelay then
                    local foundGold = false
                    goldWaitNode = nil
                    local searchRadius = tonumber(Settings.GoldDetectRange) or 13
                    local nodeModel, nodeDist = findNearbyGoldNode(hrp.Position, searchRadius)
                    if nodeModel then
                        foundGold = true
                        goldWaitNode = nodeModel
                        local now = tick()
                        if not goldLogAt[nodeModel] or now - goldLogAt[nodeModel] > 3 then
                            goldLogAt[nodeModel] = now
                            print(string.format("[GoldDelay] gold node detectado: %s a %.1f studs", nodeModel.Name, nodeDist))
                        end
                    else
                        local checkParts = workspace:GetPartBoundsInRadius(hrp.Position, searchRadius)
                        for _, p in pairs(checkParts) do
                            local parentIsGold = p.Parent and (p.Parent.Name:lower():find("gold node") or p.Parent:GetAttribute("EntityID") == 422)
                            local nameMatch = p.Name:lower():find("gold node") or parentIsGold
                            if nameMatch then
                                foundGold = true
                                goldWaitNode = parentIsGold and p.Parent or p
                                break
                            end
                        end
                    end

                    if not foundGold then diagnoseGold(hrp.Position, searchRadius) end

                    print(string.format("[GoldDelay] waypoint %d | radius=%s | wait until mined=%s | delay=%s | max=%s | gold=%s",
                        currentWaypoint, tostring(searchRadius), tostring(Settings.GoldWaitUntilMined),
                        tostring(Settings.GoldDelay), tostring(Settings.GoldMaxWait),
                    foundGold and tostring(goldWaitNode and goldWaitNode.Name) or "not found"))

                    if foundGold and (Settings.GoldDelay > 0 or Settings.GoldWaitUntilMined) then
                        isWaitingForDelay = true
                        delayStartTime = tick()
                        if isTweening then removeAlignPosition() isTweening = false hum:ChangeState(Enum.HumanoidStateType.Running) if not Settings.GoldNoclip then restoreCollision() end end
                        removeBodyVelocity(hrp)
                        hrp.Velocity = Vector3.new(0,0,0)
                        return
                    end
                else
                    local waited = tick() - delayStartTime

                    local stillMining = Settings.GoldWaitUntilMined
                        and goldWaitNode ~= nil
                        and goldWaitNode.Parent ~= nil
                        and goldWaitNode:IsDescendantOf(workspace)
                        and waited < (tonumber(Settings.GoldMaxWait) or 20)
                    if waited < Settings.GoldDelay or stillMining then
                        return
                    else
                        print(string.format("[GoldDelay] wait finished after %.1fs | node still on map=%s",
                        waited, tostring(goldWaitNode ~= nil and goldWaitNode.Parent ~= nil)))
                        isWaitingForDelay = false
                        goldWaitNode = nil
                    end
                end

                local nextIndex = currentWaypoint + 1
                if nextIndex > #Settings.recordedPositions then nextIndex = 1 end
                local currentAboveWater = Settings.WaterTweenEnabled and (isAboveWater(currentPos) or isAboveWater(target))
                local nextAboveWater = false
                local nextPosData = Settings.recordedPositions[nextIndex]
                if nextPosData then local nextVec = Vector3.new(nextPosData.X, nextPosData.Y, nextPosData.Z) nextAboveWater = Settings.WaterTweenEnabled and isAboveWater(nextVec) end
                currentWaypoint = nextIndex walkingToWaypoint = false walkAttemptTimer = 0 stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0 isWaitingForWaypoint = false
                if isTweening and nextPosData then local nextTarget = Vector3.new(nextPosData.X, nextPosData.Y, nextPosData.Z) tweenToWaypoint(hrp, hum, nextTarget, getRandomizedSpeed(WALK_SPEED)) waterTweenActive = true else
                    if isTweening then removeAlignPosition() isTweening = false hum:ChangeState(Enum.HumanoidStateType.Running) if not Settings.GoldNoclip then restoreCollision() end else removeBodyVelocity(hrp) end waterTweenActive = false
                end
                return
            end
            if #positionHistory >= 3 and not isTweening then local previousPos = positionHistory[#positionHistory - 1] if previousPos then local horizontalPrev = Vector2.new(previousPos.X, previousPos.Z) local horizontalCurrent = Vector2.new(currentPos.X, currentPos.Z) local snapDistance = (horizontalCurrent - horizontalPrev).Magnitude if snapDistance > 10 then local closestIndex, closestDist = findNearestAccessibleWaypoint(hrp.Position) if closestIndex and closestIndex ~= currentWaypoint then currentWaypoint = closestIndex else currentWaypoint = currentWaypoint + 1 end positionHistory = {} walkingToWaypoint = false walkAttemptTimer = 0 removeBodyVelocity(hrp) removeAlignPosition() isTweening = false stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0 task.wait(0.5) return end end end
            if isTweening then
                noclip()
                waterTweenActive = waterTweenActive or (Settings.WaterTweenEnabled and isAboveWater(currentPos))
                if alignPosition then alignPosition.MaxVelocity = getRandomizedSpeed(WALK_SPEED) end
                if stuckCheckStartDistance == nil then stuckCheckStartDistance = distance stuckCheckTimer = 0 end
                stuckCheckTimer = stuckCheckTimer + deltaTime
                if stuckCheckTimer > 5.0 then local progressMade = stuckCheckStartDistance - distance if progressMade < 1 then isTweening = false hum:ChangeState(Enum.HumanoidStateType.Running) removeAlignPosition() stuckCheckTimer = 0 else stuckCheckStartDistance = distance stuckCheckTimer = 0 end end
                return
            end
            if tick() - lastDecisionTick > 0.15 then
                lastDecisionTick = tick()
                local baseWalkSpeed = Settings.WalkSpeedEnabled and Settings.WalkSpeed or WALK_SPEED
                local walkSpeed = baseWalkSpeed
                local goldFound = false
                local nearbyParts = workspace:GetPartBoundsInRadius(hrp.Position, 2) for _, part in pairs(nearbyParts) do local nameMatch = part.Name:lower():find("gold node") or (part.Parent and part.Parent.Name:lower():find("gold node")) if nameMatch then goldFound = true break end end
                if not goldFound then local targetParts = workspace:GetPartBoundsInRadius(target, 2) for _, part in pairs(targetParts) do local nameMatch = part.Name:lower():find("gold node") or (part.Parent and part.Parent.Name:lower():find("gold node")) if nameMatch then goldFound = true break end end end
                if goldFound then walkSpeed = NEAR_GOLD_SPEED end
                cachedWalkSpeed = getRandomizedSpeed(walkSpeed)

                cachedShouldTween = false
                cachedTweenReason = ""

                if Settings.TweenOnly then
                    cachedShouldTween = true
                    cachedTweenReason = "Forced"
                else
                    local heightDiff = target.Y - currentPos.Y
                    local horizontalDist = math.sqrt((target.X - currentPos.X)^2 + (target.Z - currentPos.Z)^2)
                    local wouldHitTerrain, hitPoint = wouldTweenHitTerrain(currentPos, target)

                    if wouldHitTerrain then cachedShouldTween = false elseif heightDiff < -2 then cachedShouldTween = false else
                        local pathClear, hitPos = isPathClearToTarget(currentPos, target)
                        if not pathClear then cachedShouldTween = true cachedTweenReason = "Path blocked" end
                        if heightDiff > 6 and horizontalDist < 10 then cachedShouldTween = true cachedTweenReason = "Steep climb" end
                        local hasGround, groundDistance = hasGroundBeneath(target)
                        if not hasGround or groundDistance > 15 then cachedShouldTween = true cachedTweenReason = "No ground" end
                        if isAboveWater(target) then cachedShouldTween = true cachedTweenReason = "Water" waterTweenActive = true end
                        local directionToTarget = (target - currentPos).Unit
                        local rayToTarget = workspace:Raycast(currentPos, directionToTarget * distance, rayParams)
                        if rayToTarget and rayToTarget.Instance and not rayToTarget.Instance:IsDescendantOf(plr.Character) then cachedShouldTween = true cachedTweenReason = "Wall" end
                    end
                end
            end

            if walkingToWaypoint then
                walkAttemptTimer = walkAttemptTimer + deltaTime
                if walkAttemptTimer > maxWalkAttemptTime then
                    local horizontalDist = math.sqrt((target.X - currentPos.X)^2 + (target.Z - currentPos.Z)^2)
                    local startDist = (Vector3.new(targetPos.X, currentPos.Y, targetPos.Z) - currentPos).Magnitude
                    if startDist > horizontalDist - 5 then cachedShouldTween = true cachedTweenReason = "Stuck walking" walkAttemptTimer = 0 end
                end
            end

            hum.WalkSpeed = Settings.WalkSpeed or cachedWalkSpeed

            if cachedShouldTween then
                if cachedTweenReason == "Water" then waterTweenActive = true end
                walkingToWaypoint = false walkAttemptTimer = 0 stuckCheckStartDistance = distance stuckCheckTimer = 0
                tweenToWaypoint(hrp, hum, target, cachedWalkSpeed)
            else
                if not walkingToWaypoint then walkingToWaypoint = true walkAttemptTimer = 0 end
                walkToWaypoint(hrp, hum, target, cachedWalkSpeed)
            end
        end)
    end

    local goldNoclipActive = false
    do
        local old = __V_RUNTIME.connections["goldNoclip"]
        if old and old.Disconnect then
            pcall(function() old:Disconnect() end)
            __V_RUNTIME.connections["goldNoclip"] = nil
        end
    end
    function startGoldNoclip()
        if goldNoclipActive then return end
        goldNoclipActive = true
        task.spawn(function()
            local RunService = game:GetService("RunService")
            local connection
            connection = RunService.Heartbeat:Connect(function()
                if not Settings.GoldNoclip then
                    connection:Disconnect()
                    return
                end
                noclip()
            end)
            trackConnection("goldNoclip", connection)
            while Settings.GoldNoclip do
                task.wait(0.5)
            end
            if connection then connection:Disconnect() end
            __V_RUNTIME.connections["goldNoclip"] = nil
            goldNoclipActive = false
            restoreWorldNoclip()
            restoreCollision()
        end)
    end

    function getToolSlot(toolName)
        local GameUtil = nil
        pcall(function() GameUtil = require(game:GetService("ReplicatedStorage").Modules.GameUtil) end)
        if not GameUtil then return nil end
        local toolbar = GameUtil.Data.toolbar
        if not toolbar then return nil end
        for i = 1, 6 do
            if toolbar[i] and toolbar[i].name == toolName then
                return i
            end
        end
        return nil
    end

    function equipItemPacket(name)
        if ByteNetReliable then
            local slot = getToolSlot(name)
            if slot then
                local equipPacketId = getPacketId("EquipTool")
                if not equipPacketId then return end
                local b = buffer.create(4)
                buffer.writeu8(b, 0, 0)
                buffer.writeu8(b, 1, equipPacketId)
                buffer.writeu16(b, 2, slot)
                ByteNetReliable:FireServer(b)
            else
                if plr.Character then
                    local tool = plr.Backpack:FindFirstChild(name)
                    if tool then plr.Character.Humanoid:EquipTool(tool) end
                end
            end
        else
            if plr.Character then
                local tool = plr.Backpack:FindFirstChild(name)
                if tool then plr.Character.Humanoid:EquipTool(tool) end
            end
        end
    end

    function isToolEquipped(toolName)
        local playersFolder = workspace:FindFirstChild("Players")
        if playersFolder then
            local plrFolder = playersFolder:FindFirstChild(plr.Name)
            if plrFolder then
                local toolsFolder = plrFolder:FindFirstChild("Tools")
                if toolsFolder and toolsFolder:FindFirstChild(toolName) then
                    return true
                end
            end
        end
        if plr.Character and plr.Character:FindFirstChild(toolName) then
            return true
        end
        return false
    end

    function isAnyToolEquipped()
        local playersFolder = workspace:FindFirstChild("Players")
        if playersFolder then
            local plrFolder = playersFolder:FindFirstChild(plr.Name)
            if plrFolder then
                local toolsFolder = plrFolder:FindFirstChild("Tools")
                if toolsFolder and #toolsFolder:GetChildren() > 0 then
                    return true
                end
            end
        end
        if plr.Character and plr.Character:FindFirstChildOfClass("Tool") then
            return true
        end
        return false
    end

    local goldActive = false
    function stopGoldCircuit()
        Settings.GoldCircuitEnabled = false
        if movementConnection then
            movementConnection:Disconnect()
            movementConnection = nil
        end
        local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if hrp then
            removeBodyVelocity(hrp)
            removeAlignPosition()
        end
        if restoreCollision then restoreCollision() end
        local hum0 = plr.Character and plr.Character:FindFirstChild("Humanoid")
        if hum0 then hum0.WalkSpeed = Settings.WalkSpeed or 16 end
        isTweening = false
        walkingToWaypoint = false
        goldActive = false
        walkAttemptTimer = 0
        stuckCheckWaypoint = nil
        stuckCheckStartDistance = nil
        stuckCheckTimer = 0
        isWaitingForWaypoint = false
        isWaitingForDelay = false
        delayStartTime = 0
        lastFramePos = nil
    end

    function startGoldCircuit()
        if goldActive then return end
        goldActive = true
        Settings.GoldSpeed = math.clamp(tonumber(Settings.GoldSpeed) or 16, 1, GOLD_SPEED_MAX)
        Settings.GoldDelay = math.max(tonumber(Settings.GoldDelay) or 0, 0)
        WALK_SPEED = Settings.GoldSpeed

        local res = getWorkspaceResources()
        if res then
            for _, v in ipairs(res:GetChildren()) do
                if v.Name == "Old Boards" then
                    v:Destroy()
                end
            end
        end

        updateRayParams()
        local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if hrp and Settings.recordedPositions and #Settings.recordedPositions > 0 then
            local closestIndex = 1
            local closestDist = math.huge
            for idx, pos in ipairs(Settings.recordedPositions) do
                local waypoint = Vector3.new(pos.X, pos.Y, pos.Z)
                local dist = (waypoint - hrp.Position).Magnitude
                if dist < closestDist then
                    closestDist = dist
                    closestIndex = idx
                end
            end
            currentWaypoint = closestIndex
        end
        startMovementEngine()

        if Settings.GoldAutoEquip then
            startGoldEquipManager()
        end

        task.spawn(function()
            while Settings.GoldCircuitEnabled do task.wait(0.5) end
            goldActive = false
        end)
    end

    do
        WaypointUI:AddLabel("Gold Farm")
        WaypointUI:AddToggle("Start Tween", false, function(v)
            Settings.GoldCircuitEnabled = v
            HomeSync(v)
            if v then
                startGoldCircuit()
            else
                stopGoldCircuit()
            end
        end)
        WaypointUI:AddSlider("Tween Speed", 1, GOLD_SPEED_MAX, math.clamp(tonumber(Settings.GoldSpeed) or 16, 1, GOLD_SPEED_MAX), 1, function(v)
            Settings.GoldSpeed = math.clamp(tonumber(v) or 16, 1, GOLD_SPEED_MAX)
            WALK_SPEED = Settings.GoldSpeed
        end)
        WaypointUI:AddSlider("Gold Delay", 0, 2, math.max(tonumber(Settings.GoldDelay) or 0, 0), 0.01, function(v)
            Settings.GoldDelay = math.max(tonumber(v) or 0, 0)
        end)
        WaypointUI:AddToggle("Gold Wait Until Mined", Settings.GoldWaitUntilMined, function(v)
            Settings.GoldWaitUntilMined = v == true
        end)
        WaypointUI:AddSlider("Gold Max Wait", 3, 60, Settings.GoldMaxWait, 1, function(v)
            Settings.GoldMaxWait = v
        end)
        WaypointUI:AddSlider("Gold Detect Range", 5, 80, Settings.GoldDetectRange, 1, function(v)
            Settings.GoldDetectRange = v
        end)
        WaypointUI:AddToggle("Visual Waypoints", false, function(v)
            Settings.GoldVisual = v
            updateVisualNodes()
        end)
        WaypointUI:AddToggle("Tween Only (Recommended)", false, function(v)
            Settings.TweenOnly = v
        end)
    end

    do
        WaypointUI:AddButton("5NodeTween", function()
            Settings.recordedPositions = {
                { Y = -3.000000476837158, X = 950.5995483398438, waitTime = 1.04, Z = -1387.773681640625 },
                { Y = -2.826885938644409, X = 969.7044067382813, waitTime = 1.04, Z = -1409.90087890625 },
                { Y = -2.7845659255981447, X = 948.4840698242188, waitTime = 1.04, Z = -1432.767578125 },
                { Y = -1.1912038326263428, X = 912.9176635742188, waitTime = 1.04, Z = -1426.2274169921876 },
                { Y = -3.000000238418579, X = 918.389892578125, waitTime = 1.04, Z = -1396.9947509765626 },
            }

            if updateVisualNodes then updateVisualNodes() end
            if WaypointUI.Options.WaypointDropdown and WaypointUI.getWaypointList then
                WaypointUI.Options.WaypointDropdown:SetValues(WaypointUI.getWaypointList())
                WaypointUI.Options.WaypointDropdown:SetValue("None")
            end
        end)

        WaypointUI:AddToggle("Start5NodeFarm", false, function(v)
            Settings.GoldCircuitEnabled = v
            if WaypointUI.Registry["Start Tween"] and WaypointUI.Registry["Start Tween"].SetValue then
                WaypointUI.Registry["Start Tween"].SetValue(v)
            end
            if v then startGoldCircuit() else stopGoldCircuit() end
        end)
    end

end
local okW, errW = pcall(loadWaypoints)
if not okW then
    warn("[Hub] Waypoints: " .. tostring(errW))
    TabWaypoints:AddLabel("Error: " .. tostring(errW))
end

do
    local env = (getgenv and getgenv()) or _G

    local FARM2_FLAGS = { "tp", "chestPick", "delete", "waste", "antiAfk" }

    local function setGoldFarm(on)
        local f2 = env.V_F2
        if f2 and f2.flags then
            for _, key in ipairs(FARM2_FLAGS) do f2.flags[key] = on end
        end
        for _, setter in ipairs({ "setBoo", "setNoclip", "setEquip" }) do
            if StatsActions[setter] then pcall(StatsActions[setter], on) end
        end
    end

    StatsActions.selectChest = function()
        local f2 = env.V_F2
        if f2 and f2.selectChest then f2.selectChest() end
    end

    StatsActions.toggleRoute = function()
        local value = not Settings.GoldCircuitEnabled
        if value then
            setGoldFarm(true)
            Settings.GoldCircuitEnabled = true
            startGoldCircuit()
        else
            Settings.GoldCircuitEnabled = false
            stopGoldCircuit()
            setGoldFarm(false)
        end
    end
end

if okW then
    local okR, errR = pcall(function()
        local Players = game:GetService("Players")
        local UIS = game:GetService("UserInputService")
        local RunService = game:GetService("RunService")
        local HttpService = game:GetService("HttpService")
        local plr = Players.LocalPlayer

        Settings = Settings or {}

        local DEFAULTS = {
            RoutePointGap = 2,
            RoutePingPong = false,
            RouteBanto = true,
            RouteClickAdd = false,
            RouteLightVisuals = false,
            RouteLineStyle = true,
            RouteMaxDots = 300,
            RouteLift = 3,
            RouteVGain = 8,
            RouteMaxVY = 32,
            RouteSmooth = 0,
        }
        for k, v in pairs(DEFAULTS) do
            if Settings[k] == nil then Settings[k] = v end
        end

        local routeDir = 1
        local routeVy = 0
        local mountCollision = {}

        V_BANTO = V_BANTO or { busy = false, last = nil, idleT = 0, lostAt = 0 }
        V_BANTO.busy = false

        local function isBantoSeated(hum)
            return Settings.RouteBanto and hum ~= nil and hum.SeatPart ~= nil
        end

        V_BANTO.restoreMount = function()
            for part in pairs(mountCollision) do
                if part and part.Parent then part.CanCollide = true end
            end
            mountCollision = {}
        end

        local function safeRun(hum)
            if hum and not isBantoSeated(hum) then
                hum:ChangeState(Enum.HumanoidStateType.Running)
            end
        end

        local origNoclip = noclip
        local lastMountNoclip = 0
        noclip = function(...)
            if origNoclip then origNoclip(...) end
            if Settings.RouteBanto and tick() - lastMountNoclip > 0.15 and plr.Character then
                lastMountNoclip = tick()
                local humB = plr.Character:FindFirstChildOfClass("Humanoid")
                local seatB = humB and humB.SeatPart
                local mountB = seatB and seatB:FindFirstAncestorOfClass("Model")
                if mountB and mountB ~= plr.Character then
                    for _, part in ipairs(mountB:GetDescendants()) do
                        if part:IsA("BasePart") and part.CanCollide then
                            mountCollision[part] = true
                            part.CanCollide = false
                        end
                    end
                end
            end
        end

        local origRestore = restoreCollision
        restoreCollision = function(...)
            for part in pairs(mountCollision) do
                if part and part.Parent then part.CanCollide = true end
            end
            mountCollision = {}
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if isBantoSeated(hum) then

                for _, part in pairs(char:GetDescendants()) do
                    if part:IsA("BasePart") then
                        local wanted = originalCollision and originalCollision[part]
                        if wanted ~= nil then part.CanCollide = wanted end
                    end
                end
                return
            end
            if origRestore then return origRestore(...) end
        end

        local seatBV, seatGyro = nil, nil
        local lastSeatDrive = 0
        local bantoVy = 0
        local function cleanupSeatDrive()
            if seatBV then pcall(function() seatBV:Destroy() end) seatBV = nil end
            if seatGyro then pcall(function() seatGyro:Destroy() end) seatGyro = nil end
            bantoVy = 0
        end
        local function driveBantoSeat(hrp, hum, target, dt, speed)
            local seat = hum.SeatPart
            if not seat then return end
            if (seatBV and seatBV.Parent ~= seat) or (seatGyro and seatGyro.Parent ~= seat) then cleanupSeatDrive() end
            if not seatBV then
                seatBV = Instance.new("BodyVelocity")
                seatBV.Name = "_V_BV"
                seatBV.P = 624476
                seatBV.MaxForce = Vector3.new(1e9, 1e9, 1e9)
                seatBV.Velocity = Vector3.new(0, 0, 0)
                seatBV.Parent = seat
            end
            if not seatGyro then
                seatGyro = Instance.new("BodyGyro")
                seatGyro.Name = "_V_GYRO"
                seatGyro.MaxTorque = Vector3.new(1e8, 1e8, 1e8)
                seatGyro.P = 20000
                seatGyro.D = 1000
                seatGyro.CFrame = seat.CFrame
                seatGyro.Parent = seat
            end
            local d = target - hrp.Position
            local flat = Vector3.new(d.X, 0, d.Z)
            local hm = flat.Magnitude
            local vh = Vector3.new(0, 0, 0)
            if hm > 0.05 then vh = flat.Unit * math.min(speed, hm * 20) end

            local dyV = target.Y - hrp.Position.Y
            local maxV = math.max(tonumber(Settings.RouteMaxVY) or 19, 0.1)
            local want = math.clamp(dyV * (tonumber(Settings.RouteVGain) or 8), -maxV, maxV)
            local kk = 1 - math.clamp(tonumber(Settings.RouteSmooth) or 0, 0, 0.95)
            bantoVy = bantoVy + (want - bantoVy) * kk
            seatBV.Velocity = Vector3.new(vh.X, bantoVy, vh.Z)

            local _, ry = seat.CFrame:ToEulerAnglesYXZ()
            seatGyro.CFrame = CFrame.Angles(0, ry, 0)
            lastSeatDrive = tick()
            V_BANTO.lastSeatSpeed = seat.AssemblyLinearVelocity.Magnitude
        end

        RunService.Heartbeat:Connect(function()

            do
                local hB = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
                local sB = hB and hB.SeatPart
                if sB then
                    V_BANTO.lastSeat = sB
                    V_BANTO.last = sB:FindFirstAncestorOfClass("Model")
                    V_BANTO.lostAt = 0
                elseif V_BANTO.last and V_BANTO.lostAt == 0 then
                    V_BANTO.lostAt = tick()
                end
            end
            if not seatBV then return end
            local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
            if not Settings.GoldCircuitEnabled or not isBantoSeated(hum) then
                cleanupSeatDrive()
            elseif tick() - lastSeatDrive > 0.12 then
                seatBV.Velocity = Vector3.new(0, 0, 0)
                bantoVy = 0
            end
        end)

        function tweenToWaypoint(hrp, hum, target, speed)
            if isBantoSeated(hum) then

                if alignPosition then removeAlignPosition() end
                removeBodyVelocity(hrp)
                isTweening = true
                return
            end
            cleanupSeatDrive()
            removeBodyVelocity(hrp)
            if not isBantoSeated(hum) then hum:ChangeState(Enum.HumanoidStateType.Freefall) end
            if not alignPosition then createAlignPosition(hrp) end
            alignAttachment1.WorldPosition = target
            alignPosition.MaxVelocity = speed
            isTweening = true
        end

        function updateVisualNodes()
            local f = workspace:FindFirstChild("GoldNodes")
            if not Settings.GoldVisual then if f then f:Destroy() end return end
            if not f then f = Instance.new("Folder", workspace) f.Name = "GoldNodes" end
            f:ClearAllChildren()

            local positions = Settings.recordedPositions or {}
            local maxDots = math.max(tonumber(Settings.RouteMaxDots) or 300, 10)
            local light = Settings.RouteLightVisuals
            local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            local playerPos = hrp and hrp.Position or Vector3.new(0, 0, 0)

            local indices = {}
            if #positions <= maxDots then
                for i = 1, #positions do indices[i] = i end
            else
                local arr = {}
                for i, pos in ipairs(positions) do
                    arr[#arr + 1] = { i = i, d = (Vector3.new(pos.X, pos.Y, pos.Z) - playerPos).Magnitude }
                end
                table.sort(arr, function(x, y) return x.d < y.d end)
                for k = 1, maxDots do indices[k] = arr[k].i end
            end

            if Settings.RouteLineStyle then
                local inSet = {}
                for _, i in ipairs(indices) do inSet[i] = true end
                local function mk(size, color, transp)
                    local x = Instance.new("Part")
                    x.Size = size
                    x.Anchored = true
                    x.CanCollide = false
                    x.CanQuery = false
                    x.CanTouch = false
                    x.CastShadow = false
                    x.Material = Enum.Material.SmoothPlastic
                    x.Color = color
                    x.Transparency = transp
                    return x
                end
                for _, i in ipairs(indices) do
                    local pos = positions[i]
                    local a = Vector3.new(pos.X, pos.Y, pos.Z)
                    local dot
                    if i == 1 then
                        dot = mk(Vector3.new(0.5, 0.5, 0.5), Color3.fromRGB(230, 75, 75), 0.35)
                    else
                        dot = mk(Vector3.new(0.45, 0.45, 0.45), Color3.fromRGB(255, 230, 80), 0.35)
                    end
                    dot.Position = a
                    dot.Name = "_route_dot"
                    dot.Parent = f
                    if inSet[i + 1] then
                        local q = positions[i + 1]
                        local b = Vector3.new(q.X, q.Y, q.Z)
                        local len = (b - a).Magnitude
                        if len > 0.05 then
                            local ln = mk(Vector3.new(0.12, 0.12, len), Color3.fromRGB(255, 200, 70), 0.45)
                            ln.CFrame = CFrame.lookAt(a, b) * CFrame.new(0, 0, -len / 2)
                            ln.Name = "_route_line"
                            ln.Parent = f
                        end
                    end

                    if i == 1 or i == #positions or i % 10 == 0 then
                        local bg = Instance.new("BillboardGui")
                        bg.Size = UDim2.new(0, 24, 0, 14)
                        bg.StudsOffset = Vector3.new(0, 1.2, 0)
                        bg.AlwaysOnTop = true
                        bg.Parent = dot
                        local tl = Instance.new("TextLabel")
                        tl.Size = UDim2.new(1, 0, 1, 0)
                        tl.BackgroundTransparency = 1
                        tl.Text = tostring(i)
                        tl.TextColor3 = Color3.new(1, 1, 1)
                        tl.TextSize = 10
                        tl.Font = Enum.Font.GothamBold
                        tl.Parent = bg
                    end
                end
                return
            end

            for _, i in ipairs(indices) do
                local pos = positions[i]
                local p = Instance.new("Part")
                p.Size = light and Vector3.new(0.5, 0.5, 0.5) or Vector3.new(0.3, 0.3, 0.3)
                p.Position = Vector3.new(pos.X, pos.Y, pos.Z)
                p.Anchored = true
                p.CanCollide = false
                p.CanQuery = false
                p.CanTouch = false
                p.Color = Color3.fromRGB(255, 215, 0)
                p.Transparency = light and 0.35 or 0.5
                p.Material = Enum.Material.Neon
                p.Parent = f

                if light then
                    if i == 1 or i == #positions or i % 10 == 0 then
                        local bg = Instance.new("BillboardGui")
                        bg.Size = UDim2.new(0, 24, 0, 14)
                        bg.StudsOffset = Vector3.new(0, 1.2, 0)
                        bg.AlwaysOnTop = true
                        bg.Parent = p
                        local tl = Instance.new("TextLabel")
                        tl.Size = UDim2.new(1, 0, 1, 0)
                        tl.BackgroundTransparency = 1
                        tl.Text = tostring(i)
                        tl.TextColor3 = Color3.new(1, 1, 1)
                        tl.TextSize = 10
                        tl.Font = Enum.Font.GothamBold
                        tl.Parent = bg
                    end
                else
                    local bg = Instance.new("BillboardGui", p)
                    bg.Size = UDim2.new(0, 20, 0, 20)
                    bg.StudsOffset = Vector3.new(0, 1.5, 0)
                    bg.AlwaysOnTop = true
                    local frame = Instance.new("Frame", bg)
                    frame.Size = UDim2.new(1, 0, 1, 0)
                    frame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
                    frame.BackgroundTransparency = 0.3
                    local corner = Instance.new("UICorner", frame)
                    corner.CornerRadius = UDim.new(1, 0)
                    local border = Instance.new("UIStroke", frame)
                    border.Color = Color3.fromRGB(255, 215, 0)
                    border.Thickness = 1.5
                    border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                    local tl = Instance.new("TextLabel", frame)
                    tl.Size = UDim2.new(1, 0, 1, 0)
                    tl.BackgroundTransparency = 1
                    tl.Text = tostring(i)
                    tl.TextColor3 = Color3.new(1, 1, 1)
                    tl.TextSize = 10
                    tl.Font = Enum.Font.GothamBold
                end
            end
        end

        function startMovementEngine()
            if movementConnection then return end
            positionHistory = {}
            local lastFramePos = nil
            local isWaitingForDelay = false
            local delayStartTime = 0
            local goldWaitNode = nil
            routeDir = 1
            routeVy = 0

            local function isGoldNodeModel(m)
                if not m or not m:IsA("Model") then return false end
                local lname = m.Name:lower()
                if lname:find("gold node", 1, true) or m:GetAttribute("EntityID") == 422 then return true end
                if lname:find("gold", 1, true) and (m.Parent == workspace:FindFirstChild("Resources") or m.Parent == workspace:FindFirstChild("Mounds")) then
                    return true
                end
                return false
            end
            local function findNearbyGoldNode(pos, radius)
                local ignore = { workspace.Terrain }
                local playersFolder = workspace:FindFirstChild("Players")
                if playersFolder then table.insert(ignore, playersFolder) end
                local itemsFolder = workspace:FindFirstChild("Items")
                if itemsFolder then table.insert(ignore, itemsFolder) end
                if plr.Character then table.insert(ignore, plr.Character) end
                for _, o in ipairs(game:GetService("CollectionService"):GetTagged("Contents")) do table.insert(ignore, o) end
                local params = OverlapParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances = ignore
                local side = radius * 2 + 4
                local parts = workspace:GetPartBoundsInBox(CFrame.new(pos), Vector3.new(side, side, side), params)
                local best, bestDist, seen = nil, radius, {}
                for _, part in ipairs(parts) do
                    local m = part
                    while m and m ~= workspace do
                        if m:IsA("Model") and not seen[m] then
                            seen[m] = true
                            if isGoldNodeModel(m) then
                                local d
                                local okB, bcf, bsize = pcall(function() return m:GetBoundingBox() end)
                                if okB and bcf and bsize then
                                    local lp = bcf:PointToObjectSpace(pos)
                                    local h = bsize / 2
                                    d = Vector3.new(math.max(math.abs(lp.X) - h.X, 0), math.max(math.abs(lp.Y) - h.Y, 0), math.max(math.abs(lp.Z) - h.Z, 0)).Magnitude
                                else
                                    local okP, piv = pcall(function() return m:GetPivot().Position end)
                                    if okP then d = (piv - pos).Magnitude end
                                end
                                if d and d <= bestDist then best, bestDist = m, d end
                            end
                        end
                        m = m.Parent
                    end
                end
                return best, bestDist
            end
            local lastDiagTick = 0
            local goldLogAt = {}
            local function diagnoseGold(pos, radius)
                if tick() - lastDiagTick < 3 then return end
                lastDiagTick = tick()
                local ignore = { workspace.Terrain }
                if plr.Character then table.insert(ignore, plr.Character) end
                local playersFolder = workspace:FindFirstChild("Players")
                if playersFolder then table.insert(ignore, playersFolder) end
                local params = OverlapParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances = ignore
                local okS, parts = pcall(function()
                    return workspace:GetPartBoundsInBox(CFrame.new(pos), Vector3.new(120, 120, 120), params)
                end)
                if not okS then return end
                local best, bestD, bestPart = nil, math.huge, nil
                for _, part in ipairs(parts) do
                    local m = part
                    while m and m ~= workspace do
                        if m.Name:lower():find("gold", 1, true) then
                            local d = (part.Position - pos).Magnitude
                            if d < bestD then best, bestD, bestPart = m, d, part end
                            break
                        end
                        m = m.Parent
                    end
                end
                if best then
                    print(string.format("[GoldDelay] NOT detected (radius %d). Nearest 'gold': %s [%s] parent=%s at %.1f studs, height dy=%.1f",
                    radius, best.Name, best.ClassName, best.Parent and best.Parent.Name or "?", bestD, bestPart.Position.Y - pos.Y))
                else
                    print(string.format("[GoldDelay] NOT detected (radius %d). Nothing with 'gold' in its name within 60 studs", radius))
                end
            end

            local lastDecisionTick = 0
            local cachedShouldTween = false
            local cachedTweenReason = ""
            local cachedWalkSpeed = 20

            movementConnection = RunService.Heartbeat:Connect(function(deltaTime)
                if not Settings.GoldCircuitEnabled then
                    if movementConnection then movementConnection:Disconnect() movementConnection = nil end
                    local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                    if hrp then removeBodyVelocity(hrp) end
                    local hum0 = plr.Character and plr.Character:FindFirstChild("Humanoid")
                    if hum0 then hum0.WalkSpeed = Settings.WalkSpeed or 16 end
                    if hrp and not isTweening then table.insert(positionHistory, hrp.Position) if #positionHistory > maxHistorySize then table.remove(positionHistory, 1) end end
                    restoreCollision()
                    isTweening = false walkingToWaypoint = false walkAttemptTimer = 0 stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0 isWaitingForWaypoint = false
                    isWaitingForDelay = false delayStartTime = 0 goldWaitNode = nil
                    lastFramePos = nil
                    return
                end

                if #Settings.recordedPositions == 0 then return end
                local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                local hum = plr.Character and plr.Character:FindFirstChild("Humanoid")
                if not hrp or not hum then return end

                if Settings.RouteBanto and not hum.SeatPart and V_BANTO.last and V_BANTO.last.Parent
                        and V_BANTO.lostAt > 0 and tick() - V_BANTO.lostAt < 15 then
                    if alignPosition then removeAlignPosition() end
                    removeBodyVelocity(hrp)
                    isTweening = false walkingToWaypoint = false walkAttemptTimer = 0
                    stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0
                    V_BANTO.idleT = 0
                    return
                end

                local currentPos = hrp.Position
                if lastFramePos then
                    local distMoved = (currentPos - lastFramePos).Magnitude
                    if distMoved > 10 then
                        local closestIndex, closestDist = findNearestAccessibleWaypoint(currentPos)
                        if closestIndex then
                            currentWaypoint = closestIndex
                            walkingToWaypoint = false
                            isTweening = false
                            if alignPosition then removeAlignPosition() end
                            if hum then safeRun(hum) end
                            walkAttemptTimer = 0
                        end
                    end
                end
                lastFramePos = currentPos

                enableAntiFlip(hrp)
                if (hum.PlatformStand or hum.Sit or hum:GetState() == Enum.HumanoidStateType.FallingDown or hum:GetState() == Enum.HumanoidStateType.Ragdoll) and not isTweening and not isBantoSeated(hum) then
                    hum.PlatformStand = false hum.Sit = false safeRun(hum)
                end
                if currentWaypoint > #Settings.recordedPositions then currentWaypoint = 1 walkingToWaypoint = false walkAttemptTimer = 0 removeBodyVelocity(hrp) removeAlignPosition() isTweening = false if hum then safeRun(hum) hum.PlatformStand = false end stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0 isWaitingForWaypoint = false return end
                local targetPos = Settings.recordedPositions[currentWaypoint]
                if not targetPos then currentWaypoint = 1 return end

                local target = Vector3.new(targetPos.X, targetPos.Y + (tonumber(Settings.RouteLift) or 0), targetPos.Z)
                local currentPos = hrp.Position
                local direction = (target - currentPos)
                local distance = direction.Magnitude
                if walkingToWaypoint and not isTweening then local velocity = hrp.Velocity.Magnitude if velocity < 0.5 and distance > 5 then walkAttemptTimer = walkAttemptTimer + deltaTime if walkAttemptTimer > 1.0 then shouldTween = true walkingToWaypoint = false walkAttemptTimer = 0 end else if velocity > 1 then walkAttemptTimer = 0 end end end
                if not isTweening then
                    if stuckCheckWaypoint ~= currentWaypoint then stuckCheckWaypoint = currentWaypoint stuckCheckStartDistance = distance stuckCheckTimer = 0 else
                        stuckCheckTimer = stuckCheckTimer + deltaTime
                        if stuckCheckTimer >= STUCK_CHECK_INTERVAL then
                            local progressMade = stuckCheckStartDistance - distance
                            if progressMade < MINIMUM_PROGRESS then
                                local closestIndex, closestDist, foundAccessible = findNearestAccessibleWaypoint(hrp.Position)
                                if closestIndex and closestIndex ~= currentWaypoint and foundAccessible then currentWaypoint = closestIndex else currentWaypoint = currentWaypoint + 1 end
                                walkingToWaypoint = false walkAttemptTimer = 0 removeBodyVelocity(hrp) removeAlignPosition() positionHistory = {} stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0 task.wait(0.5) return
                            else stuckCheckStartDistance = distance stuckCheckTimer = 0 end
                        end
                    end
                end
                if distance <= 3 then

                    local currentWPData = Settings.recordedPositions[currentWaypoint]
                    if currentWPData and currentWPData.waitTime and currentWPData.waitTime > 0 then
                        if not isWaitingForWaypoint then
                            isWaitingForWaypoint = true
                            waypointWaitStartTime = tick()
                            if isTweening then removeAlignPosition() isTweening = false safeRun(hum) if not Settings.GoldNoclip then restoreCollision() end end
                            removeBodyVelocity(hrp)
                            hrp.Velocity = Vector3.new(0, 0, 0)
                            hum:MoveTo(hrp.Position)
                            return
                        else
                            if tick() - waypointWaitStartTime < currentWPData.waitTime then
                                return
                            else
                                isWaitingForWaypoint = false
                            end
                        end
                    else
                        isWaitingForWaypoint = false
                    end

                    if not isWaitingForDelay then
                        local foundGold = false
                        goldWaitNode = nil
                        local searchRadius = tonumber(Settings.GoldDetectRange) or 13
                        local nodeModel, nodeDist = findNearbyGoldNode(hrp.Position, searchRadius)
                        if nodeModel then
                            foundGold = true
                            goldWaitNode = nodeModel
                            local now = tick()
                            if not goldLogAt[nodeModel] or now - goldLogAt[nodeModel] > 3 then
                                goldLogAt[nodeModel] = now
                                print(string.format("[GoldDelay] gold node detectado: %s a %.1f studs", nodeModel.Name, nodeDist))
                            end
                        else
                            local checkParts = workspace:GetPartBoundsInRadius(hrp.Position, searchRadius)
                            for _, p in pairs(checkParts) do
                                local parentIsGold = p.Parent and (p.Parent.Name:lower():find("gold node") or p.Parent:GetAttribute("EntityID") == 422)
                                local nameMatch = p.Name:lower():find("gold node") or parentIsGold
                                if nameMatch then
                                    foundGold = true
                                    goldWaitNode = parentIsGold and p.Parent or p
                                    break
                                end
                            end
                        end

                        if not foundGold then diagnoseGold(hrp.Position, searchRadius) end

                        print(string.format("[GoldDelay] waypoint %d | radius=%s | wait until mined=%s | delay=%s | max=%s | gold=%s",
                            currentWaypoint, tostring(searchRadius), tostring(Settings.GoldWaitUntilMined),
                            tostring(Settings.GoldDelay), tostring(Settings.GoldMaxWait),
                        foundGold and tostring(goldWaitNode and goldWaitNode.Name) or "not found"))

                        if foundGold and (Settings.GoldDelay > 0 or Settings.GoldWaitUntilMined) then
                            isWaitingForDelay = true
                            delayStartTime = tick()
                            if isTweening then removeAlignPosition() isTweening = false safeRun(hum) if not Settings.GoldNoclip then restoreCollision() end end
                            removeBodyVelocity(hrp)
                            hrp.Velocity = Vector3.new(0, 0, 0)
                            return
                        end
                    else
                        local waited = tick() - delayStartTime
                        local stillMining = Settings.GoldWaitUntilMined
                            and goldWaitNode ~= nil
                            and goldWaitNode.Parent ~= nil
                            and goldWaitNode:IsDescendantOf(workspace)
                            and waited < (tonumber(Settings.GoldMaxWait) or 20)
                        if waited < Settings.GoldDelay or stillMining then
                            return
                        else
                            print(string.format("[GoldDelay] wait finished after %.1fs | node still on map=%s",
                            waited, tostring(goldWaitNode ~= nil and goldWaitNode.Parent ~= nil)))
                            isWaitingForDelay = false
                            goldWaitNode = nil
                        end
                    end

                    local nextIndex
                    local totalWP = #Settings.recordedPositions
                    if Settings.RoutePingPong and totalWP > 1 then
                        nextIndex = currentWaypoint + routeDir
                        if nextIndex > totalWP then routeDir = -1 nextIndex = totalWP - 1
                        elseif nextIndex < 1 then routeDir = 1 nextIndex = 2 end
                    else
                        routeDir = 1
                        nextIndex = currentWaypoint + 1
                        if nextIndex > totalWP then
                            nextIndex = 1

                            local f, l = Settings.recordedPositions[1], Settings.recordedPositions[totalWP]
                            if totalWP > 2 and f and l and (Vector3.new(f.X, f.Y, f.Z) - Vector3.new(l.X, l.Y, l.Z)).Magnitude < 1 then
                                nextIndex = 2
                            end
                        end
                    end
                    local currentAboveWater = Settings.WaterTweenEnabled and (isAboveWater(currentPos) or isAboveWater(target))
                    local nextAboveWater = false
                    local nextPosData = Settings.recordedPositions[nextIndex]
                    if nextPosData then local nextVec = Vector3.new(nextPosData.X, nextPosData.Y, nextPosData.Z) nextAboveWater = Settings.WaterTweenEnabled and isAboveWater(nextVec) end
                    currentWaypoint = nextIndex walkingToWaypoint = false walkAttemptTimer = 0 stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0 isWaitingForWaypoint = false
                    if isTweening and nextPosData then local nextTarget = Vector3.new(nextPosData.X, nextPosData.Y + (tonumber(Settings.RouteLift) or 0), nextPosData.Z) tweenToWaypoint(hrp, hum, nextTarget, getRandomizedSpeed(WALK_SPEED)) waterTweenActive = true else
                        if isTweening then removeAlignPosition() isTweening = false safeRun(hum) if not Settings.GoldNoclip then restoreCollision() end else removeBodyVelocity(hrp) end waterTweenActive = false
                    end
                    return
                end
                if #positionHistory >= 3 and not isTweening then local previousPos = positionHistory[#positionHistory - 1] if previousPos then local horizontalPrev = Vector2.new(previousPos.X, previousPos.Z) local horizontalCurrent = Vector2.new(currentPos.X, currentPos.Z) local snapDistance = (horizontalCurrent - horizontalPrev).Magnitude if snapDistance > 10 then local closestIndex, closestDist = findNearestAccessibleWaypoint(hrp.Position) if closestIndex and closestIndex ~= currentWaypoint then currentWaypoint = closestIndex else currentWaypoint = currentWaypoint + 1 end positionHistory = {} walkingToWaypoint = false walkAttemptTimer = 0 removeBodyVelocity(hrp) removeAlignPosition() isTweening = false stuckCheckWaypoint = nil stuckCheckStartDistance = nil stuckCheckTimer = 0 task.wait(0.5) return end end end
                if isTweening then
                    noclip()
                    waterTweenActive = waterTweenActive or (Settings.WaterTweenEnabled and isAboveWater(currentPos))
                    local seatedB = isBantoSeated(hum)
                    if seatedB then
                        driveBantoSeat(hrp, hum, target, deltaTime, getRandomizedSpeed(WALK_SPEED))

                        local seatP = hum.SeatPart
                        local sp = seatP and seatP.AssemblyLinearVelocity.Magnitude or 0
                        if distance > 3 and sp < 1 then
                            V_BANTO.idleT = V_BANTO.idleT + deltaTime
                        else
                            V_BANTO.idleT = 0
                        end
                        if V_BANTO.idleT > 1.2 then
                            cleanupSeatDrive()
                            removeBodyVelocity(hrp)
                            if alignPosition then removeAlignPosition() end
                            if V_BANTO.idleT > 4 then
                                V_BANTO.idleT = 0
                                currentWaypoint = currentWaypoint + 1
                                if currentWaypoint > #Settings.recordedPositions then currentWaypoint = 1 end
                            end
                            return
                        end
                    else
                        V_BANTO.idleT = 0
                    end
                    if alignPosition then alignPosition.MaxVelocity = getRandomizedSpeed(WALK_SPEED) end

                    if alignAttachment1 and not seatedB then
                        local dyV = target.Y - hrp.Position.Y
                        local maxV = math.max(tonumber(Settings.RouteMaxVY) or 19, 0.1)
                        local want = math.clamp(dyV * (tonumber(Settings.RouteVGain) or 8), -maxV, maxV)
                        local kk = 1 - math.clamp(tonumber(Settings.RouteSmooth) or 0, 0, 0.95)
                        routeVy = routeVy + (want - routeVy) * kk
                        local stepY = routeVy * deltaTime
                        if math.abs(stepY) > math.abs(dyV) then stepY = dyV end

                        alignAttachment1.WorldPosition = Vector3.new(target.X, hrp.Position.Y, target.Z)
                        hrp.CFrame = hrp.CFrame + Vector3.new(0, stepY, 0)
                    end
                    if stuckCheckStartDistance == nil then stuckCheckStartDistance = distance stuckCheckTimer = 0 end
                    stuckCheckTimer = stuckCheckTimer + deltaTime
                    if stuckCheckTimer > 5.0 then local progressMade = stuckCheckStartDistance - distance if progressMade < 1 then isTweening = false safeRun(hum) removeAlignPosition() stuckCheckTimer = 0 else stuckCheckStartDistance = distance stuckCheckTimer = 0 end end
                    return
                end
                if tick() - lastDecisionTick > 0.15 then
                    lastDecisionTick = tick()
                    local baseWalkSpeed = Settings.WalkSpeedEnabled and Settings.WalkSpeed or WALK_SPEED
                    local walkSpeed = baseWalkSpeed
                    local goldFound = false
                    local nearbyParts = workspace:GetPartBoundsInRadius(hrp.Position, 2) for _, part in pairs(nearbyParts) do local nameMatch = part.Name:lower():find("gold node") or (part.Parent and part.Parent.Name:lower():find("gold node")) if nameMatch then goldFound = true break end end
                    if not goldFound then local targetParts = workspace:GetPartBoundsInRadius(target, 2) for _, part in pairs(targetParts) do local nameMatch = part.Name:lower():find("gold node") or (part.Parent and part.Parent.Name:lower():find("gold node")) if nameMatch then goldFound = true break end end end
                    if goldFound then walkSpeed = NEAR_GOLD_SPEED end
                    cachedWalkSpeed = getRandomizedSpeed(walkSpeed)

                    cachedShouldTween = false
                    cachedTweenReason = ""

                    if Settings.TweenOnly then
                        cachedShouldTween = true
                        cachedTweenReason = "Forced"
                    else
                        local heightDiff = target.Y - currentPos.Y
                        local horizontalDist = math.sqrt((target.X - currentPos.X) ^ 2 + (target.Z - currentPos.Z) ^ 2)
                        local wouldHitTerrain, hitPoint = wouldTweenHitTerrain(currentPos, target)

                        if wouldHitTerrain then cachedShouldTween = false elseif heightDiff < -2 then cachedShouldTween = false else
                            local pathClear, hitPos = isPathClearToTarget(currentPos, target)
                            if not pathClear then cachedShouldTween = true cachedTweenReason = "Path blocked" end
                            if heightDiff > 6 and horizontalDist < 10 then cachedShouldTween = true cachedTweenReason = "Steep climb" end
                            local hasGround, groundDistance = hasGroundBeneath(target)
                            if not hasGround or groundDistance > 15 then cachedShouldTween = true cachedTweenReason = "No ground" end
                            if isAboveWater(target) then cachedShouldTween = true cachedTweenReason = "Water" waterTweenActive = true end
                            local directionToTarget = (target - currentPos).Unit
                            local rayToTarget = workspace:Raycast(currentPos, directionToTarget * distance, rayParams)
                            if rayToTarget and rayToTarget.Instance and not rayToTarget.Instance:IsDescendantOf(plr.Character) then cachedShouldTween = true cachedTweenReason = "Wall" end
                        end
                    end
                end

                if walkingToWaypoint then
                    walkAttemptTimer = walkAttemptTimer + deltaTime
                    if walkAttemptTimer > maxWalkAttemptTime then
                        local horizontalDist = math.sqrt((target.X - currentPos.X) ^ 2 + (target.Z - currentPos.Z) ^ 2)
                        local startDist = (Vector3.new(targetPos.X, currentPos.Y, targetPos.Z) - currentPos).Magnitude
                        if startDist > horizontalDist - 5 then cachedShouldTween = true cachedTweenReason = "Stuck walking" walkAttemptTimer = 0 end
                    end
                end

                if isBantoSeated(hum) then cachedShouldTween = true cachedTweenReason = "Banto" end
                hum.WalkSpeed = Settings.WalkSpeed or cachedWalkSpeed

                if cachedShouldTween then
                    if cachedTweenReason == "Water" then waterTweenActive = true end
                    walkingToWaypoint = false walkAttemptTimer = 0 stuckCheckStartDistance = distance stuckCheckTimer = 0
                    tweenToWaypoint(hrp, hum, target, cachedWalkSpeed)
                else
                    if not walkingToWaypoint then walkingToWaypoint = true walkAttemptTimer = 0 end
                    walkToWaypoint(hrp, hum, target, cachedWalkSpeed)
                end
            end)
        end

        local function refreshVisuals()
            if updateVisualNodes then pcall(updateVisualNodes) end
        end

        local function addPointHere()
            local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if not hrp then return nil end
            if not Settings.recordedPositions then Settings.recordedPositions = {} end
            local idx = vAddPoint(hrp.Position.X, hrp.Position.Y, hrp.Position.Z)
            refreshVisuals()
            return idx
        end

        local recordRunning = false
        local function startRecord()
            Settings.recordingPath = true
            if recordRunning then return end
            recordRunning = true
            task.spawn(function()
                local lastAdd = 0
                while Settings.recordingPath do
                    local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                    if hrp then
                        if not Settings.recordedPositions then Settings.recordedPositions = {} end
                        local gap = tonumber(Settings.RoutePointGap) or 2
                        local lastPos = vRefPoint()
                        local shouldAdd = true
                        if lastPos then
                            local dist = (Vector3.new(lastPos.X, lastPos.Y, lastPos.Z) - hrp.Position).Magnitude
                            if gap > 0 then
                                if dist < gap then shouldAdd = false end
                            else
                                if dist < 2 or tick() - lastAdd < 1 then shouldAdd = false end
                            end
                        end
                        if shouldAdd then
                            lastAdd = tick()
                            vAddPoint(hrp.Position.X, hrp.Position.Y, hrp.Position.Z)
                            refreshVisuals()
                        end
                    end
                    task.wait(0.1)
                end
                recordRunning = false
            end)
        end
        local function stopRecord() Settings.recordingPath = false end

        local function undoPoint()
            local t = Settings.recordedPositions
            if not (t and #t > 0) then return end
            local at = math.floor(tonumber(Settings.InsertAt) or 0)
            if at >= 2 and at <= #t then
                table.remove(t, at - 1)
                Settings.InsertAt = at - 1
                if currentWaypoint and currentWaypoint >= at then currentWaypoint = currentWaypoint - 1 end
                if vInsertRepaint then pcall(vInsertRepaint) end
            else
                table.remove(t)
            end
            refreshVisuals()
        end
        local function reverseRoute()
            local t = Settings.recordedPositions
            if t and #t > 1 then
                local r = {}
                for i = #t, 1, -1 do r[#r + 1] = t[i] end
                Settings.recordedPositions = r
                currentWaypoint = 1
                routeDir = 1
                refreshVisuals()
            end
        end

        local conns = {}
        do
            local clickStart
            local function isClick(i)
                return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
            end
            table.insert(conns, UIS.InputBegan:Connect(function(input, processed)
                if processed or not Settings.RouteClickAdd or not isClick(input) then return end
                clickStart = { pos = input.Position, t = tick() }
            end))
            table.insert(conns, UIS.InputEnded:Connect(function(input)
                if not Settings.RouteClickAdd or not clickStart or not isClick(input) then return end
                local st = clickStart
                clickStart = nil
                if (input.Position - st.pos).Magnitude > 12 or tick() - st.t > 0.35 then return end
                local cam = workspace.CurrentCamera
                if not cam then return end
                local ray = cam:ScreenPointToRay(input.Position.X, input.Position.Y)
                local params = RaycastParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances = { plr.Character }
                local res = workspace:Raycast(ray.Origin, ray.Direction * 2000, params)
                if res then
                    if not Settings.recordedPositions then Settings.recordedPositions = {} end
                    vAddPoint(res.Position.X, res.Position.Y, res.Position.Z)
                    refreshVisuals()
                end
            end))
        end

        local aliveAddon = true
        task.spawn(function()
            local lastPos
            while aliveAddon do
                task.wait(2)
                if Settings.GoldVisual and #(Settings.recordedPositions or {}) > (tonumber(Settings.RouteMaxDots) or 300) then
                    local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                    if hrp and (not lastPos or (hrp.Position - lastPos).Magnitude > 30) then
                        lastPos = hrp.Position
                        refreshVisuals()
                    end
                end
            end
        end)

        local PRESET_DIR = "VtobyData/presets"
        local PRESET_KEYS = { "RoutePointGap", "RoutePingPong", "RouteClickAdd", "RouteLightVisuals", "RouteMaxDots",
        "RouteLift", "RouteVGain", "RouteMaxVY", "RouteSmooth", "RouteBanto", "GoldSpeed" }
        local BUILTIN = {
            ["Banto Gold Farm"] = { RoutePointGap = 2, RoutePingPong = false, RouteClickAdd = false, RouteLightVisuals = false,
            RouteMaxDots = 300, RouteLift = 0, RouteVGain = 8, RouteMaxVY = 19, RouteSmooth = 0, RouteBanto = true, GoldSpeed = 19 },
        }
        local refreshers = {}
        local function repaintAll()
            for _, fn in ipairs(refreshers) do pcall(fn) end
        end
        local function ensureDir()
            pcall(function()
                if not isfolder("VtobyData") then makefolder("VtobyData") end
                if not isfolder(PRESET_DIR) then makefolder(PRESET_DIR) end
            end)
        end
        local function applyPreset(data)
            for _, key in ipairs(PRESET_KEYS) do
                local v = data[key]
                if v ~= nil then
                    Settings[key] = v
                    if key == "GoldSpeed" then
                        Settings.GoldSpeed = math.clamp(tonumber(v) or 19, 1, GOLD_SPEED_MAX or 32)
                        WALK_SPEED = Settings.GoldSpeed
                    end
                end
            end
            routeDir = 1
            repaintAll()
            refreshVisuals()
        end

        local bantoStatus = "-"
        local okPk, Pk = pcall(function() return Disc.get("Packets") end)
        if not okPk then Pk = nil end

        local function findMount(hrp)
            local best, bestSeat, bestScore
            for _, part in ipairs(workspace:GetPartBoundsInRadius(hrp.Position, 80)) do
                if part:IsA("Seat") or part:IsA("VehicleSeat") then
                    local model = part:FindFirstAncestorOfClass("Model")
                    if model and not Players:GetPlayerFromCharacter(model)
                            and not (plr.Character and model:IsDescendantOf(plr.Character)) and part.Occupant == nil then
                        local score = (model.Name:lower():find("banto", 1, true) and 0 or 1000) + (part.Position - hrp.Position).Magnitude
                        if not bestScore or score < bestScore then best, bestSeat, bestScore = model, part, score end
                    end
                end
            end
            return best, bestSeat
        end

        local function tryRemount(hum, hrp)
            local model, seat

            pcall(function() if V_BANTO.restoreMount then V_BANTO.restoreMount() end end)
            pcall(restoreCollision)

            local ls = V_BANTO.lastSeat
            if ls and ls.Parent and (ls:IsA("Seat") or ls:IsA("VehicleSeat")) and ls.Occupant == nil then
                model, seat = V_BANTO.last, ls
            else
                model, seat = findMount(hrp)
            end
            if not model then return "no Banto with a seat nearby (80 studs)" end
            if fireproximityprompt then
                for _, d in ipairs(model:GetDescendants()) do
                    if d:IsA("ProximityPrompt") then
                        pcall(fireproximityprompt, d)
                        task.wait(0.4)
                        if hum.SeatPart then return "mounted (prompt)" end
                    end
                end
            end
            if Pk then
                local id = model:GetAttribute("EntityID")
                for name, pk in pairs(Pk) do
                    local n = tostring(name):lower()
                    if (n:find("mount") or n:find("ride") or n:find("saddle")) and type(pk) == "table" and pk.send then
                        pcall(pk.send, id)
                        task.wait(0.4)
                        if hum.SeatPart then return "mounted (packet " .. tostring(name) .. ")" end
                    end
                end
            end
            hrp.CFrame = seat.CFrame * CFrame.new(0, 1.5, 0)
            hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            task.wait(0.3)
            if hum.SeatPart then return "mounted (seat)" end

            pcall(function() seat:Sit(hum) end)
            task.wait(0.4)
            if hum.SeatPart then return "mounted (Seat:Sit)" end
            pcall(function() hum.Sit = true end)
            task.wait(0.4)
            if hum.SeatPart then return "mounted (Sit)" end
            return "on top of the seat but not seated (use Debug Banto)"
        end

        task.spawn(function()
            local lastTry = 0
            local prevSeated = false
            while aliveAddon do
                task.wait(0.5)
                if Settings.RouteBanto then
                    local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
                    local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                    if hum and hrp and hum.Health > 0 then
                        local seatedNow = hum.SeatPart ~= nil
                        if prevSeated and not seatedNow then
                            local info = string.format("WP %s, state %s, seat speed %.1f (requested %.1f)",
                            tostring(currentWaypoint), hum:GetState().Name, V_BANTO.lastSeatSpeed or 0, tonumber(WALK_SPEED) or 0)
                            V_BANTO.lastDismount = info
                            print("[Vtoby-BANTO] you got off the Banto: " .. info)
                        end
                        prevSeated = seatedNow
                        if hum.SeatPart then
                            bantoStatus = "mounted"
                        elseif tick() - lastTry > 1.5 then
                            lastTry = tick()
                            local ok, msg = pcall(tryRemount, hum, hrp)
                            bantoStatus = ok and tostring(msg) or ("error: " .. tostring(msg))
                        end
                    end
                end
            end
        end)

        local function debugBanto()
            local out = {}
            local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
            local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if hum then
                local sp = hum.SeatPart
                out[#out + 1] = "SeatPart: " .. (sp and (sp.ClassName .. " / " .. sp:GetFullName()) or "none")
            end
            if Pk then
                local names = {}
                for name in pairs(Pk) do
                    local n = tostring(name):lower()
                    if n:find("mount") or n:find("ride") or n:find("saddle") or n:find("seat") or n:find("sit") or n:find("interact") then
                        names[#names + 1] = tostring(name)
                    end
                end
                table.sort(names)
                out[#out + 1] = "Packets: " .. (#names > 0 and table.concat(names, ", ") or "none")
            else
                out[#out + 1] = "Packets: could not load the module"
            end
            if hrp then
                for _, part in ipairs(workspace:GetPartBoundsInRadius(hrp.Position, 80)) do
                    if part:IsA("Seat") or part:IsA("VehicleSeat") then
                        local model = part:FindFirstAncestorOfClass("Model")
                        local attrs, prompts = {}, {}
                        if model then
                            for k, v in pairs(model:GetAttributes()) do attrs[#attrs + 1] = k .. "=" .. tostring(v) end
                            for _, d in ipairs(model:GetDescendants()) do if d:IsA("ProximityPrompt") then prompts[#prompts + 1] = d.ActionText end end
                        end
                        out[#out + 1] = string.format("Seat %s in %s (%s) | attrs: %s | prompts: %s",
                            part.ClassName, model and model.Name or "?", model and model.Parent and model.Parent.Name or "?",
                        table.concat(attrs, ","), table.concat(prompts, ","))
                    end
                end
            end
            local text = table.concat(out, "\n")
            local ok = setclipboard and pcall(setclipboard, text)
            if not ok and writefile then pcall(writefile, "VtobyData/banto_debug.txt", text) end
            bantoStatus = ok and "debug copied" or "debug saved to VtobyData/banto_debug.txt"
        end

        local TH = Hub.Theme
        local C_BTN, C_ON = TH.surface2, TH.on
        local scroll = TabRoute.Scroll

        local function nextOrder() return TabRoute:NextOrder() end

        local function header(text)
            local l = Instance.new("TextLabel")
            l.LayoutOrder = nextOrder()
            l.Size = UDim2.new(1, 0, 0, 26)
            l.BackgroundTransparency = 1
            l.Text = text
            l.TextColor3 = TH.accent
            l.Font = Enum.Font.GothamSemibold
            l.TextSize = 12
            l.TextXAlignment = Enum.TextXAlignment.Left
            l.Parent = scroll
            return l
        end

        local function infoLabel()
            local l = Instance.new("TextLabel")
            l.LayoutOrder = nextOrder()
            l.Size = UDim2.new(1, 0, 0, 20)
            l.BackgroundTransparency = 1
            l.Text = ""
            l.TextColor3 = TH.muted
            l.Font = Enum.Font.Gotham
            l.TextSize = 11
            l.TextXAlignment = Enum.TextXAlignment.Left
            l.TextTruncate = Enum.TextTruncate.AtEnd
            l.Parent = scroll
            return l
        end

        local function button(text, fn)
            local b = Instance.new("TextButton")
            b.LayoutOrder = nextOrder()
            b.Size = UDim2.new(1, 0, 0, 34)
            b.BackgroundColor3 = C_BTN
            b.BorderSizePixel = 0
            b.AutoButtonColor = false
            b.Text = text
            b.TextColor3 = TH.text
            b.Font = Enum.Font.GothamMedium
            b.TextSize = 12
            b.Parent = scroll
            Hub.Corner(b, 8)
            Hub.Outline(b, TH.stroke, 1)
            Hub.OnTap(b, function() pcall(fn) end)
            return b
        end

        local function toggle(label, key, onChange)
            local reg = TabRoute:AddToggle(label, Settings[key] and true or false, function(value)
                Settings[key] = value
                if onChange then pcall(onChange, value) end
            end)
            table.insert(refreshers, function() reg.SetValue(Settings[key] and true or false) end)
        end

        local function fieldRow(labelText, labelScale)
            local f = Instance.new("Frame")
            f.LayoutOrder = nextOrder()
            f.Size = UDim2.new(1, 0, 0, 36)
            f.BackgroundColor3 = TH.surface
            f.BorderSizePixel = 0
            f.Parent = scroll
            Hub.Corner(f, 8)
            local l = Instance.new("TextLabel")
            l.Size = UDim2.new(labelScale, 0, 1, 0)
            l.Position = UDim2.fromOffset(10, 0)
            l.BackgroundTransparency = 1
            l.Text = labelText
            l.TextColor3 = TH.text
            l.Font = Enum.Font.Gotham
            l.TextSize = 12
            l.TextXAlignment = Enum.TextXAlignment.Left
            l.TextTruncate = Enum.TextTruncate.AtEnd
            l.Parent = f
            return f
        end

        local function styleField(tb)
            tb.BackgroundColor3 = TH.surface2
            tb.BorderSizePixel = 0
            tb.TextColor3 = TH.text
            tb.PlaceholderColor3 = TH.muted
            tb.Font = Enum.Font.GothamMedium
            tb.TextSize = 12
            tb.ClearTextOnFocus = false
            Hub.Corner(tb, 6)
            Hub.Outline(tb, TH.stroke, 1)
        end

        local function number(label, key, min, max, onChange)
            local f = fieldRow(label, 0.55)
            local tb = Instance.new("TextBox")
            tb.Size = UDim2.new(0.4, -10, 1, -10)
            tb.Position = UDim2.new(0.6, 0, 0, 5)
            styleField(tb)
            tb.Parent = f
            local function paint()
                tb.Text = tostring(math.floor((tonumber(Settings[key]) or 0) * 1000 + 0.5) / 1000)
            end
            paint()
            table.insert(refreshers, paint)
            tb.FocusLost:Connect(function()
                local n = tonumber(tb.Text)
                if n then
                    Settings[key] = math.clamp(n, min, max)
                    if onChange then pcall(onChange, Settings[key]) end
                end
                paint()
            end)
            return tb, paint
        end

        local function textInput(label)
            local f = fieldRow(label, 0.34)
            local tb = Instance.new("TextBox")
            tb.Size = UDim2.new(0.62, -10, 1, -10)
            tb.Position = UDim2.new(0.38, 0, 0, 5)
            styleField(tb)
            tb.PlaceholderText = "..."
            tb.Parent = f
            return tb
        end

        local info = infoLabel()
        local function say(t) info.Text = t end
        task.spawn(function()
            while aliveAddon do
                if scroll.Visible then
                    local ins = math.floor(tonumber(Settings.InsertAt) or 0)
                    info.Text = ("Points: %d | Current WP: %d | Banto: %s%s"):format(#(Settings.recordedPositions or {}), currentWaypoint or 0, bantoStatus .. (V_BANTO.lastDismount and (" | last dismount: " .. V_BANTO.lastDismount) or ""),
                    ins >= 1 and (" | Inserting at #" .. ins) or "")
                end
                task.wait(0.5)
            end
        end)

        header("Route Setting")
        number("Point gap (studs)", "RoutePointGap", 0, 20)
        number("Follow speed", "GoldSpeed", 1, GOLD_SPEED_MAX or 32, function(v)
            WALK_SPEED = v
        end)
        toggle("Move on Banto / Auto Remount", "RouteBanto")
        toggle("Loop back & forth", "RoutePingPong", function() routeDir = 1 end)
        toggle("Add points by mouse click", "RouteClickAdd")
        toggle("Visual Waypoints", "GoldVisual", function() refreshVisuals() end)
        toggle("Lightweight visuals", "RouteLightVisuals", function() refreshVisuals() end)
        toggle("Line style (dots + lines)", "RouteLineStyle", function() refreshVisuals() end)
        number("Max dots on screen", "RouteMaxDots", 20, 1000, function() refreshVisuals() end)
        number("Base lift above path", "RouteLift", 0, 10)
        number("Vertical gain", "RouteVGain", 0, 20)
        number("Max vertical speed", "RouteMaxVY", 1, 60)
        number("Smoothing", "RouteSmooth", 0, 0.95)

        header("Fixed Points (markers + automatic path)")
        Settings.KeyPoints = Settings.KeyPoints or {}
        if Settings.KeyFollowGround == nil then Settings.KeyFollowGround = false end
        if Settings.KeyClose == nil then Settings.KeyClose = false end
        if Settings.KeyGap == nil then Settings.KeyGap = 2 end
        if Settings.KeyHover == nil then Settings.KeyHover = 3 end

        local keyFolder = workspace:FindFirstChild("_KEY_POINTS")
        if keyFolder then keyFolder:Destroy() end
        keyFolder = Instance.new("Folder")
        keyFolder.Name = "_KEY_POINTS"
        keyFolder.Parent = workspace

        local keyInfo = infoLabel()
        local function keyRedraw()
            keyFolder:ClearAllChildren()
            for i, k in ipairs(Settings.KeyPoints) do
                local part = Instance.new("Part")
                part.Anchored = true
                part.CanCollide = false
                part.CanQuery = false
                part.CanTouch = false
                part.CastShadow = false
                part.Shape = Enum.PartType.Ball
                part.Size = Vector3.new(1, 1, 1)
                part.Material = Enum.Material.Neon
                part.Color = Color3.fromRGB(255, 200, 70)
                part.Position = Vector3.new(k.X, k.Y, k.Z)
                part.Parent = keyFolder
                local bg = Instance.new("BillboardGui")
                bg.Size = UDim2.new(0, 40, 0, 16)
                bg.StudsOffset = Vector3.new(0, 1.6, 0)
                bg.AlwaysOnTop = true
                bg.Parent = part
                local tl = Instance.new("TextLabel")
                tl.Size = UDim2.new(1, 0, 1, 0)
                tl.BackgroundTransparency = 1
                tl.Text = "P" .. i
                tl.TextColor3 = Color3.new(1, 1, 1)
                tl.TextStrokeTransparency = 0.3
                tl.Font = Enum.Font.GothamBold
                tl.TextSize = 12
                tl.Parent = bg
            end
            keyInfo.Text = "Fixed points placed: " .. #Settings.KeyPoints
        end
        keyRedraw()

        local function placeKeyPoint()
            local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if not hrp then return end
            table.insert(Settings.KeyPoints, { X = hrp.Position.X, Y = hrp.Position.Y, Z = hrp.Position.Z })
            keyRedraw()
        end

        local function generateKeyPath()
            local kp = Settings.KeyPoints
            if #kp < 2 then keyInfo.Text = "Place at least 2 fixed points" return end
            local gap = math.max(0.5, tonumber(Settings.KeyGap) or 2)
            local hover = tonumber(Settings.KeyHover) or 3
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            local ex = { keyFolder }
            if plr.Character then table.insert(ex, plr.Character) end
            for _, nm in ipairs({ "GoldNodes", "_ROUTE_DOTS", "_ROUTE_LINES" }) do
                local x = workspace:FindFirstChild(nm)
                if x then table.insert(ex, x) end
            end
            params.FilterDescendantsInstances = ex

            local pts = {}
            local nSeg = Settings.KeyClose and #kp or (#kp - 1)
            for sIdx = 1, nSeg do
                local a, b = kp[sIdx], kp[sIdx % #kp + 1]
                local A, B = Vector3.new(a.X, a.Y, a.Z), Vector3.new(b.X, b.Y, b.Z)
                local n = math.max(1, math.ceil((B - A).Magnitude / gap))
                for i = (sIdx == 1 and 0 or 1), n do
                    local P = A:Lerp(B, i / n)

                    if Settings.KeyFollowGround and i ~= 0 and i ~= n then
                        local hit = workspace:Raycast(P + Vector3.new(0, 10, 0), Vector3.new(0, -20, 0), params)
                        if hit then P = hit.Position + Vector3.new(0, hover, 0) end
                    end
                    pts[#pts + 1] = P
                end
            end

            for _, P in ipairs(pts) do vAddPoint(P.X, P.Y, P.Z) end
            Settings.KeyPoints = {}
            keyRedraw()
            Settings.needsDropdownUpdate = true
            refreshVisuals()
            keyInfo.Text = "Path added: " .. #pts .. " waypoints"
        end

        button("Place fixed point here", placeKeyPoint)
        button("Generate path from fixed points", generateKeyPath)
        button("Remove last fixed point", function()
            table.remove(Settings.KeyPoints)
            keyRedraw()
        end)
        button("Clear all fixed points", function()
            Settings.KeyPoints = {}
            keyRedraw()
        end)
        number("Separacion entre waypoints (studs)", "KeyGap", 0.5, 20)
        toggle("Follow the ground (raycast)", "KeyFollowGround")
        number("Height above ground", "KeyHover", 0, 15)
        toggle("Close loop (last to first)", "KeyClose")

        header("Insert Points Mid-Route")
        local insBox, insPaint = number("Insert from # (0 = at the end)", "InsertAt", 0, 100000)
        vInsertRepaint = function()
            if insBox and not insBox:IsFocused() then insPaint() end
        end

        insBox:GetPropertyChangedSignal("Text"):Connect(function()
            if insBox:IsFocused() then
                local n = tonumber(insBox.Text)
                if n then Settings.InsertAt = math.clamp(math.floor(n), 0, 100000) end
            end
        end)
        button("Insert after the WP nearest to me", function()
            local t = Settings.recordedPositions
            local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if not (t and #t > 0 and hrp) then return end
            local best, bd = 1, math.huge
            for i, pt in ipairs(t) do
                local d = (Vector3.new(pt.X, pt.Y, pt.Z) - hrp.Position).Magnitude
                if d < bd then bd, best = d, i end
            end
            Settings.InsertAt = best + 1
            insPaint()
            say(("New points are inserted from #%d (after WP %d)"):format(best + 1, best))
        end)
        button("Append to the end again", function()
            Settings.InsertAt = 0
            insPaint()
            say("New points are appended to the end")
        end)

        header("Button Route")
        local recBtn
        recBtn = button("Start record", function()
            if Settings.recordingPath then
                stopRecord()
                recBtn.Text = "Start record"
                recBtn.BackgroundColor3 = C_BTN
            else
                startRecord()
                recBtn.Text = "Stop record"
                recBtn.BackgroundColor3 = C_ON
            end
        end)
        button("Undo last point", undoPoint)
        button("Reverse route", reverseRoute)

        local nameBox = textInput("Name")
        local function cleanName()
            return (tostring(nameBox.Text or ""):gsub("[^%w _%-]", ""))
        end
        button("Save route (by name)", function()
            local n = cleanName()
            if n == "" then n = "Route_" .. os.date("%H%M%S") end
            local ok = pcall(saveCurrentPath, n)
            say(ok and ("Route saved: " .. n) or "Failed to save route")
        end)
        button("Load route (by name)", function()
            local n = cleanName()
            if n == "" then say("Enter the route name") return end
            if loadPath(n) then
                currentWaypoint = 1
                routeDir = 1
                refreshVisuals()
                say("Route loaded: " .. n .. " (" .. #Settings.recordedPositions .. " points)")
            else
                say("Route not found: " .. n)
            end
        end)

        header("Route Preset / Profiles")
        button("Save preset (by name, with route)", function()
            local n = cleanName()
            if n == "" then say("Enter a name") return end
            local data = {}
            for _, key in ipairs(PRESET_KEYS) do data[key] = Settings[key] end
            ensureDir()
            local ok = pcall(function()
                writefile(PRESET_DIR .. "/" .. n .. ".json", HttpService:JSONEncode({ settings = data, positions = Settings.recordedPositions or {} }))
            end)
            say(ok and ("Preset saved: " .. n) or "Failed to save preset")
        end)
        button("Load preset (by name)", function()
            local n = cleanName()
            if n == "" then say("Enter the preset name") return end
            local data = BUILTIN[n]
            if not data then
                local ok, decoded = pcall(function() return HttpService:JSONDecode(readfile(PRESET_DIR .. "/" .. n .. ".json")) end)
                if not ok or type(decoded) ~= "table" then say("Preset not found: " .. n) return end
                data = decoded.settings or {}
                local cleanPos = vNormalizePositions(decoded)
                if cleanPos then
                    Settings.recordedPositions = cleanPos
                    currentWaypoint = 1
                    Settings.GoldVisual = true
                    pcall(function() if updateVisualNodes then updateVisualNodes() end end)
                end
            end
            applyPreset(data)
            say("Preset loaded: " .. n)
        end)
        button("Built-in preset: Banto Gold Farm", function()
            nameBox.Text = "Banto Gold Farm"
            applyPreset(BUILTIN["Banto Gold Farm"])
            say("Preset loaded: Banto Gold Farm")
        end)

        header("Banto")
        button("Banto debug (copy)", debugBanto)

        table.insert(Hub.OnClose, function()
            aliveAddon = false
            Settings.recordingPath = false
            for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        end)
    end)
    if not okR then
        warn("[Hub] Route: " .. tostring(errR))
        TabRoute:AddLabel("Error: " .. tostring(errR))
    end
end

local booStatusLabel = TabBoo:AddLabel("Boo Lite: iniciando...")
do
    local row = booStatusLabel.Parent
    if row then row.Size = UDim2.new(1, 0, 0, 58) end
    booStatusLabel.TextSize = 11
    booStatusLabel.TextYAlignment = Enum.TextYAlignment.Top
end
local function booStatus(t) pcall(function() booStatusLabel.Text = tostring(t) end) end
local function loadBoo()

    if getgenv().BooLite then getgenv().BooLite.unload() end
    booStatus("Boo Lite: waiting for the game to load...")
    if not game:IsLoaded() then game.Loaded:Wait() end

    local ReplicatedStorage   = cloneref(game:GetService("ReplicatedStorage"))
    local Players             = cloneref(game:GetService("Players"))
    local Workspace           = cloneref(game:GetService("Workspace"))
    local CollectionService   = cloneref(game:GetService("CollectionService"))
    local UserInputService    = cloneref(game:GetService("UserInputService"))
    local RunService          = cloneref(game:GetService("RunService"))
    local Stats               = cloneref(game:GetService("Stats"))
    local StarterGui          = cloneref(game:GetService("StarterGui"))

    repeat task.wait() until ReplicatedStorage:FindFirstChild("GameLoaded")

    local localPlayer = Players.LocalPlayer
    local mouse = localPlayer:GetMouse()
    booStatus("Boo Lite: waiting for your character (join the game)...")
    local character = localPlayer.Character or localPlayer.CharacterAdded:Wait()
    local humanoid = character:WaitForChild("Humanoid")
    local humanoidRootPart = character:WaitForChild("HumanoidRootPart")

    do
        local t0 = tick()
        while not ReplicatedStorage:FindFirstChild("GameLoaded") and tick() - t0 < 15 do
            booStatus("Boo Lite: waiting for GameLoaded...")
            task.wait(0.5)
        end
        t0 = tick()
        while tick() - t0 < 60 do
            if Disc.get("Packets") and Disc.get("GameUtil") and Disc.get("ItemIDS") then break end
            booStatus("Boo Lite: searching for game modules (Packets / GameUtil / ItemIDS)...")
            task.wait(1)
        end
        if not Disc.get("Packets", true) then
            error("Packets module not found")
        end
        booStatus("Boo Lite: loading modules...")
    end
    local game_ = ReplicatedStorage:FindFirstChild("Game")
    local Packets      = Disc.get("Packets")
    Disc.installSpy()
    local GameUtil     = Disc.get("GameUtil") or error("GameUtil module not found")
    local ItemIDS      = Disc.get("ItemIDS") or error("ItemIDS module not found")
    local ItemData     = Disc.get("ItemData") or Disc.req("ItemData", "Modules.data.itemData")
    local Clock        = Disc.get("Clock") or Disc.req("Clock", "Modules.util.clock")
    local animations   = Disc.req("animations", "Game.animations")
    local inventory    = Disc.req("inventory", "Game.inventory")
    local functions    = Disc.req("functions", "Game.functions")
    local rendering    = Disc.req("rendering", "Game.rendering")
    local statusEffects = Disc.req("statusEffects", "Game.classes.statusEffects")
    local interpolationBuffer = rendering.interpolationBuffer
    local bufferWriter, client
    pcall(function() bufferWriter = Disc.req("bufferWriter", "Modules.libraries.byteNet.process.bufferWriter") end)
    pcall(function() client = Disc.req("client", "Modules.libraries.byteNet.process.client") end)
    if bufferWriter and type(bufferWriter.alloc) ~= "function" then bufferWriter = nil end
    if client and type(client.sendReliable) ~= "function" then client = nil end

    local Boo = { flags = {}, callbacks = {}, connections = {}, running = true }
    getgenv().BooLite = Boo

    local flags = Boo.flags

    flags.resourceaura = false
    flags.resourceaurasize = 20
    flags.resourceauratargets = { "Critters", "Resources" }
    flags.resourceauraisolate = false
    flags.resourceauraface = false
    flags.resourceauraswing = false
    flags.resourceaurasync = true
    flags.resourceauramax = 3
    flags.resourceaurapad = 0.01

    flags.autoeat = false
    flags.autoeatthreshold = 1
    flags.autoeatitem = { "Bluefruit" }

    flags.autofarm = false
    flags.autoharvest = false
    flags.autoplant = false
    flags.autofarmmove = false
    flags.autofarmrange = 125
    flags.autofarmcache = 3
    flags.autofarmmovespeed = 17
    flags.autoplantitem = { "Bluefruit" }

    flags.autocraft = false
    flags.autocraftobject = "None"
    flags.autocraftuseamount = false
    flags.autocraftamount = 0
    flags.autocraftdelay = 0.05

    flags.autocampfire = false
    flags.autocampfirerange = 20
    flags.autocampfireitem = { "Leaves", "Log", "Wood" }
    flags.autocampfirethreshold = 250

    local function notify(text, extra)
        pcall(function()
            StarterGui:SetCore("SendNotification", {
                Title = "Boo Lite", Text = text .. (extra and (" " .. extra) or ""), Duration = 4,
            })
        end)
        print("[BooLite]", text, extra or "")
    end

    local function ping()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() / 1000
    end

    local function connect(signal, fn)
        local c = signal:Connect(fn)
        table.insert(Boo.connections, c)
        return c
    end

    local function toSet(v)
        local set = {}
        if type(v) == "string" then
            set[v] = true
        elseif type(v) == "table" then
            for k, name in pairs(v) do
                if type(name) == "string" then set[name] = true
                elseif type(k) == "string" and name == true then set[k] = true end
            end
        end
        return set
    end

    local function toList(v, valid)
        local list = {}
        if type(v) == "string" then
            if valid(v) then table.insert(list, v) end
        elseif type(v) == "table" then
            for _, name in ipairs(v) do
                if valid(name) then table.insert(list, name) end
            end
        end
        return list
    end

    local state = {
        inventory = {},
        inventorylist = {},
        validitems = {},
        chestitems = {},
        checkeditems = {},
        validmineaura = {},
        checkedmineaura = {},
        plantboxes = {},
        plants = {},
        lastChestItemInteract = {},
        chestteleports = {},
        tooltypes = {},
        weapons = { "Rock", "War Hammer", "Mace", "Club", "Battle Axe", "Crystal Stick", "God Rock", "Emerald Blade" },
    }

    local flagsT = {
        eating = false,
        crafting = false,
        autoChestItemsRunning = false,
        ismineauraing = false,
        isplayinghitanim = false,
    }

    local timers = {
        lastpickup = 0, lastresourceaura = 0, lastmineauracache = 0,
        lasteatcheck = 0, lastautofarmcache = 0, lastautofarmmove = 0,
        lastchestinteractcleanup = 0, lastcampfirecheck = 0,
    }

    local refs = {
        chosenchest = nil, chesthighlight = nil,
        autoeatIndex = nil, autoplantIndex = nil, autocampfireIndex = nil,
        hitanim1 = nil, hitanim2 = nil,
    }

    local restPoint = nil
    do
        local path = "Boo/games/" .. game.PlaceId .. "/restpoints/" .. localPlayer.UserId .. "/restpoint.txt"
        if isfile and isfile(path) then
            local x, y, z = readfile(path):match("([^,]+),%s*([^,]+),%s*([^,]+)")
            x, y, z = tonumber(x), tonumber(y), tonumber(z)
            if x and y and z then restPoint = Vector3.new(x, y, z) end
        end
    end

    local toolFolder = game_:FindFirstChild("tool")
    for _, mod in ipairs(toolFolder:GetChildren()) do
        state.tooltypes[mod.Name] = require(mod)
    end

    if hookfunction and client and bufferWriter and not getgenv().sendReliable then
        getgenv().sendReliable = hookfunction(client.sendReliable, function(a, b, c)
            if not getgenv().BooLite then return getgenv().sendReliable(a, b, c) end
            state.sendReliableTable = state.sendReliableTable
                or { cursor = 0, size = 256, ready = true, buff = buffer.create(256) }
            state.sendReliableTable = bufferWriter.load(state.sendReliableTable)
            bufferWriter.alloc(1)
            bufferWriter.u8(0)
            bufferWriter.alloc(1)
            bufferWriter.u8(a)
            b(c)
            state.sendReliableTable = bufferWriter.export()
            return getgenv().sendReliable(a, b, c)
        end)
    end

    local function firepacket(name, ...)
        if not Packets[name] then return false end
        Disc.ours = true
        local ok, err = pcall(function(...) Packets[name].send(...) end, ...)
        Disc.ours = false
        if not ok then
            state.lastPacketErr = name .. ": " .. tostring(err)
            warn("packet failed:", name, err)
            return false
        end
        return true
    end

    local function updateinventory()
        table.clear(state.inventory)
        local ordered, list = {}, {}
        local inv = GameUtil.Data and GameUtil.Data.inventory
        if type(inv) == "table" then
            for slot, item in pairs(inv) do
                if type(slot) == "number" and type(item) == "table" then
                    local nm = item.name or (item.itemID and ItemIDS[item.itemID])
                    if type(nm) == "string" then
                        table.insert(ordered, { item = nm, order = slot })
                    end
                end
            end
        end
        if #ordered == 0 then

            pcall(function()
                local invList = localPlayer.PlayerGui.MainGui.RightPanel.Inventory.List
                for _, child in ipairs(invList:GetChildren()) do
                    if child:IsA("GuiBase") then
                        table.insert(ordered, { item = child.Name, order = child.LayoutOrder })
                    end
                end
            end)
        end
        table.sort(ordered, function(a, b) return a.order < b.order end)
        for _, e in ipairs(ordered) do
            if state.inventory[e.item] == nil then state.inventory[e.item] = e.order end
            if not e.item:find("Chest") then table.insert(list, e.item) end
        end
        state.inventorylist = list
    end
    updateinventory()

    Packets.ItemAdded.listen(function(d)
        inventory.itemAdded(ItemIDS[d.itemID], d.quantity, d.index)
        updateinventory()
    end)
    Packets.ItemChanged.listen(function(d)
        inventory.itemChanged(d.key, d.quantity)
        updateinventory()
    end)
    Packets.ItemRemoved.listen(function(d)
        inventory.itemRemoved(d)
        updateinventory()
    end)

    local function getinventoryquantity(name)
        local slot = state.inventory[name]
        if not slot then return 0 end
        local item = GameUtil.Data.inventory[slot]
        if not item or not item.quantity then return nil end
        return tonumber(item.quantity) or 0
    end
    Boo.getQuantity = getinventoryquantity

    local function playToolAnimation(toolData, hasSecondary)
        local useType = toolData.useType
        if useType and hasSecondary then
            if flagsT.isplayinghitanim then
                if refs.hitanim1 then refs.hitanim1:Stop() refs.hitanim1 = nil end
                flagsT.isplayinghitanim = false
                refs.hitanim2 = animations.playAnimation("LSlash")
            else
                if refs.hitanim2 then refs.hitanim2:Stop() refs.hitanim2 = nil end
                flagsT.isplayinghitanim = true
                refs.hitanim1 = animations.playAnimation("Slash")
            end
        elseif useType then
            animations.playAnimation(useType)
        end
    end

    local function swingAnimation()
        local tool = ItemData[GameUtil.Data.toolbar[GameUtil.Data.equipped].name]
        if not tool or not tool.useType or not state.tooltypes[tool.useType] then return end
        animations.stopCustomAnimations()
        local speed = tool.speed
        if not speed then return end
        if statusEffects.playerHasEffect("Haste") and (tool.toolType == "Axe" or tool.toolType == "Pick") then
            speed -= speed * 0.1
        end
        local now = Clock.getServerTime(true)
        if speed <= now - GameUtil.Data.lastToolUse then
            GameUtil.Data.lastToolUse = now
            local sec = character.Tools:FindFirstChild("Secondary")
            playToolAnimation(tool, sec and sec:FindFirstChild("ToolWeld2") and true or false)
        end
    end

    local function equippedToolName()

        local d = GameUtil.Data
        local slot = d and d.equipped
        local e = type(slot) == "number" and d.toolbar and d.toolbar[slot]
        if type(e) == "table" then
            local nm = e.name or (e.itemID and ItemIDS[e.itemID])
            if type(nm) == "string" then return nm end
        end

        local tf = character and character:FindFirstChild("Tools")
        local tools = tf and tf:GetChildren() or {}
        if #tools == 1 and tools[1]:IsA("Model") then return tools[1].Name end
        for _, t in ipairs(tools) do
            if t:IsA("Model") and (table.find(state.weapons, t.Name) or t.Name:find("Axe") or t.Name:find("Pick")) then
                return t.Name
            end
        end
        return nil
    end

    local function getresource()
        local pos = humanoidRootPart.Position
        local best, bestDist = nil, flags.resourceaurasize
        for i = 1, #state.validmineaura do
            local r = state.validmineaura[i]
            if r and r.Parent then
                local d = (r:GetPivot().Position - pos).Magnitude
                if d <= bestDist then bestDist, best = d, r end
            end
        end
        return best, bestDist
    end

    local function entityIdOf(model)
        local id = model:GetAttribute("EntityID")
        if not id then
            for _, d in ipairs(model:GetDescendants()) do
                id = d:GetAttribute("EntityID")
                if id then break end
            end
        end
        return id
    end

    local function resourceaura(target)
        if not target or not target.Parent then return end
        local now = Clock.getServerTime(true)

        local interval = 0.05
        if flags.resourceaurasync then
            local nm = equippedToolName()
            local td = nm and ItemData[nm]
            local sp = td and td.speed
            if type(sp) == "number" and sp > 0 then
                if statusEffects.playerHasEffect("Haste") and (td.toolType == "Axe" or td.toolType == "Pick") then
                    sp = sp * 0.9
                end
                interval = math.max(sp + (flags.resourceaurapad or 0.01), 0.05)
            end
        end
        local last = math.max(tonumber(timers.lastresourceaura) or 0, tonumber(GameUtil.Data.lastToolUse) or 0)
        if now - last < interval then return end

        local pos = humanoidRootPart.Position
        local range = flags.resourceaurasize
        local cands, seen = {}, {}
        local function consider(model)
            if not model or not model.Parent then return end
            local id = entityIdOf(model)
            if not id or seen[id] then return end
            local d = (model:GetPivot().Position - pos).Magnitude
            if d > range then return end
            seen[id] = true
            cands[#cands + 1] = { id = id, d = d, model = model }
        end
        if flags.resourceauraisolate then
            consider(target)
        else
            for i = 1, #state.validmineaura do consider(state.validmineaura[i]) end
        end
        if #cands == 0 then return end
        table.sort(cands, function(a, b) return a.d < b.d end)
        local maxN = math.max(1, tonumber(flags.resourceauramax) or 3)
        for i = #cands, maxN + 1, -1 do cands[i] = nil end

        if flags.resourceauraswing then task.spawn(swingAnimation) end

        local cf = character:GetPivot()
        local function build(fmt)
            local list = {}
            for i, c in ipairs(cands) do
                if fmt == "ids" then
                    list[i] = c.id
                else
                    local cid = c.model:IsDescendantOf(Workspace.Players) and c.model:GetAttribute("clientIdentifier")
                    local critter = cid and rendering.critters[cid]
                    list[i] = {
                        entityID = c.id,
                        buffer = critter and interpolationBuffer.getBuffer(critter.playerBuffer) or nil,
                    }
                end
            end
            return { entityIDs = list, cframe = cf, timestamp = now }
        end
        local order = (state.swingFormat == "objects") and { "objects", "ids" } or { "ids", "objects" }
        local sent = false
        for _, fmt in ipairs(order) do
            local okB, payload = pcall(build, fmt)
            if okB and firepacket("SwingTool", payload) then
                state.swingFormat = fmt
                sent = true
                break
            end
        end
        if sent then
            timers.lastresourceaura = now
            local lu = tonumber(GameUtil.Data.lastToolUse) or 0
            if now > lu then GameUtil.Data.lastToolUse = now end
        end
    end

    local function cacheMineAura()
        table.clear(state.validmineaura)
        table.clear(state.checkedmineaura)

        local params = OverlapParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        local filter = { character, Workspace.Players, Workspace.Terrain, Workspace.Items }
        for _, t in ipairs(CollectionService:GetTagged("Contents")) do table.insert(filter, t) end
        params.FilterDescendantsInstances = filter

        local s = flags.resourceaurasize * 2.5
        local parts = Workspace:GetPartBoundsInBox(character:GetPivot(), Vector3.new(s, s, s), params)

        local targets = flags.resourceauratargets
        local function wants(name)
            return targets == name or (type(targets) == "table" and table.find(targets, name))
        end

        for i = 1, #parts do
            local model = parts[i]:FindFirstAncestorWhichIsA("Model")
            if model and not state.checkedmineaura[model] and model.Parent and model:IsA("Model") then
                local ok = false
                if wants("Resources") then
                    if model.Parent == (Workspace:FindFirstChild("Resources") or Workspace.Terrain) or model.Parent == Workspace:FindFirstChild("Mounds")
                            or model.Name == "Gold Node" or model.Name == "Iron Node" or model.Name == "Coal Node"
                            or model.Name == "Meteor Core" or model.Name == "Crystal Meteor Core"
                            or model.Name == "Crystal Meteor Rock" or model.Name == "Magnetite Meteor Rock"
                            or model.Name == "Small Rock" or model.Name == "Meteor Rock" then
                        ok = true
                    end
                end
                if not ok and wants("Critters")    and model.Parent == (Workspace:FindFirstChild("Critters") or Workspace.Terrain)    then ok = true end
                if not ok and wants("Deployables") and model.Parent == Workspace.Deployables then ok = true end
                if not ok and wants("Rubble")      and model.Parent == (Workspace:FindFirstChild("Rubble") or Workspace.Terrain)      then ok = true end

                if ok then
                    state.checkedmineaura[model] = true
                    state.validmineaura[#state.validmineaura + 1] = model
                end
            end
        end
    end

    local function doMineAura()

        local eqName = equippedToolName()
        if not eqName then return end
        if not (table.find(state.weapons, eqName) or eqName:find("Axe") or eqName:find("Pick")) then return end

        if #state.validmineaura > 0 then
            local res = getresource()
            if res then
                if flags.resourceauraface then
                    local p = res:GetPivot().Position
                    character:PivotTo(CFrame.lookAt(humanoidRootPart.Position,
                    Vector3.new(p.X, humanoidRootPart.Position.Y, p.Z)))
                end
                resourceaura(res)
                flagsT.ismineauraing = true
            else
                flagsT.ismineauraing = false
            end
        else
            flagsT.ismineauraing = false
        end

        if tick() - timers.lastmineauracache >= 0.1 then
            timers.lastmineauracache = tick()
            cacheMineAura()
        end
    end

    local function autoEatLoop()
        while Boo.running and flags.autoeat do
            if tick() - timers.lasteatcheck >= 1 then
                timers.lasteatcheck = tick()
                if not flagsT.eating and GameUtil.Data.stats.food < flags.autoeatthreshold then
                    flagsT.eating = true
                    local list = toList(flags.autoeatitem, function(n) return ItemIDS[n] and state.inventory[n] end)
                    if #list > 0 then
                        refs.autoeatIndex = (refs.autoeatIndex or 0) + 1
                        if #list < refs.autoeatIndex then refs.autoeatIndex = 1 end
                        local name = list[refs.autoeatIndex]
                        while true do
                            local slot = state.inventory[name]
                            if not slot then break end
                            firepacket("UseBagItem", slot)
                            task.wait(ping())
                            if not flags.autoeat or not Boo.running or GameUtil.Data.stats.food >= 100 then break end
                        end
                    end
                    flagsT.eating = false
                end
            end
            task.wait()
        end
        flagsT.eating = false
    end

    local function refreshautofarmtable(list, isPlantBox)
        for i = #list, 1, -1 do
            local entry = list[i]
            if not entry.Model or not entry.Model.Parent then
                table.remove(list, i)
            else
                local pos
                if isPlantBox then
                    local box = entry.Model:FindFirstChild("collisionBox")
                    if not box or entry.Model:FindFirstChild("Seed") then table.remove(list, i) continue end
                    pos = box.Position
                else
                    pos = entry.Model:GetPivot().Position
                end
                entry.Position = pos
                entry.Distance = (pos - humanoidRootPart.Position).Magnitude
                if entry.Distance > flags.autofarmrange then table.remove(list, i) end
            end
        end
        table.sort(list, function(a, b) return a.Distance < b.Distance end)
    end

    local function cacheautofarm()
        timers.lastautofarmcache = tick()
        table.clear(state.plantboxes)
        table.clear(state.plants)

        local seenBoxes, seenPlants = {}, {}

        local canPlant = #toList(flags.autoplantitem, function(n) return ItemIDS[n] and state.inventory[n] end) > 0

        local params = OverlapParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        local filter = { character, Workspace.Terrain, Workspace.Items, (Workspace:FindFirstChild("Rubble") or Workspace.Terrain),
        (Workspace:FindFirstChild("Resources") or Workspace.Terrain), Workspace.Players }
        for _, t in ipairs(CollectionService:GetTagged("Contents")) do table.insert(filter, t) end
        params.FilterDescendantsInstances = filter

        local range = flags.autofarmrange
        local center = CFrame.new(character:GetPivot().Position) - (Vector3.new(0, humanoid.HipHeight, 0) + Vector3.new(0, 2, 0))
        local parts = Workspace:GetPartBoundsInBox(center, Vector3.new(range * 2, 15, range * 2), params)

        for _, part in ipairs(parts) do
            local model = part:FindFirstAncestorWhichIsA("Model")
            if model then
                if flags.autoplant and canPlant and model.Parent == Workspace.Deployables then
                    if model.Name == "Plant Box" and model:FindFirstChild("collisionBox")
                            and not model:FindFirstChild("Seed") and not seenBoxes[model] then
                        local pos = model.collisionBox.Position
                        local dist = (pos - humanoidRootPart.Position).Magnitude
                        if dist <= range then
                            seenBoxes[model] = true
                            table.insert(state.plantboxes, { Model = model, Position = pos, Distance = dist })
                        end
                    end
                end

                if flags.autoharvest and not seenPlants[model]
                        and model.Parent ~= (Workspace:FindFirstChild("Resources") or Workspace.Terrain) and model.Parent ~= (Workspace:FindFirstChild("Critters") or Workspace.Terrain)
                        and model.Parent ~= Workspace.Deployables and model.Parent ~= (Workspace:FindFirstChild("Rubble") or Workspace.Terrain)
                        and model.Name ~= "Plant Box" then
                    local n = string.lower(model.Name)
                    if n:find("bush", 1, true) or n:find("tree", 1, true)
                            or n:find("crop", 1, true) or n:find("cacti", 1, true) then
                        local pos = model:GetPivot().Position
                        local dist = (pos - humanoidRootPart.Position).Magnitude
                        if dist <= range then
                            seenPlants[model] = true
                            table.insert(state.plants, { Model = model, Position = pos, Distance = dist })
                        end
                    end
                end
            end
        end

        refreshautofarmtable(state.plantboxes, true)
        refreshautofarmtable(state.plants, false)
    end

    local function autoFarmLoop()
        cacheautofarm()
        timers.lastautofarmmove = tick()

        while Boo.running and flags.autofarm do
            if flags.autofarmcache <= tick() - timers.lastautofarmcache then
                cacheautofarm()
            end

            task.spawn(function()
                if not flags.autofarmmove then timers.lastautofarmmove = tick() return end
                local pos
                local box = flags.autoplant and state.plantboxes[1] and state.plantboxes[1].Model
                if box and box:FindFirstChild("collisionBox") then pos = box.collisionBox.Position end
                if not pos and flags.autoharvest and state.plants[1] and state.plants[1].Model
                        and state.plants[1].Model.Parent then
                    pos = state.plants[1].Model:GetPivot().Position
                end
                if not pos and restPoint then pos = restPoint end

                if pos then
                    local goal = pos + Vector3.new(0, 3, 0)
                    local cur = humanoidRootPart.Position
                    local diff = goal - cur
                    local mag = diff.Magnitude
                    if mag > 0.1 then
                        local now = tick()
                        local step = math.min(flags.autofarmmovespeed * math.clamp(now - timers.lastautofarmmove, 0, 1/30), mag)
                        humanoidRootPart.CFrame = CFrame.new(cur + diff.Unit * step)
                        timers.lastautofarmmove = now
                    else
                        humanoidRootPart.CFrame = CFrame.new(goal)
                        timers.lastautofarmmove = tick()
                    end
                else
                    timers.lastautofarmmove = tick()
                end
            end)

            task.spawn(function()
                if flags.autoharvest and #state.plants > 0 then
                    for i = 1, #state.plants do
                        local p = state.plants[i]
                        if p and p.Model and p.Model.Parent then
                            if (p.Model:GetPivot().Position - humanoidRootPart.Position).Magnitude <= 25 then
                                firepacket("Pickup", p.Model:GetAttribute("EntityID"))
                                table.remove(state.plants, i)
                                refreshautofarmtable(state.plants, false)
                                return
                            end
                        else
                            table.remove(state.plants, i)
                            refreshautofarmtable(state.plants, false)
                            return
                        end
                    end
                end
            end)

            task.spawn(function()
                if flags.autoplant and #state.plantboxes > 0 then
                    local found, idx
                    for i = 1, #state.plantboxes do
                        local b = state.plantboxes[i]
                        if b and b.Model and b.Model.Parent and b.Model:FindFirstChild("collisionBox") then
                            if (b.Model.collisionBox.Position - humanoidRootPart.Position).Magnitude <= 25 then
                                found, idx = b, i
                                break
                            end
                        else
                            table.remove(state.plantboxes, i)
                            refreshautofarmtable(state.plantboxes, true)
                            return
                        end
                    end

                    if found then
                        local list = toList(flags.autoplantitem, function(n) return ItemIDS[n] and state.inventory[n] end)
                        if #list > 0 then
                            refs.autoplantIndex = (refs.autoplantIndex or 0) + 1
                            if #list < refs.autoplantIndex then refs.autoplantIndex = 1 end
                            local name = list[refs.autoplantIndex]
                            if not found.Model:FindFirstChild("Seed") then
                                firepacket("InteractStructure", {
                                    entityID = found.Model:GetAttribute("EntityID"),
                                    itemID = ItemIDS[name],
                                })
                            else
                                table.remove(state.plantboxes, idx)
                                refreshautofarmtable(state.plantboxes, true)
                            end
                        end
                    end
                end
            end)

            task.wait()
        end
    end

    function Boo.setRestPoint()
        restPoint = character:GetPivot().Position
        if makefolder and writefile then
            local base = "Boo/games/" .. game.PlaceId .. "/restpoints/" .. localPlayer.UserId
            local acc = ""
            for part in string.gmatch(base, "[^/]+") do
                acc = acc == "" and part or acc .. "/" .. part
                if not isfolder(acc) then makefolder(acc) end
            end
            writefile(base .. "/restpoint.txt", restPoint.X .. ", " .. restPoint.Y .. ", " .. restPoint.Z)
        end
        notify("Rest point guardado")
    end

    local function autoCraft()
        if flagsT.crafting then return end

        if flags.autocraftuseamount then
            local amount = tonumber(flags.autocraftamount)
            if not amount or amount <= 0 then flags.autocraft = false return end

            local itemName = flags.autocraftobject
            if not ItemIDS[itemName] then notify("Invalid item") flags.autocraft = false return end

            flagsT.crafting = true
            local start = getinventoryquantity(itemName)
            if not start then flagsT.crafting = false flags.autocraft = false return end

            local goal, current = start + amount, start
            while current < goal and Boo.running do
                if not GameUtil.canCraftItem(itemName, nil, true) then
                    if flags.autocraftdelay > 0 then task.wait(flags.autocraftdelay) else task.wait() end
                    current = getinventoryquantity(itemName) or 0
                    if not flags.autocraft then flagsT.crafting = false return end
                    continue
                end
                if not flags.autocraft then flagsT.crafting = false return end

                local before = current
                firepacket("CraftItem", ItemIDS[itemName])
                if flags.autocraftdelay > 0 then task.wait(flags.autocraftdelay) end

                local t0 = tick()
                while true do
                    current = getinventoryquantity(itemName) or 0
                    task.wait()
                    if not flags.autocraft or current ~= before or tick() - t0 >= 3 then break end
                end
            end

            if flags.autocraft then
                notify("Crafteo terminado", itemName .. " x" .. math.max(current - start, 0))
            end
            flagsT.crafting = false
            flags.autocraft = false
        else
            flagsT.crafting = true
            while Boo.running and flags.autocraft do
                local itemName = flags.autocraftobject
                if not ItemIDS[itemName] then
                    notify("Invalid item")
                    flags.autocraft = false
                    break
                end
                if GameUtil.canCraftItem(itemName, nil, true) then
                    firepacket("CraftItem", ItemIDS[itemName])
                end
                if flags.autocraftdelay > 0 then task.wait(flags.autocraftdelay) else task.wait() end
            end
            flagsT.crafting = false
        end
    end

    local function campfireValue(fire)
        local ok, v = pcall(function()
            return tonumber(fire.Board.Billboard.Backdrop.TextLabel.Text)
        end)
        return ok and v or nil
    end

    local function feedCampfire(fire)
        local list = toList(flags.autocampfireitem, function(n) return ItemIDS[n] and state.inventory[n] end)
        if #list == 0 then return end
        while Boo.running and flags.autocampfire and fire.Parent do
            local value = campfireValue(fire)
            if not value or value >= flags.autocampfirethreshold then break end

            list = toList(flags.autocampfireitem, function(n) return ItemIDS[n] and state.inventory[n] end)
            if #list == 0 then break end
            refs.autocampfireIndex = (refs.autocampfireIndex or 0) + 1
            if #list < refs.autocampfireIndex then refs.autocampfireIndex = 1 end
            local name = list[refs.autocampfireIndex]
            firepacket("InteractStructure", { entityID = fire:GetAttribute("EntityID"), itemID = ItemIDS[name] })
            task.wait(ping())
        end
    end

    local function autoCampfireLoop()
        while Boo.running and flags.autocampfire do
            if tick() - timers.lastcampfirecheck >= 1 then
                timers.lastcampfirecheck = tick()
                task.spawn(function()
                    for _, child in ipairs(Workspace.Deployables:GetChildren()) do
                        if child.Name == "Campfire" and humanoidRootPart then
                            local dist = (child:GetPivot().Position - humanoidRootPart.Position).Magnitude
                            if dist <= flags.autocampfirerange then
                                local value = campfireValue(child)
                                if value and value < flags.autocampfirethreshold then
                                    feedCampfire(child)
                                end
                            end
                        end
                    end
                end)
            end
            task.wait()
        end
    end

    connect(RunService.Heartbeat, function()
        if not character or not character.Parent then return end
        if not humanoid or humanoid.Health <= 0 then return end
        if not humanoidRootPart or not humanoidRootPart.Parent then return end
        if not localPlayer:GetAttribute("hasSpawned") then return end

        if tick() - timers.lastchestinteractcleanup >= 30 then
            timers.lastchestinteractcleanup = tick()
            local cutoff = tick() - 10
            for k, v in pairs(state.lastChestItemInteract) do
                if v < cutoff then state.lastChestItemInteract[k] = nil end
            end
        end
    end)

    connect(RunService.RenderStepped, function()
        if not character or not character.Parent then return end
        if not humanoid or humanoid.Health <= 0 then return end
        if not humanoidRootPart or not humanoidRootPart.Parent then return end
        if not localPlayer:GetAttribute("hasSpawned") then return end

        if flags.resourceaura then
            doMineAura()
        else
            flagsT.ismineauraing = false
        end
    end)

    connect(localPlayer.CharacterAdded, function(char)
        character = char
        humanoid = char:WaitForChild("Humanoid")
        humanoidRootPart = char:WaitForChild("HumanoidRootPart")
        flagsT.eating = false
    end)

    Boo.callbacks.autoeat = function(on) if on then task.spawn(autoEatLoop) end end
    Boo.callbacks.autofarm = function(on) if on then task.spawn(autoFarmLoop) end end
    Boo.callbacks.autocraft = function(on) if on then task.spawn(autoCraft) end end
    Boo.callbacks.autocampfire = function(on) if on then task.spawn(autoCampfireLoop) end end

    function Boo.set(name, value)
        if flags[name] == nil then warn("flag inexistente:", name) return end
        flags[name] = value
        if Boo.callbacks[name] then Boo.callbacks[name](value) end
    end

    function Boo.unload()
        Boo.running = false
        for k, v in pairs(flags) do
            if type(v) == "boolean" then flags[k] = false end
        end
        for _, c in ipairs(Boo.connections) do pcall(function() c:Disconnect() end) end
        table.clear(Boo.connections)
        if refs.chosenchest and refs.chosenchest.highlight then refs.chosenchest.highlight:Destroy() end
        getgenv().BooLite = nil
    end

    function Boo.debug()
        local eqn = equippedToolName()
        return string.format("spawned=%s | tool=%s | resources in range=%d | nearby items=%d | pickup=%s mine=%s eat=%s farm=%s",
            tostring(localPlayer:GetAttribute("hasSpawned")), eqn or "NINGUNA (equipa pico/hacha)",
            #state.validmineaura, 0, "farm2", tostring(flags.resourceaura),
        tostring(flags.autoeat), tostring(flags.autofarm))
            .. "\nLast packet error: " .. tostring(state.lastPacketErr)
            .. "\n" .. Disc.spyReport()
    end

    booStatus("Boo Lite: ready")
    notify("Boo Lite cargado")
    return Boo
end

task.spawn(function()
    local okB, Boo = pcall(loadBoo)
    if not okB or type(Boo) ~= "table" then
        warn("[Hub] Boo Lite: " .. tostring(Boo))
        booStatus("Boo Lite ERROR: " .. tostring(Boo))
        return
    end
    local flags = Boo.flags
    local syncs = {}

    local GOLD_FLAGS = { "resourceaura", "autoeat", "autofarm", "autoharvest", "autoplant", "autocampfire" }
    StatsActions.setBoo = function(on)
        for _, name in ipairs(GOLD_FLAGS) do pcall(Boo.set, name, on) end
    end

    local function bToggle(label, flag)
        local reg = TabBoo:AddToggle(label, flags[flag], function(v) Boo.set(flag, v) end)
        syncs[#syncs + 1] = function() reg.SetValue(flags[flag]) end
    end

    local function bBox(label, flag, kind)
        local cur = flags[flag]
        local txt = type(cur) == "table" and table.concat(cur, ", ") or tostring(cur)
        TabBoo:AddInput(label, txt, function(t)
            if t == "" then return end
            if kind == "number" then
                local n = tonumber(t)
                if n then flags[flag] = n end
            elseif kind == "list" then
                local list = {}
                for name in string.gmatch(t, "[^,]+") do
                    list[#list + 1] = (name:gsub("^%s+", ""):gsub("%s+$", ""))
                end
                flags[flag] = list
            else
                flags[flag] = t
            end
        end)
    end

    bToggle("Mine Aura", "resourceaura")
    bBox("Mine range", "resourceaurasize", "number")
    TabBoo:AddSlider("Mine: targets per swing", 1, 10, flags.resourceauramax or 3, 1, function(v)
        flags.resourceauramax = v
    end)

    TabBoo:AddSlider("Mine: timing margin (s)", -0.05, 0.1, flags.resourceaurapad or 0.01, 0.005, function(v)
        flags.resourceaurapad = v
    end)
    bToggle("Mine swing anim", "resourceauraswing")
    bToggle("Mine: respect tool speed", "resourceaurasync")
    bToggle("Auto Eat", "autoeat")
    bBox("Eat threshold", "autoeatthreshold", "number")
    bBox("Eat items (Bloodfruit, Apple)", "autoeatitem", "list")
    bToggle("Auto Farm", "autofarm")
    bToggle("Auto Harvest", "autoharvest")
    bToggle("Auto Plant", "autoplant")
    bToggle("Auto Move", "autofarmmove")
    bBox("Plant items (Bloodfruit, Berry)", "autoplantitem", "list")
    bBox("Farm range", "autofarmrange", "number")
    bToggle("Auto Campfire", "autocampfire")
    bBox("Campfire range", "autocampfirerange", "number")
    bBox("Campfire items (Leaves, Wood, Log, Coal)", "autocampfireitem", "list")
    bBox("Campfire threshold (50-250)", "autocampfirethreshold", "number")
    bToggle("Auto Craft", "autocraft")
    bBox("Craft item (e.g. Steel)", "autocraftobject", "text")
    bToggle("Craft by amount", "autocraftuseamount")
    bBox("Craft amount", "autocraftamount", "number")
    booStatus("Boo Lite: ready.")

    table.insert(Hub.OnClose, function()
        local b = getgenv and getgenv().BooLite
        if b and b.unload then b.unload() end
    end)

    while Boo.running do
        for _, refresh in ipairs(syncs) do refresh() end
        task.wait(0.25)
    end
end)

local loadLbl = TabFarm:AddLabel("Farm2: searching for game modules...")
task.spawn(function()
    local okF, errF = pcall(function()
        local Players = game:GetService("Players")
        local RS = game:GetService("ReplicatedStorage")
        local RunService = game:GetService("RunService")
        local UIS = game:GetService("UserInputService")
        local Stats = game:GetService("Stats")
        local StarterGui = game:GetService("StarterGui")
        local env = (getgenv and getgenv()) or _G
        local plr = Players.LocalPlayer

        if env.V_F2 then pcall(env.V_F2.unload) end
        if not game:IsLoaded() then game.Loaded:Wait() end

        local AF = { running = true, conns = {}, cards = {} }
        env.V_F2 = AF
        local function connect(sig, fn) local c = sig:Connect(fn) AF.conns[#AF.conns + 1] = c return c end

        local t0 = tick()
        local LOG = {}
        local function log(s)
            LOG[#LOG + 1] = ("[%7.1f] %s"):format(tick() - t0, s)
            if #LOG > 300 then table.remove(LOG, 1) end
        end
        local function notify(t)
            pcall(function() StarterGui:SetCore("SendNotification", { Title = "Vtoby Farm2", Text = t, Duration = 4 }) end)
            log(t)
        end
        local feat = {}
        local function mark(name, ok, note)
            local f = feat[name]
            if not f then f = { ok = 0, fail = 0, note = "", last = 0 } feat[name] = f end
            if ok then f.ok = f.ok + 1 f.last = tick() else f.fail = f.fail + 1 end
            if note then f.note = note end
        end
        local function statusText(name)
            local f = feat[name]
            if not f then return "waiting..." end
            local ago = f.last > 0 and (" | last ok " .. math.floor(tick() - f.last) .. "s ago") or ""
            if f.ok == 0 and f.fail > 0 then return "FAILED: " .. f.note end
            if f.fail > 0 and tick() - f.last > 30 then return "WARNING: " .. f.note .. " (ok " .. f.ok .. ")" end
            return "OK x" .. f.ok .. ago .. (f.note ~= "" and (" | " .. f.note) or "")
        end

        local F = {
            speed = false, speedVal = 19,
            pickup = false, pickupAll = true, pickupList = "Gold", pickupRange = 40,
            tp = false, tpAll = false, tpList = "Raw Gold", tpRange = 25,
            chestPick = false, chestPickAll = true, chestPickList = "Gold", chestPickRange = 30,
            delete = false, deleteAll = false, deleteList = "Wood, Log, Stone, Raw Iron, Leaves", deleteRange = 25,
            drop = false, dropList = "Bluefruit", dropAmount = 300, dropDelay = 0.1,
            waste = false, wasteList = "Bluefruit", wasteKeep = 100, wasteDelay = 0.1, wasteDrop = true,
            antiAfk = false,
        }
        AF.flags = F

        local function matchSet(str)
            local set = {}
            for n in tostring(str):gmatch("[^,]+") do
                local k = (n:gsub("^%s+", ""):gsub("%s+$", "")):lower()
                if k ~= "" then set[k] = true end
            end
            return set
        end
        local function listSet(str)
            local set = {}
            for n in tostring(str):gmatch("[^,]+") do set[(n:gsub("^%s+", ""):gsub("%s+$", ""))] = true end
            return set
        end

        local function char()
            local c = plr.Character
            local h = c and c:FindFirstChildOfClass("Humanoid")
            local r = c and c:FindFirstChild("HumanoidRootPart")
            if h and r and h.Health > 0 then return c, h, r end
        end

        local sigs = {
            Packets = function(t) return type(t.EquipTool) == "table" and type(t.EquipTool.send) == "function" end,
            GameUtil = function(t) return type(t.Data) == "table" and (type(t.canCraftItem) == "function" or t.Data.toolbar ~= nil or t.Data.inventory ~= nil) end,
            ItemIDS = function(t) return type(t.Gold) == "number" or type(t.Wood) == "number" end,
            functions = function(t) return type(t.canBearLoad) == "function" end,
        }
        local M = {}
        local lastScan = 0
        local function ensureModules(force)
            local missing = false
            for k in pairs(sigs) do if not M[k] then missing = true end end
            if not missing or (not force and tick() - lastScan < 5) then return end
            lastScan = tick()
            pcall(function()
                for k in pairs(sigs) do
                    if not M[k] then
                        local okD, r = pcall(Disc.get, k)
                        if okD and r then M[k] = r log("module " .. k .. ": (Hub)") end
                    end
                end
            end)
            local list, seen = {}, {}
            local function add(m) if typeof(m) == "Instance" and m:IsA("ModuleScript") and not seen[m] then seen[m] = true list[#list + 1] = m end end
            if getloadedmodules then pcall(function() for _, m in ipairs(getloadedmodules()) do add(m) end end) end
            for _, d in ipairs(RS:GetDescendants()) do add(d) end
            for _, m in ipairs(list) do
                local pending = false
                for k in pairs(sigs) do if not M[k] then pending = true break end end
                if not pending then break end
                local ok, t = pcall(require, m)
                if ok and type(t) == "table" then
                    for k, sig in pairs(sigs) do
                        if not M[k] then
                            local okS, res = pcall(sig, t)
                            if okS and res then M[k] = t log("module " .. k .. ": " .. m:GetFullName()) end
                        end
                    end
                end
            end
        end

        local pk = {}
        local function resolvePackets()
            local P = M.Packets
            if not P then return end
            local function find(canon, pats)
                local c = P[canon]
                if type(c) == "table" and type(c.send) == "function" then return canon end
                for name, p in pairs(P) do
                    if type(name) == "string" and type(p) == "table" and type(p.send) == "function" then
                        local l = name:lower()
                        for _, pat in ipairs(pats) do if l:find(pat, 1, true) then return name end end
                    end
                end
            end
            local new = {
                Pickup = find("Pickup", { "pickup" }),
                Drop = find("DropBagItem", { "dropbag", "drop" }),
                Force = find("ForceInteract", { "forceinteract", "interact" }),
                Eat = find("UseBagItem", { "usebag", "useitem" }),
            }
            for k, v in pairs(new) do
                if pk[k] ~= v then log("packet " .. k .. " -> " .. tostring(v)) end
                pk[k] = v
            end
        end

        local function startup()
            local t = tick()
            while tick() - t < 60 and not (M.Packets and M.GameUtil) do
                ensureModules(true)
                if M.Packets and M.GameUtil then break end
                task.wait(1)
            end
            resolvePackets()
        end
        startup()

        pcall(function()
            local function req(name, hint)
                local cur = RS
                for seg in hint:gmatch("[^%.]+") do cur = cur and cur:FindFirstChild(seg) end
                if cur and cur:IsA("ModuleScript") then return require(cur) end
                for _, m in ipairs(RS:GetDescendants()) do
                    if m:IsA("ModuleScript") and m.Name:lower() == name:lower() then return require(m) end
                end
            end
            local bufferWriter = req("bufferWriter", "Modules.libraries.byteNet.process.bufferWriter")
            local client = req("client", "Modules.libraries.byteNet.process.client")
            if bufferWriter and type(bufferWriter.alloc) ~= "function" then bufferWriter = nil end
            if client and type(client.sendReliable) ~= "function" then client = nil end
            if env.sendReliable then
                if not env.BooLite then env.BooLite = { unload = function() end, flags = {}, connections = {}, running = true, dummy = true } end
            elseif hookfunction and client and bufferWriter then
                local st
                env.BooLite = env.BooLite or { unload = function() end, flags = {}, connections = {}, running = true, dummy = true }
                env.sendReliable = hookfunction(client.sendReliable, function(a, b, c)
                    if not env.BooLite then return env.sendReliable(a, b, c) end
                    st = st or { cursor = 0, size = 256, ready = true, buff = buffer.create(256) }
                    st = bufferWriter.load(st)
                    bufferWriter.alloc(1) bufferWriter.u8(0)
                    bufferWriter.alloc(1) bufferWriter.u8(a)
                    b(c)
                    st = bufferWriter.export()
                    return env.sendReliable(a, b, c)
                end)
                log("hook sendReliable instalado")
            end
        end)

        local function fire(kind, ...)
            local name = pk[kind]
            if not name or not M.Packets or not M.Packets[name] then return false end
            pcall(function() Disc.ours = true end)
            local ok, err = pcall(M.Packets[name].send, ...)
            pcall(function() Disc.ours = false end)
            if not ok then log("packet " .. name .. " failed: " .. tostring(err)) end
            return ok
        end
        local function ping()
            local ok, v = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() / 1000 end)
            return ok and v or 0.1
        end

        local function runLoop(name, interval, fn)
            task.spawn(function()
                local errs = 0
                while AF.running do
                    local ok, err = pcall(fn)
                    if ok then errs = 0 else
                        errs = errs + 1
                        log(name .. " error: " .. tostring(err))
                        if errs >= 5 then
                            mark(name, false, "errores repetidos: " .. tostring(err))
                            errs = 0
                            task.wait(5)
                            ensureModules(true) resolvePackets()
                        end
                    end
                    task.wait(interval)
                end
            end)
        end

        local function itemsFolder() return workspace:FindFirstChild("Items") end
        local function itemPos(item)
            local ok, p = pcall(function() return item:GetPivot().Position end)
            return ok and p or nil
        end

        local speedResets = 0
        local function enforceSpeed()
            if not F.speed then return end
            local _, h = char()
            if h and h.WalkSpeed ~= F.speedVal then
                if feat.Velocidad and feat.Velocidad.ok > 0 then speedResets = speedResets + 1 end
                h.WalkSpeed = F.speedVal
                mark("Speed", true, speedResets > 0 and ("the game overrides it, reapplying") or "")
            end
        end
        connect(RunService.Heartbeat, enforceSpeed)
        connect(RunService.RenderStepped, enforceSpeed)

        local sentPick = setmetatable({}, { __mode = "k" })
        local tpHandled = setmetatable({}, { __mode = "k" })
        runLoop("Pickup", 0.1, function()
            if not F.pickup then return end
            local _, _, root = char()
            local items = itemsFolder()
            if not root or not items then return end
            local now = tick()
            for item, info in pairs(sentPick) do
                if not item.Parent then
                    mark("Pickup", true, "")
                    sentPick[item] = nil
                end
            end
            local want = (not F.pickupAll) and matchSet(F.pickupList) or nil
            local did = 0
            for _, item in ipairs(items:GetChildren()) do
                if did >= 2 then break end
                if F.pickupAll or (want and want[item.Name:lower()]) then
                    local p = itemPos(item)
                    if p and (p - root.Position).Magnitude <= F.pickupRange and not (F.tp and tpHandled[item]) then
                        local info = sentPick[item]
                        if not info then info = { n = 0, t = 0, block = 0 } sentPick[item] = info end
                        if now >= info.block and now - info.t >= 0.4 then
                            local canBear = true
                            if M.functions then
                                local okB, r = pcall(M.functions.canBearLoad, item)
                                if okB then canBear = r end
                            end
                            if canBear then
                                info.n = info.n + 1
                                info.t = now
                                did = did + 1
                                local id = item:GetAttribute("EntityID")
                                if info.n <= 3 then
                                    if not (id and fire("Pickup", id)) then mark("Pickup", false, "could not send the Pickup packet") end
                                elseif info.n <= 6 then

                                    local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
                                    if prompt and fireproximityprompt then pcall(fireproximityprompt, prompt) end
                                    mark("Pickup", false, "cannot be picked up via packet, trying prompt")
                                else
                                    info.block = now + 10
                                    info.n = 0
                                    mark("Pickup", false, item.Name .. " cannot be picked up (ignored for 10s)")
                                end
                            end
                        end
                    end
                end
            end
        end)

        local manualChest, autoChest, chestHl = nil, nil, nil
        local lastChestScan, lastFullScan = 0, 0
        local function chestOk(m) return m and m.Parent and m:FindFirstChild("Hitbox") end
        local function findChests(full)
            local list = {}
            local function consider(m)
                if m:IsA("Model") and m.Name:find("Chest") and m:FindFirstChild("Hitbox") then list[#list + 1] = m end
            end
            local dep = workspace:FindFirstChild("Deployables")
            if dep then for _, m in ipairs(dep:GetChildren()) do consider(m) end end
            if #list == 0 and full then
                for _, d in ipairs(workspace:GetDescendants()) do consider(d) end
            end
            return list
        end
        local function setHighlight(model)
            if chestHl and chestHl.Adornee == model then return end
            if chestHl then pcall(function() chestHl:Destroy() end) chestHl = nil end
            if model then
                chestHl = Instance.new("Highlight")
                chestHl.Adornee = model chestHl.Parent = model
                chestHl.FillColor = Color3.new(1, 1, 1) chestHl.FillTransparency = 0.6
                chestHl.DepthMode = Enum.HighlightDepthMode.Occluded
            end
        end
        local function getChest()
            if chestOk(manualChest) then setHighlight(manualChest) return manualChest end
            if manualChest then log("the selected chest no longer exists") end
            manualChest = nil
            setHighlight(nil)
            return nil
        end

        local selecting, chestLbl = false, nil
        local selectMsg, selectUntil = nil, 0
        local function say(msg)
            selectMsg, selectUntil = msg, tick() + 6
            if chestLbl then chestLbl.Text = msg end
            log(msg)
        end
        local function overOurUI(pos)
            local w = Hub and Hub.Main
            if not w or not w.Parent then return false end
            local a, z = w.AbsolutePosition, w.AbsoluteSize
            return pos.X >= a.X and pos.X <= a.X + z.X and pos.Y >= a.Y and pos.Y <= a.Y + z.Y
        end
        local function chestFromInstance(inst)
            local m = inst
            while m and m ~= workspace do
                if m:IsA("Model") and (m.Name:find("Chest") or m:FindFirstChild("Hitbox")) and m.Name ~= "Players" then
                    if m.Name:find("Chest") then return m end
                end
                m = m.Parent
            end
            return nil
        end
        connect(UIS.InputBegan, function(input)
            if not selecting then return end
            local t = input.UserInputType
            if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
            if overOurUI(Vector2.new(input.Position.X, input.Position.Y)) then return end
            local cam = workspace.CurrentCamera
            local ray = cam:ScreenPointToRay(input.Position.X, input.Position.Y)
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            local c = plr.Character
            params.FilterDescendantsInstances = c and { c } or {}
            local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
            local model = hit and chestFromInstance(hit.Instance)
            if not model and hit then

                local best, bd = nil, 15
                for _, m in ipairs(findChests(true)) do
                    local hb = m:FindFirstChild("Hitbox")
                    local d = hb and (hb.Position - hit.Position).Magnitude or math.huge
                    if d < bd then best, bd = m, d end
                end
                model = best
            end
            if not model then
                say(hit and ("You tapped '" .. hit.Instance.Name .. "' (not a chest), try again") or "Nothing was tapped, try again")
                return
            end
            selecting = false
            if manualChest == model then manualChest = nil say("Chest removed")
            else manualChest = model say("Chest selected: " .. model.Name) notify("Chest selected: " .. model.Name) end
        end)

        function AF.selectChest()
            selecting = true
            say("Tap a chest on the map...")
        end
        function AF.chestName()
            local c = chestOk(manualChest) and manualChest or nil
            return c and c.Name or nil
        end

        local chestMethod, tpStreak = 1, 0
        local moved = setmetatable({}, { __mode = "k" })
        local busy = setmetatable({}, { __mode = "k" })
        local function movePivot(item, hb)
            if not (item and item.Parent and hb and hb.Parent) then return end
            if item:IsA("Model") then
                if item.PrimaryPart and not item.PrimaryPart.Anchored then item:PivotTo(hb.CFrame) end
            elseif item:IsA("BasePart") and not item.Anchored then
                item:PivotTo(hb.CFrame)
            end
        end

        runLoop("Chest", 0.5, function()
            local c = getChest()
        end)
        runLoop("Chest TP", 0, function()
            if not F.tp then tpHandled = setmetatable({}, { __mode = "k" }) return end
            local _, _, root = char()
            local items = itemsFolder()
            if not root or not items then return end

            for item, info in pairs(moved) do
                if tick() - info.t > 0.35 then
                    moved[item] = nil
                    if not item.Parent or item.Parent ~= items then
                        tpStreak = 0
                        mark("Chest TP", true, "metodo " .. chestMethod)
                    else
                        local p = itemPos(item)
                        if p and info.hb.Parent and (p - info.hb.Position).Magnitude > 8 then
                            tpStreak = tpStreak + 1
                            mark("Chest TP", false, "the server returns the item (method " .. chestMethod .. ")")
                            if tpStreak >= 5 then
                                chestMethod = chestMethod == 1 and 2 or 1
                                tpStreak = 0
                                log("TP: switched to method " .. chestMethod)
                            end
                        end
                    end
                end
            end
            local chest = getChest()
            if not chest then mark("Chest TP", false, "select a chest (Select Chest button)") return end
            local hb = chest:FindFirstChild("Hitbox")
            local want = (not F.tpAll) and matchSet(F.tpList) or nil
            if want and next(want) == nil then mark("Chest TP", false, "enter which item to send (or enable ALL)") return end
            for _, item in ipairs(items:GetChildren()) do
                if F.tpAll or (want and want[item.Name:lower()]) then
                    local p = itemPos(item)
                    if p and (p - root.Position).Magnitude <= F.tpRange then
                        tpHandled[item] = true
                        if not busy[item] and not moved[item] then
                            local anchored = (item:IsA("Model") and item.PrimaryPart and item.PrimaryPart.Anchored)
                                or (item:IsA("BasePart") and item.Anchored)
                            if anchored or chestMethod == 2 then
                                local id = item:GetAttribute("EntityID")
                                if id then
                                    busy[item] = true
                                    task.spawn(function()
                                        fire("Force", id)
                                        task.wait(ping())
                                        movePivot(item, hb)
                                        moved[item] = { t = tick(), hb = hb }
                                        busy[item] = nil
                                    end)
                                end
                            else
                                movePivot(item, hb)
                                moved[item] = { t = tick(), hb = hb }
                            end
                        end
                    end
                end
            end
        end)

        local CollectionService = game:GetService("CollectionService")
        local sentChest = setmetatable({}, { __mode = "k" })
        runLoop("Chest Pick", 0.15, function()
            if not F.chestPick then return end
            local _, _, root = char()
            if not root then return end
            local now = tick()
            for item in pairs(sentChest) do
                if not item.Parent then
                    mark("Chest Pick", true, "")
                    sentChest[item] = nil
                end
            end
            local want = (not F.chestPickAll) and matchSet(F.chestPickList) or nil
            local did, seenAny = 0, false
            for _, container in ipairs(CollectionService:GetTagged("Contents")) do
                if did >= 3 then break end
                for _, item in ipairs(container:GetChildren()) do
                    if did >= 3 then break end
                    local id = item:GetAttribute("EntityID")
                    if id and (F.chestPickAll or (want and want[item.Name:lower()])) then
                        local p = itemPos(item)
                        if p and (p - root.Position).Magnitude <= F.chestPickRange then
                            seenAny = true
                            local info = sentChest[item]
                            if not info then info = { n = 0, t = 0, block = 0 } sentChest[item] = info end
                            if now >= info.block and now - info.t >= 0.4 then
                                local canBear = true
                                if M.functions then
                                    local okB, r = pcall(M.functions.canBearLoad, item)
                                    if okB then canBear = r end
                                end
                                if canBear then
                                    info.n = info.n + 1
                                    info.t = now
                                    did = did + 1
                                    if info.n <= 4 then
                                        if not fire("Pickup", id) then mark("Chest Pick", false, "could not send the Pickup packet") end
                                    else
                                        info.block = now + 10
                                        info.n = 0
                                        mark("Chest Pick", false, item.Name .. " will not leave the chest (ignored for 10s)")
                                    end
                                else
                                    mark("Chest Pick", false, "mochila llena")
                                end
                            end
                        end
                    end
                end
            end
        end)

        runLoop("Delete", 0.2, function()
            if not F.delete then return end
            local _, _, root = char()
            local items = itemsFolder()
            if not root or not items then return end
            local want = (not F.deleteAll) and matchSet(F.deleteList) or nil
            local n = 0
            for _, item in ipairs(items:GetChildren()) do
                if F.deleteAll or (want and want[item.Name:lower()]) then
                    local p = itemPos(item)
                    if p and (p - root.Position).Magnitude <= F.deleteRange then
                        item:Destroy() n = n + 1
                    end
                end
            end
            if n > 0 then mark("Delete", true, "") end
        end)

        local function invCounts()
            local out = {}
            local inv = M.GameUtil and M.GameUtil.Data and M.GameUtil.Data.inventory
            if type(inv) == "table" then
                for slot, item in pairs(inv) do
                    if type(slot) == "number" and type(item) == "table" then
                        local nm = item.name or (item.itemID and M.ItemIDS and M.ItemIDS[item.itemID])
                        if type(nm) == "string" and not out[nm] then out[nm] = { slot = slot, qty = tonumber(item.quantity) or 0 } end
                    end
                end
            else
                mark("Drop", false, "cannot read your inventory")
            end
            return out
        end

        runLoop("Drop", 0.3, function()
            if not F.drop then return end
            local amount = math.max(1, math.floor(tonumber(F.dropAmount) or 1))
            local report_ = {}
            for name in pairs(listSet(F.dropList)) do
                if not (AF.running and F.drop) then break end
                local e0 = invCounts()[name]
                if not e0 or e0.qty <= 0 then
                    mark("Drop", false, name .. ": you do not have that item")
                else
                    local start = e0.qty
                    local target = math.min(amount, start)
                    if not fire("Drop", e0.slot) then mark("Drop", false, "no drop packet") break end
                    task.wait(ping() * 1.5 + 0.15)
                    local e1 = invCounts()[name]
                    local u = e1 and (start - e1.qty) or (start)
                    if u < 1 then
                        mark("Drop", false, name .. ": inventory does not decrease when dropping")
                    else
                        local dropped, sends, stuck = u, 1, 0
                        while AF.running and F.drop and dropped + u <= target and sends < target * 2 + 20 do
                            local e = invCounts()[name]
                            if not e or e.qty <= 0 then break end
                            if not fire("Drop", e.slot) then break end
                            dropped = dropped + u
                            sends = sends + 1
                            task.wait(math.max(tonumber(F.dropDelay) or 0.1, 0.05))
                        end
                        task.wait(ping() * 1.5 + 0.2)
                        local e2 = invCounts()[name]
                        local real = start - (e2 and e2.qty or 0)
                        mark("Drop", true, ("%s: dropped %d of %d"):format(name, real, amount))
                        report_[#report_ + 1] = name .. " x" .. real
                    end
                end
            end

            F.drop = false
            if AF.paint and AF.paint.drop then AF.paint.drop() end
            if #report_ > 0 then notify("Auto Drop terminado: " .. table.concat(report_, ", ")) end
        end)

        local wasteMethod = "eat"
        runLoop("Waste", 0.5, function()
            if not F.waste then return end
            local keep = math.max(0, math.floor(tonumber(F.wasteKeep) or 100))
            for name in pairs(listSet(F.wasteList)) do
                if not (AF.running and F.waste) then break end
                local e = invCounts()[name]
                local guard, bad = 0, 0
                while e and e.qty > keep and AF.running and F.waste and guard < 800 do
                    guard = guard + 1
                    local before = e.qty
                    local kind = (wasteMethod == "eat") and "Eat" or "Drop"
                    if not fire(kind, e.slot) then
                        if wasteMethod == "eat" and F.wasteDrop then wasteMethod = "drop" log("Waste: no eat packet, switching to drop")
                        else mark("Waste", false, "no " .. kind .. " packet") break end
                    else
                        task.wait(ping() * 1.5 + 0.1)
                        local e2 = invCounts()[name]
                        local dec = before - (e2 and e2.qty or 0)
                        if dec >= 1 then
                            bad = 0
                            mark("Waste", true, ("%s: %d (mantengo %d, %s)"):format(name, e2 and e2.qty or 0, keep, wasteMethod == "eat" and "comiendo" or "tirando"))
                            e = e2
                        else
                            bad = bad + 1
                            if bad >= 3 then
                                if wasteMethod == "eat" and F.wasteDrop then
                                    wasteMethod = "drop" bad = 0
                                    mark("Waste", false, "eating does not lower the item, switching to drop")
                                else
                                    mark("Waste", false, name .. ": inventory does not decrease")
                                    break
                                end
                            end
                            e = invCounts()[name]
                        end
                    end
                    task.wait(math.max(tonumber(F.wasteDelay) or 0.1, 0.05))
                end
            end
        end)

        pcall(function()
            local VU = game:GetService("VirtualUser")
            local lastAfk = tick()
            local function antiAfkPulse(why)
                if not F.antiAfk then return end
                local ok = pcall(function()
                    VU:CaptureController()
                    VU:ClickButton2(Vector2.new())
                end)
                lastAfk = tick()
                if ok then mark("AntiAFK", true, why) else mark("AntiAFK", false, "could not simulate input") end
            end
            connect(plr.Idled, function() antiAfkPulse("Idled") end)

            task.spawn(function()
                while AF.running do
                    task.wait(30)
                    if F.antiAfk and tick() - lastAfk > 240 then antiAfkPulse("fallback") end
                end
            end)
        end)
        task.spawn(function()
            local n = 0
            while AF.running do
                task.wait(30)
                n = n + 1
                pcall(function()
                    ensureModules() resolvePackets()

                    for item in pairs(sentPick) do if not item.Parent then sentPick[item] = nil end end
                    for item in pairs(tpHandled) do if not item.Parent then tpHandled[item] = nil end end
                    if n % 10 == 0 then log("vivo | memoria " .. math.floor(collectgarbage("count") / 1024) .. " MB") end
                end)
            end
        end)

        local function report()
            local out = { "=== Vtoby Farm2 diagnostico ===" }
            for k in pairs(sigs) do out[#out + 1] = ("module %s: %s"):format(k, M[k] and "OK" or "NOT FOUND") end
            for k, v in pairs(pk) do out[#out + 1] = ("packet %s -> %s"):format(k, tostring(v)) end
            if M.Packets then
                local names = {}
                for n, p in pairs(M.Packets) do if type(n) == "string" and type(p) == "table" and type(p.send) == "function" then names[#names + 1] = n end end
                table.sort(names)
                out[#out + 1] = "all packets (" .. #names .. "): " .. table.concat(names, ", ")
            end
            local items = itemsFolder()
            out[#out + 1] = "ground items: " .. (items and #items:GetChildren() or "no Items folder")
            local ch = findChests(true)
            local _, _, root = char()
            for i, m in ipairs(ch) do
                if i > 8 then break end
                local hb = m:FindFirstChild("Hitbox")
                out[#out + 1] = ("chest %s in %s%s"):format(m.Name, m:GetFullName(),
                root and (" a " .. math.floor((hb.Position - root.Position).Magnitude) .. " st") or "")
            end
            out[#out + 1] = "chest in use: " .. (chestOk(manualChest) and ("manual " .. manualChest.Name) or "none")
            out[#out + 1] = "metodo TP: " .. chestMethod .. " | ping " .. math.floor(ping() * 1000) .. " ms"
            local inv = invCounts()
            local invs = {}
            for n, e in pairs(inv) do invs[#invs + 1] = n .. "=" .. e.qty end
            out[#out + 1] = "inventario: " .. table.concat(invs, ", ")
            for _, n in ipairs({ "Speed", "Pickup", "Chest TP", "Chest Pick", "Delete", "Drop", "Waste" }) do out[#out + 1] = n .. ": " .. statusText(n) end
            out[#out + 1] = "--- last log lines ---"
            for i = math.max(1, #LOG - 40), #LOG do out[#out + 1] = LOG[i] end
            return table.concat(out, "\n")
        end

        local body = TabFarm.Scroll
        local TH = Hub.Theme
        local function nextOrder() return TabFarm:NextOrder() end

        local function cfgLabel(parent, txt)
            local l = Instance.new("TextLabel", parent)
            l.Size = UDim2.new(1, 0, 0, 18)
            l.BackgroundTransparency = 1
            l.Text = txt
            l.TextColor3 = TH.muted
            l.Font = Enum.Font.Gotham
            l.TextSize = 11
            l.TextXAlignment = Enum.TextXAlignment.Left
            l.TextTruncate = Enum.TextTruncate.AtEnd
            l.LayoutOrder = nextOrder()
            return l
        end

        local function styleBox(box)
            box.BackgroundColor3 = TH.surface2
            box.BorderSizePixel = 0
            box.TextColor3 = TH.text
            box.PlaceholderColor3 = TH.muted
            box.Font = Enum.Font.GothamMedium
            box.TextSize = 12
            box.ClearTextOnFocus = false
            Hub.Corner(box, 6)
            Hub.Outline(box, TH.stroke, 1)
        end

        local function cfgButton(parent, txt, fn)
            local b = Instance.new("TextButton", parent)
            b.Size = UDim2.new(1, 0, 0, 30)
            b.Font = Enum.Font.GothamMedium
            b.TextSize = 12
            b.TextColor3 = TH.text
            b.BackgroundColor3 = TH.surface2
            b.AutoButtonColor = false
            b.Text = txt
            b.LayoutOrder = nextOrder()
            Hub.Corner(b, 6)
            Hub.Outline(b, TH.stroke, 1)
            Hub.OnTap(b, function() fn(b) end)
            return b
        end

        local function cfgSwitch(parent, txt, key, onChange)
            local row = Instance.new("Frame", parent)
            row.Size = UDim2.new(1, 0, 0, 28)
            row.BackgroundTransparency = 1
            row.LayoutOrder = nextOrder()
            local l = Instance.new("TextLabel", row)
            l.Size = UDim2.new(1, -50, 1, 0)
            l.BackgroundTransparency = 1
            l.Text = txt
            l.TextColor3 = TH.text
            l.Font = Enum.Font.Gotham
            l.TextSize = 12
            l.TextXAlignment = Enum.TextXAlignment.Left
            l.TextWrapped = true
            Hub.MakeSwitch(row, F[key], function(value)
                F[key] = value
                if onChange then onChange(value) end
            end, { pad = 0, wide = true })
        end

        local function cfgNumber(parent, txt, key, lo, hi)
            local row = Instance.new("Frame", parent)
            row.Size = UDim2.new(1, 0, 0, 28)
            row.BackgroundTransparency = 1
            row.LayoutOrder = nextOrder()
            local l = Instance.new("TextLabel", row)
            l.Size = UDim2.new(1, -84, 1, 0)
            l.BackgroundTransparency = 1
            l.Text = txt
            l.TextColor3 = TH.text
            l.Font = Enum.Font.Gotham
            l.TextSize = 12
            l.TextXAlignment = Enum.TextXAlignment.Left
            l.TextTruncate = Enum.TextTruncate.AtEnd
            local box = Instance.new("TextBox", row)
            box.Size = UDim2.new(0, 76, 1, 0)
            box.Position = UDim2.new(1, -76, 0, 0)
            styleBox(box)
            box.Text = tostring(F[key])
            box.FocusLost:Connect(function()
                local n = tonumber(box.Text)
                if n then F[key] = math.clamp(n, lo, hi) end
                box.Text = tostring(F[key])
            end)
        end

        local function cfgText(parent, txt, key)
            cfgLabel(parent, txt)
            local box = Instance.new("TextBox", parent)
            box.Size = UDim2.new(1, 0, 0, 30)
            styleBox(box)
            box.Text = tostring(F[key])
            box.PlaceholderText = "e.g. Gold, Wood"
            box.LayoutOrder = nextOrder()
            box.FocusLost:Connect(function() F[key] = box.Text end)
        end

        local statusLabels = {}
        local function newCard(titleTxt, featName, mainKey, onMain, collapsed)
            local card = Instance.new("Frame", body)
            AF.cards[#AF.cards + 1] = card
            card.Size = UDim2.new(1, 0, 0, 0)
            card.AutomaticSize = Enum.AutomaticSize.Y
            card.BackgroundColor3 = TH.surface
            card.BorderSizePixel = 0
            card.LayoutOrder = nextOrder()
            Hub.Corner(card, 8)
            local pad = Instance.new("UIPadding", card)
            pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
            pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
            local ly = Instance.new("UIListLayout", card)
            ly.Padding = UDim.new(0, 6)
            ly.SortOrder = Enum.SortOrder.LayoutOrder

            local head = Instance.new("Frame", card)
            head.Size = UDim2.new(1, 0, 0, 30)
            head.BackgroundTransparency = 1
            head.LayoutOrder = 1

            local chevron = Instance.new("TextLabel", head)
            chevron.Size = UDim2.fromOffset(14, 30)
            chevron.BackgroundTransparency = 1
            chevron.Text = "›"
            chevron.TextColor3 = TH.muted
            chevron.Font = Enum.Font.GothamBold
            chevron.TextSize = 18

            local arrow = Instance.new("TextButton", head)
            arrow.Size = UDim2.new(1, -52, 1, 0)
            arrow.Position = UDim2.fromOffset(18, 0)
            arrow.BackgroundTransparency = 1
            arrow.TextXAlignment = Enum.TextXAlignment.Left
            arrow.TextColor3 = TH.text
            arrow.Font = Enum.Font.GothamSemibold
            arrow.TextSize = 13
            arrow.TextTruncate = Enum.TextTruncate.AtEnd

            if mainKey then
                local switch = Hub.MakeSwitch(head, F[mainKey], function(value)
                    F[mainKey] = value
                    if onMain then onMain(value) end
                end, { pad = 0 })
                AF.paint = AF.paint or {}
                AF.paint[mainKey] = function() switch.Set(F[mainKey]) end
            end
            if featName then
                local st = Instance.new("TextLabel", card)
                st.Size = UDim2.new(1, 0, 0, 16)
                st.BackgroundTransparency = 1
                st.Text = "status: waiting..."
                st.TextColor3 = TH.muted
                st.Font = Enum.Font.Gotham
                st.TextSize = 11
                st.TextXAlignment = Enum.TextXAlignment.Left
                st.TextTruncate = Enum.TextTruncate.AtEnd
                st.LayoutOrder = 2
                statusLabels[featName] = st
            end
            local cfg = Instance.new("Frame", card)
            cfg.Size = UDim2.new(1, 0, 0, 0)
            cfg.AutomaticSize = Enum.AutomaticSize.Y
            cfg.BackgroundTransparency = 1
            cfg.LayoutOrder = 3
            local cl = Instance.new("UIListLayout", cfg)
            cl.Padding = UDim.new(0, 6)
            cl.SortOrder = Enum.SortOrder.LayoutOrder
            local open = not collapsed
            local function paintArrow()
                arrow.Text = titleTxt
                chevron.Rotation = open and 90 or 0
                cfg.Visible = open
            end
            paintArrow()
            Hub.OnTap(arrow, function() open = not open paintArrow() end)
            return cfg
        end

        do
            local c = newCard("Speed", "Speed", "speed", function(on) local _, h = char() if not on and h then h.WalkSpeed = 16 end end)
            cfgNumber(c, "Speed (16 = normal)", "speedVal", 16, 120)
        end
        do
            local c = newCard("Auto Pickup (collect from ground)", "Pickup", "pickup")
            cfgSwitch(c, "Pick up EVERYTHING (ALL mode)", "pickupAll")
            cfgText(c, "Only these items (when ALL = NO):", "pickupList")
            cfgNumber(c, "Range (studs)", "pickupRange", 5, 100)
        end
        do
            local c = newCard("Auto TP Items to Chest", "Chest TP", "tp")
            chestLbl = cfgLabel(c, "Chest: searching...")
            cfgButton(c, "Select Chest (tap it on the map)", function() selecting = true end)
            cfgText(c, "Items to send to the chest (comma-separated):", "tpList")
            cfgSwitch(c, "Send ALL items", "tpAll")
            cfgNumber(c, "Item range (studs)", "tpRange", 5, 60)
        end
        do
            local c = newCard("Auto Pick Chest (take from chests)", "Chest Pick", "chestPick")
            cfgSwitch(c, "Take EVERYTHING (ALL mode)", "chestPickAll")
            cfgText(c, "Only these items (when ALL = NO):", "chestPickList")
            cfgNumber(c, "Range (studs)", "chestPickRange", 5, 60)
        end
        do
            local c = newCard("Auto Delete (removes ground items, local)", "Delete", "delete")
            cfgSwitch(c, "Delete EVERYTHING (careful)", "deleteAll")
            cfgText(c, "Delete only these items:", "deleteList")
            cfgNumber(c, "Range (studs)", "deleteRange", 5, 100)
        end
        do
            local c = newCard("Auto Drop (drop a set amount)", "Drop", "drop")
            cfgText(c, "Items to drop:", "dropList")
            cfgNumber(c, "Amount to drop (per item)", "dropAmount", 1, 99999)
            cfgNumber(c, "Delay between drops (s)", "dropDelay", 0.05, 2)
        end
        do
            local c = newCard("Auto Waste (eat the excess)", "Waste", "waste")
            cfgText(c, "Items (comma-separated):", "wasteList")
            cfgNumber(c, "Amount to keep", "wasteKeep", 0, 99999)
            cfgSwitch(c, "Drop when eating is not possible", "wasteDrop")
            cfgNumber(c, "Delay between uses (s)", "wasteDelay", 0.05, 2)
        end
        do
            local c = newCard("Extra", nil, nil, nil, true)
            cfgSwitch(c, "Anti-AFK", "antiAfk")
        end

        task.spawn(function()
            while AF.running do
                for name, lbl in pairs(statusLabels) do
                    local t = statusText(name)
                    lbl.Text = "status: " .. t
                    lbl.TextColor3 = t:find("^FAILED") and Color3.fromRGB(235, 90, 90)
                        or t:find("^WARNING") and Color3.fromRGB(235, 190, 70)
                        or t:find("^OK") and Color3.fromRGB(100, 210, 130)
                        or Color3.fromRGB(150, 150, 160)
                end
                local c = chestOk(manualChest) and manualChest or nil
                if chestLbl then
                    chestLbl.Text = (selectMsg and tick() < selectUntil) and selectMsg or ("Chest: " .. (selecting and "tap a chest..." or (c and c.Name or "none (select one)")))
                end
                task.wait(1)
            end
        end)
        function AF.unload()
            AF.running = false
            for k, v in pairs(F) do if type(v) == "boolean" then F[k] = false end end
            for _, c in ipairs(AF.conns) do pcall(function() c:Disconnect() end) end
            pcall(function() local _, h = char() if h then h.WalkSpeed = 16 end end)
            pcall(function() if chestHl then chestHl:Destroy() end end)
            for _, c in ipairs(AF.cards) do pcall(function() c:Destroy() end) end
            if env.V_F2 == AF then env.V_F2 = nil end
        end
        table.insert(Hub.OnClose, function() AF.unload() end)
        pcall(function() if loadLbl and loadLbl.Parent then loadLbl.Parent:Destroy() end end)
        notify(("Ready | Packets:%s GameUtil:%s"):format(M.Packets and "OK" or "NO", M.GameUtil and "OK" or "NO"))
    end)
    if not okF then
        warn("[Hub] Farm2: " .. tostring(errF))
        pcall(function() loadLbl.Text = "Farm2 ERROR: " .. tostring(errF) end)
    end
end)

local function loadAutoEquip()

    if not game:IsLoaded() then game.Loaded:Wait() end
    do
        local RS0 = game:GetService("ReplicatedStorage")
        local t0 = tick()
        repeat task.wait() until RS0:FindFirstChild("GameLoaded") or tick() - t0 > 15
    end
    task.wait(1)

    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local plr = Players.LocalPlayer

    local AutoEquip = {}
    local running = false

    local ByteNetReliable = ReplicatedStorage:FindFirstChild("ByteNetReliable")
        or ReplicatedStorage:WaitForChild("ByteNetReliable", 5)
    if not ByteNetReliable then
        for _, v in ipairs(ReplicatedStorage:GetDescendants()) do
            if v.Name == "ByteNetReliable" and v:IsA("RemoteEvent") then
                ByteNetReliable = v
                break
            end
        end
    end

    local PACKET_IDS = {}

    local function readPacketObjectId(obj)
        if type(obj) ~= "table" then return nil end
        for _, key in ipairs({ "id", "Id", "_id", "packetId", "packetID", "ID" }) do
            local v = obj[key]
            if type(v) == "number" and v == v and v > 0 then return v end
        end
        return nil
    end

    local function discoverPacketIds()
        local modules = ReplicatedStorage:FindFirstChild("Modules") or ReplicatedStorage:WaitForChild("Modules", 10)
        local packetsInst = modules and (modules:FindFirstChild("Packets") or modules:WaitForChild("Packets", 10))
        if not packetsInst then return end
        local ok, gamePackets = pcall(require, packetsInst)
        if not ok or type(gamePackets) ~= "table" then return end

        for name, obj in pairs(gamePackets) do
            local id = readPacketObjectId(obj)
            if type(name) == "string" and id then PACKET_IDS[name] = id end
        end

        local byteNet = modules:FindFirstChild("ByteNet")
        local folder = byteNet and byteNet:FindFirstChild("packets")
        local idsInst = (folder and (folder:FindFirstChild("packetIDs") or folder:FindFirstChild("packetIds")))
            or (byteNet and (byteNet:FindFirstChild("packetIDs") or byteNet:FindFirstChild("packetIds")))
            or modules:FindFirstChild("packetIDs")
        if idsInst then
            local okIds, packetIDs = pcall(require, idsInst)
            if okIds and type(packetIDs) == "table" then
                for name, obj in pairs(gamePackets) do
                    if not PACKET_IDS[name] then
                        for id, reg in pairs(packetIDs) do
                            if type(id) == "number" and reg == obj then PACKET_IDS[name] = id break end
                        end
                    end
                end
            end
        end
    end

    local function getPacketId(name)
        if next(PACKET_IDS) == nil then pcall(discoverPacketIds) end
        return PACKET_IDS[name]
    end

    local slotName, equippedName, equippedModel
    local function getToolSlot(toolName)
        local GameUtil
        pcall(function() GameUtil = Disc.get("GameUtil") end)
        local toolbar = GameUtil and GameUtil.Data and GameUtil.Data.toolbar
        if not toolbar then return nil end
        for i = 1, 8 do
            if slotName(toolbar[i]) == toolName then return i end
        end
        return nil
    end

    local function fallbackEquip(name)
        local char = plr.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local tool = plr.Backpack and plr.Backpack:FindFirstChild(name)
        if hum and tool then hum:EquipTool(tool) end
    end

    local GamePackets
    local function getGamePackets()
        if not GamePackets then
            pcall(function() GamePackets = Disc.get("Packets") end)
            pcall(Disc.installSpy)
        end
        return GamePackets
    end

    local lastEquipSend = 0

    function AutoEquip.equip(name)
        local slot = getToolSlot(name)
        local msg = { ("equip '%s' slot=%s"):format(tostring(name), tostring(slot)) }
        local function say() AutoEquip.lastMsg = table.concat(msg, " | ") end
        if not slot then
            msg[#msg + 1] = "not in the toolbar"
            say()
            return false
        end
        local function isOn()
            local gu = Disc.get("GameUtil")
            local d = gu and gu.Data
            return d ~= nil and d.equipped == slot
        end
        if isOn() then msg[#msg + 1] = "already equipped" say() return true end

        if tick() - lastEquipSend < 1.2 then
            msg[#msg + 1] = "waiting (another equip was just sent)"
            say()
            return false
        end
        local P = getGamePackets()
        if not (P and P.EquipTool and P.EquipTool.send) then
            msg[#msg + 1] = "no EquipTool packet, using Humanoid:EquipTool"
            say()
            fallbackEquip(name)
            return false
        end

        lastEquipSend = tick()
        Disc.ours = true
        local ok, err = pcall(P.EquipTool.send, slot)
        Disc.ours = false
        msg[#msg + 1] = ok and "packet sent" or ("packet ERROR " .. tostring(err))
        if not ok then say() return false end

        local t0 = tick()
        while tick() - t0 < 1.0 do
            task.wait(0.05)
            if isOn() then
                msg[#msg + 1] = "OK"
                say()
                return true
            end
        end
        msg[#msg + 1] = "unconfirmed (not resending to avoid unequipping)"
        say()
        return false
    end

    function slotName(e)
        if type(e) ~= "table" then return nil end
        if type(e.name) == "string" then return e.name end
        local ids = Disc.get("ItemIDS")
        if ids and e.itemID and type(ids[e.itemID]) == "string" then return ids[e.itemID] end
        return nil
    end

    function equippedName()
        local gu = Disc.get("GameUtil")
        local d = gu and gu.Data
        local slot = d and d.equipped
        local tb = d and d.toolbar
        if type(slot) == "number" and type(tb) == "table" then
            return slotName(tb[slot])
        end
        return nil
    end

    function equippedModel()
        local char = plr.Character
        local tools = char and char:FindFirstChild("Tools")
        return tools and tools:FindFirstChildOfClass("Model")
    end

    function AutoEquip.isEquipped(name)
        local en = equippedName()
        if en then return en == name end
        local m = equippedModel()
        if m then return m.Name == name end
        local players = workspace:FindFirstChild("Players")
        local folder = players and players:FindFirstChild(plr.Name)
        local tools = folder and folder:FindFirstChild("Tools")
        if tools and tools:FindFirstChild(name) then return true end
        return plr.Character ~= nil and plr.Character:FindFirstChild(name) ~= nil
    end

    function AutoEquip.isAnyEquipped()
        if equippedName() or equippedModel() then return true end
        local players = workspace:FindFirstChild("Players")
        local folder = players and players:FindFirstChild(plr.Name)
        local tools = folder and folder:FindFirstChild("Tools")
        if tools and #tools:GetChildren() > 0 then return true end
        return plr.Character ~= nil and plr.Character:FindFirstChildOfClass("Tool") ~= nil
    end

    function AutoEquip.start(name, interval)
        if running then return end
        running = true
        task.spawn(function()
            while running do
                if not AutoEquip.isEquipped(name) then pcall(AutoEquip.equip, name) end
                task.wait(interval or 0.5)
            end
        end)
    end

    function AutoEquip.stop() running = false end

    function AutoEquip.debug(name)
        print("[AutoEquip] ByteNetReliable:", ByteNetReliable and ByteNetReliable:GetFullName() or "NOT FOUND")
        local m = ReplicatedStorage:FindFirstChild("Modules")
        print("[AutoEquip] Modules:", m and "ok" or "NOT FOUND")
        print("[AutoEquip] Modules.Packets:", (m and m:FindFirstChild("Packets")) and "ok" or "NOT FOUND")
        local okD, errD = pcall(discoverPacketIds)
        print("[AutoEquip] discoverPacketIds:", okD and "ok" or errD)
        local count = 0
        for _ in pairs(PACKET_IDS) do count += 1 end
        print("[AutoEquip] packets found:", count)
        print("[AutoEquip] EquipTool ID:", PACKET_IDS["EquipTool"])
        print("[AutoEquip] slot of '" .. tostring(name) .. "':", getToolSlot(name))
        local GameUtil
        local okG, errG = pcall(function() GameUtil = Disc.get("GameUtil") end)
        print("[AutoEquip] GameUtil:", okG and "ok" or errG)
        if GameUtil and GameUtil.Data and GameUtil.Data.toolbar then
            for i = 1, 6 do
                local t = GameUtil.Data.toolbar[i]
                print("  slot", i, t and t.name or "(empty)")
            end
        end
        print("[AutoEquip] equipped now:", AutoEquip.isEquipped(name))
    end

    local PICK_PRIORITY = { "God Pick", "Void Pick", "Pink Diamond Pick", "Emerald Pick" }

    local function toolNames()
        local names, seen = {}, {}
        local function add(n)
            if n and not seen[n] then seen[n] = true table.insert(names, n) end
        end
        local GameUtil
        pcall(function() GameUtil = Disc.get("GameUtil") end)
        local toolbar = GameUtil and GameUtil.Data and GameUtil.Data.toolbar
        if toolbar then
            for i = 1, 8 do add(slotName(toolbar[i])) end
        end
        if plr.Backpack then for _, t in ipairs(plr.Backpack:GetChildren()) do add(t.Name) end end
        if plr.Character then
            for _, t in ipairs(plr.Character:GetChildren()) do if t:IsA("Tool") then add(t.Name) end end
        end
        return names
    end

    local function resolveHoe(custom)
        local names = toolNames()
        if custom then return custom end
        local any
        for _, n in ipairs(names) do
            local l = n:lower()
            if l:find("hoe", 1, true) then
                if l:find("crystal", 1, true) then return n end
                any = any or n
            end
        end
        return any
    end

    local function resolvePick(custom)
        if custom then return custom end
        local names = toolNames()
        local set = {}
        for _, n in ipairs(names) do set[n] = true end
        for _, n in ipairs(PICK_PRIORITY) do if set[n] then return n end end
        for _, n in ipairs(names) do
            if n:lower():find("pick", 1, true) then return n end
        end
        return nil
    end

    local function plantBoxNearby(range)
        local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        local deployables = workspace:FindFirstChild("Deployables")
        if not hrp or not deployables then return false end
        local rangeSq = range * range
        for _, model in ipairs(deployables:GetChildren()) do
            if model.Name:lower():find("plant box", 1, true) then
                local part = model:IsA("Model") and (model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true))
                    or (model:IsA("BasePart") and model)
                if part then
                    local d = hrp.Position - part.Position
                    if d.X * d.X + d.Y * d.Y + d.Z * d.Z <= rangeSq then return true end
                end
            end
        end
        return false
    end

    function AutoEquip.startSmart(opts)
        opts = opts or {}
        if running then return end
        running = true
        local range = opts.range or 25
        local last
        task.spawn(function()
            while running do
                local wantHoe = plantBoxNearby(range)
                local target = wantHoe and resolveHoe(opts.hoe) or resolvePick(opts.pick)
                if target then
                    if opts.verbose ~= false and target ~= last then
                        print("[AutoEquip] " .. (wantHoe and "Plant Box nearby -> " or "No Plant Box -> ") .. target)
                        last = target
                    end
                    if not AutoEquip.isEquipped(target) then pcall(AutoEquip.equip, target) end
                elseif opts.verbose ~= false and last ~= "none" then
                    warn("[AutoEquip] Could not find " .. (wantHoe and "any hoe" or "any pickaxe") .. " in your inventory")
                    last = "none"
                end
                task.wait(opts.interval or 0.3)
            end
        end)
    end

    AutoEquip.resolvePick = resolvePick
    AutoEquip.resolveHoe = resolveHoe
    function AutoEquip.report()
        local m = equippedModel()
        return ("toolbar: %s | equipped (data): %s | model: %s | pickaxe: %s | hoe: %s | %s"):format(
            table.concat(toolNames(), ", "), tostring(equippedName()), m and m.Name or "none",
        tostring(resolvePick()), tostring(resolveHoe()), tostring(AutoEquip.lastMsg))
            .. "\n" .. Disc.spyReport()
    end

    local env = (getgenv and getgenv()) or _G
    if env.__AUTOEQUIP_RUNNING then
        pcall(function() env.__AUTOEQUIP_RUNNING.stop() end)
    end
    env.__AUTOEQUIP_RUNNING = AutoEquip
    return AutoEquip
end

task.spawn(function()
    local eqStatus = TabEquip:AddLabel("AutoEquip: loading...")
    do
        local row = eqStatus.Parent
        if row then row.Size = UDim2.new(1, 0, 0, 64) end
        eqStatus.TextSize = 11
        eqStatus.TextYAlignment = Enum.TextYAlignment.Top
    end
    local okE, AE = pcall(loadAutoEquip)
    if not okE or type(AE) ~= "table" then
        warn("[Hub] AutoEquip: " .. tostring(AE))
        eqStatus.Text = "AutoEquip ERROR: " .. tostring(AE)
        return
    end
    eqStatus.Text = "AutoEquip: ready"
    local LPlayer = game:GetService("Players").LocalPlayer
    local cfg = { enabled = false, hoe = nil, pick = nil, range = 25 }
    local gen = 0

    local function apply()
        gen = gen + 1
        local my = gen
        AE.stop()
        task.delay(0.5, function()
            if my ~= gen or not cfg.enabled then return end
            AE.startSmart({ hoe = cfg.hoe, pick = cfg.pick, range = cfg.range })
        end)
    end

    TabEquip:AddLabel("Auto Equip (hoe / pickaxe)")
    TabEquip:AddButton("Equip pickaxe now", function()
        local n = AE.resolvePick(cfg.pick)
        if n then AE.equip(n) else AE.lastMsg = "no pickaxe found in your toolbar" end
        task.wait(0.4)
        eqStatus.Text = AE.report()
    end)
    TabEquip:AddButton("Equip hoe now", function()
        local n = AE.resolveHoe(cfg.hoe)
        if n then AE.equip(n) else AE.lastMsg = "no hoe found in your toolbar" end
        task.wait(0.4)
        eqStatus.Text = AE.report()
    end)
    TabEquip:AddToggle("Smart Equip", false, function(v) cfg.enabled = v apply() end)
    TabEquip:AddInput("Hoe (empty = auto)", "", function(t)
        cfg.hoe = (t ~= "" and t) or nil
        apply()
    end)
    TabEquip:AddInput("Pickaxe (empty = auto)", "", function(t)
        cfg.pick = (t ~= "" and t) or nil
        apply()
    end)
    TabEquip:AddSlider("Plant Box range", 5, 100, 25, 1, function(v)
        cfg.range = v
        apply()
    end)

    table.insert(Hub.OnClose, function()
        cfg.enabled = false
        gen = gen + 1
        AE.stop()
    end)

    StatsActions.isEquip = function() return cfg.enabled end
    StatsActions.setEquip = function(on)
        task.spawn(function()
            if on then
                repeat task.wait(0.5) until LPlayer.Character and LPlayer.Character:FindFirstChild("HumanoidRootPart")
            end
            cfg.enabled = on
            apply()
        end)
    end
end)

task.spawn(function()
    local RunService = game:GetService("RunService")
    local lp = game:GetService("Players").LocalPlayer
    local P = { noclip = false, vnoclip = false, walk = false, speed = 20 }
    local saved = {}

    local function forceOff(part)
        if part:IsA("BasePart") and part.CanCollide then
            if saved[part] == nil then saved[part] = true end
            part.CanCollide = false
        end
    end

    local function restoreCollide()
        for part, orig in pairs(saved) do
            if part.Parent then pcall(function() part.CanCollide = orig end) end
        end
        table.clear(saved)
    end

    local function humanoid()
        local ch = lp.Character
        return ch and ch:FindFirstChildOfClass("Humanoid")
    end

    local stepConn = RunService.Stepped:Connect(function()
        local ch = lp.Character
        if not ch then return end
        if P.noclip then
            for _, d in ipairs(ch:GetDescendants()) do forceOff(d) end
        end
        if P.vnoclip then

            local hum = humanoid()
            local seat = hum and hum.SeatPart
            if seat then
                local model = seat:FindFirstAncestorWhichIsA("Model")
                if model and model ~= ch and model ~= workspace then
                    for _, d in ipairs(model:GetDescendants()) do forceOff(d) end
                else
                    forceOff(seat)
                end
            end
        end
    end)

    local hbConn = RunService.Heartbeat:Connect(function()
        if not P.walk then return end
        local hum = humanoid()
        if hum and hum.WalkSpeed ~= P.speed then hum.WalkSpeed = P.speed end
    end)

    TabPlayer:AddLabel("Player")
    TabPlayer:AddToggle("Noclip", false, function(v)
        P.noclip = v
        if not v then restoreCollide() end
    end)
    TabPlayer:AddToggle("VehicleNoclip", false, function(v)
        P.vnoclip = v
        if not v then restoreCollide() end
    end)
    TabPlayer:AddLabel("Walk speed is now in the Farm2 tab.")

    StatsActions.isNoclip = function() return P.noclip end
    StatsActions.setNoclip = function(on)
        P.noclip, P.vnoclip = on, on
        if not on then restoreCollide() end
    end

    table.insert(Hub.OnClose, function()
        P.noclip, P.vnoclip, P.walk = false, false, false
        pcall(function() stepConn:Disconnect() end)
        pcall(function() hbConn:Disconnect() end)
        restoreCollide()
        local hum = humanoid()
        if hum then hum.WalkSpeed = 16 end
    end)
end)

table.insert(Hub.OnClose, function()
    pcall(function()
        if Settings then Settings.recordingPath = false end
        if stopGoldCircuit then stopGoldCircuit() end
        if Settings then Settings.GoldVisual = false end
        if updateVisualNodes then updateVisualNodes() end
        local rt = getgenv().__V_RUNTIME
        if type(rt) == "table" then rt.sessionId = (rt.sessionId or 0) + 1 end
    end)
end)
