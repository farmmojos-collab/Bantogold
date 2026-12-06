--[[ Vtoby Lite: Start Path / Stop Path farm. Saved routes live in "VtobyData". Unload: getgenv().VtobyLite.Unload() ]]
local function VtobyMain()

local Shared = (getgenv and getgenv()) or _G
if type(Shared.VtobyLite) == "table" and type(Shared.VtobyLite.Unload) == "function" then
    local okUnload, errUnload = pcall(Shared.VtobyLite.Unload)
    if not okUnload then warn("[Vtoby] previous instance did not unload cleanly: " .. tostring(errUnload)) end
    Shared.VtobyLite = nil
end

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

    local Hub = { OnClose = {} }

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

    Hub.Connections = {}
    function Hub.Track(connection)
        if connection then Hub.Connections[#Hub.Connections + 1] = connection end
        return connection
    end

    local closed = false
    local lastErrors, activeLoops = {}, {}

    function Hub.Try(name, fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then
            local message = tostring(err)
            if lastErrors[name] ~= message then
                lastErrors[name] = message
                warn("[Vtoby] " .. name .. ": " .. message)
            end
        end
        return ok
    end

    function Hub.Safe(name, fn)
        return function(...) return Hub.Try(name, fn, ...) end
    end

    function Hub.Supervise(name, loop, wanted, cleanup)
        if activeLoops[name] then return end
        activeLoops[name] = true
        task.spawn(function()
            local failures = 0
            while not closed and wanted() do
                local ok, err = pcall(loop)
                if ok then break end
                failures = failures + 1
                warn(("[Vtoby] %s failed (%d/5): %s"):format(name, failures, tostring(err)))
                if cleanup then pcall(cleanup) end
                if failures >= 5 then
                    warn("[Vtoby] " .. name .. " stopped after repeated errors")
                    break
                end
                task.wait(math.min(failures, 3))
            end
            activeLoops[name] = nil
        end)
    end

    function Hub:Close()
        if closed then return end
        closed = true

        for index = #Hub.OnClose, 1, -1 do
            local ok, err = pcall(Hub.OnClose[index])
            if not ok then warn("[Vtoby] close handler failed: " .. tostring(err)) end
        end
        for _, connection in ipairs(Hub.Connections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(Hub.Connections)
        if Shared.VtobyLite == Hub.Api then Shared.VtobyLite = nil end
        gui:Destroy()
    end

    Hub.Api = { Version = "lite-2", Unload = function() Hub:Close() end }
    Shared.VtobyLite = Hub.Api

    return Hub
end)()

local StatsActions = {}
local CoinPress = {
    status = "Starting", working = false, active = 0, found = 0,
    goldUsed = 0, made = 0, startTime = tick(),
}

local Settings, TweenService, runs, httpservice
local __V_RUNTIME, CURRENT_SESSION, V_BANTO, V_EMBEDDED_PATH_NAME
local getVEnv, isRuntimeSessionActive, trackConnection
local getWorkspaceResources, getWorkspaceDeployables

local currentWaypoint, isTweening, isWaitingForWaypoint, walkingToWaypoint
local waypointWaitStartTime, waterTweenActive, positionHistory, maxHistorySize
local stuckCheckWaypoint, stuckCheckStartDistance, stuckCheckTimer
local walkAttemptTimer, maxWalkAttemptTime, noclipTimer, movementConnection

local GOLD_SPEED_MAX, WALK_SPEED, NEAR_GOLD_SPEED
local SPEED_VARIANCE, SPEED_CHANGE_INTERVAL, lastSpeedChange, currentSpeedMultiplier
local MINIMUM_PROGRESS, STUCK_CHECK_INTERVAL

local alignPosition, alignAttachment0, alignAttachment1, antiFlipGyro
local originalCollision, restoreCollision, rayParams
local captureCollisionState, updateRayParams
local createAlignPosition, removeAlignPosition, removeBodyVelocity
local enableAntiFlip, disableAntiFlip, disableWorldCollision, restoreWorldNoclip, noclip
local hasLineOfSight, hasGroundBeneath, isAboveWater, isPathClearToTarget
local wouldTweenHitTerrain, findNearestAccessibleWaypoint, getRandomizedSpeed

local tweenToWaypoint, walkToWaypoint, startMovementEngine, initializeCircuit
local startGoldCircuit, stopGoldCircuit, startGoldNoclip, updateVisualNodes

local vAddPoint, vRefPoint, vNormalizePositions, vInsertRepaint
local getGoldPathList, saveCurrentPath, loadPath
local getToolSlot, equipItemPacket, isToolEquipped, isAnyToolEquipped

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
        paintMod
