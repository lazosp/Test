-- Client-seitige Waffe: Eingabe, Fadenkreuz, Munitionsanzeige, Hitmarker und Tracer.
-- Schüsse werden sofort lokal dargestellt und vom Server bestätigt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local matchState = ReplicatedStorage:WaitForChild("MatchState")

local W = Config.Weapon
local player = Players.LocalPlayer
local rng = Random.new()

local ammo = W.MagazineSize
local reloading = false
local reloadRequested = false
local equippedTool: Tool? = nil
local triggerHeld = false
local lastShot = 0
local toolConnections: { RBXScriptConnection } = {}

----------------------------------------------------------------------
-- UI
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "WeaponGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- damit GUI-Koordinaten = Mausposition
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local crosshair = Instance.new("Frame")
crosshair.Name = "Crosshair"
crosshair.BackgroundTransparency = 1
crosshair.Size = UDim2.fromOffset(0, 0)
crosshair.Parent = gui

local function crosshairBar(size: Vector2, offset: Vector2)
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.BackgroundColor3 = Color3.new(1, 1, 1)
	bar.BorderSizePixel = 0
	bar.Size = UDim2.fromOffset(size.X, size.Y)
	bar.Position = UDim2.fromOffset(offset.X, offset.Y)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1
	stroke.Transparency = 0.4
	stroke.Parent = bar
	bar.Parent = crosshair
end
crosshairBar(Vector2.new(2, 8), Vector2.new(0, -9))
crosshairBar(Vector2.new(2, 8), Vector2.new(0, 9))
crosshairBar(Vector2.new(8, 2), Vector2.new(-9, 0))
crosshairBar(Vector2.new(8, 2), Vector2.new(9, 0))
crosshairBar(Vector2.new(2, 2), Vector2.new(0, 0))

local hitmarker = Instance.new("TextLabel")
hitmarker.AnchorPoint = Vector2.new(0.5, 0.5)
hitmarker.Size = UDim2.fromOffset(40, 40)
hitmarker.BackgroundTransparency = 1
hitmarker.Font = Enum.Font.GothamBlack
hitmarker.TextSize = 34
hitmarker.Text = "X"
hitmarker.Visible = false
hitmarker.Parent = crosshair

local ammoLabel = Instance.new("TextLabel")
ammoLabel.AnchorPoint = Vector2.new(1, 1)
ammoLabel.Position = UDim2.new(1, -30, 1, -30)
ammoLabel.Size = UDim2.fromOffset(260, 60)
ammoLabel.BackgroundTransparency = 1
ammoLabel.Font = Enum.Font.GothamBlack
ammoLabel.TextSize = 42
ammoLabel.TextXAlignment = Enum.TextXAlignment.Right
ammoLabel.TextColor3 = Color3.new(1, 1, 1)
local ammoStroke = Instance.new("UIStroke")
ammoStroke.Thickness = 2
ammoStroke.Parent = ammoLabel
ammoLabel.Parent = gui

local function updateAmmoLabel()
	if reloading then
		ammoLabel.Text = "NACHLADEN..."
		ammoLabel.TextColor3 = Color3.fromRGB(255, 200, 60)
	else
		ammoLabel.Text = ammo .. " / " .. W.MagazineSize
		ammoLabel.TextColor3 = if ammo <= W.MagazineSize * 0.25 then Color3.fromRGB(255, 90, 90) else Color3.new(1, 1, 1)
	end
end
updateAmmoLabel()

local hitToken = 0
local function showHitmarker(headshot: boolean, killed: boolean)
	hitToken += 1
	local token = hitToken
	hitmarker.TextColor3 = if killed
		then Color3.fromRGB(255, 60, 60)
		elseif headshot then Color3.fromRGB(255, 200, 60)
		else Color3.new(1, 1, 1)
	hitmarker.TextSize = if killed then 44 else 34
	hitmarker.Visible = true
	task.delay(if killed then 0.4 else 0.15, function()
		if hitToken == token then
			hitmarker.Visible = false
		end
	end)
end

----------------------------------------------------------------------
-- Effekte
----------------------------------------------------------------------

local function drawTracer(from: Vector3, to: Vector3, color: Color3)
	local distance = (to - from).Magnitude
	if distance < 0.1 then
		return
	end
	local beam = Instance.new("Part")
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = color
	beam.Size = Vector3.new(0.08, 0.08, distance)
	beam.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -distance / 2)
	beam.Parent = workspace
	Debris:AddItem(beam, 0.06)

	local spark = Instance.new("Part")
	spark.Shape = Enum.PartType.Ball
	spark.Anchored = true
	spark.CanCollide = false
	spark.CanQuery = false
	spark.CanTouch = false
	spark.CastShadow = false
	spark.Material = Enum.Material.Neon
	spark.Color = color
	spark.Size = Vector3.new(0.4, 0.4, 0.4)
	spark.Position = to
	spark.Parent = workspace
	Debris:AddItem(spark, 0.1)
