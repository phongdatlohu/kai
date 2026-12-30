local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local RunService = game:GetService("RunService")

local INTERVAL_SECONDS = 15 * 60
local STOP_KEY = Enum.KeyCode.End
-- Names from a vfx_scan.lua run with Draco V4 active (scan of 2026-12-30).
-- That these are the circle and the orange tint is inferred from the names.
local CIRCLE_NAMES = { "FieldModel", "ThornModel" }
local CIRCLE_TRANSPARENCY = 1
-- Graphics/FPS flags only, as ["FlagName"] = "value". Empty means not configured.
local FAST_FLAGS = {
    ["FIntDebugForceMSAASamples"] = "1",
    ["DFIntDebugFRMQualityLevelOverride"] = "1",
    ["FIntDebugTextureManagerSkipMips"] = "7",
    ["DFFlagTextureQualityOverrideEnabled"] = "True",
    ["FFlagRenderGpuTextureCompressor"] = "True",
    ["FFlagFastGPULightCulling3"] = "True",
    ["FIntRenderLocalLightFadeInMs"] = "0",
    ["FIntRenderLocalLightUpdatesMax"] = "2",
    ["FIntRenderShadowmapBias"] = "0",
    ["FIntRobloxGuiBlurIntensity"] = "0",
    ["FIntTerrainArraySliceSize"] = "0",
    ["FIntFRMMinGrassDistance"] = "0",
    ["FIntFRMMaxGrassDistance"] = "0",
    ["FIntGrassMovementReducedMotionFactor"] = "0",
    ["DFIntCSGLevelOfDetailSwitchingDistance"] = "1",
    ["DFIntCSGLevelOfDetailSwitchingDistanceL12"] = "2",
    ["DFIntCSGLevelOfDetailSwitchingDistanceL23"] = "3",
    ["DFIntCSGLevelOfDetailSwitchingDistanceL34"] = "4",
    ["FFlagFRMUseParticleCountBudget"] = "True",
    ["FFlagFRMUseGlobalParticleCountBudget"] = "True",
    ["FIntFRMGlobalParticleBudgetMaxLerp"] = "0",
    ["FIntFRMGlobalParticleBudgetMinLerp"] = "0",
    ["FIntFRMParticleBudgetMaxLerp"] = "0",
    ["FIntFRMParticleBudgetMinLerp"] = "0",
    ["FIntFRMParticleTargetMaxLerp"] = "0",
    ["FIntFRMParticleTargetMinLerp"] = "0",
    ["FIntParticleScalabilityMinMultNearHundredths"] = "0",
    ["FIntParticleScalabilityMinMultMidHundredths"] = "0",
    ["FIntParticleScalabilityMinMultFarHundredths"] = "0",
}
local DASH_INTERVAL_SECONDS = 0.1
local DASH_KEY = Enum.KeyCode.Q -- assumed dash key

local env = (getgenv and getgenv()) or _G
if env.AutoJumpStop then
    env.AutoJumpStop()
end
if env.AutoDashStop then
    env.AutoDashStop()
end

local player = Players.LocalPlayer
local connections = {}
local afkGeneration = 0
local savedFlags = {}

local function connect(signal, callback)
    table.insert(connections, signal:Connect(callback))
end

local function create(className, properties)
    local object = Instance.new(className)
    for key, value in pairs(properties) do
        object[key] = value
    end
    return object
end

local guiParent = (gethui and gethui()) or player:WaitForChild("PlayerGui")

local blackGui = create("ScreenGui", {
    Name = "BlackScreenGui", ResetOnSpawn = false, IgnoreGuiInset = true,
    DisplayOrder = 998, Enabled = false, Parent = guiParent,
})
create("Frame", {
    Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
    BorderSizePixel = 0, Active = true, Parent = blackGui,
})

