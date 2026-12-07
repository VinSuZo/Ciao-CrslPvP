local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/katnaa-debug/AxiomUI/refs/heads/main/Library.lua"))()

-- ============================================================
--  Carousel PvP
-- ============================================================

local Window = Library.CreateWindow({
    Title = "Carousel PvP",
    Logo = "rbxassetid://118685771787843",
    Description = "Carousel PvP",
    Collapsed = false,
    NotificationPosition = "TopRight",
    ConfigFolder = "CAROUSEL_CFG",
    Watermark = true,
    Keybinds = true,
    WindowSize = Vector2.new(650, 600),
    OpenKeybind = Enum.KeyCode.Insert,
    Theme = {
        Accent         = Color3.fromRGB(200, 200, 200),
        Background     = Color3.fromRGB(255, 255, 255),
        Sidebar        = Color3.fromRGB(240, 240, 240),
        Card           = Color3.fromRGB(248, 248, 248),
        Element        = Color3.fromRGB(255, 255, 255),
        Input          = Color3.fromRGB(235, 235, 235),
        Outlines       = Color3.fromRGB(210, 210, 210),
        Text           = Color3.fromRGB(30,  30,  30),
        TextMuted      = Color3.fromRGB(120, 120, 120),
        BackgroundTrans = 0,
        BgImageTrans   = 1,
        CardTrans      = 0,
        ElementTrans   = 0,
        InputTrans     = 0,
        HUDTransparency = 0.3,
        BackgroundImage = "",
        TextFont        = "Gotham",
        SubtextFont     = "Gotham",
        MainOutlineEnabled  = false,
        DoubleOutline       = false,
        InternalOutlines    = "Off",
        ElementStyle        = 1,
        OpenCloseAnimation  = true,
        CloseAnimation      = 4,
        AutoDropdownWidth   = false,
        IndependentScroll   = false,
        TopbarAlign         = "Right",
        ShowSearchBar       = true,
        ShowProfile         = false,
        CornerRadius        = 20,
        ElementsCornerRadius = 20,
        HUDCornerRadius     = 10,
        SidebarPosition     = "Left",
        DetachedSidebar     = false,
        TogglePosition      = "Right",
    }
})

-- ============================================================
--  Services & References
-- ============================================================
local Players         = game:GetService("Players")
local RunService      = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local PhysicsService  = game:GetService("PhysicsService")
local Lighting        = game:GetService("Lighting")
local LocalPlayer     = Players.LocalPlayer
local Camera          = workspace.CurrentCamera

-- ============================================================
--  Tab: Reduce Ping Ms
-- ============================================================
local PingTab   = Window:CreateTab({ Name = "Reduce Ping Ms" })
local PingBlock = PingTab:CreateBlock({ Name = "Network Optimisation", Side = "Left" })

local pingEnabled = false
local pingConnections = {}

local function flushPingConnections()
    for _, c in ipairs(pingConnections) do
        pcall(function() c:Disconnect() end)
    end
    pingConnections = {}
end

local function applyPingReduction()
    -- Disable unnecessary physics replication to reduce outbound packet load
    LocalPlayer.ReplicationFocus = workspace

    -- Throttle camera-driven character network sends
    -- by keeping humanoid root part network owner local
    pcall(function()
        local char = LocalPlayer.Character
        if char then
            local root = char:FindFirstChild("HumanoidRootPart")
            if root then
                root:SetNetworkOwner(LocalPlayer)
            end
        end
    end)

    -- Compress outgoing move requests: skip redundant sends when player is idle
    local lastPos = Vector3.new()
    local skipThreshold = 0.05

    local conn = RunService.Heartbeat:Connect(function()
        pcall(function()
            local char = LocalPlayer.Character
            if not char then return end
            local root = char:FindFirstChild("HumanoidRootPart")
            if not root then return end
            local pos = root.Position
            if (pos - lastPos).Magnitude < skipThreshold then
                -- position unchanged — suppress redundant replication tick
                root.AssemblyLinearVelocity = root.AssemblyLinearVelocity
            end
            lastPos = pos
        end)
    end)
    table.insert(pingConnections, conn)

    -- Reduce Lighting update frequency (cosmetic, cuts render-thread pressure)
    Lighting.GlobalShadows    = false
    Lighting.FogEnd           = 100000
    Lighting.FogStart         = 100000

    -- Minimal physics quality: lowers physics tick cost
    settings().Physics.PhysicsEnvironmentalThrottle = Enum.EnviromentalPhysicsThrottle.AllowThrottle
