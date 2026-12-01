-- First-Person-Viewmodel: AK-47 mit Händen, die an der Kamera hängt.
-- Animationen (alles prozedural, keine Assets nötig):
--   Ziehen beim Spawnen, Wackeln beim Laufen, Nachziehen bei Mausbewegung,
--   federnder Rückstoß, Verschluss fährt zurück, Mündungsfeuer mit Rauch, Nachladen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local AK47Model = require(Shared:WaitForChild("AK47Model"))

local W = Config.Weapon
local RUN_SPEED = Config.Movement.RunSpeed

-- Position des Griffs relativ zur Kamera
-- (rechts unten, leicht zur Bildmitte gedreht, damit man die Seite der Waffe sieht)
local BASE_OFFSET = CFrame.new(0.7, -0.72, -1.25) * CFrame.Angles(0, math.rad(6), 0)
-- Beim Blender-Modell kommt die Position aus AK47MeshData (gleich wie im Vorschau-Render)
local MeshData = require(Shared:WaitForChild("AK47MeshData"))
local MESH_OFFSET = CFrame.new(MeshData.ViewmodelOffset)
	* CFrame.Angles(0, math.rad(MeshData.ViewmodelYaw), math.rad(MeshData.ViewmodelRoll))
local offset = BASE_OFFSET

local GLOVE = Color3.fromRGB(30, 30, 32)
local SLEEVE = Color3.fromRGB(70, 78, 58)

local Viewmodel = {}

local random = Random.new()

local model: Model? = nil
local magParts: { BasePart } = {}
local flash: BasePart? = nil
local flashLight: PointLight? = nil
local flashUntil = 0

local sway = Vector2.zero
local bobTime = 0
local bobAmount = 0
local equipStart = 0

-- Feder für den Rückstoß: schlägt beim Schuss aus und schwingt gedämpft zurück
local function newSpring(stiffness: number, damping: number)
	return { x = Vector3.zero, v = Vector3.zero, k = stiffness, d = damping }
end
local function stepSpring(spring, dt: number)
	local steps = math.max(1, math.ceil(dt / (1 / 240)))
	local h = dt / steps
	for _ = 1, steps do
		local a = -spring.k * spring.x - spring.d * spring.v
		spring.v += a * h
		spring.x += spring.v * h
	end
	return spring.x
end
local recoilPos = newSpring(260, 22) -- Verschiebung (Studs)
local recoilRot = newSpring(220, 18) -- Drehung (Radiant: Nicken, Gieren, Rollen)

-- Verschluss
local BOLT_TRAVEL = 0.38 -- Studs (~11 cm wie beim Original)
local bolt: BasePart? = nil
local boltBase = CFrame.identity
local lastShot = -1

-- Mündungsfeuer: mehrere Neon-Zacken (Stern) + Licht + Rauch
local flashParts: { BasePart } = {}
local smoke: ParticleEmitter? = nil

-- Unterarm als Quader zwischen zwei Punkten
local function limb(parent: Model, name: string, from: Vector3, to: Vector3, thickness: number, color: Color3)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(thickness, thickness, (to - from).Magnitude)
	part.CFrame = CFrame.lookAt((from + to) / 2, to)
	part.Color = color
	part.Material = Enum.Material.Fabric
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
end

local function hand(parent: Model, name: string, at: Vector3, rotation: CFrame)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(0.22, 0.24, 0.3)
	part.CFrame = CFrame.new(at) * rotation
	part.Color = GLOVE
	part.Material = Enum.Material.Fabric
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
end

