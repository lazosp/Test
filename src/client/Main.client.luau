-- Client-Hauptskript: verbindet Kamera, Bewegung, Waffe, Viewmodel, Effekte und HUD
-- und führt alles jeden Frame in der richtigen Reihenfolge aus.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local AK47Model = require(Shared:WaitForChild("AK47Model"))

local CameraController = require(script.Parent:WaitForChild("CameraController"))
local MovementController = require(script.Parent:WaitForChild("MovementController"))
local WeaponController = require(script.Parent:WaitForChild("WeaponController"))
local Viewmodel = require(script.Parent:WaitForChild("Viewmodel"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local HUD = require(script.Parent:WaitForChild("HUD"))

local player = Players.LocalPlayer
local W = Config.Weapon

-- Standard-UI & -Steuerung von Roblox abschalten (wir machen alles selbst)
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)
local PlayerModule = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
PlayerModule:GetControls():Disable()

HUD.create(player:WaitForChild("PlayerGui"))

-- Kurz auf die Blender-Modelle warten (ReplicatedStorage.Assets), damit das Viewmodel
-- nicht aus Versehen mit der Part-AK gebaut wird, bevor sie beim Client angekommen sind.
local assets = ReplicatedStorage:WaitForChild("Assets", 5)
if assets then
	assets:WaitForChild("AK47", 5)
	assets:WaitForChild("Arms", 5)
end

local character: Model? = nil
local humanoid: Humanoid? = nil
local rootPart: BasePart? = nil
local settleUntil = 0
local lastEye = Vector3.zero

local function onCharacterAdded(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local root = char:WaitForChild("HumanoidRootPart") :: BasePart
	character, humanoid, rootPart = char, hum, root
	PlayerModule:GetControls():Disable() -- sicherstellen, dass es nach dem Respawn aus bleibt

	hum.AutoRotate = false -- wir drehen den Charakter selbst mit der Maus
	hum.UseJumpPower = false
	hum.JumpHeight = Config.Movement.JumpHeight

	-- kurz warten, bis der Server uns zum Spawnpunkt gesetzt hat
	settleUntil = os.clock() + 0.5

	MovementController.reset(hum, root)
	WeaponController.reset()
	Viewmodel.onSpawn()
end

player.CharacterAdded:Connect(onCharacterAdded)
if player.Character then
	task.spawn(onCharacterAdded, player.Character)
end

-- Eigener Schuss: Leuchtspur aus dem Viewmodel-Lauf + Einschlag
local shellRandom = Random.new()

-- Hülse nach rechts oben auswerfen (cf = Auswurföffnung, Waffe zeigt entlang LookVector)
local function ejectShell(cf: CFrame, inheritVelocity: Vector3)
	local velocity = cf.RightVector * shellRandom:NextNumber(7, 10)
		+ cf.UpVector * shellRandom:NextNumber(3, 5)
		- cf.LookVector * shellRandom:NextNumber(0.5, 2)
	Effects.shell(cf.Position, velocity + inheritVelocity)
end

WeaponController.onShot = function(hitPos: Vector3, result: RaycastResult?)
	Viewmodel.onShot()
	local ejectCF = Viewmodel.getEjectCFrame()
	if ejectCF then
		ejectShell(ejectCF, if rootPart then rootPart.AssemblyLinearVelocity else Vector3.zero)
	end
	local from = Viewmodel.getMuzzlePosition() or workspace.CurrentCamera.CFrame.Position
	Effects.tracer(from, hitPos)
	if result then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local isCharacter = model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
		Effects.impact(hitPos, result.Normal, isCharacter, (hitPos - workspace.CurrentCamera.CFrame.Position).Unit)
	end
	Effects.sound(Config.Sounds.Fire, workspace.CurrentCamera, 0.5)
end

-- Schüsse anderer Spieler
Remotes.Tracer.OnClientEvent:Connect(function(shooter: Player, from: Vector3, to: Vector3, normal: Vector3?, hitCharacter: boolean)
	Effects.tracer(from, to)
	Effects.impact(to, normal, hitCharacter, (to - from).Unit)
	Effects.soundAt(Config.Sounds.Fire, from, 0.8)
	local tool = shooter.Character and shooter.Character:FindFirstChild(W.Name)
	local muzzle = tool and AK47Model.getMuzzle(tool)
	if muzzle then
		Effects.worldFlash(muzzle)
	end
	local eject = tool and AK47Model.getEject(tool)
	if eject then
		ejectShell(eject.WorldCFrame, Vector3.zero)
	end
end)

Remotes.HitConfirm.OnClientEvent:Connect(function(damage: number, group: string, killed: boolean, targetName: string)
	HUD.showHit(damage, group, killed, targetName)
	Effects.sound(if group == "Kopf" then Config.Sounds.Headshot else Config.Sounds.Hit, workspace.CurrentCamera, 0.7)
end)

Remotes.Tagged.OnClientEvent:Connect(function()
	MovementController.tag()
	HUD.flashDamage()
end)

local function hideOwnCharacter(char: Model)
	for _, part in char:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = 1
		end
	end
end

-- Läuft direkt NACH Robloxs Kamera-Update, damit unsere Kamera gewinnt
RunService:BindToRenderStep("FPSController", Enum.RenderPriority.Camera.Value + 1, function(dt)
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false
	local mouseDelta = UserInputService:GetMouseDelta()

	local char, hum, root = character, humanoid, rootPart
	if not (char and hum and root and char.Parent) then
		return
	end
	local alive = hum.Health > 0

	-- Blickrichtung
	if os.clock() < settleUntil then
		CameraController.setFromLookVector(root.CFrame.LookVector)
		mouseDelta = Vector2.zero
	elseif alive then
		CameraController.applyMouse(mouseDelta)
		root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, CameraController.yaw, 0)
	end

	-- Bewegung
	local move = MovementController.update(dt, CameraController.yaw, alive)

	-- Augenposition (beim Ducken tiefer); nach dem Tod bleibt die Kamera stehen
	local eye = root.Position
		+ Vector3.new(0, Config.Camera.EyeHeight - Config.Camera.CrouchEyeDrop * move.crouchAlpha, 0)
	if alive then
		lastEye = eye
	else
		eye = lastEye
	end

	-- Waffe
	local hasWeapon = char:FindFirstChild(W.Name) ~= nil
	WeaponController.update(dt, move, eye, CameraController, char, alive and hasWeapon)
	local weaponState = WeaponController.getState()

	-- Kamera inkl. sichtbarem Rückstoß
	local punch = WeaponController.getViewPunch()
	local cameraCFrame = CameraController.render(eye, punch.X, punch.Y)

	Viewmodel.update(dt, cameraCFrame, move, mouseDelta, weaponState, alive and hasWeapon)
	HUD.update(dt, weaponState.inaccuracy, weaponState, hum.Health, move.speed, hasWeapon)
	hideOwnCharacter(char)
end)