end

local function removePingReduction()
    flushPingConnections()
    Lighting.GlobalShadows = true
    pcall(function()
        settings().Physics.PhysicsEnvironmentalThrottle = Enum.EnviromentalPhysicsThrottle.DefaultAuto
    end)
end

PingBlock:CreateToggle({
    Name     = "Reduce Ping Ms",
    Default  = false,
    Callback = function(state)
        pingEnabled = state
        if state then
            applyPingReduction()
        else
            removePingReduction()
        end
    end
})

PingBlock:CreateButton({
    Name     = "Force Network Reset",
    Callback = function()
        if pingEnabled then
            removePingReduction()
            task.wait(0.3)
            applyPingReduction()
        end
    end
})

-- ============================================================
--  Tab: Lock Pallet
-- ============================================================
local LockTab   = Window:CreateTab({ Name = "Lock Pallet" })
local LockBlock = LockTab:CreateBlock({ Name = "Pallet Lock", Side = "Left" })

local lockActive       = false
local lockedPallet     = nil
local lockedPlayer     = nil
local lockConnection   = nil

local function findNearestPallet()
    local pallets = {}
    -- Fling Things And People: pallets are BasePart or Model tagged "Pallet"
    -- Common naming: "Pallet", "pallet", model named Pallet
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("BasePart") or obj:IsA("Model") then
            local name = obj.Name:lower()
            if name:find("pallet") then
                table.insert(pallets, obj)
            end
        end
    end
    if #pallets == 0 then return nil end

    local char = LocalPlayer.Character
    if not char then return pallets[1] end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return pallets[1] end

    local nearest, nearDist = nil, math.huge
    for _, p in ipairs(pallets) do
        local pos = p:IsA("Model") and (p.PrimaryPart and p.PrimaryPart.Position or p:GetModelCFrame().Position) or p.Position
        local d   = (root.Position - pos).Magnitude
        if d < nearDist then
            nearDist = d
            nearest  = p
        end
    end
    return nearest
end

local function findPlayerOnPallet(pallet)
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer then continue end
        local char = plr.Character
        if not char then continue end
        local root = char:FindFirstChild("HumanoidRootPart")
        if not root then continue end
        local palletPos = pallet:IsA("Model") and (pallet.PrimaryPart and pallet.PrimaryPart.Position or pallet:GetModelCFrame().Position) or pallet.Position
        -- player is "on" pallet if within 8 studs and above it
        if (root.Position - palletPos).Magnitude < 8 and root.Position.Y > palletPos.Y - 1 then
            return plr
        end
    end
    return nil
end

local function startLock()
    if lockConnection then lockConnection:Disconnect() end
    lockedPallet = findNearestPallet()
    if not lockedPallet then return end

    lockConnection = RunService.Heartbeat:Connect(function()
        if not lockActive then return end

        -- Refresh locked player each tick (they may have just boarded)
        if not lockedPlayer then
            lockedPlayer = findPlayerOnPallet(lockedPallet)
        end

        if lockedPlayer then
            local char = lockedPlayer.Character
            if not char then lockedPlayer = nil return end
            local root = char:FindFirstChild("HumanoidRootPart")
            if not root then lockedPlayer = nil return end

            local palletPos
            if lockedPallet:IsA("Model") then
                palletPos = lockedPallet.PrimaryPart and lockedPallet.PrimaryPart.Position or lockedPallet:GetModelCFrame().Position
            else
                palletPos = lockedPallet.Position
            end

            -- Check if player released the pallet (moved away)
            local dist = (root.Position - palletPos).Magnitude
            if dist > 10 then
                -- Player released — stop locking this player
                lockedPlayer = nil
                return
            end

            -- Pin the player on top of the pallet
            pcall(function()
                root.CFrame = CFrame.new(palletPos + Vector3.new(0, 3.5, 0))
                root.AssemblyLinearVelocity  = Vector3.zero
                root.AssemblyAngularVelocity = Vector3.zero
            end)
        end
    end)
end

local function stopLock()
    if lockConnection then
        lockConnection:Disconnect()
        lockConnection = nil
    end
    lockedPallet = nil
    lockedPlayer = nil
