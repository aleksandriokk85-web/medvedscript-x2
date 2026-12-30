local MEDVED_RunService = game:GetService("RunService")

if MEDVED_RunService:IsServer() then
    --==========================================================
    -- SERVER: permissions, remote events, ammo/stamina/speed
    --==========================================================

    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local RunService = game:GetService("RunService")
    local CollectionService = game:GetService("CollectionService")

    -- Replace this with your Roblox UserId. Add other trusted UserIds as needed.
    local ADMINS = {
        [123456789] = true,
    }

    local GUNS = {
        ["Pistol"] = true,
        ["Shotgun"] = true,
        ["Combat Rifle"] = true,
        ["SMG"] = true,
        ["Ol' Reliable"] = true,
        ["Flamethrower"] = true,
        ["Combat Shotgun"] = true,
        ["Golden Gatling"] = true,
        ["Golden Pistol"] = true,
        ["Minigun"] = true,
    }

    local remote = ReplicatedStorage:FindFirstChild("MEDVED_ModRemote")
    if not remote then
        remote = Instance.new("RemoteEvent")
        remote.Name = "MEDVED_ModRemote"
        remote.Parent = ReplicatedStorage
    end

    local permission = ReplicatedStorage:FindFirstChild("MEDVED_ModPermission")
    if not permission then
        permission = Instance.new("RemoteFunction")
        permission.Name = "MEDVED_ModPermission"
        permission.Parent = ReplicatedStorage
    end

    permission.OnServerInvoke = function(player)
        return ADMINS[player.UserId] == true
    end

    local states = {}

    local function getState(player)
        if not states[player] then
            states[player] = {
                gate = false,
                infiniteAmmo = false,
                playerStamina = false,
                bearStamina = false,
                tripleFire = false,
                speed = 1,
            }
        end
        return states[player]
    end

    local function setPlayerAttributes(player, state)
        local enabled = state.gate

        player:SetAttribute("MEDVED_InfiniteAmmo", enabled and state.infiniteAmmo)
        player:SetAttribute("MEDVED_InfinitePlayerStamina", enabled and state.playerStamina)
        player:SetAttribute("MEDVED_InfiniteBearStamina", enabled and state.bearStamina)
        player:SetAttribute("MEDVED_TripleFire", enabled and state.tripleFire)
        player:SetAttribute("MEDVED_FireRateMultiplier", enabled and state.tripleFire and 30 or 1)
        player:SetAttribute("MEDVED_SpeedMultiplier", enabled and state.speed or 1)
    end

    local function applySpeed(player)
        local state = getState(player)
        local character = player.Character
        if not character then return end

        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if not humanoid then return end

        local baseSpeed = humanoid:GetAttribute("MEDVED_BaseWalkSpeed")
        if not baseSpeed then
            baseSpeed = humanoid.WalkSpeed
            humanoid:SetAttribute("MEDVED_BaseWalkSpeed", baseSpeed)
        end

        local multiplier = state.gate and math.clamp(state.speed, 0.5, 30) or 1
        humanoid.WalkSpeed = math.clamp(baseSpeed * multiplier, 0, 500)
    end

    local function updateGunTools(player)
        local state = getState(player)
        local function inspect(container)
            if not container then return end
            for _, object in ipairs(container:GetDescendants()) do
                if object:IsA("Tool") and GUNS[object.Name] then
                    object:SetAttribute("MEDVED_InfiniteAmmo", state.gate and state.infiniteAmmo)
                end
            end
        end
        inspect(player:FindFirstChildOfClass("Backpack"))
        inspect(player.Character)
    end

    local function readMaximumStamina(container, stamina)
        local maximum = container:GetAttribute("MaxStamina") or 100
        local maxValue = stamina.Parent and stamina.Parent:FindFirstChild("MaxStamina")
        if maxValue and (maxValue:IsA("NumberValue") or maxValue:IsA("IntValue")) then
            maximum = maxValue.Value
        end
        return maximum
    end

    local function refillStamina(container)
        if not container then return end
        for _, object in ipairs(container:GetDescendants()) do
            if object.Name == "Stamina" and (object:IsA("NumberValue") or object:IsA("IntValue")) then
                object.Value = readMaximumStamina(container, object)
            end
        end
    end

    local function applyStamina(player)
        local state = getState(player)
        local character = player.Character
        if not character or not state.gate then
            if character then
                character:SetAttribute("MEDVED_InfiniteStamina", false)
            end
            player:SetAttribute("MEDVED_InfiniteStamina", false)
            return
        end

        local isBear = character:GetAttribute("IsBear") == true
            or character:GetAttribute("MEDVED_IsBear") == true
            or CollectionService:HasTag(character, "MEDVED_PlayerBear")

        local enabled = isBear and state.bearStamina or (not isBear and state.playerStamina)
        character:SetAttribute("MEDVED_InfiniteStamina", enabled)
        player:SetAttribute("MEDVED_InfiniteStamina", enabled)

        if enabled then
            refillStamina(character)
            refillStamina(player)
        end
    end

    local function applyEverything(player)
        local state = getState(player)
        setPlayerAttributes(player, state)
        applySpeed(player)
        updateGunTools(player)
        applyStamina(player)
    end

    local function resetState(state)
        state.infiniteAmmo = false
        state.playerStamina = false
        state.bearStamina = false
        state.tripleFire = false
        state.speed = 1
    end

    remote.OnServerEvent:Connect(function(player, action, key, value)
        if not ADMINS[player.UserId] then return end
        local state = getState(player)

        if action == "Gate" then
            state.gate = value == true
            if not state.gate then resetState(state) end
            applyEverything(player)
            return
        end

        if not state.gate then return end

        if action == "Toggle" then
            if typeof(value) ~= "boolean" then return end

            if key == "infiniteAmmo" then
                state.infiniteAmmo = value
            elseif key == "playerStamina" then
                state.playerStamina = value
            elseif key == "bearStamina" then
                state.bearStamina = value
            elseif key == "tripleFire" then
                state.tripleFire = value
            else
                return
            end
            applyEverything(player)

        elseif action == "Speed" then
            local speed = tonumber(value)
            if not speed then return end
            state.speed = math.clamp(speed, 0.5, 30)
            applyEverything(player)
        end
    end)

    local function setupPlayer(player)
        getState(player)

        player.CharacterAdded:Connect(function(character)
            character:WaitForChild("Humanoid", 10)
            task.wait(0.2)
            applyEverything(player)

            character.DescendantAdded:Connect(function(object)
                if object:IsA("Tool") then
                    task.defer(updateGunTools, player)
                end
            end)
        end)

        local backpack = player:WaitForChild("Backpack")
        backpack.DescendantAdded:Connect(function(object)
            if object:IsA("Tool") then
                task.defer(updateGunTools, player)
            end
        end)

        if player.Character then
            task.defer(applyEverything, player)
        end
    end

    Players.PlayerAdded:Connect(setupPlayer)
    for _, player in ipairs(Players:GetPlayers()) do
        task.spawn(setupPlayer, player)
    end

    Players.PlayerRemoving:Connect(function(player)
        states[player] = nil
    end)

    -- Refill stamina periodically while enabled and keep tool attributes current.
    local accumulator = 0
    RunService.Heartbeat:Connect(function(deltaTime)
        accumulator += deltaTime
        if accumulator < 0.2 then return end
        accumulator = 0

        for player, state in pairs(states) do
            if state.gate then
                updateGunTools(player)
                applyStamina(player)
            end
        end
    end)