local function build(): Model
	local vm = AK47Model.build(true)
	vm.Name = "Viewmodel"

	-- Rechte Hand am Pistolengriff, linke am Handschutz
	local grip = AK47Model.GRIP_POINT
	local guard = AK47Model.getLeftHandPoint(vm)
	local arms = AK47Model.buildArms(vm)
	if arms then
		arms.Parent = vm -- realistische Hände aus Blender
	else
		hand(vm, "RightHand", grip + Vector3.new(0.03, -0.02, 0.02), CFrame.Angles(math.rad(-15), 0, 0))
		limb(vm, "RightForearm", grip + Vector3.new(0.06, -0.1, 0.12), grip + Vector3.new(0.45, -1.3, 1.0), 0.3, SLEEVE)
		hand(vm, "LeftHand", guard + Vector3.new(-0.04, -0.08, 0), CFrame.Angles(0, 0, math.rad(20)))
		limb(vm, "LeftForearm", guard + Vector3.new(-0.08, -0.15, 0.1), guard + Vector3.new(-0.6, -1.1, 0.95), 0.3, SLEEVE)
	end
	offset = if AK47Model.usesMeshModel() then MESH_OFFSET else BASE_OFFSET

	-- Mündungsfeuer: Kern + drei Zacken im Stern, alle unsichtbar bis zum Schuss
	local muzzleAttachment = AK47Model.getMuzzle(vm)
	local muzzlePoint = if muzzleAttachment then muzzleAttachment.WorldPosition else AK47Model.MUZZLE_POINT
	table.clear(flashParts)
	local function flashPart(name: string, size: Vector3, cf: CFrame, color: Color3): Part
		local f = Instance.new("Part")
		f.Name = name
		f.Size = size
		f.CFrame = cf
		f.Color = color
		f.Material = Enum.Material.Neon
		f.Transparency = 1
		f.Anchored = true
		f.CanCollide = false
		f.CanQuery = false
		f.CanTouch = false
		f.CastShadow = false
		f.Parent = vm
		table.insert(flashParts, f)
		return f
	end
	local core = flashPart("Flash", Vector3.new(0.22, 0.22, 0.45), CFrame.new(muzzlePoint + Vector3.new(0, 0, -0.2)), Color3.fromRGB(255, 230, 160))
	for i = 0, 2 do
		flashPart(
			"FlashProng",
			Vector3.new(0.05, 0.55, 0.05),
			CFrame.new(muzzlePoint + Vector3.new(0, 0, -0.12)) * CFrame.Angles(0, 0, math.rad(60 * i)),
			Color3.fromRGB(255, 170, 70)
		)
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 180, 90)
	light.Brightness = 5
	light.Range = 14
	light.Enabled = false
	light.Parent = core
	flash = core
	flashLight = light

	-- Rauch an der Mündung
	if muzzleAttachment then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Enabled = false
		emitter.Lifetime = NumberRange.new(0.5, 0.9)
		emitter.Speed = NumberRange.new(1, 2.5)
		emitter.SpreadAngle = Vector2.new(15, 15)
		emitter.EmissionDirection = Enum.NormalId.Front
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 0.9) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.75), NumberSequenceKeypoint.new(1, 1) })
		emitter.Color = ColorSequence.new(Color3.fromRGB(190, 190, 190))
		emitter.RotSpeed = NumberRange.new(-40, 40)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.LightInfluence = 1
		emitter.Parent = muzzleAttachment
		smoke = emitter
	end

	-- Verschluss merken (Position relativ zum Griff)
	bolt = AK47Model.getBolt(vm)
	if bolt and vm.PrimaryPart then
		boltBase = vm.PrimaryPart.CFrame:ToObjectSpace(bolt.CFrame)
	end

	table.clear(magParts)
	for _, part in vm:GetDescendants() do
		if part:IsA("BasePart") then
			part.CastShadow = false
			if part.Name == "Mag" or part:FindFirstAncestor("Mag") then
				table.insert(magParts, part)
			end
		end
	end
	return vm
end

function Viewmodel.onSpawn()
	if not model then
		model = build()
	end
	equipStart = os.clock()
	recoilPos.x, recoilPos.v = Vector3.zero, Vector3.zero
	recoilRot.x, recoilRot.v = Vector3.zero, Vector3.zero
end

function Viewmodel.onShot()
	-- Federstoß: nach hinten & leicht hoch, zufälliges Gieren/Rollen
	recoilPos.v += Vector3.new(random:NextNumber(-0.4, 0.4), random:NextNumber(0.6, 1.0), random:NextNumber(2.6, 3.2))
	recoilRot.v += Vector3.new(random:NextNumber(1.6, 2.1), random:NextNumber(-0.5, 0.5), random:NextNumber(-1.2, 1.2))
	flashUntil = os.clock() + 0.045
	lastShot = os.clock()
	if smoke then
		smoke:Emit(2)
	end
end

-- Position & Ausrichtung der Auswurföffnung (für Patronenhülsen)
function Viewmodel.getEjectCFrame(): CFrame?
	local eject = model and AK47Model.getEject(model)
	return eject and eject.WorldCFrame
end