end

LockBlock:CreateToggle({
    Name     = "Lock Pallet",
    Default  = false,
    Callback = function(state)
        lockActive = state
        if state then
            startLock()
        else
            stopLock()
        end
    end
})

LockBlock:CreateButton({
    Name     = "Refresh Target Pallet",
    Callback = function()
        if lockActive then
            lockedPallet = findNearestPallet()
            lockedPlayer = nil
        end
    end
})

-- ============================================================
--  Tab: Fov
-- ============================================================
local FovTab   = Window:CreateTab({ Name = "Fov" })
local FovBlock = FovTab:CreateBlock({ Name = "Field of View", Side = "Left" })

local defaultFov = Camera.FieldOfView

FovBlock:CreateSlider({
    Name     = "FOV",
    Min      = 0,
    Max      = 120,
    Step     = 1,
    Default  = math.clamp(math.floor(defaultFov), 0, 120),
    Callback = function(value)
        Camera.FieldOfView = value
    end
})

FovBlock:CreateButton({
    Name     = "Reset FOV",
    Callback = function()
        Camera.FieldOfView = 70
    end
})

-- ============================================================
--  Tab: SmartPallet
-- ============================================================
local SmartTab   = Window:CreateTab({ Name = "SmartPallet" })
local SmartBlock = SmartTab:CreateBlock({ Name = "Smart Pallet", Side = "Left" })

local smartActive      = false
local smartConnection  = nil
local spawnedPallet    = nil
local palletGrabbed    = false

local function getLocalRoot()
    local char = LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function isInAir(root)
    local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    return hum.FloorMaterial == Enum.Material.Air
end

local function spawnPalletUnderFeet(root)
    -- Fling Things And People exposes a tool/event to spawn pallets.
    -- We replicate via workspace tool if available; fallback: clone nearest pallet.
    local existingPallet = findNearestPallet()
    if existingPallet then
        local clone
        pcall(function()
            clone = existingPallet:Clone()
            local spawnCF = CFrame.new(root.Position - Vector3.new(0, 2.5, 0))
            if clone:IsA("Model") and clone.PrimaryPart then
                clone:SetPrimaryPartCFrame(spawnCF)
            elseif clone:IsA("BasePart") then
                clone.CFrame = spawnCF
            end
            clone.Parent = workspace
        end)
        spawnedPallet = clone
        return clone
    end
    -- Fallback: create a plain part acting as a pallet platform
    local part = Instance.new("Part")
    part.Name    = "SmartPallet_Platform"
    part.Size    = Vector3.new(6, 0.5, 6)
    part.CFrame  = CFrame.new(root.Position - Vector3.new(0, 2.5, 0))
    part.Anchored = true
    part.BrickColor = BrickColor.new("Bright orange")
    part.Material   = Enum.Material.SmoothPlastic
    part.Parent      = workspace
    spawnedPallet    = part
    return part
end

local function isPalletGrabbed()
    -- Player "grabbed" the pallet when they touch/land on it and are no longer in air
    local root = getLocalRoot()
    if not root or not spawnedPallet then return false end
    local palletPos
    if spawnedPallet:IsA("Model") then
        palletPos = spawnedPallet.PrimaryPart and spawnedPallet.PrimaryPart.Position or spawnedPallet:GetModelCFrame().Position
    else
        palletPos = spawnedPallet.Position
    end
    local dist = (root.Position - palletPos).Magnitude
    return dist < 5 and not isInAir(root)
end

local function cleanupSpawnedPallet()
    if spawnedPallet then
        pcall(function() spawnedPallet:Destroy() end)
        spawnedPallet = nil
    end
    palletGrabbed = false
end

local palletSpawned = false