end

----------------------------------------------------------------------
-- Schießen
----------------------------------------------------------------------

local function applySpread(direction: Vector3): Vector3
	if W.Spread <= 0 then
		return direction
	end
	local angle = rng:NextNumber(0, math.pi * 2)
	local radius = rng:NextNumber(0, W.Spread)
	local cf = CFrame.lookAt(Vector3.zero, direction) * CFrame.Angles(math.sin(angle) * radius, math.cos(angle) * radius, 0)
	return cf.LookVector
end

local function requestReload()
	if equippedTool and not reloading and not reloadRequested and ammo < W.MagazineSize then
		reloadRequested = true
		Remotes.Reload:FireServer()
	end
end

local function shoot()
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not char or not head or not equippedTool then
		return
	end
	local camera = workspace.CurrentCamera

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }

	-- 1) Wohin zielt die Kamera (Maus / Bildschirmmitte)?
	local mouse = UserInputService:GetMouseLocation()
	local camRay = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local camHit = workspace:Raycast(camRay.Origin, camRay.Direction * W.Range, params)
	local aimPoint = if camHit then camHit.Position else camRay.Origin + camRay.Direction * W.Range

	-- 2) Schuss vom Kopf aus in diese Richtung (+ Streuung)
	local origin = head.Position
	local direction = applySpread((aimPoint - origin).Unit)
	Remotes.Fire:FireServer(origin, direction)

	-- 3) Sofortiges lokales Feedback
	local result = workspace:Raycast(origin, direction * W.Range, params)
	local hitPos = if result then result.Position else origin + direction * W.Range
	local handle = equippedTool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle") :: Attachment?
	drawTracer(if muzzle then muzzle.WorldPosition else origin, hitPos, W.Color)

	camera.CFrame *= CFrame.Angles(math.rad(W.Recoil), 0, 0)

	ammo -= 1
	lastShot = os.clock()
	updateAmmoLabel()
end

----------------------------------------------------------------------
-- Ausrüsten
----------------------------------------------------------------------

local function setEquipped(tool: Tool?)
	for _, conn in toolConnections do
		conn:Disconnect()
	end
	table.clear(toolConnections)

	equippedTool = tool
	triggerHeld = false
	gui.Enabled = tool ~= nil
	UserInputService.MouseIconEnabled = tool == nil

	if tool then
		table.insert(toolConnections, tool.Activated:Connect(function()
			triggerHeld = true
		end))
		table.insert(toolConnections, tool.Deactivated:Connect(function()
			triggerHeld = false
		end))
	end
end

local function onCharacter(char: Model)
	setEquipped(nil)
	char.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child.Name == W.Name then
			setEquipped(child)
		end
	end)
	char.ChildRemoved:Connect(function(child)
		if child == equippedTool then
			setEquipped(nil)
		end
	end)
	local existing = char:FindFirstChild(W.Name)
	if existing and existing:IsA("Tool") then
		setEquipped(existing)
	end
end

player.CharacterAdded:Connect(onCharacter)
if player.Character then
	onCharacter(player.Character)
end

----------------------------------------------------------------------
-- Eingabe & Loop
----------------------------------------------------------------------

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not gameProcessed and input.KeyCode == Enum.KeyCode.R then
		requestReload()
	end
end)

RunService.RenderStepped:Connect(function()
	if not equippedTool then
		return
	end
	local mouse = UserInputService:GetMouseLocation()
	crosshair.Position = UDim2.fromOffset(mouse.X, mouse.Y)

	if triggerHeld and matchState:GetAttribute("State") == "Round" and not reloading then
		if ammo <= 0 then
			requestReload()
		elseif os.clock() - lastShot >= W.FireInterval then
			shoot()
			if not W.Automatic then
				triggerHeld = false
			end
		end
	end
end)

----------------------------------------------------------------------
-- Server-Nachrichten
----------------------------------------------------------------------

Remotes.Ammo.OnClientEvent:Connect(function(newAmmo: number, isReloading: boolean)
	ammo = newAmmo
	reloading = isReloading
	reloadRequested = false
	updateAmmoLabel()
end)

Remotes.HitConfirm.OnClientEvent:Connect(showHitmarker)

Remotes.Tracer.OnClientEvent:Connect(function(from: Vector3, to: Vector3)
	drawTracer(from, to, Color3.fromRGB(255, 120, 80))
end)
