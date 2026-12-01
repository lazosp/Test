-- Visuelle Effekte: Leuchtspur, Einschusslöcher, Funken, Treffer am Körper, Sounds.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local B = Config.Blood

local Effects = {}

local folder = Instance.new("Folder")
folder.Name = "ClientEffects"
folder.Parent = workspace

local function effectPart(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Kurze Leuchtspur. Wie bei echten Leuchtspurgeschossen nur ein Teilstück der Flugbahn.
function Effects.tracer(from: Vector3, to: Vector3)
	local distance = (to - from).Magnitude
	if distance < 1 then
		return
	end
	local length = math.min(distance * 0.6, 14)
	local startOffset = math.random() * (distance - length)
	local direction = (to - from).Unit
	local a = from + direction * startOffset
	local b = a + direction * length

	local beam = effectPart()
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(255, 215, 140)
	beam.Transparency = 0.2
	beam.Size = Vector3.new(0.05, 0.05, length)
	beam.CFrame = CFrame.lookAt((a + b) / 2, b)
	beam.Parent = folder
	Debris:AddItem(beam, 0.035)
end

-- ── Blut ─────────────────────────────────────────────────────────────
local rng = Random.new()
local BLOOD = Color3.fromRGB(105, 6, 6)
local splats: { { BasePart } } = {}

-- Raycasts für Blutflecken sollen keine Charaktere treffen
local function worldOnlyParams(): RaycastParams
	local exclude: { Instance } = { folder, workspace.CurrentCamera }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local dummies = workspace:FindFirstChild("TrainingDummies")
	if dummies then
		table.insert(exclude, dummies)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	return params
end

-- Unregelmäßiger Blutfleck aus mehreren überlappenden Scheiben, liegt flach auf der Fläche
local function addSplat(position: Vector3, normal: Vector3, size: number)
	local base = CFrame.lookAt(position + normal * 0.012, position + normal * 2)
	local parts = {}
	for i = 1, rng:NextInteger(3, 5) do
		local disc = effectPart()
		disc.Shape = Enum.PartType.Cylinder
		local r = size * rng:NextNumber(0.35, 1)
		disc.Size = Vector3.new(0.02 + i * 0.003, r, r)
		disc.CFrame = base
			* CFrame.new(rng:NextNumber(-0.4, 0.4) * size, rng:NextNumber(-0.4, 0.4) * size, 0)
			* CFrame.Angles(0, math.rad(90), 0)
		local shade = rng:NextNumber(0.75, 1.1)
		disc.Color = Color3.new(BLOOD.R * shade, BLOOD.G * shade, BLOOD.B * shade)
		disc.Material = Enum.Material.SmoothPlastic
		disc.Reflectance = 0.05
		disc.Parent = folder
		table.insert(parts, disc)
	end
	table.insert(splats, parts)
	if #splats > B.MaxSplats then
		for _, part in table.remove(splats, 1) :: { BasePart } do
			part:Destroy()
		end
	end
	task.delay(B.SplatLifetime, function()
		for _, part in parts do
			if part.Parent then
				TweenService:Create(part, TweenInfo.new(2), { Transparency = 1 }):Play()
				Debris:AddItem(part, 2.1)
			end
		end
	end)
end

-- Treffer an einem Körper: Sprühnebel, fliegende Tropfen, Flecken an Wand & Boden
function Effects.blood(position: Vector3, direction: Vector3?)
	if not B.Enabled then
		return
	end
	local dir = if direction and direction.Magnitude > 0 then direction.Unit else Vector3.new(0, 0, -1)

	-- Sprühnebel (dehnt sich kurz aus und verblasst)
	local mist = effectPart()
	mist.Shape = Enum.PartType.Ball
	mist.Material = Enum.Material.SmoothPlastic
	mist.Color = BLOOD
	mist.Transparency = 0.35
	mist.Size = Vector3.new(0.3, 0.3, 0.3)
	mist.Position = position + dir * 0.2
	mist.Parent = folder
	TweenService:Create(mist, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(1.3, 1.3, 1.3),
		Transparency = 1,
	}):Play()
	Debris:AddItem(mist, 0.2)

	-- Tropfen fliegen in Schussrichtung weiter und fallen runter
	for _ = 1, B.Droplets do
		local drop = Instance.new("Part")
		local s = rng:NextNumber(0.06, 0.14)
		drop.Size = Vector3.new(s, s, s * 1.6)
		drop.Color = BLOOD
		drop.Material = Enum.Material.SmoothPlastic
		drop.CanCollide = false
		drop.CanQuery = false
		drop.CanTouch = false
		drop.CastShadow = false
		drop.Position = position
		drop.Parent = folder
		local spread = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.5, 1), rng:NextNumber(-1, 1)) * 0.6
		drop.AssemblyLinearVelocity = (dir + spread).Unit * rng:NextNumber(6, 16) + Vector3.new(0, 2, 0)
		Debris:AddItem(drop, 0.9)
	end

	local params = worldOnlyParams()
	-- Spritzer an der Wand hinter dem Gegner
	local wall = workspace:Raycast(position + dir * 0.3, dir * 10, params)
	if wall then
		addSplat(wall.Position, wall.Normal, rng:NextNumber(0.7, 1.4))
	end
	-- Fleck am Boden unter / leicht hinter dem Treffer
	local floorStart = position + Vector3.new(dir.X, 0, dir.Z) * rng:NextNumber(0.5, 2.5)
	local floor = workspace:Raycast(floorStart, Vector3.new(0, -15, 0), params)
	if floor then
		addSplat(floor.Position, floor.Normal, rng:NextNumber(0.5, 1.1))
	end