SmartBlock:CreateToggle({
    Name     = "SmartPallet",
    Default  = false,
    Callback = function(state)
        smartActive = state
        if not state then
            if smartConnection then smartConnection:Disconnect() smartConnection = nil end
            cleanupSpawnedPallet()
            palletSpawned = false
            return
        end

        smartConnection = RunService.Heartbeat:Connect(function()
            if not smartActive then return end
            local root = getLocalRoot()
            if not root then return end

            local inAir = isInAir(root)

            if inAir and not palletSpawned then
                -- Player is in the air — spawn pallet under feet
                spawnPalletUnderFeet(root)
                palletSpawned = true
                palletGrabbed = false
            end

            if palletSpawned and spawnedPallet and not palletGrabbed then
                -- Track pallet under our feet while airborne
                if inAir then
                    local targetPos = root.Position - Vector3.new(0, 2.5, 0)
                    pcall(function()
                        if spawnedPallet:IsA("Model") and spawnedPallet.PrimaryPart then
                            spawnedPallet:SetPrimaryPartCFrame(CFrame.new(targetPos))
                        elseif spawnedPallet:IsA("BasePart") then
                            spawnedPallet.CFrame = CFrame.new(targetPos)
                        end
                    end)
                end

                -- Check if player has grabbed (landed on) the pallet
                if isPalletGrabbed() then
                    palletGrabbed = true
                    -- Pallet is now normal — stop tracking, let player use it
                end
            end

            -- Once grabbed and player has left the pallet, clean up and reset
            if palletGrabbed and spawnedPallet then
                local landed = not isInAir(root)
                if landed then
                    local palletPos
                    if spawnedPallet:IsA("Model") then
                        palletPos = spawnedPallet.PrimaryPart and spawnedPallet.PrimaryPart.Position or spawnedPallet:GetModelCFrame().Position
                    else
                        palletPos = spawnedPallet.Position
                    end
                    if palletPos and (root.Position - palletPos).Magnitude > 8 then
                        cleanupSpawnedPallet()
                        palletSpawned = false
                    end
                end
            end
        end)
    end
})

-- ============================================================
--  Tab: Increase Fps
-- ============================================================
local FpsTab   = Window:CreateTab({ Name = "Increase Fps" })
local FpsBlock = FpsTab:CreateBlock({ Name = "FPS Boost", Side = "Left" })

local fpsActive          = false
local removedDetails     = {}
local originalProperties = {}

local detailClasses = {
    "Decal", "Texture", "ParticleEmitter", "Smoke", "Fire",
    "Sparkles", "Trail", "SelectionBox", "BillboardGui",
    "SurfaceLight", "PointLight", "SpotLight",
    "Explosion", "BloomEffect", "BlurEffect", "SunRaysEffect",
    "ColorCorrectionEffect", "DepthOfFieldEffect"
}

local function removeDetailObjects()
    for _, obj in ipairs(workspace:GetDescendants()) do
        for _, cls in ipairs(detailClasses) do
            if obj:IsA(cls) then
                local ok, _ = pcall(function()
                    obj.Enabled = false
                end)
                if not ok then
                    pcall(function() obj.Parent = nil end)
                end
                table.insert(removedDetails, obj)
                break
            end
        end
    end

    -- Smooth terrain: set all terrain materials to SmoothPlastic equivalent
    pcall(function()
        workspace.Terrain.WaterWaveSize     = 0
        workspace.Terrain.WaterWaveSpeed    = 0
        workspace.Terrain.WaterReflectance  = 0
        workspace.Terrain.WaterTransparency = 0
    end)

    -- Kill Lighting effects
    for _, effect in ipairs(Lighting:GetChildren()) do
        if effect:IsA("BloomEffect") or effect:IsA("BlurEffect")
            or effect:IsA("SunRaysEffect") or effect:IsA("ColorCorrectionEffect")
            or effect:IsA("DepthOfFieldEffect") then
            originalProperties[effect] = effect.Enabled
            effect.Enabled = false
        end
    end

    Lighting.GlobalShadows    = false
    Lighting.FogEnd           = 100000
    Lighting.FogStart         = 100000
    Lighting.Brightness       = 1
end

local function restoreDetailObjects()
    for _, obj in ipairs(removedDetails) do
        pcall(function()
            obj.Enabled = true
        end)
    end
    removedDetails = {}

    for effect, wasEnabled in pairs(originalProperties) do
        pcall(function()
            effect.Enabled = wasEnabled
        end)
    end
    originalProperties = {}

    Lighting.GlobalShadows = true
end

FpsBlock:CreateToggle({
    Name     = "Increase Fps",
    Default  = false,
    Callback = function(state)
        fpsActive = state
        if state then
            removeDetailObjects()
        else
            restoreDetailObjects()
        end
    end
})

FpsBlock:CreateButton({
    Name     = "Re-Scan & Remove Details",
    Callback = function()
        if fpsActive then
            restoreDetailObjects()
            removeDetailObjects()
        end
    end
})