local menuGui = create("ScreenGui", {
    Name = "AutoMenuGui", ResetOnSpawn = false, DisplayOrder = 999, Parent = guiParent,
})
local panel = create("Frame", {
    Size = UDim2.fromOffset(240, 438), Position = UDim2.fromOffset(12, 120),
    BackgroundColor3 = Color3.fromRGB(45, 45, 45), BorderSizePixel = 0, Parent = menuGui,
})
create("UICorner", { CornerRadius = UDim.new(0, 8), Parent = panel })

local title = create("TextLabel", {
    Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, Active = true,
    Text = "MENU (Alt: ẩn/hiện)", Font = Enum.Font.GothamBold, TextSize = 16,
    TextColor3 = Color3.new(1, 1, 1), Parent = panel,
})

local function addButton(index)
    local button = create("TextButton", {
        Size = UDim2.new(1, -16, 0, 44), Position = UDim2.fromOffset(8, 34 + (index - 1) * 50),
        BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 18,
        TextColor3 = Color3.new(1, 1, 1), Parent = panel,
    })
    create("UICorner", { CornerRadius = UDim.new(0, 8), Parent = button })
    return button
end

local function paint(button, name, on)
    button.Text = name .. (on and ": ON" or ": OFF")
    button.BackgroundColor3 = on and Color3.fromRGB(0, 170, 0) or Color3.new(0, 0, 0)
end

local function addToggle(index, name, apply)
    local button = addButton(index)
    local on = false
    paint(button, name, on)
    local function set(value)
        if value ~= on and apply(value) then
            on = value
            paint(button, name, on)
        end
    end
    connect(button.Activated, function()
        set(not on)
    end)
    return set, button
end

local function jump()
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then
        return
    end
    humanoid.Jump = true
    humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
    if not UserInputService:GetFocusedTextBox() then
        pcall(function()
            local input = game:GetService("VirtualInputManager")
            input:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
            task.wait(0.1)
            input:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
        end)
    end
end

local afkOn = false
local setBlack = addToggle(1, "BLACK SCREEN", function(value)
    blackGui.Enabled = value
    pcall(function()
        RunService:Set3dRenderingEnabled(not value)
    end)
    return true
end)

local function applyFlags(value)
    if value then
        local applied, failed = 0, 0
        for name, flagValue in pairs(FAST_FLAGS) do
            local ok, old = pcall(getfflag, name)
            if ok and old ~= nil and pcall(setfflag, name, flagValue) then
                savedFlags[name] = old
                applied += 1
            else
                failed += 1
                warn("[Menu] fast flag skipped:", name)
            end
        end
        print("[Menu] fast flags applied:", applied, "skipped:", failed)
        return applied > 0
    end
    for name, old in pairs(savedFlags) do
        pcall(setfflag, name, tostring(old))
    end
    table.clear(savedFlags)
    return true
end

local setFlags, flagButton = addToggle(2, "FAST FLAG", applyFlags)
if not (setfflag and getfflag) or next(FAST_FLAGS) == nil then
    flagButton.Text = (setfflag and getfflag) and "FAST FLAG: CHƯA CÀI" or "FAST FLAG: N/A"
    flagButton.Active = false
    flagButton.Interactable = false
end

local setAfk = addToggle(3, "AFK", function(value)
    afkOn = value
    afkGeneration += 1
    local current = afkGeneration
    if value then
        task.spawn(function()
            jump()
            while current == afkGeneration do
                task.wait(INTERVAL_SECONDS)
                if current == afkGeneration then
                    jump()
                end
            end
        end)
    end
    return true
end)

local dashGeneration = 0
local setDash = addToggle(4, "DASH", function(value)
    dashGeneration += 1
    local current = dashGeneration
    if value then
        task.spawn(function()
            while current == dashGeneration do
                if not UserInputService:GetFocusedTextBox() then
                    local ok, err = pcall(function()
                        local input = game:GetService("VirtualInputManager")
                        input:SendKeyEvent(true, DASH_KEY, false, game)
                        task.wait(0.1)
                        input:SendKeyEvent(false, DASH_KEY, false, game)
                    end)
                    if not ok then
                        warn("[Menu] dash failed:", err)
                    end
                end
                task.wait(DASH_INTERVAL_SECONDS)
            end
        end)
    end
    return true
end)