end

function Effects.impact(position: Vector3, normal: Vector3?, hitCharacter: boolean, direction: Vector3?)
	if hitCharacter then
		Effects.blood(position, direction)
		return
	end
	if not normal then
		return
	end

	-- Einschussloch (rund, liegt flach auf der Oberfläche)
	local hole = effectPart()
	hole.Shape = Enum.PartType.Cylinder
	hole.Size = Vector3.new(0.02, 0.16, 0.16)
	hole.CFrame = CFrame.lookAt(position + normal * 0.01, position + normal) * CFrame.Angles(0, math.rad(90), 0)
	hole.Color = Color3.fromRGB(20, 20, 20)
	hole.Material = Enum.Material.SmoothPlastic
	hole.Parent = folder
	Debris:AddItem(hole, 10)

	-- Funken / Staub
	for _ = 1, 3 do
		local spark = effectPart()
		spark.Material = Enum.Material.Neon
		spark.Color = Color3.fromRGB(255, 200, 120)
		spark.Size = Vector3.new(0.05, 0.05, 0.25)
		local dir = (normal + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)).Unit
		spark.CFrame = CFrame.lookAt(position + dir * 0.2, position + dir)
		spark.Parent = folder
		Debris:AddItem(spark, 0.05)
	end
end

-- Leere Patronenhülse (7,62×39, Messing) fliegt aus der Auswurföffnung
local BRASS = Color3.fromRGB(196, 150, 62)
function Effects.shell(position: Vector3, velocity: Vector3)
	local shell = Instance.new("Part")
	shell.Name = "Shell"
	shell.Shape = Enum.PartType.Cylinder
	shell.Size = Vector3.new(0.14, 0.045, 0.045)
	shell.CFrame = CFrame.new(position) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	shell.Color = BRASS
	shell.Material = Enum.Material.Metal
	shell.Reflectance = 0.15
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CanCollide = false -- erst kurz später, damit sie nicht am eigenen Körper hängen bleibt
	shell.CastShadow = false
	shell.Massless = false
	shell.Parent = folder
	shell.AssemblyLinearVelocity = velocity
	shell.AssemblyAngularVelocity = Vector3.new(math.random(-25, 25), math.random(-25, 25), math.random(-40, 40))
	task.delay(0.15, function()
		if shell.Parent then
			shell.CanCollide = true
		end
	end)
	Debris:AddItem(shell, 3)
end

-- Mündungsfeuer an der Waffe eines anderen Spielers
function Effects.worldFlash(muzzle: Attachment)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 180, 90)
	light.Brightness = 4
	light.Range = 10
	light.Parent = muzzle
	Debris:AddItem(light, 0.04)
end

function Effects.sound(soundId: string, parent: Instance, volume: number?)
	if soundId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.6
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, 4)
end

-- Sound an einer Position in der Welt (für Schüsse anderer Spieler)
function Effects.soundAt(soundId: string, position: Vector3, volume: number?)
	if soundId == "" then
		return
	end
	local anchor = effectPart()
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Position = position
	anchor.Parent = folder
	Effects.sound(soundId, anchor, volume)
	Debris:AddItem(anchor, 4)
end

return Effects
