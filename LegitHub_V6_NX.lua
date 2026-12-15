local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

local CONFIG_FILE = "LegitHub_Config.json"
local CONFIG_VERSION = 6

local Settings = {
    ConfigVersion = CONFIG_VERSION,
    ESP = {Enabled=false, Boxes=true, Names=true, Health=true, Tool=true, ShowDistance=true, DistanceMax=1000, TeamCheck=true, WallCheck=false},
    Colors = {
        ESPBox=Color3.fromRGB(255,255,255), ESPName=Color3.fromRGB(255,255,255),
        ESPSkeleton=Color3.fromRGB(255,255,255), ESPHealth=Color3.fromRGB(80,255,120),
        ESPDistance=Color3.fromRGB(160,160,160), ESPTool=Color3.fromRGB(255,210,80),
        ESPTeammate=Color3.fromRGB(100,180,255), ESPWhitelisted=Color3.fromRGB(180,180,180),
        ESPAdmin=Color3.fromRGB(255,45,85),
        Loot=Color3.fromRGB(255,190,60), LootEmpty=Color3.fromRGB(120,120,120),
        AimFOV=Color3.fromRGB(255,255,255), SilentFOV=Color3.fromRGB(255,60,60), SilentDot=Color3.fromRGB(255,40,40),
    },
    Aim={Enabled=false,Smoothness=0.3,FOV=150,TargetPart="Head",Prediction=true,WallCheck=true,FOVX=0,FOVY=-40,BulletSpeed=500},
    SilentAim={Enabled=false,FOV=200,WallCheck=true,Prediction=true,TargetPart="Head",
        IgnoreFriends=true,IgnoreTeammates=true},
    Loot={BagESP=false,ShowContents=true,Distance=1000,FastLoot=false,HoldDuration=0.01,AutoRefresh=true,HideEmpty=true},
    Extra={
        FireRateEnabled=false, FireRate=0.1,
        ForceGunType=false, GunTypeValue="Auto",
        ReloadEnabled=false, ReloadTime=0.2,
        DamageEnabled=false, DamageValue=28,
        AutoFireEnabled=false,
        VehicleBoost2=false, VehicleSpeed=120,
        FastTP=true, TPRepeat=6,
        AutoRespawn=false,
        InstantPrompts=false,
        Invisible=false,
        MountTool=false,
        AntiAnim=false,
        VehicleSpeedNX=false,
        VehicleMult=2,
        FastFist=false,
        FastFistRate=0.32,
        CarFlingDist=180,
    },
    Teleports={},
    Noclip=false,
}

local ManualWhitelist = {}

local function SerializeSettings()
    local out = {}
    for k, v in pairs(Settings) do
        if k ~= "Teleports" then out[k] = v end
    end
    out.Teleports = {}
    for _, t in ipairs(Settings.Teleports) do
        table.insert(out.Teleports, {name=t.name, px=t.pos.X, py=t.pos.Y, pz=t.pos.Z})
    end
    return out
end

local function SaveSettings()
    pcall(function()
        if writefile then
            writefile(CONFIG_FILE, HttpService:JSONEncode({Settings = SerializeSettings(), ManualWhitelist = ManualWhitelist}))
        end
    end)
end

local function LoadSettings()
    pcall(function()
        if isfile and isfile(CONFIG_FILE) then
            local decoded = HttpService:JSONDecode(readfile(CONFIG_FILE))
            if decoded.Settings and decoded.Settings.ConfigVersion == CONFIG_VERSION then
                for k, v in pairs(decoded.Settings) do
                    if k == "Teleports" then
                        Settings.Teleports = {}
                        if type(v) == "table" then
                            for _, t in ipairs(v) do
                                if type(t) == "table" and t.name and type(t.px) == "number" then
                                    table.insert(Settings.Teleports, {
                                        name = tostring(t.name),
                                        pos = Vector3.new(t.px, t.py, t.pz)
                                    })
                                end
                            end
                        end
                    elseif type(v) == "table" and type(Settings[k]) == "table" then
                        for k2, v2 in pairs(v) do
                            if Settings[k][k2] ~= nil and type(Settings[k][k2]) == type(v2) then
                                Settings[k][k2] = v2
                            end
                        end
                    elseif type(v) == type(Settings[k]) then
                        Settings[k] = v
                    end
                end
            end
            if decoded.ManualWhitelist then
                for uid, val in pairs(decoded.ManualWhitelist) do
                    ManualWhitelist[tonumber(uid) or uid] = val
                end
            end
        end
    end)
end

LoadSettings()

local FriendCache = {}
local function UpdateFriendStatus(player)
    if player == LocalPlayer then return end
    task.spawn(function()
        local ok, res = pcall(function() return LocalPlayer:IsFriendsWith(player.UserId) end)
        FriendCache[player.UserId] = ok and res or false
    end)
end
local function RefreshFriendCache()
    for _, p in ipairs(Players:GetPlayers()) do UpdateFriendStatus(p) end
end
Players.PlayerAdded:Connect(UpdateFriendStatus)
Players.PlayerRemoving:Connect(function(p) FriendCache[p.UserId] = nil end)
task.spawn(function() RefreshFriendCache(); while task.wait(15) do RefreshFriendCache() end end)

local function IsTeammate(player)
    if player == LocalPlayer then return false end
    if player.Team and LocalPlayer.Team then return player.Team == LocalPlayer.Team end
    if player.TeamColor and LocalPlayer.TeamColor and not LocalPlayer.Team then
        return player.TeamColor == LocalPlayer.TeamColor
    end
    return false
end

local STAFF_GROUP = game.CreatorId
local KnownAdmins = {}
local function IsAdminOf(p)
    if not p then return false end
    if KnownAdmins[p.UserId] then return true end
    local ok, rank = pcall(function() return p:GetRankInGroup(STAFF_GROUP) end)
    if ok and type(rank) == "number" and rank >= 2 then
        KnownAdmins[p.UserId] = rank
        return true
    end
    return false
end

local function ShouldIgnore(player)
    if player == LocalPlayer then return true end
    if ManualWhitelist[player.UserId] then return true end
    if Settings.SilentAim.IgnoreFriends and FriendCache[player.UserId] then return true end
    if Settings.SilentAim.IgnoreTeammates and IsTeammate(player) then return true end
    return false
end

local function GetTargetPart(char, partName)
    if not char then return nil end
    local direct = char:FindFirstChild(partName)
    if direct and direct:IsA("BasePart") then return direct end
    if partName == "Torso" then
        return char:FindFirstChild("UpperTorso") or char:FindFirstChild("LowerTorso") or char:FindFirstChild("HumanoidRootPart")
    elseif partName == "Head" then
        return char:FindFirstChild("Head")
    end
    return char:FindFirstChild("HumanoidRootPart")
end

-- ═══ THEME — أسود فخم، حاد ═══
local Theme = {
    BG = Color3.fromRGB(8, 8, 8),
    BG2 = Color3.fromRGB(15, 15, 15),
    BG3 = Color3.fromRGB(24, 24, 24),
    Line = Color3.fromRGB(42, 42, 42),
    Accent = Color3.fromRGB(245, 245, 245),
    Text = Color3.fromRGB(235, 235, 235),
    TextDim = Color3.fromRGB(105, 105, 105),
    Danger = Color3.fromRGB(200, 55, 55),
    Good = Color3.fromRGB(60, 200, 120),
    Warn = Color3.fromRGB(220, 170, 60),
}

local function Corner(inst, r)
    local c = Instance.new("UICorner", inst)
    c.CornerRadius = UDim.new(0, r or 0)
    return c
end
local function Stroke(inst, color, thick, transparency)
    local s = Instance.new("UIStroke", inst)
    s.Color = color or Theme.Line
    s.Thickness = thick or 1
    s.Transparency = transparency or 0
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    return s
end

-- ═══ ROOT GUI ═══
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "LegitHub"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.DisplayOrder = 999
ScreenGui.Parent = game:GetService("CoreGui")

-- ═══ TOGGLE ═══
local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Parent = ScreenGui
ToggleBtn.Size = UDim2.new(0, 40, 0, 40)
ToggleBtn.Position = UDim2.new(0, 16, 0, 80)
ToggleBtn.BackgroundColor3 = Theme.BG
ToggleBtn.BackgroundTransparency = 0.1
ToggleBtn.TextColor3 = Theme.Accent
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.Text = "LH"
ToggleBtn.TextSize = 13
ToggleBtn.BorderSizePixel = 0
ToggleBtn.AutoButtonColor = false
Corner(ToggleBtn, 0)
local toggleStroke = Stroke(ToggleBtn, Theme.Accent, 1, 0.4)
ToggleBtn.MouseEnter:Connect(function()
    TweenService:Create(ToggleBtn, TweenInfo.new(0.12), {BackgroundTransparency=0}):Play()
    TweenService:Create(toggleStroke, TweenInfo.new(0.12), {Transparency=0}):Play()
end)
ToggleBtn.MouseLeave:Connect(function()
    TweenService:Create(ToggleBtn, TweenInfo.new(0.12), {BackgroundTransparency=0.1}):Play()
    TweenService:Create(toggleStroke, TweenInfo.new(0.12), {Transparency=0.4}):Play()
end)

-- ═══ MAIN FRAME (أصغر) ═══
local MainFrame = Instance.new("Frame")
MainFrame.Parent = ScreenGui
MainFrame.Size = UDim2.new(0, 265, 0, 355)
MainFrame.Position = UDim2.new(0.5, -132, 0.5, -177)
MainFrame.BackgroundColor3 = Theme.BG
MainFrame.BackgroundTransparency = 0.04
MainFrame.BorderSizePixel = 0
MainFrame.Visible = false
MainFrame.Active = true
MainFrame.ClipsDescendants = true
Corner(MainFrame, 2)
Stroke(MainFrame, Theme.Line, 1, 0.2)

-- Header
local Header = Instance.new("Frame")
Header.Parent = MainFrame
Header.Size = UDim2.new(1, 0, 0, 34)
Header.BackgroundColor3 = Theme.BG2
Header.BackgroundTransparency = 0.05
Header.BorderSizePixel = 0
Corner(Header, 2)

local LogoDot = Instance.new("Frame")
LogoDot.Parent = Header
LogoDot.Size = UDim2.new(0, 6, 0, 6)
LogoDot.Position = UDim2.new(0, 12, 0.5, -3)
LogoDot.BackgroundColor3 = Theme.Accent
LogoDot.BorderSizePixel = 0
Corner(LogoDot, 0)

local Title = Instance.new("TextLabel")
Title.Parent = Header
Title.Size = UDim2.new(1, -70, 1, 0)
Title.Position = UDim2.new(0, 24, 0, 0)
Title.BackgroundTransparency = 1
Title.TextColor3 = Theme.Text
Title.Font = Enum.Font.GothamBold
Title.Text = "LEGIT HUB  ·  V6"
Title.TextSize = 10
Title.TextXAlignment = Enum.TextXAlignment.Left

local CloseBtn = Instance.new("TextButton")
CloseBtn.Parent = Header
CloseBtn.Size = UDim2.new(0, 22, 0, 22)
CloseBtn.Position = UDim2.new(1, -28, 0.5, -11)
CloseBtn.BackgroundColor3 = Theme.BG3
CloseBtn.BackgroundTransparency = 0.2
CloseBtn.Text = "×"
CloseBtn.TextColor3 = Theme.TextDim
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 14
CloseBtn.BorderSizePixel = 0
CloseBtn.AutoButtonColor = false
Corner(CloseBtn, 0)
CloseBtn.MouseEnter:Connect(function()
    TweenService:Create(CloseBtn, TweenInfo.new(0.12), {BackgroundTransparency=0, TextColor3=Theme.Text}):Play()
end)
CloseBtn.MouseLeave:Connect(function()
    TweenService:Create(CloseBtn, TweenInfo.new(0.12), {BackgroundTransparency=0.2, TextColor3=Theme.TextDim}):Play()
end)
CloseBtn.MouseButton1Click:Connect(function() ScreenGui:Destroy() end)

-- Tab Bar
local TabBar = Instance.new("Frame")
TabBar.Parent = MainFrame
TabBar.Size = UDim2.new(1, -12, 0, 24)
TabBar.Position = UDim2.new(0, 6, 0, 40)
TabBar.BackgroundColor3 = Theme.BG2
TabBar.BackgroundTransparency = 0.2
TabBar.BorderSizePixel = 0
Corner(TabBar, 0)
Stroke(TabBar, Theme.Line, 1, 0.5)

local TOTAL_TABS = 8
local tabIndicator = Instance.new("Frame")
tabIndicator.Parent = TabBar
tabIndicator.Size = UDim2.new(1/TOTAL_TABS, -4, 1, -4)
tabIndicator.Position = UDim2.new(0, 2, 0, 2)
tabIndicator.BackgroundColor3 = Theme.Accent
tabIndicator.BorderSizePixel = 0
Corner(tabIndicator, 0)

local TabButtons = {}
local function CreateTab(name, index)
    local Tab = Instance.new("TextButton")
    Tab.Parent = TabBar
    Tab.Size = UDim2.new(1/TOTAL_TABS, -4, 1, -4)
    Tab.Position = UDim2.new((index - 1) / TOTAL_TABS, 2, 0, 2)
    Tab.BackgroundTransparency = 1
    Tab.TextColor3 = Theme.TextDim
    Tab.Font = Enum.Font.GothamBold
    Tab.Text = name
    Tab.TextSize = 7
    Tab.ZIndex = 2
    Tab.AutoButtonColor = false
    TabButtons[index] = Tab
    return Tab
end

-- Content
local ContentFrame = Instance.new("Frame")
ContentFrame.Parent = MainFrame
ContentFrame.Size = UDim2.new(1, -12, 1, -78)
ContentFrame.Position = UDim2.new(0, 6, 0, 70)
ContentFrame.BackgroundTransparency = 1

local function CreatePage()
    local page = Instance.new("ScrollingFrame", ContentFrame)
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = Theme.Accent
    page.ScrollBarImageTransparency = 0.3
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.ScrollingDirection = Enum.ScrollingDirection.Y
    page.ElasticBehavior = Enum.ElasticBehavior.Never

    local pad = Instance.new("UIPadding", page)
    pad.PaddingTop = UDim.new(0, 2)
    pad.PaddingBottom = UDim.new(0, 14)
    pad.PaddingLeft = UDim.new(0, 0)
    pad.PaddingRight = UDim.new(0, 4)

    local layout = Instance.new("UIListLayout", page)
    layout.Padding = UDim.new(0, 3)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    return page
end

local ESPPage   = CreatePage()
local AimPage   = CreatePage(); AimPage.Visible = false
local LootPage  = CreatePage(); LootPage.Visible = false
local GunPage   = CreatePage(); GunPage.Visible = false
local ExtPage   = CreatePage(); ExtPage.Visible = false
local TpPage    = CreatePage(); TpPage.Visible = false
local ColorsPage= CreatePage(); ColorsPage.Visible = false
local ConfigPage= CreatePage(); ConfigPage.Visible = false
local Pages = {ESPPage, AimPage, LootPage, GunPage, ExtPage, TpPage, ColorsPage, ConfigPage}

