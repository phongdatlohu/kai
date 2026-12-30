local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local INTERVAL_SECONDS = 0.1
local JUMP_INTERVAL_SECONDS = 15 * 60
local DASH_KEY = Enum.KeyCode.Q -- assumed dash key, change to match the game
-- Graphics/FPS flags only, as ["FlagName"] = "value". Empty means not configured.
local FAST_FLAGS = {}

local env = (getgenv and getgenv()) or _G
if env.AutoDashStop then
    env.AutoDashStop()
end

local player = Players.LocalPlayer
local generation = 0
local enabled = false

local gui = Instance.new("ScreenGui")
gui.Name = "AutoDashGui"
gui.ResetOnSpawn = false

local button = Instance.new("TextButton")
button.Size = UDim2.fromOffset(180, 60)
button.Position = UDim2.new(0, 12, 0.7, 0)
button.BorderSizePixel = 0
button.Font = Enum.Font.GothamBold
button.TextSize = 20
button.TextColor3 = Color3.new(1, 1, 1)
button.Parent = gui

local function render()
    button.Text = enabled and "DASH: ON" or "DASH: OFF"
    button.BackgroundColor3 = enabled and Color3.fromRGB(0, 170, 0) or Color3.new(0, 0, 0)
end

local function dash()
    if UserInputService:GetFocusedTextBox() then
        return
    end
    local ok, err = pcall(function()
        local input = game:GetService("VirtualInputManager")
        input:SendKeyEvent(true, DASH_KEY, false, game)
        task.wait(0.1)
        input:SendKeyEvent(false, DASH_KEY, false, game)
    end)
    if not ok then
        warn("[AutoDash] key press failed:", err)
    end
end

button.Activated:Connect(function()
    enabled = not enabled
    generation += 1
    render()
    if not enabled then
        return
    end
    local current = generation
    task.spawn(function()
        while current == generation do
            dash()
            task.wait(INTERVAL_SECONDS)
        end
    end)
end)

local flagButton = button:Clone()
flagButton.Position = UDim2.new(0, 12, 0.7, 68)
flagButton.Parent = gui

local supported = setfflag ~= nil and getfflag ~= nil
local flagsOn = false
local savedFlags = {}

local function restoreFlags()
    for name, old in pairs(savedFlags) do
        pcall(setfflag, name, tostring(old))
    end
    table.clear(savedFlags)
    flagsOn = false
end

local function applyFlags()
    for name, value in pairs(FAST_FLAGS) do
        local ok, old = pcall(getfflag, name)
        if not ok or old == nil or not pcall(setfflag, name, value) then
            warn("[AutoDash] fast flag failed:", name)
            restoreFlags()
            return
        end
        savedFlags[name] = old
    end
    flagsOn = true
end

local function renderFlags()
    if not supported then
        flagButton.Text = "FAST FLAG: N/A"
    elseif next(FAST_FLAGS) == nil then
        flagButton.Text = "FLAG: CHƯA CÀI"
    else
        flagButton.Text = flagsOn and "FAST FLAG: ON" or "FAST FLAG: OFF"
    end
    flagButton.BackgroundColor3 = flagsOn and Color3.fromRGB(0, 170, 0) or Color3.new(0, 0, 0)
end

flagButton.Activated:Connect(function()
    if not supported or next(FAST_FLAGS) == nil then
        return
    end
    if flagsOn then
        restoreFlags()
    else
        applyFlags()
    end
    renderFlags()
end)
renderFlags()

local jumpButton = button:Clone()
jumpButton.Position = UDim2.new(0, 12, 0.7, -68)
jumpButton.Parent = gui

local jumpOn = false
local jumpGeneration = 0

local function renderJump()
    jumpButton.Text = jumpOn and "JUMP: ON" or "JUMP: OFF"
    jumpButton.BackgroundColor3 = jumpOn and Color3.fromRGB(0, 170, 0) or Color3.new(0, 0, 0)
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

jumpButton.Activated:Connect(function()
    jumpOn = not jumpOn
    jumpGeneration += 1
    renderJump()
    if not jumpOn then
        return
    end
    local current = jumpGeneration
    task.spawn(function()
        while current == jumpGeneration do
            jump()
            task.wait(JUMP_INTERVAL_SECONDS)
        end
    end)
end)
renderJump()

local idleConnection = player.Idled:Connect(function()
    if jumpOn then
        local virtualUser = game:GetService("VirtualUser")
        virtualUser:CaptureController()
        virtualUser:ClickButton2(Vector2.new())
    end
end)

env.AutoDashStop = function()
    generation += 1
    jumpGeneration += 1
    idleConnection:Disconnect()
    restoreFlags()
    gui:Destroy()
    env.AutoDashStop = nil
end

render()
gui.Parent = (gethui and gethui()) or player:WaitForChild("PlayerGui")