local Lighting = game:GetService("Lighting")
local boostGeneration = 0
local boostConnection
local originals = {}

local function override(object, property, value)
    local ok, old = pcall(function()
        return object[property]
    end)
    if not ok or old == value or not pcall(function() object[property] = value end) then
        return
    end
    originals[object] = originals[object] or {}
    if originals[object][property] == nil then
        originals[object][property] = old
    end
end

local function simplify(object)
    if object:IsA("ParticleEmitter") or object:IsA("Trail") or object:IsA("Beam")
        or object:IsA("Smoke") or object:IsA("Fire") or object:IsA("Sparkles")
        or object:IsA("PostEffect") then
        override(object, "Enabled", false)
    elseif object:IsA("Decal") then
        override(object, "Transparency", 1)
    elseif object:IsA("BasePart") and not object:IsA("Terrain") then
        override(object, "CastShadow", false)
        override(object, "Material", Enum.Material.SmoothPlastic)
        override(object, "Reflectance", 0)
    end
end

local setBoost = addToggle(5, "FPS BOOST", function(value)
    boostGeneration += 1
    local current = boostGeneration
    if value then
        override(Lighting, "GlobalShadows", false)
        override(workspace.Terrain, "WaterWaveSize", 0)
        override(workspace.Terrain, "WaterReflectance", 0)
        boostConnection = workspace.DescendantAdded:Connect(simplify)
        task.spawn(function()
            for _, root in ipairs({ Lighting, workspace }) do
                for index, object in ipairs(root:GetDescendants()) do
                    if current ~= boostGeneration then
                        return
                    end
                    simplify(object)
                    if index % 500 == 0 then
                        task.wait()
                    end
                end
            end
        end)
    else
        if boostConnection then
            boostConnection:Disconnect()
            boostConnection = nil
        end
        for object, properties in pairs(originals) do
            for property, old in pairs(properties) do
                pcall(function() object[property] = old end)
            end
        end
        table.clear(originals)
    end
    return true
end)

local tintOn = false
local tintOriginals = {}

local function holdTint()
    for _, root in ipairs({ Lighting, workspace.CurrentCamera }) do
        for _, effect in ipairs(root:GetChildren()) do
            if effect:IsA("ColorCorrectionEffect") and effect.Enabled then
                if tintOriginals[effect] == nil then
                    tintOriginals[effect] = true
                end
                effect.Enabled = false
            end
        end
    end
end

connect(RunService.RenderStepped, function()
    if tintOn then
        holdTint()
    end
end)

local setTint = addToggle(6, "XÓA LÓA MÀU", function(value)
    tintOn = value
    if not value then
        for effect in pairs(tintOriginals) do
            pcall(function() effect.Enabled = true end)
        end
        table.clear(tintOriginals)
    end
    return true
end)

local circleOriginals = {}
local circleConnection
local circleOn = false

local function fadedValue(value)
    return 1 - (1 - value) * (1 - CIRCLE_TRANSPARENCY)
end

local function inCircle(object)
    while object and object ~= workspace do
        if table.find(CIRCLE_NAMES, object.Name) then
            return true
        end
        object = object.Parent
    end
    return false
end

local function fade(item)
    if circleOriginals[item] or not inCircle(item) then
        return
    end
    local faded
    if item:IsA("BasePart") or item:IsA("Decal") then
        faded = fadedValue(item.Transparency)
    elseif item:IsA("ParticleEmitter") or item:IsA("Beam") or item:IsA("Trail") then
        local keypoints = {}
        for _, point in ipairs(item.Transparency.Keypoints) do
            table.insert(keypoints, NumberSequenceKeypoint.new(point.Time, fadedValue(point.Value)))
        end
        faded = NumberSequence.new(keypoints)
    else
        return
    end
    circleOriginals[item] = { old = item.Transparency, faded = faded }
    item.Transparency = faded
    if item:IsA("ParticleEmitter") then
        item:Clear()
    end