local function SwitchTab(index)
    for i, page in ipairs(Pages) do page.Visible = (i == index) end
    for i, btn in ipairs(TabButtons) do
        btn.TextColor3 = (i == index) and Theme.BG or Theme.TextDim
    end
    TweenService:Create(tabIndicator, TweenInfo.new(0.15, Enum.EasingStyle.Quad), {
        Position = UDim2.new((index - 1) / TOTAL_TABS, 2, 0, 2)
    }):Play()

    local page = Pages[index]
    if page then
        task.defer(function()
            local layout = page:FindFirstChildOfClass("UIListLayout")
            if layout then
                page.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 14)
            end
        end)
    end
end

local TabESP   = CreateTab("ESP", 1)
local TabAim   = CreateTab("AIM", 2)
local TabLoot  = CreateTab("LOOT", 3)
local TabGun   = CreateTab("GUN", 4)
local TabExt   = CreateTab("EXT", 5)
local TabTp    = CreateTab("TP", 6)
local TabClr   = CreateTab("CLR", 7)
local TabCfg   = CreateTab("CFG", 8)

TabESP.MouseButton1Click:Connect(function() SwitchTab(1) end)
TabAim.MouseButton1Click:Connect(function() SwitchTab(2) end)
TabLoot.MouseButton1Click:Connect(function() SwitchTab(3) end)
TabGun.MouseButton1Click:Connect(function() SwitchTab(4) end)
TabExt.MouseButton1Click:Connect(function() SwitchTab(5) end)
TabTp.MouseButton1Click:Connect(function() SwitchTab(6) end)
TabClr.MouseButton1Click:Connect(function() SwitchTab(7) end)
TabCfg.MouseButton1Click:Connect(function() SwitchTab(8) end)
SwitchTab(1)

ToggleBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = not MainFrame.Visible
end)

-- Drag
local dragging, dragStart, startPos
Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true; dragStart = input.Position; startPos = MainFrame.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)

-- ═══ COMPONENTS ═══
local function CreateSectionHeader(parent, text)
    local lbl = Instance.new("TextLabel")
    lbl.Parent = parent
    lbl.Size = UDim2.new(1, -2, 0, 16)
    lbl.BackgroundTransparency = 1
    lbl.Text = "▸ " .. text
    lbl.TextColor3 = Theme.TextDim
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 8
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    return lbl
end

local function CreateToggle(parent, text, default, callback)
    local btn = Instance.new("TextButton")
    btn.Parent = parent
    btn.Size = UDim2.new(1, -2, 0, 24)
    btn.BackgroundColor3 = Theme.BG2
    btn.BackgroundTransparency = 0.15
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.BorderSizePixel = 0
    Corner(btn, 0)
    Stroke(btn, Theme.Line, 1, 0.6)

    local label = Instance.new("TextLabel")
    label.Parent = btn
    label.Size = UDim2.new(1, -50, 1, 0)
    label.Position = UDim2.new(0, 8, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 10
    label.TextXAlignment = Enum.TextXAlignment.Left

    local track = Instance.new("Frame")
    track.Parent = btn
    track.Size = UDim2.new(0, 24, 0, 12)
    track.Position = UDim2.new(1, -32, 0.5, -6)
    local isOn = (default == true)
    track.BackgroundColor3 = isOn and Theme.Accent or Theme.BG3
    track.BackgroundTransparency = isOn and 0 or 0.2
    track.BorderSizePixel = 0
    Corner(track, 0)

    local knob = Instance.new("Frame")
    knob.Parent = track
    knob.Size = UDim2.new(0, 8, 0, 8)
    knob.Position = isOn and UDim2.new(1, -10, 0.5, -4) or UDim2.new(0, 2, 0.5, -4)
    knob.BackgroundColor3 = isOn and Theme.BG or Theme.TextDim
    knob.BorderSizePixel = 0
    Corner(knob, 0)

    btn.MouseButton1Click:Connect(function()
        isOn = not isOn
        TweenService:Create(track, TweenInfo.new(0.12), {
            BackgroundColor3 = isOn and Theme.Accent or Theme.BG3,
            BackgroundTransparency = isOn and 0 or 0.2
        }):Play()
        TweenService:Create(knob, TweenInfo.new(0.12), {
            Position = isOn and UDim2.new(1, -10, 0.5, -4) or UDim2.new(0, 2, 0.5, -4),
            BackgroundColor3 = isOn and Theme.BG or Theme.TextDim
        }):Play()
        callback(isOn)
        SaveSettings()
    end)
    return btn
end

local function CreateSlider(parent, text, min, max, default, callback)
    local frame = Instance.new("Frame")
    frame.Parent = parent
    frame.Size = UDim2.new(1, -2, 0, 34)
    frame.BackgroundColor3 = Theme.BG2
    frame.BackgroundTransparency = 0.15
    frame.BorderSizePixel = 0
    Corner(frame, 0)
    Stroke(frame, Theme.Line, 1, 0.6)

    local label = Instance.new("TextLabel")
    label.Parent = frame
    label.Size = UDim2.new(1, -60, 0, 12)
    label.Position = UDim2.new(0, 8, 0, 3)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 10
    label.TextXAlignment = Enum.TextXAlignment.Left

    local valueLbl = Instance.new("TextLabel")
    valueLbl.Parent = frame
    valueLbl.Size = UDim2.new(0, 46, 0, 12)
    valueLbl.Position = UDim2.new(1, -54, 0, 3)
    valueLbl.BackgroundTransparency = 1
    valueLbl.Text = tostring(default)
    valueLbl.TextColor3 = Theme.Accent
    valueLbl.Font = Enum.Font.GothamBold
    valueLbl.TextSize = 10
    valueLbl.TextXAlignment = Enum.TextXAlignment.Right

    local bar = Instance.new("Frame", frame)
    bar.Size = UDim2.new(1, -16, 0, 4)
    bar.Position = UDim2.new(0, 8, 0, 22)
    bar.BackgroundColor3 = Theme.BG3
    bar.BorderSizePixel = 0
    Corner(bar, 0)

    local fill = Instance.new("Frame", bar)
    fill.Size = UDim2.new((default - min) / (max - min), 0, 1, 0)
    fill.BackgroundColor3 = Theme.Accent
    fill.BorderSizePixel = 0
    Corner(fill, 0)

    local knob = Instance.new("Frame", bar)
    knob.Size = UDim2.new(0, 6, 0, 8)
    knob.Position = UDim2.new((default - min) / (max - min), -3, 0.5, -4)
    knob.BackgroundColor3 = Theme.Accent
    knob.BorderSizePixel = 0
    Corner(knob, 0)

    local isDragging = false
    local function update(input)
        local pos = math.clamp((input.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
        fill.Size = UDim2.new(pos, 0, 1, 0)
        knob.Position = UDim2.new(pos, -3, 0.5, -4)
        local val = math.floor(min + (max - min) * pos)
        valueLbl.Text = tostring(val)
        callback(val)
    end
    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            isDragging = true; update(input)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if isDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            update(input)
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            if isDragging then isDragging = false; SaveSettings() end
        end
    end)
    return {setValue = function(v) valueLbl.Text = tostring(v) end}
end

local function CreateCycleButton(parent, text, options, currentIdx, callback)
    local btn = Instance.new("TextButton")
    btn.Parent = parent
    btn.Size = UDim2.new(1, -2, 0, 24)
    btn.BackgroundColor3 = Theme.BG2
    btn.BackgroundTransparency = 0.15
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.BorderSizePixel = 0
    Corner(btn, 0)
    Stroke(btn, Theme.Line, 1, 0.6)

    local label = Instance.new("TextLabel")
    label.Parent = btn
    label.Size = UDim2.new(1, -85, 1, 0)
    label.Position = UDim2.new(0, 8, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 10
    label.TextXAlignment = Enum.TextXAlignment.Left

    local valLabel = Instance.new("TextLabel")
    valLabel.Parent = btn
    valLabel.Size = UDim2.new(0, 68, 0, 16)
    valLabel.Position = UDim2.new(1, -74, 0.5, -8)
    valLabel.BackgroundColor3 = Theme.BG3
    valLabel.BackgroundTransparency = 0.3
    valLabel.Text = string.upper(options[currentIdx])
    valLabel.TextColor3 = Theme.Accent
    valLabel.Font = Enum.Font.GothamBold
    valLabel.TextSize = 9
    valLabel.BorderSizePixel = 0
    Corner(valLabel, 0)

    local idx = currentIdx
    btn.MouseButton1Click:Connect(function()
        idx = (idx % #options) + 1
        valLabel.Text = string.upper(options[idx])
        callback(options[idx])
        SaveSettings()
    end)
end

local function CreateActionButton(parent, text, color, callback)
    local btn = Instance.new("TextButton")
    btn.Parent = parent
    btn.Size = UDim2.new(1, -2, 0, 24)
    btn.BackgroundColor3 = color or Theme.BG2
    btn.BackgroundTransparency = 0.15
    btn.Text = text
    btn.TextColor3 = Theme.Text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 9
    btn.AutoButtonColor = false
    btn.BorderSizePixel = 0
    Corner(btn, 0)
    Stroke(btn, Theme.Line, 1, 0.6)
    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundTransparency=0}):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundTransparency=0.15}):Play()
    end)
    btn.MouseButton1Click:Connect(callback)
    return btn
end

