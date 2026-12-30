local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local RunService = game:GetService("RunService")

local INTERVAL_SECONDS = 15 * 60
local STOP_KEY = Enum.KeyCode.End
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
    Size = UDim2.fromOffset(240, 238), Position = UDim2.fromOffset(12, 120),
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