function Viewmodel.getMuzzlePosition(): Vector3?
	local muzzle = model and AK47Model.getMuzzle(model)
	return muzzle and muzzle.WorldPosition
end

local function smoothBump(t: number): number
	-- 0 -> 1 -> 0, weich
	return math.sin(math.clamp(t, 0, 1) * math.pi)
end

-- weaponState: Zustand aus WeaponController.getState()
function Viewmodel.update(dt: number, cameraCFrame: CFrame, move, mouseDelta: Vector2, weaponState, visible: boolean)
	local vm = model
	if not vm then
		return
	end
	if not visible then
		vm.Parent = nil
		return
	end
	vm.Parent = workspace.CurrentCamera
	local now = os.clock()

	-- Nachziehen bei Mausbewegung
	local swayTarget = Vector2.new(
		math.clamp(-mouseDelta.X * 0.0016, -0.08, 0.08),
		math.clamp(-mouseDelta.Y * 0.0016, -0.08, 0.08)
	)
	sway = sway:Lerp(swayTarget, math.min(1, dt * 12))

	-- Wackeln beim Laufen
	local speedFraction = if move.grounded then math.clamp(move.speed / RUN_SPEED, 0, 1) else 0
	bobAmount += (speedFraction - bobAmount) * math.min(1, dt * 8)
	bobTime += dt * (4 + move.speed * 0.45)
	local bob = CFrame.new(math.sin(bobTime) * 0.035 * bobAmount, -math.abs(math.cos(bobTime)) * 0.03 * bobAmount, 0)
	local airOffset = if move.grounded then CFrame.identity else CFrame.new(0, -0.04, 0) * CFrame.Angles(math.rad(-3), 0, 0)

	-- Rückstoß (Federn)
	local rp = stepSpring(recoilPos, dt)
	local rr = stepSpring(recoilRot, dt)
	-- (pro Schuss ca. 0,1 Studs nach hinten und ~4,5° nach oben)
	local kickCF = CFrame.new(rp.X, rp.Y, rp.Z) * CFrame.Angles(rr.X, rr.Y, rr.Z)

	-- Ziehen nach dem Spawnen
	local equip = math.clamp((now - equipStart) / W.EquipTime, 0, 1)
	local e = 1 - (1 - equip) ^ 3
	local equipCF = CFrame.new(0, -0.9 * (1 - e), 0.3 * (1 - e)) * CFrame.Angles(math.rad(-50) * (1 - e), 0, 0)

	-- Nachladen: Waffe kippen, Magazin raus & wieder rein
	local reloadCF = CFrame.identity
	local magVisible = true
	if weaponState.reloading then
		local p = (now - weaponState.reloadStart) / W.ReloadTime
		local a = smoothBump(p)
		reloadCF = CFrame.new(-0.1 * a, -0.18 * a, 0.1 * a) * CFrame.Angles(math.rad(12) * a, math.rad(-10) * a, math.rad(35) * a)
		magVisible = p < 0.3 or p > 0.7
	end
	for _, part in magParts do
		part.Transparency = if magVisible then 0 else 1
	end

	-- Ducken: Waffe minimal näher
	local crouchCF = CFrame.new(0.03 * move.crouchAlpha, 0.03 * move.crouchAlpha, 0)

	vm:PivotTo(
		cameraCFrame
			* offset
			* bob
			* airOffset
			* crouchCF
			* CFrame.Angles(sway.Y, sway.X, sway.X * 0.6)
			* kickCF
			* reloadCF
			* equipCF
	)

	-- Verschluss: schnell zurück, dann wieder vor (ca. 70 ms)
	if bolt and vm.PrimaryPart then
		local t = (now - lastShot) / 0.07
		local travel = if t < 0.35 then t / 0.35 elseif t < 1 then 1 - (t - 0.35) / 0.65 else 0
		bolt.CFrame = vm.PrimaryPart.CFrame * boltBase * CFrame.new(0, 0, BOLT_TRAVEL * travel)
	end

	-- Mündungsfeuer: jedes Mal zufällig gedreht & skaliert
	local showFlash = now < flashUntil
	if flashLight then
		flashLight.Enabled = showFlash
	end
	local spin = CFrame.Angles(0, 0, random:NextNumber(0, math.pi))
	for _, part in flashParts do
		part.Transparency = if showFlash then random:NextNumber(0.05, 0.35) else 1
		if showFlash then
			part.CFrame *= spin
		end
	end
end

return Viewmodel