local function CreateTextBox(parent, text, default, callback, placeholder)
    local frame = Instance.new("Frame")
    frame.Parent = parent
    frame.Size = UDim2.new(1, -2, 0, 26)
    frame.BackgroundColor3 = Theme.BG2
    frame.BackgroundTransparency = 0.15
    frame.BorderSizePixel = 0
    Corner(frame, 0)
    Stroke(frame, Theme.Line, 1, 0.6)

    local label = Instance.new("TextLabel")
    label.Parent = frame
    label.Size = UDim2.new(0.5, -10, 1, 0)
    label.Position = UDim2.new(0, 8, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 10
    label.TextXAlignment = Enum.TextXAlignment.Left

    local box = Instance.new("TextBox")
    box.Parent = frame
    box.Size = UDim2.new(0.5, -10, 1, -8)
    box.Position = UDim2.new(0.5, 2, 0, 4)
    box.BackgroundColor3 = Theme.BG3
    box.BackgroundTransparency = 0.3
    box.Text = tostring(default)
    box.PlaceholderText = placeholder or "..."
    box.TextColor3 = Theme.Text
    box.PlaceholderColor3 = Theme.TextDim
    box.Font = Enum.Font.GothamBold
    box.TextSize = 10
    box.BorderSizePixel = 0
    box.ClearTextOnFocus = false
    Corner(box, 0)
    Stroke(box, Theme.Line, 1, 0.5)

    box.FocusLost:Connect(function()
        local n = tonumber(box.Text)
        if n then
            callback(n)
            SaveSettings()
        else
            box.Text = tostring(default)
        end
    end)
    return {
        set = function(v) box.Text = tostring(v) end,
        get = function() return tonumber(box.Text) end
    }
end

local function CreateColorPicker(parent, text, colorKey, callback)
    local frame = Instance.new("Frame")
    frame.Parent = parent
    frame.Size = UDim2.new(1, -2, 0, 64)
    frame.BackgroundColor3 = Theme.BG2
    frame.BackgroundTransparency = 0.15
    frame.BorderSizePixel = 0
    Corner(frame, 0)
    Stroke(frame, Theme.Line, 1, 0.6)

    local label = Instance.new("TextLabel")
    label.Parent = frame
    label.Size = UDim2.new(1, -46, 0, 14)
    label.Position = UDim2.new(0, 8, 0, 3)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 10
    label.TextXAlignment = Enum.TextXAlignment.Left

    local preview = Instance.new("Frame")
    preview.Parent = frame
    preview.Size = UDim2.new(0, 32, 0, 12)
    preview.Position = UDim2.new(1, -40, 0, 3)
    preview.BackgroundColor3 = Settings.Colors[colorKey]
    preview.BorderSizePixel = 0
    Corner(preview, 0)
    Stroke(preview, Theme.Line, 1, 0.4)

    local sliders = {}
    local function updateColor()
        local c = Color3.fromRGB(sliders.R.value, sliders.G.value, sliders.B.value)
        preview.BackgroundColor3 = c
        Settings.Colors[colorKey] = c
        if callback then callback(c) end
        SaveSettings()
    end

    local function createChannel(chName, yPos, initVal, col)
        local row = Instance.new("Frame")
        row.Parent = frame
        row.Size = UDim2.new(1, -16, 0, 11)
        row.Position = UDim2.new(0, 8, 0, yPos)
        row.BackgroundTransparency = 1
        local chLabel = Instance.new("TextLabel", row)
        chLabel.Size = UDim2.new(0, 10, 1, 0)
        chLabel.BackgroundTransparency = 1
        chLabel.Text = chName
        chLabel.TextColor3 = col
        chLabel.Font = Enum.Font.GothamBold
        chLabel.TextSize = 8
        chLabel.TextXAlignment = Enum.TextXAlignment.Left
        local chVal = Instance.new("TextLabel", row)
        chVal.Size = UDim2.new(0, 22, 1, 0)
        chVal.Position = UDim2.new(1, -22, 0, 0)
        chVal.BackgroundTransparency = 1
        chVal.Text = tostring(initVal)
        chVal.TextColor3 = Theme.TextDim
        chVal.Font = Enum.Font.Gotham
        chVal.TextSize = 8
        chVal.TextXAlignment = Enum.TextXAlignment.Right
        local bar = Instance.new("Frame", row)
        bar.Size = UDim2.new(1, -38, 0, 3)
        bar.Position = UDim2.new(0, 12, 0.5, -1)
        bar.BackgroundColor3 = Theme.BG3
        bar.BorderSizePixel = 0
        Corner(bar, 0)
        local fill = Instance.new("Frame", bar)
        fill.Size = UDim2.new(initVal / 255, 0, 1, 0)
        fill.BackgroundColor3 = col
        fill.BorderSizePixel = 0
        local knob = Instance.new("Frame", bar)
        knob.Size = UDim2.new(0, 6, 0, 6)
        knob.Position = UDim2.new(initVal / 255, -3, 0.5, -3)
        knob.BackgroundColor3 = Color3.fromRGB(255,255,255)
        knob.BorderSizePixel = 0
        local draggin = false
        local function upd(input)
            local pos = math.clamp((input.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
            fill.Size = UDim2.new(pos, 0, 1, 0)
            knob.Position = UDim2.new(pos, -3, 0.5, -3)
            local v = math.floor(pos * 255)
            chVal.Text = tostring(v)
            sliders[chName].value = v
            updateColor()
        end
        bar.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggin = true; upd(input)
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if draggin and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then upd(input) end
        end)
        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then draggin = false end
        end)
        sliders[chName] = {value = initVal}
    end
    local c = Settings.Colors[colorKey]
    createChannel("R", 20, math.floor(c.R * 255), Color3.fromRGB(255,80,80))
    createChannel("G", 34, math.floor(c.G * 255), Color3.fromRGB(80,255,80))
    createChannel("B", 48, math.floor(c.B * 255), Color3.fromRGB(80,80,255))
    return frame
end

-- ═══ RAYCAST ═══
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude

local function IsVisible(targetPart)
    if not targetPart then return false end
    local filter = {Camera}
    if LocalPlayer.Character then table.insert(filter, LocalPlayer.Character) end
    raycastParams.FilterDescendantsInstances = filter
    local origin = Camera.CFrame.Position
    local result = workspace:Raycast(origin, targetPart.Position - origin, raycastParams)
    if result then
        if result.Instance:IsDescendantOf(targetPart.Parent) then return true end
        local hum = targetPart.Parent:FindFirstChild("Humanoid")
        if hum and hum.SeatPart then
            local vehicle = hum.SeatPart:FindFirstAncestorOfClass("Model")
            if vehicle and result.Instance:IsDescendantOf(vehicle) then return true end
        end
        return false
    end
    return true
end

-- ═══ ESP ═══
local Drawings = {}
local function CreateDrawing(class, props)
    local d = Drawing.new(class)
    for k, v in pairs(props) do d[k] = v end
    return d
end
local function AddESP(player)
    if player == LocalPlayer then return end
    Drawings[player] = {
        Box = CreateDrawing("Square", {Thickness=1, Color=Settings.Colors.ESPBox, Filled=false}),
        Name = CreateDrawing("Text", {Size=11, Center=true, Outline=true, Color=Settings.Colors.ESPName}),
        Health = CreateDrawing("Text", {Size=9, Center=false, Outline=true, Color=Settings.Colors.ESPHealth}),
        Tool = CreateDrawing("Text", {Size=9, Center=true, Outline=true, Color=Settings.Colors.ESPTool}),
        Distance = CreateDrawing("Text", {Size=9, Center=true, Outline=true, Color=Settings.Colors.ESPDistance}),
    }
end
local function RemoveESP(player)
    if Drawings[player] then
        for _, d in pairs(Drawings[player]) do pcall(function() d:Remove() end) end
        Drawings[player] = nil
    end
end
local function HideAll(d)
    if not d then return end
    for _, drawing in pairs(d) do drawing.Visible = false end
end
for _, p in ipairs(Players:GetPlayers()) do AddESP(p) end
Players.PlayerAdded:Connect(AddESP)
Players.PlayerRemoving:Connect(RemoveESP)

RunService.RenderStepped:Connect(function()
    local camPos = Camera.CFrame.Position
    local maxDist = Settings.ESP.DistanceMax
    local wallCheck = Settings.ESP.WallCheck
    local teamCheck = Settings.ESP.TeamCheck

    for player, d in pairs(Drawings) do
        if not player.Parent then HideAll(d); continue end
        local char = player.Character
        if not char then HideAll(d); continue end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChildOfClass("Humanoid")
        local head = char:FindFirstChild("Head")
        if not (hrp and hum and head) or hum.Health <= 0 then HideAll(d); continue end

        local dist = (camPos - hrp.Position).Magnitude
        if dist > maxDist then HideAll(d); continue end

        local visible = not wallCheck or IsVisible(hrp)
        if not (Settings.ESP.Enabled and visible) then HideAll(d); continue end

        local vec, onScreen = Camera:WorldToViewportPoint(hrp.Position)
        if not onScreen or vec.Z <= 0 then HideAll(d); continue end

        -- simple stable height (no GetBoundingBox = no hitch)
        local topY = head.Position.Y + 0.6
        local bottomY = hrp.Position.Y - 2.5
        local hip = hum.HipHeight
        if hip and hip > 0 then
            bottomY = hrp.Position.Y - (hip + 1.1)
        end

        local headSp = Camera:WorldToViewportPoint(Vector3.new(hrp.Position.X, topY, hrp.Position.Z))
        local legSp  = Camera:WorldToViewportPoint(Vector3.new(hrp.Position.X, bottomY, hrp.Position.Z))
        if legSp.Z <= 0 or headSp.Z <= 0 then HideAll(d); continue end

        local height = math.abs(legSp.Y - headSp.Y)
        local minH = math.clamp(1200 / math.max(dist, 1), 5, 24)
        if height < minH then height = minH end
        local width = math.max(height * 0.52, 3)
        local topScreenY = math.min(headSp.Y, legSp.Y)

        local isTeam = teamCheck and IsTeammate(player)
        local ignored = ShouldIgnore(player)
        local isAdmin = IsAdminOf(player)
        local boxColor = Settings.Colors.ESPBox
        if isAdmin then boxColor = Settings.Colors.ESPAdmin
        elseif isTeam then boxColor = Settings.Colors.ESPTeammate
        elseif ignored then boxColor = Settings.Colors.ESPWhitelisted end

        d.Box.Color = boxColor
        d.Box.Size = Vector2.new(width, height)
        d.Box.Position = Vector2.new(vec.X - width/2, topScreenY)
        d.Box.Visible = Settings.ESP.Boxes

        local tags = {}
        if ManualWhitelist[player.UserId] then table.insert(tags, "W") end
        if Settings.SilentAim.IgnoreFriends and FriendCache[player.UserId] then table.insert(tags, "F") end
        if isTeam then table.insert(tags, "T") end
        if isAdmin then table.insert(tags, "ADMIN") end
        local tagStr = #tags > 0 and (" [" .. table.concat(tags, ",") .. "]") or ""

        d.Name.Position = Vector2.new(vec.X, topScreenY - 13)
        d.Name.Text = player.Name .. tagStr
        d.Name.Color = isAdmin and Settings.Colors.ESPAdmin or (isTeam and Settings.Colors.ESPTeammate or (ignored and Settings.Colors.ESPWhitelisted or Settings.Colors.ESPName))
        d.Name.Visible = Settings.ESP.Names

        d.Health.Position = Vector2.new(vec.X + width/2 + 3, topScreenY + height/2 - 5)
        d.Health.Text = "HP: " .. math.floor(hum.Health)
        d.Health.Color = Settings.Colors.ESPHealth
        d.Health.Visible = Settings.ESP.Health

        d.Distance.Position = Vector2.new(vec.X, topScreenY - 1)
        d.Distance.Text = "[" .. math.floor(dist) .. "m]"
        d.Distance.Color = Settings.Colors.ESPDistance
        d.Distance.Visible = Settings.ESP.ShowDistance

        local tool = char:FindFirstChildOfClass("Tool")
        if tool then
            d.Tool.Position = Vector2.new(vec.X, topScreenY + height + 3)
            d.Tool.Text = "[" .. tool.Name .. "]"
            d.Tool.Color = Settings.Colors.ESPTool
            d.Tool.Visible = Settings.ESP.Tool
        else
            d.Tool.Visible = false
        end
    end
end)

-- ═══ AIMBOT ═══
local FOVCircle = CreateDrawing("Circle", {Thickness=1, Color=Settings.Colors.AimFOV, Filled=false})

local function GetFOVCenter()
    return Vector2.new((Camera.ViewportSize.X / 2) + Settings.Aim.FOVX, (Camera.ViewportSize.Y / 2) + Settings.Aim.FOVY)
end

local function GetClosestPlayer()
    local closest, shortestDist = nil, Settings.Aim.FOV
    local center = GetFOVCenter()
    for _, player in pairs(Players:GetPlayers()) do
        if not ShouldIgnore(player) and player.Character then
            local hum = player.Character:FindFirstChild("Humanoid")
            if hum and hum.Health > 0 then
                local targetPart = GetTargetPart(player.Character, Settings.Aim.TargetPart)
                if targetPart then
                    local sp, onScreen = Camera:WorldToViewportPoint(targetPart.Position)
                    if onScreen and sp.Z > 0 then
                        local distToCenter = (center - Vector2.new(sp.X, sp.Y)).Magnitude
                        if distToCenter < shortestDist then
                            if Settings.Aim.WallCheck and not IsVisible(targetPart) then continue end
                            closest = targetPart
                            shortestDist = distToCenter
                        end
                    end
                end
            end
        end
    end
    return closest
end

RunService.RenderStepped:Connect(function()
    FOVCircle.Position = GetFOVCenter()
    FOVCircle.Radius = Settings.Aim.FOV
    FOVCircle.Color = Settings.Colors.AimFOV
    FOVCircle.Visible = Settings.Aim.Enabled
    if Settings.Aim.Enabled then
        local target = GetClosestPlayer()
        if target then
            local currentCFrame = Camera.CFrame
            local targetPos = target.Position
            if Settings.Aim.Prediction then
                local distance = (target.Position - currentCFrame.Position).Magnitude
                local leadTime = math.min(distance / math.max(Settings.Aim.BulletSpeed, 1), 0.5)
                targetPos = targetPos + target.AssemblyLinearVelocity * leadTime
            end
            Camera.CFrame = currentCFrame:Lerp(CFrame.new(currentCFrame.Position, targetPos), Settings.Aim.Smoothness)
        end
    end
end)

-- ═══ SILENT AIM (النسخة القديمة) ═══
local SilentFOVCircle = CreateDrawing("Circle", {Thickness=1, Color=Settings.Colors.SilentFOV, Filled=false, Transparency=0.3})
local SilentDot = CreateDrawing("Circle", {Thickness=0, Radius=3, Color=Settings.Colors.SilentDot, Filled=true, Visible=false})

local silentRayParams = RaycastParams.new()
silentRayParams.FilterType = Enum.RaycastFilterType.Exclude
silentRayParams.IgnoreWater = true

local function SilentIsVisible(part, char)
    if not Settings.SilentAim.WallCheck then return true end
    local lc = LocalPlayer.Character
    silentRayParams.FilterDescendantsInstances = lc and {lc} or {}
    local origin = Camera.CFrame.Position
    local result = workspace:Raycast(origin, part.Position - origin, silentRayParams)
    return result == nil or result.Instance:IsDescendantOf(char)
end

local SilentCurrent = nil

local function GetSilentTarget()
    local vs = Camera.ViewportSize
    local center = Vector2.new(vs.X * 0.5, vs.Y * 0.5)
    local best, bestDist = nil, Settings.SilentAim.FOV
    for _, plr in ipairs(Players:GetPlayers()) do
        if not ShouldIgnore(plr) then
            local char = plr.Character
            local hum = char and char:FindFirstChildWhichIsA("Humanoid")
            local targetPart = char and GetTargetPart(char, Settings.SilentAim.TargetPart)
            if hum and targetPart and hum.Health > 0 then
                local sp, on = Camera:WorldToViewportPoint(targetPart.Position)
                if on and sp.Z > 0 then
                    local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                    if d < bestDist and SilentIsVisible(targetPart, char) then
                        best, bestDist = targetPart, d
                    end
                end
            end
        end
    end
    return best
end

local function SilentAimPoint(part, origin, speed)
    local pos = part.Position
    if Settings.SilentAim.Prediction and speed and speed > 0 and speed < 5000 then
        pos = pos + part.AssemblyLinearVelocity * ((pos - origin).Magnitude / speed)
    end
    return pos
end

RunService.RenderStepped:Connect(function()
    Camera = workspace.CurrentCamera
    local vs = Camera.ViewportSize
    local center = Vector2.new(vs.X * 0.5, vs.Y * 0.5)
    SilentFOVCircle.Position = center
    SilentFOVCircle.Radius = Settings.SilentAim.FOV
    SilentFOVCircle.Color = Settings.Colors.SilentFOV
    SilentFOVCircle.Visible = Settings.SilentAim.Enabled

    if Settings.SilentAim.Enabled then
        SilentCurrent = GetSilentTarget()
        if SilentCurrent then
            local sp = Camera:WorldToViewportPoint(SilentCurrent.Position)
            SilentDot.Position = Vector2.new(sp.X, sp.Y)
            SilentDot.Color = Settings.Colors.SilentDot
            SilentDot.Visible = true
        else
            SilentDot.Visible = false
        end
    else
        SilentCurrent = nil
        SilentDot.Visible = false
    end
end)

pcall(function()
    local SimpleCast = require(RS:WaitForChild("SimpleCast", 5))
    if SimpleCast and type(SimpleCast.Fire) == "function" then
        local original = SimpleCast.Fire
        SimpleCast.Fire = function(self, origin, direction, speed, options)
            local t = SilentCurrent
            if t and t.Parent then
                direction = (SilentAimPoint(t, origin, speed) - origin).Unit
            end
            return original(self, origin, direction, speed, options)
        end
    end
end)

-- ═══ BAG ESP ═══
local BagObjects, BagDrawings = {}, {}
local function IsBag(obj)
    if not obj or not obj.Parent then return false end
    return obj:FindFirstChild("LootProxy", true) ~= nil
end
local function FindBags()
    local lootables = workspace:FindFirstChild("Lootables")
    if not lootables then return {} end
    local bags = {}
    for _, child in ipairs(lootables:GetChildren()) do
        if IsBag(child) then table.insert(bags, child) end
    end
    return bags
end
local function GetBagPart(bag)
    if not bag then return nil end
    local proxy = bag:FindFirstChild("LootProxy", true)
    if proxy then
        if proxy:IsA("BasePart") then return proxy end
        local p = proxy:FindFirstChildWhichIsA("BasePart", true)
        if p then return p end
    end
    if bag:IsA("BasePart") then return bag end
    if bag:IsA("Model") then return bag.PrimaryPart or bag:FindFirstChildWhichIsA("BasePart", true) end
    return bag:FindFirstChildWhichIsA("BasePart", true)
end
local function GetBagItems(bag)
    if not bag then return {} end
    local folder = bag:FindFirstChild("Items") or bag:FindFirstChild("Items", true)
    if not folder then return {} end
    local list = {}
    for _, item in ipairs(folder:GetChildren()) do table.insert(list, item.Name) end
    return list
end
local function FormatItemsShort(items, maxShow)
    maxShow = maxShow or 3
    if #items == 0 then return "(empty)" end
    if #items <= maxShow then return table.concat(items, ", ") end
    local shown = {}
    for i = 1, maxShow do table.insert(shown, items[i]) end
    return table.concat(shown, ", ") .. " +" .. (#items - maxShow)
end
local function RefreshBagList()
    local validSet, newObjects = {}, {}
    for _, bag in ipairs(FindBags()) do
        local part = GetBagPart(bag)
        if part then
            table.insert(newObjects, {Bag=bag, Part=part})
            validSet[bag] = true
        end
    end
    BagObjects = newObjects
    for _, entry in ipairs(BagObjects) do
        if not BagDrawings[entry.Bag] then
            local ok, dr = pcall(function()
                local t = Drawing.new("Text")
                t.Size = 11; t.Center = true; t.Outline = true
                t.Color = Settings.Colors.Loot; t.Visible = false
                return t
            end)
            if ok and dr then BagDrawings[entry.Bag] = dr end
        end
    end
    local toRemove = {}
    for bag in pairs(BagDrawings) do
        if not validSet[bag] then table.insert(toRemove, bag) end
    end
    for _, bag in ipairs(toRemove) do
        if BagDrawings[bag] then pcall(function() BagDrawings[bag]:Remove() end) end
        BagDrawings[bag] = nil
    end
    if _G.LH_BagListRefresh then pcall(_G.LH_BagListRefresh) end
end
RunService.RenderStepped:Connect(function()
    if not Settings.Loot.BagESP then
        for _, dr in pairs(BagDrawings) do dr.Visible = false end
        return
    end
    for bag, dr in pairs(BagDrawings) do
        if not bag or not bag.Parent then dr.Visible = false; continue end
        local items = GetBagItems(bag)
        local isEmpty = #items == 0
        if Settings.Loot.HideEmpty and isEmpty then dr.Visible = false; continue end
        local part = GetBagPart(bag)
        if not part then dr.Visible = false; continue end
        local dist = (Camera.CFrame.Position - part.Position).Magnitude
        if dist > Settings.Loot.Distance then dr.Visible = false; continue end
        local sp, on = Camera:WorldToViewportPoint(part.Position)
        if not on or sp.Z <= 0 then dr.Visible = false; continue end
        local idx = "?"
        for i, entry in ipairs(BagObjects) do
            if entry.Bag == bag then idx = tostring(i); break end
        end
        local text = "#" .. idx .. " " .. bag.Name .. " [" .. math.floor(dist) .. "m]"
        if Settings.Loot.ShowContents then text = text .. "\n" .. FormatItemsShort(items, 3) end
        dr.Text = text
        dr.Color = isEmpty and Settings.Colors.LootEmpty or Settings.Colors.Loot
        dr.Position = Vector2.new(sp.X, sp.Y)
        dr.Visible = true
    end
end)
local function SetBagFastLoot(bag)
    if not bag then return false end
    local proxy = bag:FindFirstChild("LootProxy", true)
    if not proxy then return false end
    local val = Settings.Loot.HoldDuration
    local applied = false
    local prompt = proxy:FindFirstChildWhichIsA("ProximityPrompt", true) or bag:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt then
        if prompt.HoldDuration ~= val then pcall(function() prompt.HoldDuration = val end) end
        applied = true
    end
    return applied
end
RunService.Heartbeat:Connect(function()
    if not Settings.Loot.FastLoot then return end
    for _, bag in ipairs(FindBags()) do pcall(SetBagFastLoot, bag) end
end)
task.spawn(function()
    task.wait(1)
    while true do
        if Settings.Loot.AutoRefresh or Settings.Loot.BagESP then pcall(RefreshBagList) end
        task.wait(2)
    end
end)

-- ═══ WEAPONS ═══
local function HasStats(o)
    local st = o:FindFirstChild("Stats")
    return st ~= nil and st:IsA("Folder")
end
local function GetTools()
    local out, seen = {}, {}
    local function scan(container)
        if not container then return end
        for _, t in ipairs(container:GetChildren()) do
            if not seen[t] and HasStats(t) then
                seen[t] = true; table.insert(out, t)
            end
        end
    end
    local bp = LocalPlayer:FindFirstChild("Backpack")
    scan(bp); scan(LocalPlayer.Character)
    if bp then
        for _, c in ipairs(bp:GetChildren()) do
            if c:IsA("Model") then scan(c) end
        end
    end
    return out
end
local function GetStat(tool, name)
    local st = tool and tool:FindFirstChild("Stats")
    return st and st:FindFirstChild(name)
end
local OriginalStats = {}
local function Snapshot(tool)
    if OriginalStats[tool.Name] then return end
    local snap = {}
    local st = tool:FindFirstChild("Stats")
    if st then
        for _, v in ipairs(st:GetChildren()) do
            snap[v.Name] = {class=v.ClassName, value=v.Value}
        end
    end
    OriginalStats[tool.Name] = snap
end
local function ApplyWeaponSettings(tool)
    if not tool then return end
    Snapshot(tool)
    local S = Settings.Extra
    if S.FireRateEnabled then
        local fr = GetStat(tool, "FireRate")
        if fr and fr:IsA("NumberValue") then fr.Value = math.max(0.01, S.FireRate) end
    end
    if S.ForceGunType and S.GunTypeValue then
        local gt = GetStat(tool, "GunType")
        if gt and gt:IsA("StringValue") then gt.Value = S.GunTypeValue end
    end
    if S.ReloadEnabled then
        local rt = GetStat(tool, "ReloadTime")
        if rt and rt:IsA("NumberValue") then rt.Value = math.max(0.05, S.ReloadTime) end
    end
    if S.DamageEnabled then
        local d = GetStat(tool, "Damage")
        if d and (d:IsA("NumberValue") or d:IsA("IntValue")) then d.Value = math.floor(S.DamageValue) end
    end
end
task.spawn(function()
    while task.wait(0.5) do
        if Settings.Extra.FireRateEnabled or Settings.Extra.ReloadEnabled
           or Settings.Extra.ForceGunType or Settings.Extra.DamageEnabled then
            for _, tool in ipairs(GetTools()) do pcall(ApplyWeaponSettings, tool) end
        end
    end
end)
local function EquipFromBackpack()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildWhichIsA("Humanoid")
    if not hum then return false, "No Humanoid" end
    if char:FindFirstChildWhichIsA("Tool") then return false, "Already holding" end
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if not bp then return false, "No backpack" end
    local tool = bp:FindFirstChildWhichIsA("Tool")
    if not tool then return false, "No tool in backpack" end
    hum:EquipTool(tool)
    return true, tool.Name
end
local function InstantReload()
    local char = LocalPlayer.Character
    local tool = char and char:FindFirstChildWhichIsA("Tool")
    if not tool then return false, "No tool" end
    local rem = RS:FindFirstChild("GunRemotes")
    local reload = rem and rem:FindFirstChild("Reload")
    if reload then
        pcall(function() reload:FireServer(tool.Name) end)
        return true, "Reload sent"
    end
    pcall(function() tool:Activate() end)
    return true, "Activated"
end
local function FireOnce()
    local char = LocalPlayer.Character
    local tool = char and char:FindFirstChildWhichIsA("Tool")
    if not tool then return false end
    local rem = RS:FindFirstChild("GunRemotes")
    local fire = rem and rem:FindFirstChild("Fire")
    if not fire then return false end
    pcall(function() fire:FireServer(tool.Name, workspace.CurrentCamera.CFrame.LookVector) end)
    return true
end
task.spawn(function()
    while task.wait(0.05) do
        if Settings.Extra.AutoFireEnabled then
            local char = LocalPlayer.Character
            local tool = char and char:FindFirstChildWhichIsA("Tool")
            if tool then
                local fr = GetStat(tool, "FireRate")
                local rate = fr and fr.Value or 0.1
                if Settings.Extra.FireRateEnabled then rate = math.min(rate, Settings.Extra.FireRate) end
                FireOnce()
                task.wait(math.max(0.01, rate))
            end
        end
    end
end)

-- ═══ GUN DB & SHOP ═══
local GUN_DB = {
    {"Skittles",2,0},{"BlankCard",200,0},{"SkittlesPack",200,0},{"C4",250,0},
    {"ActiveCard",400,0},{"SkittlesMulti",500,0},{"Revolver",800,0},{"BankLog",1000,0},
    {"Beretta",1500,5},{"BulletProofVest",1500,0},{"P80",1500,0},{"Glock19X",1750,10},
    {"Glock",2000,5},{"Glock43",2000,0},{"GTO1911",2500,0},{"BerettaEXT",3000,10},
    {"M1911",3500,10},{"UMP",3500,10},{"UZI",3500,10},{"DoubleBarrel",4000,15},
    {"GlockS",4000,35},{"HellcatEXT",4000,20},{"PumpShotgun",4000,10},{"Roni",4000,10},
    {"ARP",5000,15},{"ARP-9",5000,0},{"INFSkittlesMulti",5000,0},{"ARPBinary",6000,0},
    {"AR-15",6500,20},{".50Caliber",7500,0},{"GhostARP",7500,0},{"FNEXT",8000,25},
    {"FullyARP",8000,0},{"Glock20Auto",8000,0},{"LootVector",8000,0},{"MP5",8000,25},
    {"TactDraco",8000,0},{"Vector",8000,0},{"Draco",8500,0},{"P320",8500,28},
    {"AK74U",9000,25},{"223Rifle",9500,0},{"AK762",9500,0},{"FAL",10000,25},
    {".300BLKRifle",11500,0},{"ASVAL",12000,0},{"Deagle",12000,0},{"SupremeGlock",12000,25},
    {"NRC-AR",12500,30},{"ARPAuto",15000,25},{"GlockAuto",15000,25},{"GoldButton",15000,0},
    {"Wesson",15000,25},{"DracoD",17500,25},{"HBDrum",17500,100},{"AR-DRUM",20000,35},
    {"ASVALD",20000,0},{"GoldDeagle",20000,0},{"GoldDraco",20000,100},{"HWGlockAuto",20000,100},
    {"Killtec",20000,100},{"SUBZEROAK",20000,25},{"SUBZEROGLOCK",20000,5},{"WhiteAR9",20000,100},
    {"XMASM249",20000,35},{"Magnum",25000,100},{"R700",25000,25},{"AR15B",30000,0},
    {"BabyARP",30000,0},{"RPG",250000,100},
}
local function GetGunDealer()
    local ui = RS:FindFirstChild("UI")
    return ui and ui:FindFirstChild("GunDealer")
end
local function OpenGunView(name)
    local gs = workspace:FindFirstChild("GunstoreStuff")
    if not gs then return false, "GunstoreStuff missing" end
    local model = gs:FindFirstChild(name)
    if not model then return false, "Not shown in world" end
    local oh = model:FindFirstChild("OriginHandle")
    if not oh then return false, "No OriginHandle" end
    for _, d in ipairs(oh:GetChildren()) do
        if d:IsA("ProximityPrompt") then
            pcall(function() d.MaxActivationDistance = 0; d.HoldDuration = 0 end)
            pcall(fireproximityprompt, d)
            task.delay(0.4, function() pcall(function() d.MaxActivationDistance = 10 end) end)
            for _ = 1, 12 do
                if LocalPlayer.PlayerGui:FindFirstChild("ViewWeapon") then return true end
                task.wait(0.1)
            end
            return false, "ViewWeapon not created"
        end
    end
    return false, "No prompt"
end
local function PressViewBuy()
    local vw = LocalPlayer.PlayerGui and LocalPlayer.PlayerGui:FindFirstChild("ViewWeapon")
    if not vw then return false, "No ViewWeapon" end
    local buy = vw:FindFirstChild("Buy")
    if not buy then return false, "No Buy button" end
    local conns
    for _ = 1, 25 do
        local okC, c = pcall(getconnections, buy.Activated)
        if okC and c and #c > 0 then conns = c; break end
        task.wait(0.12)
    end
    if conns then
        for _, c in ipairs(conns) do pcall(function() c.Function() end) end
        return true
    end
    return false, "No handlers"
end
local function LH_GunBuy(name)
    local info
    for _, g in ipairs(GUN_DB) do if g[1] == name then info = g; break end end
    if not info then return false, "Unknown gun" end
    local vs = LocalPlayer:FindFirstChild("Valuestats")
    local wallet = vs and vs:FindFirstChild("Wallet")
    local lvl = vs and vs:FindFirstChild("Level")
    if wallet and wallet.Value < info[2] then
        return false, ("Not enough money (have £%d, need £%d)"):format(wallet.Value, info[2])
    end
    if lvl and lvl.Value < info[3] then
        return false, ("Level %d < %d"):format(lvl.Value, info[3])
    end
    local opened, how = OpenGunView(name)
    if not opened then
        local gd = GetGunDealer()
        if gd then pcall(function() gd:FireServer("Purchase", name) end) end
        task.wait(1.2)
        local bp = LocalPlayer:FindFirstChild("Backpack")
        if bp and bp:FindFirstChild(name) then return true, name .. " ✓" end
        return false, name .. " — " .. tostring(how)
    end
    local ok, err = PressViewBuy()
    task.wait(2)
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if bp and bp:FindFirstChild(name) then return true, name .. " ✓ bought" end
    return false, name .. " — " .. tostring(err)
end

-- ═══ VEHICLE BOOST ═══
local VehicleBoost = {active=false, tuner=nil, origHP=nil, origTorque=nil, veh=nil}
local function GetRiddenVehicle()
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildWhichIsA("Humanoid")
    local seat = hum and hum.SeatPart
    if not seat or not seat:IsA("VehicleSeat") then return nil end
    return seat:FindFirstAncestorOfClass("Model")
end
local function StopBoost()
    if VehicleBoost.tuner then
        pcall(function()
            if VehicleBoost.origHP then VehicleBoost.tuner.E_Horsepower = VehicleBoost.origHP end
            if VehicleBoost.origTorque then VehicleBoost.tuner.E_Torque = VehicleBoost.origTorque end
        end)
    end
    VehicleBoost.active = false
    VehicleBoost.tuner = nil
    VehicleBoost.veh = nil
end
local function StartBoost()
    local veh = GetRiddenVehicle()
    if not veh then return false, "Not in vehicle" end
    local tunerScript = veh:FindFirstChild("Tuner")
    if not tunerScript then return false, "No Tuner" end
    local ok, t = pcall(require, tunerScript)
    if not ok or type(t) ~= "table" then return false, "Tuner load failed" end
    if VehicleBoost.veh ~= veh then
        VehicleBoost.origHP = t.E_Horsepower
        VehicleBoost.origTorque = t.E_Torque
        VehicleBoost.veh = veh
    end
    VehicleBoost.tuner = t
    local mult = math.clamp((Settings.Extra.VehicleSpeed or 120) / 100, 1.2, 3)
    t.E_Horsepower = math.floor((VehicleBoost.origHP or 500) * mult)
    t.E_Torque = math.floor((VehicleBoost.origTorque or 286) * mult)
    VehicleBoost.active = true
    return true, ("%s ×%.1f"):format(veh.Name, mult)
end
task.spawn(function()
    while task.wait(1) do
        if Settings.Extra.VehicleBoost2 then
            local veh = GetRiddenVehicle()
            if veh then
                if not VehicleBoost.active or VehicleBoost.veh ~= veh then pcall(StartBoost) end
            elseif VehicleBoost.active then StopBoost() end
        elseif VehicleBoost.active then StopBoost() end
    end
end)

-- ═══ VEHICLE MOUNT ═══
local function AllVehicleSeats()
    local out = {}
    local cars = workspace:FindFirstChild("Cars")
    if cars then
        for _, c in ipairs(cars:GetChildren()) do
            local s = c:FindFirstChildWhichIsA("VehicleSeat", true)
            if s then table.insert(out, s) end
        end
    end
    return out
end
local function NearestSeat()
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local best, bestD = nil, math.huge
    for _, s in ipairs(AllVehicleSeats()) do
        local d = (s.Position - hrp.Position).Magnitude
        if d < bestD then best, bestD = s, d end
    end
    return best, bestD
end
local function FindVehicleSeatFrom(part)
    local node = part
    for _ = 1, 8 do
        if not node then break end
        if node:IsA("VehicleSeat") then return node end
        local model = node:FindFirstAncestorOfClass("Model")
        if model then
            for _, d in ipairs(model:GetDescendants()) do
                if d:IsA("VehicleSeat") then return d end
            end
        end
        node = node.Parent
        if node == workspace then break end
    end
    return nil
end
local function MountSeat(seat)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildWhichIsA("Humanoid")
    if not (hrp and hum) then return false end
    pcall(function()
        hrp.CFrame = seat.CFrame * CFrame.new(0, 2.5, 0)
        task.wait(0.25)
        seat:Sit(hum)
    end)
    task.wait(0.5)
    return hum.SeatPart ~= nil
end
local function MountNearest()
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildWhichIsA("Humanoid")
    if not hum then return false, "No Humanoid" end
    if hum.SeatPart then return false, "Already seated" end
    local seat = NearestSeat()
    if not seat then return false, "No vehicle" end
    MountSeat(seat)
    return true, "Mounted"
end

-- Mount Tool (Toggle + Auto re-give)
local MOUNT_TOOL_NAME = "LH Mount"
local mountToolEnabled = false

local function GiveMountTool()
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if bp then
        local ex = bp:FindFirstChild(MOUNT_TOOL_NAME)
        if ex then ex:Destroy() end
    end
    local char = LocalPlayer.Character
    if char then
        local ex = char:FindFirstChild(MOUNT_TOOL_NAME)
        if ex then ex:Destroy() end
    end
    if not bp then return nil end

    local tool = Instance.new("Tool")
    tool.Name = MOUNT_TOOL_NAME
    tool.RequiresHandle = false
    tool.CanBeDropped = false
    tool.ToolTip = "Click any vehicle to mount"
    tool.Parent = bp
    tool.Activated:Connect(function()
        local mouse = LocalPlayer:GetMouse()
        if mouse and mouse.Target then
            local seat = FindVehicleSeatFrom(mouse.Target)
            if seat then MountSeat(seat); return end
        end
        MountNearest()
    end)
    return tool
end

local function SetMountTool(on)
    mountToolEnabled = on
    Settings.Extra.MountTool = on
    if on then
        GiveMountTool()
    else
        local bp = LocalPlayer:FindFirstChild("Backpack")
        if bp then
            local t = bp:FindFirstChild(MOUNT_TOOL_NAME)
            if t then t:Destroy() end
        end
        local char = LocalPlayer.Character
        if char then
            local t = char:FindFirstChild(MOUNT_TOOL_NAME)
            if t then t:Destroy() end
        end
    end
end

LocalPlayer.CharacterAdded:Connect(function()
    if mountToolEnabled then
        task.wait(1)
        GiveMountTool()
    end
end)

task.spawn(function()
    task.wait(2)
    if Settings.Extra.MountTool then
        mountToolEnabled = true
        GiveMountTool()
    end
end)

-- ═══ INSTANT PROMPTS ═══
local InstantPrompt = {saved = {}}
local function ApplyInstantPrompts()
    local n = 0
    for _, o in ipairs(workspace:GetDescendants()) do
        if o:IsA("ProximityPrompt") and o.HoldDuration > 0 then
            InstantPrompt.saved[o] = o.HoldDuration
            pcall(function() o.HoldDuration = 0 end)
            pcall(function() task.defer(function() if o.Parent then o.HoldDuration = 0 end end) end)
            n = n + 1
        end
    end
    return n
end
local function RestoreHold()
    local n = 0
    for o, h in pairs(InstantPrompt.saved) do
        if o and o.Parent then
            pcall(function() o.HoldDuration = h end)
            n = n + 1
        end
    end
    InstantPrompt.saved = {}
    return n
end
task.spawn(function()
    while task.wait(2) do
        if Settings.Extra.InstantPrompts then pcall(ApplyInstantPrompts) end
    end
end)

-- ═══ INVISIBLE ═══
local Invis = {active=false, orig={}, char=nil}
local function HideNameTag(hide)
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    if hide then
        pcall(function()
            hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
            hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
        end)
    else
        pcall(function()
            hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
            hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.DisplayWhenDamaged
        end)
    end
end
local function HideChar(char)
    if not char then return 0 end
    local n = 0
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BillboardGui") then pcall(function() d.Enabled = false end) end
        if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
            local ok, old = pcall(function() return d.Transparency end)
            if ok then
                if Invis.orig[d] == nil then Invis.orig[d] = old end
                if old < 1 then pcall(function() d.Transparency = 1 end) end
                n = n + 1
            end
        end
    end
    return n
end
local function SetInvisible(on)
    local char = LocalPlayer.Character
    if not char then return false end
    if on then
        if not Invis.active then Invis.orig = {} end
        Invis.char = char
        Invis.active = true
        Settings.Extra.Invisible = true
        HideNameTag(true)
        HideChar(char)
    else
        Invis.active = false
        Settings.Extra.Invisible = false
        HideNameTag(false)
        for obj, old in pairs(Invis.orig) do
            if obj and obj.Parent then pcall(function() obj.Transparency = old end) end
        end
        Invis.orig = {}
        Invis.char = nil
    end
    return true
end
task.spawn(function()
    while task.wait(0.15) do
        if Invis.active then
            local char = LocalPlayer.Character
            if char then
                HideNameTag(true)
                if char ~= Invis.char then Invis.char = char end
                HideChar(char)
            end
        end
    end
end)
task.defer(function()
    if Settings.Extra.Invisible then
        task.wait(2)
        pcall(function() SetInvisible(true) end)
    end
end)

-- ═══ RESPAWN (fixed) ═══
local function RespawnNow()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildWhichIsA("Humanoid")
    if hum and hum.Health > 0 then
        return true, "Already alive"
    end
    if hum then
        pcall(function() hum.Health = hum.MaxHealth end)
        pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end)
    else
        pcall(function() LocalPlayer:LoadCharacter() end)
    end
    task.wait(0.4)
    char = LocalPlayer.Character
    hum = char and char:FindFirstChildWhichIsA("Humanoid")
    if hum and hum.Health > 0 then
        return true, "Respawned"
    end
    pcall(function() LocalPlayer:LoadCharacter() end)
    return true, "LoadCharacter sent"
end
task.spawn(function()
    while task.wait(1) do
        if Settings.Extra.AutoRespawn then
            local char = LocalPlayer.Character
            local hum = char and char:FindFirstChildWhichIsA("Humanoid")
            if not char or not hum or hum.Health <= 0 then
                task.wait(0.8)
                pcall(RespawnNow)
            end
        end
    end
end)

-- ═══ ADMIN DETECTION ═══
local AdminColor = Color3.fromRGB(255, 45, 85)
local function RoleLabel(rank)
    if rank >= 255 then return "Owner" end
    if rank >= 200 then return "Admin" end
    if rank >= 100 then return "Moderator" end
    if rank >= 2 then return "Staff (" .. rank .. ")" end
    return nil
end
local function Notify(text)
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if not pg then return end
    local old = pg:FindFirstChild("LH_Notify")
    if old then old:Destroy() end
    local sg = Instance.new("ScreenGui")
    sg.Name = "LH_Notify"; sg.ResetOnSpawn = false
    sg.IgnoreGuiInset = true; sg.DisplayOrder = 999999
    sg.Parent = pg
    local f = Instance.new("Frame", sg)
    f.Size = UDim2.new(0, 320, 0, 42)
    f.Position = UDim2.new(0.5, -160, 0, 14)
    f.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
    f.BackgroundTransparency = 0.05
    f.BorderSizePixel = 0
    Corner(f, 0)
    local s = Instance.new("UIStroke", f)
    s.Color = AdminColor; s.Thickness = 2; s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    local lbl = Instance.new("TextLabel", f)
    lbl.Size = UDim2.new(1, -16, 1, 0)
    lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = Color3.fromRGB(240, 240, 240)
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextWrapped = true
    task.delay(7, function() pcall(function() sg:Destroy() end) end)
end
_G.LH_Notify = Notify
local function CheckPlayer(p)
    if p == LocalPlayer then return end
    if IsAdminOf(p) then
        local rank = KnownAdmins[p.UserId] or 0
        Notify("⚠ Admin: " .. p.Name .. " — " .. tostring(RoleLabel(rank) or "Staff"))
    end
end
for _, p in ipairs(Players:GetPlayers()) do task.spawn(function() CheckPlayer(p) end) end
Players.PlayerAdded:Connect(function(p) task.spawn(function() task.wait(1.5); CheckPlayer(p) end) end)


-- ═══ ANTI-ANIM ═══
local AA = { on = false, conns = {}, keeper = nil }
local KEEP = {
    Walk = true, WalkLeft = true, WalkRight = true,
    RunningAnim = true, RunStopAnim = true,
}
local DRIVE = {
    Driver = true, TruckDriver = true, Passanger = true,
    RideScooter = true, RideDirtBike = true, DirtBikeStopped = true,
    Dirtbike = true, TurnLeft = true, TurnRight = true,
}
local STATES = { "FallingDown", "Ragdoll", "Physics", "PlatformStanding", "GettingUp", "StrafingNoPhysics" }

local function allowed(name)
    if DRIVE[name] then return true end
    return KEEP[name] == true
end

local function purge()
    local ch = LocalPlayer.Character
    if not ch then return 0 end
    local n = 0
    for _, d in ipairs(ch:GetDescendants()) do
        if d:IsA("Animation") and not allowed(d.Name) then
            pcall(function() d:Destroy() end)
            n = n + 1
        end
    end
    return n
end

local function lockStates(off)
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    if not hum then return 0 end
    local n = 0
    for _, s in ipairs(STATES) do
        local ok, e = pcall(function() return Enum.HumanoidStateType[s] end)
        if ok and e then
            pcall(function() hum:SetStateEnabled(e, not off) end)
            n = n + 1
        end
    end
    return n
end

local function guardRagdoll()
    local ch = LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    table.insert(AA.conns, hum:GetPropertyChangedSignal("PlatformStand"):Connect(function()
        if AA.on and hum.PlatformStand then hum.PlatformStand = false end
    end))
end

local function guardState()
    local ch = LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    table.insert(AA.conns, hum.StateChanged:Connect(function(_, new)
        if not AA.on then return end
        if new == Enum.HumanoidStateType.FallingDown
        or new == Enum.HumanoidStateType.Ragdoll
        or new == Enum.HumanoidStateType.PlatformStanding
        or new == Enum.HumanoidStateType.Physics then
            hum:ChangeState(Enum.HumanoidStateType.Running)
            pcall(function() hum.PlatformStand = false end)
        end
    end))
end

local function EnableAntiAnim()
    if AA.on then return end
    AA.on = true
    purge()
    lockStates(true)
    guardRagdoll()
    guardState()
    AA.keeper = task.spawn(function()
        while AA.on do
            task.wait(0.75)
            if AA.on then
                purge()
                local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
                if hum and (hum:GetState() == Enum.HumanoidStateType.FallingDown
                or hum:GetState() == Enum.HumanoidStateType.Ragdoll) then
                    hum:ChangeState(Enum.HumanoidStateType.Running)
                end
            end
        end
    end)
end

local function DisableAntiAnim()
    if not AA.on then return end
    AA.on = false
    for _, c in ipairs(AA.conns) do pcall(function() c:Disconnect() end) end
    AA.conns = {}
    if AA.keeper then pcall(function() task.cancel(AA.keeper) end); AA.keeper = nil end
    lockStates(false)
end

Players.LocalPlayer.CharacterAdded:Connect(function()
    task.wait(1.2)
    if Settings.Extra.AntiAnim then
        AA.on = false
        EnableAntiAnim()
    end
end)

-- ═══ VEHICLE SPEED NX ═══
local SP = {
    on = false, mult = 2, base = 45, cap = 160,
    driver = nil, mine = {}, savedPhys = {}, held = 0
}

local function isVehicleSeat(s)
    return s and s:IsA("VehicleSeat")
       and (s.Name == "ScooterSeat" or s.Name == "DriveSeat" or s.Name == "BikeDriveSeat")
end

local function currentSeat()
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    local sp = hum and hum.SeatPart
    if isVehicleSeat(sp) then return sp end
    return nil
end

local PHYS = PhysicalProperties.new(0.01, 0.02, 0, 1, 1)

local function loosen(model)
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") then
            if not SP.savedPhys[d] then SP.savedPhys[d] = d.CustomPhysicalProperties end
            pcall(function() d.CustomPhysicalProperties = PHYS end)
        end
    end
end

local function restorePhys()
    for obj, props in pairs(SP.savedPhys) do
        if obj and obj.Parent then pcall(function() obj.CustomPhysicalProperties = props end) end
    end
    SP.savedPhys = {}
end

local function prepSeat(seat)
    if SP.mine[seat] then return SP.mine[seat] end
    for _, d in ipairs(seat:GetChildren()) do
        if d.Name == "NXVelocity" or d.Name == "NXVel" then pcall(function() d:Destroy() end) end
    end
    local theirs = seat:FindFirstChild("LinearVelocity")
    local att = Instance.new("Attachment")
    att.Name = "NXVel"
    att.Parent = seat
    local lv = Instance.new("LinearVelocity")
    lv.Name = "NXVelocity"
    lv.Attachment0 = att
    lv.RelativeTo = Enum.ActuatorRelativeTo.Attachment0
    lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
    lv.MaxAxesForce = Vector3.new(1e6, 1e6, 1e6)
    lv.MaxForce = 1e6
    lv.VectorVelocity = Vector3.zero
    lv.Parent = seat
    if theirs then pcall(function() theirs.Enabled = false end) end
    SP.mine[seat] = { lv = lv, att = att, theirs = theirs }
    return SP.mine[seat]
end

local function unprepSeat(seat)
    local d = SP.mine[seat]
    if not d then return end
    if d.theirs and d.theirs.Parent then pcall(function() d.theirs.Enabled = true end) end
    if d.lv and d.lv.Parent then d.lv:Destroy() end
    if d.att and d.att.Parent then d.att:Destroy() end
    SP.mine[seat] = nil
end

local function EnableVehicleNX()
    if SP.on then return end
    SP.on = true
    SP.mult = Settings.Extra.VehicleMult or 2
    SP.driver = task.spawn(function()
        local lastSeat = nil
        while SP.on do
            local seat = currentSeat()
            if seat then
                if seat ~= lastSeat then
                    if lastSeat then unprepSeat(lastSeat) end
                    lastSeat = seat
                    local model = seat:FindFirstAncestorOfClass("Model")
                    if model then loosen(model) end
                    prepSeat(seat)
                end
                local d = SP.mine[seat]
                if d and d.lv then
                    local th = seat.ThrottleFloat
                    if math.abs(th) > 0.02 then SP.held = th end
                    local speed = math.clamp(SP.held * SP.base * SP.mult, -SP.cap, SP.cap)
                    pcall(function()
                        d.lv.VectorVelocity = Vector3.new(0, 0, -speed)
                    end)
                end
            else
                lastSeat = nil
                SP.held = 0
            end
            RunService.Heartbeat:Wait()
        end
    end)
end

local function DisableVehicleNX()
    if not SP.on then return end
    SP.on = false
    if SP.driver then pcall(function() task.cancel(SP.driver) end); SP.driver = nil end
    for seat in pairs(SP.mine) do pcall(unprepSeat, seat) end
    restorePhys()
    SP.held = 0
end

-- ═══ CAR FLING ═══
local FL = { busy = false, dist = 180, power = 2.5e5, lastHits = 0 }

local function nearestCar(maxDist)
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local best, bd = nil, maxDist or 900
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("VehicleSeat") or d:IsA("Seat") then
            local dist = (hrp.Position - d.Position).Magnitude
            if dist < bd then
                local model = d:FindFirstAncestorOfClass("Model")
                if model and model ~= workspace then
                    bd = dist
                    best = { car = model, seat = d, dist = dist }
                end
            end
        end
    end
    return best
end

local function doFling(car, seat, hum, hrp)
    local chr = LocalPlayer.Character
    local myCF = hrp.CFrame
    local oldMax = hum.MaxHealth

    pcall(function()
        hum.MaxHealth = 1000000
        hum.Health = 1000000
        hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
        hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
        hum:SetStateEnabled(Enum.HumanoidStateType.Physics, false)
    end)

    local hits = 0
    local cH = hum.HealthChanged:Connect(function(h)
        if h < hum.MaxHealth then
            hits = hits + 1
            pcall(function() hum.Health = hum.MaxHealth end)
        end
    end)

    for i = 1, 4 do
        pcall(function() chr:PivotTo(CFrame.new(seat.Position + Vector3.new(0, 1.5, 0))) end)
        task.wait(0.15)
        pcall(function() seat:Sit(hum) end)
        task.wait(0.4)
        if hum.SeatPart then break end
    end

    local seatCF = seat.CFrame
    pcall(function() hum.Sit = false end)
    task.wait(0.2)
    pcall(function() chr:PivotTo(myCF) end)
    task.wait(0.25)

    local bf = Instance.new("BodyForce")
    bf.Name = "LHFling"
    bf.Parent = seat
    local p0 = seat.Position
    local dir = seatCF.LookVector
    local t0 = os.clock()
    local maxDist = Settings.Extra.CarFlingDist or FL.dist
    while os.clock() - t0 < 1.6 do
        if (seat.Position - p0).Magnitude > maxDist then break end
        local up = (os.clock() - t0 < 0.2) and 4e5 or (4e5 * 0.3)
        bf.Force = dir * FL.power + Vector3.new(0, up, 0)
        RunService.Heartbeat:Wait()
    end
    bf:Destroy()

    local flew = (seat.Position - p0).Magnitude
    task.wait(0.4)
    if cH then cH:Disconnect() end
    pcall(function()
        hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
        hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
        hum:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
        hum.MaxHealth = oldMax
        if hum.Health > oldMax then hum.Health = oldMax end
    end)
    FL.lastHits = hits
    return true, flew
end

local function DoCarFling()
    if FL.busy then return false, "busy" end
    local ch = LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    if not hum or not hrp or hum.Health <= 0 then return false, "no character" end

    local near = nearestCar(900)
    if not near then return false, "no car nearby" end

    FL.busy = true
    local ok, flew = doFling(near.car, near.seat, hum, hrp)
    FL.busy = false
    return ok, flew or 0
end

-- ═══ FAST FIST ═══
local FF = { on = false, hits = 0, rate = 0.32, target = nil }

local function nearestPlayerFF(maxD)
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local best, bd = nil, maxD or 14
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local h = p.Character:FindFirstChildOfClass("Humanoid")
            local r = p.Character:FindFirstChild("HumanoidRootPart")
            if h and r and h.Health > 0 then
                local d = (r.Position - hrp.Position).Magnitude
                if d < bd then bd = d; best = p end
            end
        end
    end
    return best
end

local function equipFist()
    local ch = LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end
    local f = ch:FindFirstChild("Fist")
    if not f then
        local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
        f = bp and bp:FindFirstChild("Fist")
        if f then pcall(function() hum:EquipTool(f) end); task.wait(0.3) end
    end
    return f
end

local function doPunch(i)
    local f = equipFist()
    if not f then return false end
    local mc = f:FindFirstChild("MainClient")
    local fol = mc and mc:FindFirstChild("Folder")
    local anims = {}
    if fol then
        for _, a in ipairs(fol:GetChildren()) do
            if a:IsA("Animation") and (a.Name == "Punch1" or a.Name == "Punch2") then
                anims[a.Name] = a
            end
        end
    end
    local nm = (i % 2 == 0) and "Punch1" or "Punch2"
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    if hum and anims[nm] then
        pcall(function()
            local tr = hum:LoadAnimation(anims[nm])
            tr:Play(0.08)
        end)
    end
    local RS = game:GetService("ReplicatedStorage")
    local ev = RS:FindFirstChild("SwingBegin", true) or RS:FindFirstChild("CombatRemote", true)
    if ev and ev:IsA("RemoteEvent") then
        pcall(function() ev:FireServer("SwingBegin", { nm }) end)
    end
    return true
end

local function StartFastFist()
    if FF.on then return true end
    if not equipFist() then return false, "no Fist tool" end
    FF.on = true
    FF.hits = 0
    FF.rate = Settings.Extra.FastFistRate or 0.32
    task.spawn(function()
        local i = 0
        while FF.on do
            local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
            if not hum or hum.Health <= 0 then break end
            i = i + 1
            if doPunch(i) then FF.hits = FF.hits + 1 end
            task.wait(FF.rate)
        end
        FF.on = false
    end)
    return true
end

local function StopFastFist()
    FF.on = false
end


-- ═══ NOCLIP ═══
RunService.Stepped:Connect(function()
    if LocalPlayer.Character then
        for _, v in ipairs(LocalPlayer.Character:GetDescendants()) do
            if v:IsA("BasePart") then
                if Settings.Noclip then v.CanCollide = false
                elseif v.Name == "HumanoidRootPart" or v.Name == "Head" or v.Name == "Torso" or v.Name == "UpperTorso" or v.Name == "LowerTorso" then
                    v.CanCollide = true
                elseif v.Name:find("Foot") or v.Name:find("Hand") or v.Name:find("Arm") or v.Name:find("Leg") then
                    v.CanCollide = false
                else v.CanCollide = true end
            end
        end
    end
end)

-- ═══ TELEPORT ═══
local function TeleportTo(pos)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end
    hrp.CFrame = CFrame.new(pos + Vector3.new(0, 3.5, 0))
    return true
end
local function TeleportBurst(pos, times)
    times = times or Settings.Extra.TPRepeat
    task.spawn(function()
        for i = 1, times do
            TeleportTo(pos)
            task.wait(0.03)
        end
    end)
end
local function SaveCurrentLocation(name)
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false, "No character" end
    for _, t in ipairs(Settings.Teleports) do
        if t.name == name then
            t.pos = hrp.Position
            SaveSettings()
            return true, "Updated: " .. name
        end
    end
    table.insert(Settings.Teleports, {name=name, pos=hrp.Position})
    SaveSettings()
    return true, "Saved: " .. name
end
local function DeleteLocation(name)
    for i, t in ipairs(Settings.Teleports) do
        if t.name == name then
            table.remove(Settings.Teleports, i)
            SaveSettings()
            return true
        end
    end
    return false
end

-- ═══════════════════════════════════════════════════════════
--  ═══ UI BUILD ═══
-- ═══════════════════════════════════════════════════════════

-- ESP PAGE
CreateSectionHeader(ESPPage, "PLAYER ESP")
CreateToggle(ESPPage, "Enable ESP", Settings.ESP.Enabled, function(s) Settings.ESP.Enabled = s end)
CreateToggle(ESPPage, "Boxes", Settings.ESP.Boxes, function(s) Settings.ESP.Boxes = s end)
CreateToggle(ESPPage, "Names", Settings.ESP.Names, function(s) Settings.ESP.Names = s end)
CreateToggle(ESPPage, "Health", Settings.ESP.Health, function(s) Settings.ESP.Health = s end)
CreateToggle(ESPPage, "Weapon", Settings.ESP.Tool, function(s) Settings.ESP.Tool = s end)
CreateToggle(ESPPage, "Show Distance", Settings.ESP.ShowDistance, function(s) Settings.ESP.ShowDistance = s end)
CreateToggle(ESPPage, "Team Check", Settings.ESP.TeamCheck, function(s) Settings.ESP.TeamCheck = s end)
CreateToggle(ESPPage, "Wall Check", Settings.ESP.WallCheck, function(s) Settings.ESP.WallCheck = s end)
CreateSlider(ESPPage, "Max Distance", 100, 2000, Settings.ESP.DistanceMax, function(v) Settings.ESP.DistanceMax = v end)

-- AIM PAGE
CreateSectionHeader(AimPage, "AIMBOT")
CreateToggle(AimPage, "Enable AimBot", Settings.Aim.Enabled, function(s) Settings.Aim.Enabled = s end)
CreateToggle(AimPage, "Wall Check", Settings.Aim.WallCheck, function(s) Settings.Aim.WallCheck = s end)
CreateToggle(AimPage, "Prediction", Settings.Aim.Prediction, function(s) Settings.Aim.Prediction = s end)
CreateSlider(AimPage, "Bullet Speed", 100, 2000, Settings.Aim.BulletSpeed, function(v) Settings.Aim.BulletSpeed = v end)
CreateSlider(AimPage, "Smoothness x20", 1, 20, math.floor(Settings.Aim.Smoothness * 20), function(v) Settings.Aim.Smoothness = v / 20 end)
CreateSlider(AimPage, "FOV Radius", 50, 400, Settings.Aim.FOV, function(v) Settings.Aim.FOV = v end)
local aimTargets = {"Head", "Torso", "HumanoidRootPart"}
local aimIdx = 1
for i, v in ipairs(aimTargets) do if v == Settings.Aim.TargetPart then aimIdx = i; break end end
CreateCycleButton(AimPage, "Target Part", aimTargets, aimIdx, function(v) Settings.Aim.TargetPart = v end)

CreateSectionHeader(AimPage, "SILENT AIM")
CreateToggle(AimPage, "Enable Silent Aim", Settings.SilentAim.Enabled, function(s) Settings.SilentAim.Enabled = s end)
CreateToggle(AimPage, "Wall Check", Settings.SilentAim.WallCheck, function(s) Settings.SilentAim.WallCheck = s end)
CreateToggle(AimPage, "Prediction", Settings.SilentAim.Prediction, function(s) Settings.SilentAim.Prediction = s end)
CreateSlider(AimPage, "Silent FOV", 20, 500, Settings.SilentAim.FOV, function(v) Settings.SilentAim.FOV = v end)
local silentIdx = 1
for i, v in ipairs(aimTargets) do if v == Settings.SilentAim.TargetPart then silentIdx = i; break end end
CreateCycleButton(AimPage, "Silent Target", aimTargets, silentIdx, function(v) Settings.SilentAim.TargetPart = v end)

-- LOOT PAGE
CreateSectionHeader(LootPage, "BAG ESP")
local bagCountLabel = Instance.new("TextLabel")
bagCountLabel.Parent = LootPage
bagCountLabel.Size = UDim2.new(1, -2, 0, 16)
bagCountLabel.BackgroundColor3 = Theme.BG2
bagCountLabel.BackgroundTransparency = 0.15
bagCountLabel.Text = "  Bags: 0 / 0"
bagCountLabel.TextColor3 = Settings.Colors.Loot
bagCountLabel.Font = Enum.Font.GothamBold
bagCountLabel.TextSize = 9
bagCountLabel.TextXAlignment = Enum.TextXAlignment.Left
Corner(bagCountLabel, 0)

CreateToggle(LootPage, "Enable Bag ESP", Settings.Loot.BagESP, function(s)
    Settings.Loot.BagESP = s
    if s then pcall(RefreshBagList) end
end)
CreateToggle(LootPage, "Hide Empty", Settings.Loot.HideEmpty, function(s) Settings.Loot.HideEmpty = s end)
CreateToggle(LootPage, "Show Contents", Settings.Loot.ShowContents, function(s) Settings.Loot.ShowContents = s end)
CreateToggle(LootPage, "Auto-Refresh", Settings.Loot.AutoRefresh, function(s) Settings.Loot.AutoRefresh = s end)
CreateSlider(LootPage, "Max Distance", 100, 3000, Settings.Loot.Distance, function(v) Settings.Loot.Distance = v end)

CreateSectionHeader(LootPage, "FAST LOOT")
CreateToggle(LootPage, "Enable Fast Loot", Settings.Loot.FastLoot, function(s) Settings.Loot.FastLoot = s end)
CreateSlider(LootPage, "Hold x100", 1, 100, math.floor(Settings.Loot.HoldDuration * 100), function(v) Settings.Loot.HoldDuration = v / 100 end)
CreateActionButton(LootPage, "Apply Fast Loot Now", Theme.BG2, function()
    for _, bag in ipairs(FindBags()) do SetBagFastLoot(bag) end
end)

CreateSectionHeader(LootPage, "BAG TELEPORT")
CreateActionButton(LootPage, "Refresh Bags", Theme.BG2, function() pcall(RefreshBagList) end)

local bagListContainer = Instance.new("Frame", LootPage)
bagListContainer.Size = UDim2.new(1, -2, 0, 160)
bagListContainer.BackgroundColor3 = Theme.BG2
bagListContainer.BackgroundTransparency = 0.15
bagListContainer.BorderSizePixel = 0
Corner(bagListContainer, 0)
Stroke(bagListContainer, Theme.Line, 1, 0.6)
local bagScroll = Instance.new("ScrollingFrame", bagListContainer)
bagScroll.Size = UDim2.new(1, -8, 1, -8)
bagScroll.Position = UDim2.new(0, 4, 0, 4)
bagScroll.BackgroundTransparency = 1
bagScroll.BorderSizePixel = 0
bagScroll.ScrollBarThickness = 2
bagScroll.ScrollBarImageColor3 = Settings.Colors.Loot
bagScroll.ScrollBarImageTransparency = 0.3
bagScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
bagScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
bagScroll.ScrollingDirection = Enum.ScrollingDirection.Y
bagScroll.ElasticBehavior = Enum.ElasticBehavior.Never
local bagLayout = Instance.new("UIListLayout", bagScroll)
bagLayout.Padding = UDim.new(0, 3)
bagLayout.SortOrder = Enum.SortOrder.LayoutOrder

local function RefreshBagUI()
    for _, child in ipairs(bagScroll:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end
    local filledCount = 0
    for i, entry in ipairs(BagObjects) do
        local bag = entry.Bag
        local dist = math.floor((Camera.CFrame.Position - entry.Part.Position).Magnitude)
        local items = GetBagItems(bag)
        if #items > 0 then filledCount = filledCount + 1 end
        local row = Instance.new("TextButton", bagScroll)
        row.Size = UDim2.new(1, -4, 0, 32)
        row.BackgroundColor3 = Theme.BG3
        row.BackgroundTransparency = #items > 0 and 0.2 or 0.5
        row.Text = "  #" .. i .. "  " .. bag.Name .. "   [" .. dist .. "m]\n  " .. FormatItemsShort(items, 3)
        row.TextColor3 = #items > 0 and Settings.Colors.Loot or Settings.Colors.LootEmpty
        row.Font = Enum.Font.Gotham
        row.TextSize = 8
        row.TextXAlignment = Enum.TextXAlignment.Left
        row.TextYAlignment = Enum.TextYAlignment.Top
        row.TextWrapped = true
        row.AutoButtonColor = false
        Corner(row, 0)
        row.MouseButton1Click:Connect(function()
            local part = GetBagPart(bag)
            if part then TeleportTo(part.Position) end
        end)
    end
    bagCountLabel.Text = "  Bags: " .. filledCount .. " / " .. #BagObjects
end
_G.LH_BagListRefresh = RefreshBagUI

-- GUN PAGE
CreateSectionHeader(GunPage, "WEAPON CONTROL")
CreateToggle(GunPage, "Override FireRate", Settings.Extra.FireRateEnabled, function(s) Settings.Extra.FireRateEnabled = s end)
CreateTextBox(GunPage, "FireRate (s)", Settings.Extra.FireRate, function(v) Settings.Extra.FireRate = math.max(0.01, v) end, "0.1")
CreateCycleButton(GunPage, "GunType", {"Semi", "Auto"}, Settings.Extra.GunTypeValue == "Auto" and 2 or 1, function(v) Settings.Extra.GunTypeValue = v; Settings.Extra.ForceGunType = true end)
CreateToggle(GunPage, "Force GunType", Settings.Extra.ForceGunType, function(s) Settings.Extra.ForceGunType = s end)
CreateToggle(GunPage, "Override ReloadTime", Settings.Extra.ReloadEnabled, function(s) Settings.Extra.ReloadEnabled = s end)
CreateTextBox(GunPage, "ReloadTime (s)", Settings.Extra.ReloadTime, function(v) Settings.Extra.ReloadTime = math.max(0.05, v) end, "0.2")
CreateToggle(GunPage, "Override Damage", Settings.Extra.DamageEnabled, function(s) Settings.Extra.DamageEnabled = s end)
CreateTextBox(GunPage, "Damage", Settings.Extra.DamageValue, function(v) Settings.Extra.DamageValue = math.floor(v) end, "28")


CreateSectionHeader(GunPage, "FAST FIST")
CreateToggle(GunPage, "Fast Fist", Settings.Extra.FastFist, function(s)
    Settings.Extra.FastFist = s
    if s then
        local ok, msg = StartFastFist()
        if not ok then pcall(Notify, msg or "Fast Fist failed") end
    else
        StopFastFist()
    end
end)
CreateSlider(GunPage, "Fist Rate x100", 15, 60, math.floor((Settings.Extra.FastFistRate or 0.32)*100), function(v)
    Settings.Extra.FastFistRate = v / 100
    FF.rate = Settings.Extra.FastFistRate
end)

CreateSectionHeader(GunPage, "ACTIONS")
CreateActionButton(GunPage, "Equip Weapon from Backpack", Theme.BG2, function()
    local ok, msg = EquipFromBackpack()
    if not ok then pcall(Notify, "Equip: " .. msg) end
end)
CreateActionButton(GunPage, "Instant Reload", Theme.BG2, function()
    local ok, msg = InstantReload()
    if not ok then pcall(Notify, "Reload: " .. msg) end
end)
CreateToggle(GunPage, "Auto Fire", Settings.Extra.AutoFireEnabled, function(s) Settings.Extra.AutoFireEnabled = s end)
CreateActionButton(GunPage, "Apply Now to All Weapons", Theme.BG2, function()
    for _, t in ipairs(GetTools()) do pcall(ApplyWeaponSettings, t) end
    pcall(Notify, "Applied to all weapons")
end)

CreateActionButton(GunPage, "Apply to Held Weapon", Theme.Accent, function()
    local char = LocalPlayer.Character
    local tool = char and char:FindFirstChildOfClass("Tool")
    if not tool then
        pcall(Notify, "No weapon held")
        return
    end
    pcall(ApplyWeaponSettings, tool)
    pcall(Notify, "Applied to " .. tool.Name)
end)

CreateActionButton(GunPage, "Apply to Selected (Backpack)", Theme.BG2, function()
    local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
    if not bp then pcall(Notify, "No backpack"); return end
    local tools = {}
    for _, t in ipairs(bp:GetChildren()) do
        if t:IsA("Tool") then table.insert(tools, t) end
    end
    if #tools == 0 then pcall(Notify, "Backpack empty"); return end
    for _, child in ipairs(gunScroll:GetChildren()) do
        if child:IsA("TextButton") and child.Name == "APPLY_ROW" then child:Destroy() end
    end
    for _, tool in ipairs(tools) do
        local row = Instance.new("TextButton", gunScroll)
        row.Name = "APPLY_ROW"
        row.Size = UDim2.new(1, -4, 0, 20)
        row.BackgroundColor3 = Theme.BG3
        row.BackgroundTransparency = 0.25
        row.Text = "  APPLY → " .. tool.Name
        row.TextColor3 = Theme.Accent
        row.Font = Enum.Font.GothamBold
        row.TextSize = 9
        row.TextXAlignment = Enum.TextXAlignment.Left
        row.AutoButtonColor = false
        Corner(row, 0)
        row.MouseButton1Click:Connect(function()
            pcall(ApplyWeaponSettings, tool)
            pcall(Notify, "Applied settings to " .. tool.Name)
            row:Destroy()
        end)
    end
    pcall(Notify, "Select a weapon from the list above")
end)

CreateSectionHeader(GunPage, "GUN SHOP")
local gunSearchBox = Instance.new("TextBox", GunPage)
gunSearchBox.Size = UDim2.new(1, -2, 0, 24)
gunSearchBox.BackgroundColor3 = Theme.BG3
gunSearchBox.BackgroundTransparency = 0.3
gunSearchBox.PlaceholderText = "Search gun name..."
gunSearchBox.Text = ""
gunSearchBox.TextColor3 = Theme.Text
gunSearchBox.PlaceholderColor3 = Theme.TextDim
gunSearchBox.Font = Enum.Font.Gotham
gunSearchBox.TextSize = 10
gunSearchBox.BorderSizePixel = 0
gunSearchBox.ClearTextOnFocus = false
Corner(gunSearchBox, 0)
Stroke(gunSearchBox, Theme.Line, 1, 0.6)

local gunListFrame = Instance.new("Frame", GunPage)
gunListFrame.Size = UDim2.new(1, -2, 0, 180)
gunListFrame.BackgroundColor3 = Theme.BG2
gunListFrame.BackgroundTransparency = 0.15
gunListFrame.BorderSizePixel = 0
Corner(gunListFrame, 0)
Stroke(gunListFrame, Theme.Line, 1, 0.6)
local gunScroll = Instance.new("ScrollingFrame", gunListFrame)
gunScroll.Size = UDim2.new(1, -8, 1, -8)
gunScroll.Position = UDim2.new(0, 4, 0, 4)
gunScroll.BackgroundTransparency = 1
gunScroll.BorderSizePixel = 0
gunScroll.ScrollBarThickness = 2
gunScroll.ScrollBarImageColor3 = Theme.Accent
gunScroll.ScrollBarImageTransparency = 0.3
gunScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
gunScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
gunScroll.ScrollingDirection = Enum.ScrollingDirection.Y
gunScroll.ElasticBehavior = Enum.ElasticBehavior.Never
local gunLayout = Instance.new("UIListLayout", gunScroll)
gunLayout.Padding = UDim.new(0, 2)
gunLayout.SortOrder = Enum.SortOrder.LayoutOrder

local function RenderGunList(filter)
    for _, c in ipairs(gunScroll:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    filter = string.lower(filter or "")
    for _, g in ipairs(GUN_DB) do
        local name, price, lvl = g[1], g[2], g[3]
        if filter == "" or string.find(string.lower(name), filter, 1, true) then
            local row = Instance.new("TextButton", gunScroll)
            row.Size = UDim2.new(1, -4, 0, 18)
            row.BackgroundColor3 = Theme.BG3
            row.BackgroundTransparency = 0.3
            row.Text = "  " .. name .. "   £" .. price .. "   Lv" .. lvl
            row.TextColor3 = Theme.Text
            row.Font = Enum.Font.Gotham
            row.TextSize = 8
            row.TextXAlignment = Enum.TextXAlignment.Left
            row.AutoButtonColor = false
            Corner(row, 0)
            row.MouseButton1Click:Connect(function()
                local ok, msg = LH_GunBuy(name)
                pcall(Notify, (ok and "✓ " or "✗ ") .. tostring(msg))
            end)
        end
    end
end
RenderGunList("")
gunSearchBox:GetPropertyChangedSignal("Text"):Connect(function()
    RenderGunList(gunSearchBox.Text)
end)

CreateActionButton(GunPage, "View Selected Gun", Theme.BG2, function()
    if gunSearchBox.Text ~= "" then
        local ok, msg = OpenGunView(gunSearchBox.Text)
        pcall(Notify, (ok and "✓ Viewed " or "✗ ") .. tostring(msg or gunSearchBox.Text))
    end
end)

-- EXT PAGE
CreateSectionHeader(ExtPage, "VEHICLE")
CreateToggle(ExtPage, "Vehicle Boost (Tuner)", Settings.Extra.VehicleBoost2, function(s)
    Settings.Extra.VehicleBoost2 = s
    if not s then StopBoost() end
end)
CreateSlider(ExtPage, "Boost Speed", 50, 400, Settings.Extra.VehicleSpeed, function(v) Settings.Extra.VehicleSpeed = v end)
CreateToggle(ExtPage, "Mount Tool (Auto re-give)", Settings.Extra.MountTool or false, function(s)
    SetMountTool(s)
    pcall(Notify, s and "Mount tool given ✓ (auto after death)" or "Mount tool removed")
end)
CreateActionButton(ExtPage, "Mount Nearest Vehicle", Theme.BG2, function()
    local ok, msg = MountNearest()
    pcall(Notify, (ok and "✓ " or "✗ ") .. tostring(msg))
end)

local vehicleListFrame = Instance.new("Frame", ExtPage)
vehicleListFrame.Size = UDim2.new(1, -2, 0, 100)
vehicleListFrame.BackgroundColor3 = Theme.BG2
vehicleListFrame.BackgroundTransparency = 0.15
vehicleListFrame.BorderSizePixel = 0
Corner(vehicleListFrame, 0)
Stroke(vehicleListFrame, Theme.Line, 1, 0.6)
local vehScroll = Instance.new("ScrollingFrame", vehicleListFrame)
vehScroll.Size = UDim2.new(1, -8, 1, -8)
vehScroll.Position = UDim2.new(0, 4, 0, 4)
vehScroll.BackgroundTransparency = 1
vehScroll.BorderSizePixel = 0
vehScroll.ScrollBarThickness = 2
vehScroll.ScrollBarImageColor3 = Theme.Accent
vehScroll.ScrollBarImageTransparency = 0.3
vehScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
vehScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
vehScroll.ScrollingDirection = Enum.ScrollingDirection.Y
vehScroll.ElasticBehavior = Enum.ElasticBehavior.Never
local vehLayout = Instance.new("UIListLayout", vehScroll)
vehLayout.Padding = UDim.new(0, 2)
vehLayout.SortOrder = Enum.SortOrder.LayoutOrder

local function RefreshVehicleList()
    for _, c in ipairs(vehScroll:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    local seen = {}
    for _, s in ipairs(AllVehicleSeats()) do
        local veh = s:FindFirstAncestorOfClass("Model")
        if veh and not seen[veh] then
            seen[veh] = true
            local row = Instance.new("TextButton", vehScroll)
            row.Size = UDim2.new(1, -4, 0, 18)
            row.BackgroundColor3 = Theme.BG3
            row.BackgroundTransparency = 0.3
            row.Text = "  " .. veh.Name
            row.TextColor3 = Theme.Text
            row.Font = Enum.Font.Gotham
            row.TextSize = 8
            row.TextXAlignment = Enum.TextXAlignment.Left
            row.AutoButtonColor = false
            Corner(row, 0)
            row.MouseButton1Click:Connect(function()
                MountSeat(s)
                pcall(Notify, "Mounted " .. veh.Name)
            end)
        end
    end
end
CreateActionButton(ExtPage, "Refresh Vehicle List", Theme.BG2, RefreshVehicleList)
task.defer(RefreshVehicleList)


CreateSectionHeader(ExtPage, "ANTI-ANIM")
CreateToggle(ExtPage, "Anti-Anim + Anti-Ragdoll", Settings.Extra.AntiAnim, function(s)
    Settings.Extra.AntiAnim = s
    if s then EnableAntiAnim() else DisableAntiAnim() end
end)

CreateSectionHeader(ExtPage, "VEHICLE NX")
CreateToggle(ExtPage, "Vehicle Speed NX", Settings.Extra.VehicleSpeedNX, function(s)
    Settings.Extra.VehicleSpeedNX = s
    if s then EnableVehicleNX() else DisableVehicleNX() end
end)
CreateSlider(ExtPage, "Speed Mult x10", 10, 50, math.floor((Settings.Extra.VehicleMult or 2)*10), function(v)
    Settings.Extra.VehicleMult = v / 10
    SP.mult = Settings.Extra.VehicleMult
end)

CreateSectionHeader(ExtPage, "CAR FLING")
CreateSlider(ExtPage, "Fling Distance", 80, 300, Settings.Extra.CarFlingDist or 180, function(v)
    Settings.Extra.CarFlingDist = v
end)
CreateActionButton(ExtPage, "Fling Nearest Car", Theme.Danger, function()
    local ok, res = DoCarFling()
    if ok then
        pcall(Notify, string.format("Flew %.0fm · hits %d", res, FL.lastHits or 0))
    else
        pcall(Notify, "Fling failed: " .. tostring(res))
    end
end)

CreateSectionHeader(ExtPage, "PROMPTS")
CreateToggle(ExtPage, "Instant Prompts (all)", Settings.Extra.InstantPrompts, function(s)
    Settings.Extra.InstantPrompts = s
    if s then ApplyInstantPrompts() else RestoreHold() end
end)
CreateActionButton(ExtPage, "Apply Instant Now", Theme.BG2, function()
    local n = ApplyInstantPrompts()
    pcall(Notify, "Applied to " .. n .. " prompts")
end)

CreateSectionHeader(ExtPage, "INVISIBLE")
CreateToggle(ExtPage, "Invisible", Invis.active, function(s) SetInvisible(s) end)

CreateSectionHeader(ExtPage, "RESPAWN")
CreateToggle(ExtPage, "Auto Respawn", Settings.Extra.AutoRespawn, function(s) Settings.Extra.AutoRespawn = s end)
CreateActionButton(ExtPage, "Respawn Now", Theme.BG2, function()
    local ok, msg = RespawnNow()
    pcall(Notify, msg)
end)

CreateSectionHeader(ExtPage, "ADMIN")
CreateActionButton(ExtPage, "Scan for Admins", Theme.BG2, function()
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and IsAdminOf(p) then
            table.insert(list, p.Name .. " (" .. tostring(RoleLabel(KnownAdmins[p.UserId]) or "?") .. ")")
        end
    end
    pcall(Notify, #list > 0 and ("Admins: " .. table.concat(list, ", ")) or "No admins found")
end)

-- TP PAGE
CreateSectionHeader(TpPage, "SAVE LOCATIONS")
local tpNameBox = Instance.new("TextBox", TpPage)
tpNameBox.Size = UDim2.new(1, -2, 0, 24)
tpNameBox.BackgroundColor3 = Theme.BG3
tpNameBox.BackgroundTransparency = 0.3
tpNameBox.PlaceholderText = "Location name..."
tpNameBox.Text = ""
tpNameBox.TextColor3 = Theme.Text
tpNameBox.PlaceholderColor3 = Theme.TextDim
tpNameBox.Font = Enum.Font.Gotham
tpNameBox.TextSize = 10
tpNameBox.BorderSizePixel = 0
tpNameBox.ClearTextOnFocus = false
Corner(tpNameBox, 0)
Stroke(tpNameBox, Theme.Line, 1, 0.6)

local tpListFrame = Instance.new("Frame", TpPage)
tpListFrame.Size = UDim2.new(1, -2, 0, 140)
tpListFrame.BackgroundColor3 = Theme.BG2
tpListFrame.BackgroundTransparency = 0.15
tpListFrame.BorderSizePixel = 0
Corner(tpListFrame, 0)
Stroke(tpListFrame, Theme.Line, 1, 0.6)
local tpScroll = Instance.new("ScrollingFrame", tpListFrame)
tpScroll.Size = UDim2.new(1, -8, 1, -8)
tpScroll.Position = UDim2.new(0, 4, 0, 4)
tpScroll.BackgroundTransparency = 1
tpScroll.BorderSizePixel = 0
tpScroll.ScrollBarThickness = 2
tpScroll.ScrollBarImageColor3 = Theme.Accent
tpScroll.ScrollBarImageTransparency = 0.3
tpScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
tpScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
tpScroll.ScrollingDirection = Enum.ScrollingDirection.Y
tpScroll.ElasticBehavior = Enum.ElasticBehavior.Never
local tpLayout = Instance.new("UIListLayout", tpScroll)
tpLayout.Padding = UDim.new(0, 3)
tpLayout.SortOrder = Enum.SortOrder.LayoutOrder

local function RefreshTpList()
    for _, c in ipairs(tpScroll:GetChildren()) do
        if c:IsA("Frame") or c:IsA("TextLabel") then c:Destroy() end
    end
    if #Settings.Teleports == 0 then
        local empty = Instance.new("TextLabel", tpScroll)
        empty.Size = UDim2.new(1, -4, 0, 26)
        empty.BackgroundTransparency = 1
        empty.Text = "  No saved locations yet"
        empty.TextColor3 = Theme.TextDim
        empty.Font = Enum.Font.Gotham
        empty.TextSize = 9
        empty.TextXAlignment = Enum.TextXAlignment.Left
    end
    for _, t in ipairs(Settings.Teleports) do
        local row = Instance.new("Frame", tpScroll)
        row.Size = UDim2.new(1, -4, 0, 20)
        row.BackgroundColor3 = Theme.BG3
        row.BackgroundTransparency = 0.3
        row.BorderSizePixel = 0
        Corner(row, 0)

        local tpBtn = Instance.new("TextButton", row)
        tpBtn.Size = UDim2.new(0.75, 0, 1, 0)
        tpBtn.BackgroundTransparency = 1
        tpBtn.Text = "  " .. t.name
        tpBtn.TextColor3 = Theme.Text
        tpBtn.Font = Enum.Font.Gotham
        tpBtn.TextSize = 9
        tpBtn.TextXAlignment = Enum.TextXAlignment.Left
        tpBtn.AutoButtonColor = false
        tpBtn.MouseButton1Click:Connect(function()
            if Settings.Extra.FastTP then TeleportBurst(t.pos) else TeleportTo(t.pos) end
            pcall(Notify, "Teleported: " .. t.name)
        end)

        local delBtn = Instance.new("TextButton", row)
        delBtn.Size = UDim2.new(0.25, -4, 1, -6)
        delBtn.Position = UDim2.new(0.75, 2, 0, 3)
        delBtn.BackgroundColor3 = Theme.Danger
        delBtn.BackgroundTransparency = 0.3
        delBtn.Text = "×"
        delBtn.TextColor3 = Theme.Text
        delBtn.Font = Enum.Font.GothamBold
        delBtn.TextSize = 10
        delBtn.AutoButtonColor = false
        delBtn.BorderSizePixel = 0
        Corner(delBtn, 0)
        delBtn.MouseButton1Click:Connect(function()
            DeleteLocation(t.name)
            RefreshTpList()
        end)
    end
end

CreateActionButton(TpPage, "Save Current Position", Theme.BG2, function()
    local name = tpNameBox.Text
    if name == "" then pcall(Notify, "Enter a name first"); return end
    local ok, msg = SaveCurrentLocation(name)
    if ok then tpNameBox.Text = ""; RefreshTpList() end
    pcall(Notify, msg)
end)
CreateActionButton(TpPage, "Refresh List", Theme.BG2, RefreshTpList)
task.defer(RefreshTpList)

CreateSectionHeader(TpPage, "FAST TP OPTIONS")
CreateToggle(TpPage, "Fast TP (Repeat)", Settings.Extra.FastTP, function(s) Settings.Extra.FastTP = s end)
CreateSlider(TpPage, "TP Repeat Count", 1, 20, Settings.Extra.TPRepeat, function(v) Settings.Extra.TPRepeat = v end)

CreateSectionHeader(TpPage, "TELEPORT TO PLAYER")
local tpPlrFrame = Instance.new("Frame", TpPage)
tpPlrFrame.Size = UDim2.new(1, -2, 0, 26)
tpPlrFrame.BackgroundColor3 = Theme.BG2
tpPlrFrame.BackgroundTransparency = 0.15
tpPlrFrame.BorderSizePixel = 0
Corner(tpPlrFrame, 0)
Stroke(tpPlrFrame, Theme.Line, 1, 0.6)
local tpBox = Instance.new("TextBox", tpPlrFrame)
tpBox.Size = UDim2.new(0.62, -6, 1, -8)
tpBox.Position = UDim2.new(0, 4, 0, 4)
tpBox.BackgroundColor3 = Theme.BG3
tpBox.BackgroundTransparency = 0.3
tpBox.PlaceholderText = "Player name..."
tpBox.Text = ""
tpBox.TextColor3 = Theme.Text
tpBox.PlaceholderColor3 = Theme.TextDim
tpBox.Font = Enum.Font.Gotham
tpBox.TextSize = 9
tpBox.BorderSizePixel = 0
Corner(tpBox, 0)
local tpBtn = Instance.new("TextButton", tpPlrFrame)
tpBtn.Size = UDim2.new(0.38, -6, 1, -8)
tpBtn.Position = UDim2.new(0.62, 2, 0, 4)
tpBtn.BackgroundColor3 = Theme.Accent
tpBtn.Text = "Teleport"
tpBtn.TextColor3 = Theme.BG
tpBtn.Font = Enum.Font.GothamBold
tpBtn.TextSize = 9
tpBtn.AutoButtonColor = false
tpBtn.BorderSizePixel = 0
Corner(tpBtn, 0)
tpBtn.MouseButton1Click:Connect(function()
    local search = string.lower(tpBox.Text)
    if search == "" then return end
    local target
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and string.lower(player.Name):find(search, 1, true) then
            target = player; break
        end
    end
    if not target then pcall(Notify, "Player not found"); return end
    local myHRP = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not myHRP then return end
    if not target.Character then pcall(Notify, "Target has no character"); return end
    local tHRP = target.Character:FindFirstChild("HumanoidRootPart")
    if not tHRP then pcall(Notify, "Target HRP missing"); return end
    if Settings.Extra.FastTP then
        TeleportBurst(tHRP.Position)
    else
        TeleportTo(tHRP.Position)
    end
end)

-- COLORS PAGE
CreateSectionHeader(ColorsPage, "ESP COLORS")
CreateColorPicker(ColorsPage, "ESP Box", "ESPBox")
CreateColorPicker(ColorsPage, "ESP Name", "ESPName")
CreateColorPicker(ColorsPage, "Health", "ESPHealth")
CreateColorPicker(ColorsPage, "Distance", "ESPDistance")
CreateColorPicker(ColorsPage, "Weapon", "ESPTool")
CreateColorPicker(ColorsPage, "Teammate", "ESPTeammate")
CreateColorPicker(ColorsPage, "Whitelisted", "ESPWhitelisted")
CreateColorPicker(ColorsPage, "Admin", "ESPAdmin")
CreateSectionHeader(ColorsPage, "LOOT COLORS")
CreateColorPicker(ColorsPage, "Loot Filled", "Loot")
CreateColorPicker(ColorsPage, "Loot Empty", "LootEmpty")
CreateSectionHeader(ColorsPage, "AIM COLORS")
CreateColorPicker(ColorsPage, "Aim FOV", "AimFOV")
CreateColorPicker(ColorsPage, "Silent FOV", "SilentFOV")
CreateColorPicker(ColorsPage, "Silent Dot", "SilentDot")
CreateActionButton(ColorsPage, "Reset All Colors", Theme.BG2, function()
    Settings.Colors = {
        ESPBox=Color3.fromRGB(255,255,255), ESPName=Color3.fromRGB(255,255,255),
        ESPSkeleton=Color3.fromRGB(255,255,255), ESPHealth=Color3.fromRGB(80,255,120),
        ESPDistance=Color3.fromRGB(160,160,160), ESPTool=Color3.fromRGB(255,210,80),
        ESPTeammate=Color3.fromRGB(100,180,255), ESPWhitelisted=Color3.fromRGB(180,180,180),
        ESPAdmin=Color3.fromRGB(255,45,85),
        Loot=Color3.fromRGB(255,190,60), LootEmpty=Color3.fromRGB(120,120,120),
        AimFOV=Color3.fromRGB(255,255,255), SilentFOV=Color3.fromRGB(255,60,60), SilentDot=Color3.fromRGB(255,40,40),
    }
    SaveSettings()
end)

-- CFG PAGE
CreateSectionHeader(ConfigPage, "FRIENDS & TEAM")
CreateToggle(ConfigPage, "Ignore Friends", Settings.SilentAim.IgnoreFriends, function(s) Settings.SilentAim.IgnoreFriends = s end)
CreateToggle(ConfigPage, "Ignore Teammates", Settings.SilentAim.IgnoreTeammates, function(s) Settings.SilentAim.IgnoreTeammates = s end)

CreateSectionHeader(ConfigPage, "MANUAL WHITELIST")
CreateActionButton(ConfigPage, "Refresh List", Theme.BG2, function()
    if _G.LH_RefreshWL then _G.LH_RefreshWL() end
end)
local wlContainer = Instance.new("Frame", ConfigPage)
wlContainer.Size = UDim2.new(1, -2, 0, 120)
wlContainer.BackgroundColor3 = Theme.BG2
wlContainer.BackgroundTransparency = 0.15
wlContainer.BorderSizePixel = 0
Corner(wlContainer, 0)
Stroke(wlContainer, Theme.Line, 1, 0.6)
local wlScroll = Instance.new("ScrollingFrame", wlContainer)
wlScroll.Size = UDim2.new(1, -8, 1, -8)
wlScroll.Position = UDim2.new(0, 4, 0, 4)
wlScroll.BackgroundTransparency = 1
wlScroll.BorderSizePixel = 0
wlScroll.ScrollBarThickness = 2
wlScroll.ScrollBarImageColor3 = Theme.Accent
wlScroll.ScrollBarImageTransparency = 0.3
wlScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
wlScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
wlScroll.ScrollingDirection = Enum.ScrollingDirection.Y
wlScroll.ElasticBehavior = Enum.ElasticBehavior.Never
local wlLayout = Instance.new("UIListLayout", wlScroll)
wlLayout.Padding = UDim.new(0, 3)
wlLayout.SortOrder = Enum.SortOrder.Name
local function RefreshWhitelistUI()
    for _, child in ipairs(wlScroll:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end
    local sorted = Players:GetPlayers()
    table.sort(sorted, function(a, b) return string.lower(a.Name) < string.lower(b.Name) end)
    for _, plr in ipairs(sorted) do
        if plr ~= LocalPlayer then
            local row = Instance.new("TextButton", wlScroll)
            row.Size = UDim2.new(1, -4, 0, 20)
            row.BackgroundColor3 = ManualWhitelist[plr.UserId] and Theme.Accent or Theme.BG3
            row.BackgroundTransparency = ManualWhitelist[plr.UserId] and 0 or 0.3
            row.Text = "  " .. plr.Name
            row.TextColor3 = ManualWhitelist[plr.UserId] and Theme.BG or Theme.Text
            row.Font = Enum.Font.Gotham
            row.TextSize = 9
            row.TextXAlignment = Enum.TextXAlignment.Left
            row.AutoButtonColor = false
            Corner(row, 0)
            row.MouseButton1Click:Connect(function()
                if ManualWhitelist[plr.UserId] then
                    ManualWhitelist[plr.UserId] = nil
                    row.BackgroundColor3 = Theme.BG3
                    row.BackgroundTransparency = 0.3
                    row.TextColor3 = Theme.Text
                else
                    ManualWhitelist[plr.UserId] = true
                    row.BackgroundColor3 = Theme.Accent
                    row.BackgroundTransparency = 0
                    row.TextColor3 = Theme.BG
                end
                SaveSettings()
            end)
        end
    end
end
_G.LH_RefreshWL = RefreshWhitelistUI
Players.PlayerAdded:Connect(function() task.wait(0.5); RefreshWhitelistUI() end)
Players.PlayerRemoving:Connect(function() task.wait(0.2); RefreshWhitelistUI() end)
task.spawn(function() task.wait(1); RefreshWhitelistUI() end)

CreateSectionHeader(ConfigPage, "MISC")
CreateToggle(ConfigPage, "Noclip", Settings.Noclip, function(s) Settings.Noclip = s end)
CreateActionButton(ConfigPage, "Reset Saved Config", Theme.Danger, function()
    pcall(function()
        if delfile and isfile and isfile(CONFIG_FILE) then delfile(CONFIG_FILE) end
    end)
    pcall(Notify, "Config deleted. Restart script to apply.")
end)

print("[LEGIT HUB V6 + NX] loaded — ESP fix / Silent FOV lock / Apply held")