end

-- The game may tween these back, so the faded value is reapplied every frame.
connect(RunService.RenderStepped, function()
    if not circleOn then
        return
    end
    for item, state in pairs(circleOriginals) do
        if not item.Parent then
            circleOriginals[item] = nil
        elseif item.Transparency ~= state.faded then
            item.Transparency = state.faded
        end
    end
end)

local setCircle, circleButton = addToggle(7, "XÓA VÒNG", function(value)
    circleOn = value
    if value then
        circleConnection = workspace.DescendantAdded:Connect(function(object)
            task.defer(fade, object)
        end)
        for _, object in ipairs(workspace:GetDescendants()) do
            fade(object)
        end
    else
        if circleConnection then
            circleConnection:Disconnect()
            circleConnection = nil
        end
        for item, state in pairs(circleOriginals) do
            pcall(function() item.Transparency = state.old end)
        end
        table.clear(circleOriginals)
    end
    return true
end)
if #CIRCLE_NAMES == 0 then
    circleButton.Text = "VÒNG: CHƯA CÀI"
    circleButton.Interactable = false
end

local TeleportService = game:GetService("TeleportService")
local rejoinButton = addButton(8)
rejoinButton.Text = "REJOIN"
rejoinButton.BackgroundColor3 = Color3.new(0, 0, 0)

connect(TeleportService.TeleportInitFailed, function(who, result, message)
    if who == player then
        warn("[Menu] rejoin failed:", result, message)
        rejoinButton.Text = "REJOIN LỖI"
    end
end)

connect(rejoinButton.Activated, function()
    rejoinButton.Text = "ĐANG VÀO LẠI..."
    local ok, err = pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
    end)
    if not ok then
        warn("[Menu] rejoin failed:", err)
        rejoinButton.Text = "REJOIN LỖI"
    end
end)

local dragInput, dragStart, startPosition
connect(title.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragInput, dragStart = input, input.Position
        startPosition = Vector2.new(panel.Position.X.Offset, panel.Position.Y.Offset)
    end
end)
connect(UserInputService.InputChanged, function(input)
    if not dragInput then
        return
    end
    local isMouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseMovement
    if isMouse or input == dragInput then
        local delta = input.Position - dragStart
        local limit = menuGui.AbsoluteSize - panel.AbsoluteSize
        panel.Position = UDim2.fromOffset(
            math.clamp(startPosition.X + delta.X, 0, math.max(limit.X, 0)),
            math.clamp(startPosition.Y + delta.Y, 0, math.max(limit.Y, 0))
        )
    end
end)
connect(UserInputService.InputEnded, function(input)
    if dragInput and (input == dragInput or input.UserInputType == dragInput.UserInputType) then
        dragInput = nil
    end
end)

connect(player.Idled, function()
    if afkOn then
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end
end)

local function stop()
    setAfk(false)
    setDash(false)
    setBoost(false)
    setTint(false)
    setCircle(false)
    setBlack(false)
    setFlags(false)
    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end
    table.clear(connections)
    menuGui:Destroy()
    blackGui:Destroy()
    env.AutoJumpStop = nil
end
env.AutoJumpStop = stop

connect(UserInputService.InputBegan, function(input, processed)
    if (input.KeyCode == Enum.KeyCode.LeftAlt or input.KeyCode == Enum.KeyCode.RightAlt)
        and not UserInputService:GetFocusedTextBox() then
        menuGui.Enabled = not menuGui.Enabled
        dragInput = nil
    elseif not processed and input.KeyCode == STOP_KEY then
        stop()
    end
end)
