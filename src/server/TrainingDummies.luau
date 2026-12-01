-- Gegner zum Testen: klassische Roblox-Block-Avatare (R6) mit AK-47 im Anschlag.
-- Drei stehen still, einer läuft hin und her und bleibt ab und zu stehen
-- (wie ein Spieler beim Strafen). Trefferzonen: Kopf, Brust, Arme, Beine.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AK47Model = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AK47Model"))

local TrainingDummies = {}

local RESPAWN_DELAY = 3

local SKIN = Color3.fromRGB(234, 184, 146)
local SHIRT = Color3.fromRGB(52, 64, 92)
local PANTS = Color3.fromRGB(45, 45, 50)
local GLOVE = Color3.fromRGB(70, 70, 75)
local VEST = Color3.fromRGB(78, 88, 62)

local function block(rig: Model, name: string, size: Vector3, color: Color3, cf: CFrame): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = cf
	p.Parent = rig
	return p
end

local function motor(name: string, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame)
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = c1
	m.Parent = part0
end

local function weldTo(base: BasePart, part: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = base
	w.Part1 = part
	w.Parent = part
end

-- Baut einen R6-Block-Avatar, der die AK im Anschlag hält
local function buildAvatar(cframe: CFrame): Model
	local rig = Instance.new("Model")
	rig.Name = "Gegner"

	local root = block(rig, "HumanoidRootPart", Vector3.new(2, 2, 1), SHIRT, cframe)
	root.Transparency = 1
	local torso = block(rig, "Torso", Vector3.new(2, 2, 1), SHIRT, cframe)
	local head = block(rig, "Head", Vector3.new(1.2, 1.2, 1.2), SKIN, cframe * CFrame.new(0, 1.6, 0))
	local rightArm = block(rig, "Right Arm", Vector3.new(1, 2, 1), SHIRT, cframe)
	local leftArm = block(rig, "Left Arm", Vector3.new(1, 2, 1), SHIRT, cframe)
	local rightLeg = block(rig, "Right Leg", Vector3.new(1, 2, 1), PANTS, cframe * CFrame.new(0.5, -2, 0))
	local leftLeg = block(rig, "Left Leg", Vector3.new(1, 2, 1), PANTS, cframe * CFrame.new(-0.5, -2, 0))

	local face = Instance.new("Decal")
	face.Name = "face"
	face.Texture = "rbxasset://textures/face.png"
	face.Face = Enum.NormalId.Front
	face.Parent = head

	-- Gelenke (Arme nach vorne gestreckt, wie beim Zielen)
	motor("RootJoint", root, torso, CFrame.identity, CFrame.identity)
	motor("Neck", torso, head, CFrame.new(0, 1, 0), CFrame.new(0, -0.6, 0))
	motor("Right Shoulder", torso, rightArm, CFrame.new(1.5, 0.5, 0) * CFrame.Angles(math.rad(90), 0, 0), CFrame.new(0, 0.5, 0))
	motor(
		"Left Shoulder",
		torso,
		leftArm,
		CFrame.new(-1.5, 0.5, 0) * CFrame.Angles(0, math.rad(-35), 0) * CFrame.Angles(math.rad(90), 0, 0),
		CFrame.new(0, 0.5, 0)
	)
	motor("Right Hip", torso, rightLeg, CFrame.new(0.5, -1, 0), CFrame.new(0, 1, 0))
	motor("Left Hip", torso, leftLeg, CFrame.new(-0.5, -1, 0), CFrame.new(0, 1, 0))

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.MaxHealth = 100
	humanoid.Health = 100
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	humanoid.Parent = rig
	rig.PrimaryPart = root

	-- Gelenke einmal anwenden, damit Arme & Kopf richtig stehen, bevor wir anschweißen
	rig:PivotTo(cframe)
	for _, m in rig:GetDescendants() do
		if m:IsA("Motor6D") and m.Part0 and m.Part1 then
			(m.Part1 :: BasePart).CFrame = (m.Part0 :: BasePart).CFrame * m.C0 * m.C1:Inverse()
		end
	end

	-- Handschuhe & Schutzweste (zählen als Arm bzw. Brust)
	for _, arm in { rightArm, leftArm } do
		local glove = block(rig, arm.Name .. " Glove", Vector3.new(1.06, 0.55, 1.06), GLOVE, arm.CFrame * CFrame.new(0, -0.75, 0))
		glove:SetAttribute("HitGroup", "Arm")
		glove.CanCollide = false
		glove.Massless = true
		weldTo(arm, glove)
	end
	local vest = block(rig, "Vest", Vector3.new(2.1, 1.4, 1.12), VEST, torso.CFrame * CFrame.new(0, 0.15, 0))
	vest:SetAttribute("HitGroup", "Chest")
	vest.CanCollide = false
	vest.Massless = true
	weldTo(torso, vest)

	-- AK-47 im Anschlag (rechte Hand am Griff)
	local gun = AK47Model.build(false)
	gun.Name = "Waffe"
	gun:PivotTo(torso.CFrame * CFrame.new(0.75, 0.45, -1.75))
	gun.Parent = rig
	if gun.PrimaryPart then
		weldTo(torso, gun.PrimaryPart)
	end

	return rig
end

local function nearestPlayerPosition(from: Vector3): Vector3?
	local best, bestDist = nil, math.huge
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local d = (root.Position - from).Magnitude
			if d < bestDist then
				best, bestDist = root.Position, d
			end
		end
	end
	return best
end

local function spawnDummy(parent: Instance, cframe: CFrame, strafe: boolean)
	local rig = buildAvatar(cframe)
	local hum = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = rig.PrimaryPart :: BasePart
	rig.Parent = parent

	if strafe then
		-- Läuft seitlich hin und her, bleibt manchmal kurz stehen, schaut immer zum Spieler
		hum.WalkSpeed = 14
		hum.AutoRotate = false
		root:SetNetworkOwner(nil)
		local anchor = cframe.Position
		local side = cframe.RightVector
		task.spawn(function()
			local rng = Random.new()
			while hum.Health > 0 and rig.Parent do
				local target = anchor + side * rng:NextNumber(-14, 14)
				hum:MoveTo(target)
				local t0 = os.clock()
				while hum.Health > 0 and rig.Parent and os.clock() - t0 < 2.5 do
					if (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(target.X, 0, target.Z)).Magnitude < 1 then
						break
					end
					local look = nearestPlayerPosition(root.Position)
					if look then
						root.CFrame = CFrame.lookAt(root.Position, Vector3.new(look.X, root.Position.Y, look.Z))
					end
					task.wait(0.05)
				end
				hum:Move(Vector3.zero)
				task.wait(rng:NextNumber(0.1, 0.8)) -- kurz stehen bleiben (genau zielen!)
			end
		end)
	else
		root.Anchored = true
	end

	hum.Died:Connect(function()
		root.Anchored = false
		task.wait(RESPAWN_DELAY)
		rig:Destroy()
		spawnDummy(parent, cframe, strafe)
	end)
end

-- center = Mitte der generierten Arena, lookAt = wohin die Gegner schauen
function TrainingDummies.spawn(center: Vector3, lookAt: Vector3)
	local folder = Instance.new("Folder")
	folder.Name = "TrainingDummies"
	folder.Parent = workspace

	local function at(x: number, z: number): CFrame
		local pos = center + Vector3.new(x, 3, z)
		return CFrame.lookAt(pos, Vector3.new(lookAt.X, pos.Y, lookAt.Z))
	end

	spawnDummy(folder, at(8, -15), false)
	spawnDummy(folder, at(35, 14), false)
	spawnDummy(folder, at(60, -12), false)
	spawnDummy(folder, at(-20, 0), true) -- läuft quer zur Schussrichtung
end

return TrainingDummies