else
    --==========================================================
    -- CLIENT: menu GUI, toggles, ESP, and speed slider
    --==========================================================

    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local UserInputService = game:GetService("UserInputService")
    local CollectionService = game:GetService("CollectionService")
    local Workspace = game:GetService("Workspace")

    local player = Players.LocalPlayer
    local playerGui = player:WaitForChild("PlayerGui")

    local remote = ReplicatedStorage:WaitForChild("MEDVED_ModRemote")
    local permission = ReplicatedStorage:WaitForChild("MEDVED_ModPermission")

    local TOP_ICON = "rbxassetid://139305252943394"
    local OFF_ICON = "rbxassetid://118871226606872"
    local ON_ICON = "rbxassetid://7068842272"

    local authorized = false
    local success, result = pcall(function()
        return permission:InvokeServer()
    end)
    authorized = success and result == true

    local gui = Instance.new("ScreenGui")
    gui.Name = "MEDVED_ModGUI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = false
    gui.Parent = playerGui

    -- Top-middle square opener.
    local openButton = Instance.new("ImageButton")
    openButton.Name = "MEDVED_OpenButton"
    openButton.Size = UDim2.fromOffset(54, 54)
    openButton.Position = UDim2.new(0.5, 0, 0, 8)
    openButton.AnchorPoint = Vector2.new(0.5, 0)
    openButton.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
    openButton.BorderSizePixel = 0
    openButton.Image = TOP_ICON
    openButton.ScaleType = Enum.ScaleType.Fit
    openButton.Parent = gui

    local openCorner = Instance.new("UICorner")
    openCorner.CornerRadius = UDim.new(0, 8)
    openCorner.Parent = openButton

    local window = Instance.new("Frame")
    window.Name = "MEDVED_Window"
    window.Size = UDim2.new(0.9, 0, 0.78, 0)
    window.Position = UDim2.new(0.5, 0, 0.53, 0)
    window.AnchorPoint = Vector2.new(0.5, 0.5)
    window.BackgroundColor3 = Color3.fromRGB(19, 20, 25)
    window.BorderSizePixel = 0
    window.Visible = false
    window.Parent = gui

    local windowCorner = Instance.new("UICorner")
    windowCorner.CornerRadius = UDim.new(0, 12)
    windowCorner.Parent = window

    local sizeLimit = Instance.new("UISizeConstraint")
    sizeLimit.MinSize = Vector2.new(300, 330)
    sizeLimit.MaxSize = Vector2.new(460, 650)
    sizeLimit.Parent = window

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -55, 0, 44)
    title.Position = UDim2.fromOffset(12, 2)
    title.BackgroundTransparency = 1
    title.Text = "MEDVED | MOD MENU"
    title.TextColor3 = Color3.fromRGB(245, 245, 245)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 18
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = window

    local closeButton = Instance.new("TextButton")
    closeButton.Size = UDim2.fromOffset(36, 34)
    closeButton.Position = UDim2.new(1, -44, 0, 7)
    closeButton.BackgroundColor3 = Color3.fromRGB(55, 55, 65)
    closeButton.Text = "X"
    closeButton.TextColor3 = Color3.new(1, 1, 1)
    closeButton.Font = Enum.Font.GothamBold
    closeButton.TextSize = 16
    closeButton.Parent = window

    local closeCorner = Instance.new("UICorner")
    closeCorner.CornerRadius = UDim.new(0, 7)
    closeCorner.Parent = closeButton

    local scrolling = Instance.new("ScrollingFrame")
    scrolling.Name = "Options"
    scrolling.Position = UDim2.fromOffset(8, 48)
    scrolling.Size = UDim2.new(1, -16, 1, -56)
    scrolling.BackgroundTransparency = 1
    scrolling.BorderSizePixel = 0
    scrolling.ScrollBarThickness = 5
    scrolling.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scrolling.CanvasSize = UDim2.new()
    scrolling.Parent = window

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 7)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = scrolling

    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 5)
    padding.PaddingBottom = UDim.new(0, 8)
    padding.PaddingLeft = UDim.new(0, 3)
    padding.PaddingRight = UDim.new(0, 5)
    padding.Parent = scrolling

    local gateEnabled = false
    local toggleSetters = {}
    local optionRows = {}

    local function makeRow(titleText, description, height)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -5, 0, height or 68)
        row.BackgroundColor3 = Color3.fromRGB(34, 35, 43)
        row.BorderSizePixel = 0
        row.Parent = scrolling

        local rowCorner = Instance.new("UICorner")
        rowCorner.CornerRadius = UDim.new(0, 8)
        rowCorner.Parent = row

        local heading = Instance.new("TextLabel")
        heading.Position = UDim2.fromOffset(10, 6)
        heading.Size = UDim2.new(1, -88, 0, 22)
        heading.BackgroundTransparency = 1
        heading.Text = titleText
        heading.TextColor3 = Color3.fromRGB(245, 245, 245)
        heading.Font = Enum.Font.GothamBold
        heading.TextSize = 14
        heading.TextXAlignment = Enum.TextXAlignment.Left
        heading.Parent = row

        local detail = Instance.new("TextLabel")
        detail.Position = UDim2.fromOffset(10, 29)
        detail.Size = UDim2.new(1, -88, 0, height - 32)
        detail.BackgroundTransparency = 1
        detail.Text = description
        detail.TextColor3 = Color3.fromRGB(170, 173, 185)
        detail.Font = Enum.Font.Gotham
        detail.TextSize = 10
        detail.TextWrapped = true
        detail.TextXAlignment = Enum.TextXAlignment.Left
        detail.TextYAlignment = Enum.TextYAlignment.Top
        detail.Parent = row

        return row
    end

    local function makeToggle(titleText, description, key, isGate, onChanged)
        local row = makeRow(titleText, description, 70)
        local button = Instance.new("ImageButton")
        button.Name = "Toggle"
        button.Size = UDim2.fromOffset(54, 34)
        button.Position = UDim2.new(1, -65, 0.5, -17)
        button.BackgroundTransparency = 1
        button.Image = OFF_ICON
        button.ScaleType = Enum.ScaleType.Fit
        button.Parent = row

        local current = false

        local function setState(value, sendToServer)
            current = value == true
            button.Image = current and ON_ICON or OFF_ICON

            if isGate then
                gateEnabled = current
                for _, option in ipairs(optionRows) do
                    option.Visible = gateEnabled
                end

                if not gateEnabled then
                    for _, setter in ipairs(toggleSetters) do
                        setter(false, false)
                    end
                end

                if sendToServer then
                    remote:FireServer("Gate", "", current)
                end
            else
                if sendToServer and gateEnabled and key ~= "esp" then
                    remote:FireServer("Toggle", key, current)
                end
            end

            if onChanged then
                onChanged(current)
            end
        end

        button.Activated:Connect(function()
            if isGate or gateEnabled then
                setState(not current, true)
            end
        end)

        if not isGate then
            table.insert(toggleSetters, setState)
            table.insert(optionRows, row)
        end

        return setState
    end

    -- Main unlock switch.
    makeToggle(
        "Anti-Hack Limit",
        "WARNING: Turn this ON first to unlock the MEDVED settings. This is a menu access switch, not a real anti-cheat system.",
        "gate",
        true
    )

    makeToggle(
        "Infinite Ammo",
        "Marks supported MEDVED guns for unlimited ammunition.",
        "infiniteAmmo"
    )

    makeToggle(
        "Infinite Stamina | Player",
        "Unlimited stamina for regular player characters.",
        "playerStamina"
    )

    makeToggle(
        "Infinite Stamina | Bear",
        "Unlimited stamina for characters identified as bears.",
        "bearStamina"
    )

    makeToggle(
        "Triple Fire",
        "Requests a 30x fire-rate multiplier from supported gun scripts.",
        "tripleFire"
    )

    -- ESP -----------------------------------------------------------------
    local BEAR_NAMES = {
        ["cutie bear"] = true,
        ["hypersonic boo boo"] = true,
        ["grinder bear"] = true,
        ["demon bear"] = true,
        ["ghost bear"] = true,
        ["spike bear"] = true,
        ["boo boo"] = true,
        ["ball bear"] = true,
        ["burrowing bear"] = true,
        ["tall bear"] = true,
        ["medved"] = true,
        ["grizzly medved"] = true,
        ["grizzly spike bear"] = true,
        ["grizzly tall bear"] = true,
        ["thin bear"] = true,
        ["worm bear"] = true,
        ["psycho bear"] = true,
        ["bird bear"] = true,
        ["classic bear"] = true,
        ["wall bear"] = true,
    }

    local espEnabled = false
    local espObjects = {}

    local function isBearModel(model)
        if not model or not model:IsA("Model") then return false end
        if model:GetAttribute("IsBear") == true or model:GetAttribute("MEDVED_IsBear") == true then
            return true
        end
        if CollectionService:HasTag(model, "MEDVED_Bear") then
            return true
        end
        return BEAR_NAMES[string.lower(model.Name)] == true
    end

    local function findAdornee(model)
        return model:FindFirstChild("Head", true)
            or model:FindFirstChild("HumanoidRootPart", true)
            or model.PrimaryPart
            or model:FindFirstChildWhichIsA("BasePart", true)
    end

    local function getStat(container, statName)
        if not container then return "?" end
        local attribute = container:GetAttribute(statName)
        if attribute ~= nil then return tostring(attribute) end

        local leaderstats = container:FindFirstChild("leaderstats")
        if leaderstats then
            local value = leaderstats:FindFirstChild(statName)
            if value and value:IsA("ValueBase") then return tostring(value.Value) end
        end

        local value = container:FindFirstChild(statName, true)
        if value and value:IsA("ValueBase") then return tostring(value.Value) end
        return "?"
    end

    local function clearESP()
        for model, billboard in pairs(espObjects) do
            if billboard then billboard:Destroy() end
            espObjects[model] = nil
        end
    end

    local function addESP(model, targetPlayer)
        if not espEnabled or not model or espObjects[model] then return end
        if targetPlayer == player then return end
        if not targetPlayer and not isBearModel(model) then return end

        local adornee = findAdornee(model)
        if not adornee then return end

        local billboard = Instance.new("BillboardGui")
        billboard.Name = "MEDVED_ESP"
        billboard.Adornee = adornee
        billboard.Size = UDim2.fromOffset(230, 76)
        billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0)
        billboard.AlwaysOnTop = true
        billboard.MaxDistance = 5000
        billboard.Parent = playerGui

        local label = Instance.new("TextLabel")
        label.Size = UDim2.fromScale(1, 1)
        label.BackgroundTransparency = 1
        label.TextColor3 = Color3.fromRGB(255, 255, 255)
        label.TextStrokeTransparency = 0.2
        label.Font = Enum.Font.GothamBold
        label.TextSize = 12
        label.TextWrapped = true
        label.Parent = billboard

        espObjects[model] = billboard
    end

    local function scanForESP()
        if not espEnabled then return end
        for _, otherPlayer in ipairs(Players:GetPlayers()) do
            if otherPlayer ~= player and otherPlayer.Character then
                addESP(otherPlayer.Character, otherPlayer)
            end
        end
        for _, object in ipairs(Workspace:GetDescendants()) do
            if object:IsA("Model") and isBearModel(object) then
                addESP(object, Players:GetPlayerFromCharacter(object))
            end
        end
    end

    local function setESP(enabled)
        espEnabled = enabled == true
        if not espEnabled then
            clearESP()
        else
            scanForESP()
        end
    end

    makeToggle(
        "ESP",
        "Shows players and MEDVED bears with money, infamy, and distance.",
        "esp",
        false,
        setESP
    )

    local function connectPlayer(otherPlayer)
        otherPlayer.CharacterAdded:Connect(function(character)
            task.wait(0.5)
            if espEnabled then addESP(character, otherPlayer) end
        end)
    end

    for _, otherPlayer in ipairs(Players:GetPlayers()) do
        if otherPlayer ~= player then connectPlayer(otherPlayer) end
    end
    Players.PlayerAdded:Connect(connectPlayer)

    Workspace.DescendantAdded:Connect(function(object)
        if object:IsA("Model") then
            task.defer(function()
                if espEnabled and object.Parent and isBearModel(object) then
                    addESP(object, Players:GetPlayerFromCharacter(object))
                end
            end)
        end
    end)

    task.spawn(function()
        while gui.Parent do
            if espEnabled then
                local localCharacter = player.Character
                local localRoot = localCharacter and localCharacter:FindFirstChild("HumanoidRootPart")

                for model, billboard in pairs(espObjects) do
                    if not model.Parent or not billboard.Parent then
                        if billboard then billboard:Destroy() end
                        espObjects[model] = nil
                    else
                        local targetPlayer = Players:GetPlayerFromCharacter(model)
                        local money = targetPlayer and getStat(targetPlayer, "Money") or getStat(model, "Money")
                        local infamy = targetPlayer and getStat(targetPlayer, "Infamy") or getStat(model, "Infamy")
                        local adornee = findAdornee(model)
                        local distanceText = "Distance: ?"

                        if localRoot and adornee then
                            local distance = (localRoot.Position - adornee.Position).Magnitude
                            distanceText = "Distance: " .. math.floor(distance + 0.5) .. " studs"
                        end

                        local displayName = model.Name
                        if targetPlayer then
                            displayName = targetPlayer.DisplayName .. " (@" .. targetPlayer.Name .. ")"
                        end

                        local label = billboard:FindFirstChildOfClass("TextLabel")
                        if label then
                            label.Text = displayName .. "\nMoney: " .. money
                                .. " | Infamy: " .. infamy .. "\n" .. distanceText
                        end
                    end
                end
            end
            task.wait(0.35)
        end
    end)

    -- Speed slider: left = 30x; right = 0.5x.
    local speedRow = makeRow("Speed Increase", "LEFT = 30x speed. RIGHT = 0.5x speed.", 94)
    table.insert(optionRows, speedRow)

    local speedValue = 1
    local speedText = Instance.new("TextLabel")
    speedText.Position = UDim2.new(1, -75, 0, 5)
    speedText.Size = UDim2.fromOffset(65, 22)
    speedText.BackgroundTransparency = 1
    speedText.Text = "1.0x"
    speedText.TextColor3 = Color3.fromRGB(110, 220, 255)
    speedText.Font = Enum.Font.GothamBold
    speedText.TextSize = 13
    speedText.Parent = speedRow

    local track = Instance.new("Frame")
    track.Position = UDim2.new(0, 12, 0, 65)
    track.Size = UDim2.new(1, -24, 0, 7)
    track.BackgroundColor3 = Color3.fromRGB(75, 77, 90)
    track.BorderSizePixel = 0
    track.Parent = speedRow

    local trackCorner = Instance.new("UICorner")
    trackCorner.CornerRadius = UDim.new(1, 0)
    trackCorner.Parent = track

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(17, 17)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new((30 - speedValue) / 29.5, 0, 0.5, 0)
    knob.BackgroundColor3 = Color3.fromRGB(100, 210, 255)
    knob.BorderSizePixel = 0
    knob.Parent = track

    local knobCorner = Instance.new("UICorner")
    knobCorner.CornerRadius = UDim.new(1, 0)
    knobCorner.Parent = knob

    local hitbox = Instance.new("TextButton")
    hitbox.Size = UDim2.new(1, 0, 0, 30)
    hitbox.Position = UDim2.new(0, 0, 0.5, -15)
    hitbox.BackgroundTransparency = 1
    hitbox.Text = ""
    hitbox.Parent = track

    local dragging = false
    local function setSpeedFromX(x, sendToServer)
        local width = math.max(track.AbsoluteSize.X, 1)
        local fraction = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
        speedValue = 30 - (fraction * 29.5)
        knob.Position = UDim2.new(fraction, 0, 0.5, 0)
        speedText.Text = string.format("%.1fx", speedValue)
        if sendToServer and gateEnabled then
            remote:FireServer("Speed", "", speedValue)
        end
    end

    hitbox.InputBegan:Connect(function(input)
        if not gateEnabled then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            setSpeedFromX(input.Position.X, true)
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            setSpeedFromX(input.Position.X, true)
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    -- Roblox does not expose an engine FPS-cap/V-Sync setting through normal Luau.
    local frameRow = makeRow(
        "FRAME LIMIT (UNAVAILABLE)",
        "Normal Roblox Luau cannot set the engine FPS cap or force V-Sync across PC, mobile, console, Switch, and VR.",
        100
    )
    table.insert(optionRows, frameRow)

    local frameLabel = Instance.new("TextLabel")
    frameLabel.Position = UDim2.new(0, 12, 0, 72)
    frameLabel.Size = UDim2.new(1, -24, 0, 18)
    frameLabel.BackgroundTransparency = 1
    frameLabel.Text = "2160 FPS  ----------------  60 FPS (V-Sync)"
    frameLabel.TextColor3 = Color3.fromRGB(125, 130, 145)
    frameLabel.Font = Enum.Font.Gotham
    frameLabel.TextSize = 10
    frameLabel.Parent = frameRow

    openButton.Activated:Connect(function()
        if not authorized then
            warn("MEDVED Mod Menu: add your UserId to ADMINS in MEDVED_ModServer.")
            return
        end
        window.Visible = not window.Visible
    end)

    closeButton.Activated:Connect(function()
        window.Visible = false
    end)

    -- Hide every option until Anti-Hack Limit is enabled.
    for _, row in ipairs(optionRows) do
        row.Visible = false
    end

    if not authorized then
        openButton.ImageColor3 = Color3.fromRGB(130, 130, 130)
        warn("MEDVED Mod Menu: your UserId is not authorized.")
    end
end -- MEDVED_RunService:IsServer()
