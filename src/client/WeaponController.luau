-- Client-seitige AK-Logik: Feuerrate, Ungenauigkeit, Spraymuster, Nachladen.
-- Schüsse werden sofort lokal dargestellt; Treffer & Schaden berechnet der Server.
--
-- Wohin eine Kugel fliegt =
--   Blickrichtung
--   + Rückstoß aus dem Spraymuster (je länger man feuert, desto höher/seitlicher)
--   + zufällige Streuung (Stehen < Gehen < Laufen < Springen; wächst mit jedem Schuss)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local W = Config.Weapon
local I = W.Inaccuracy
local RUN_SPEED = Config.Movement.RunSpeed

local WeaponController = {}

-- Wird von Main gesetzt: (hitPosition, raycastResult?) -> ()
WeaponController.onShot = function(_hitPos: Vector3, _result: RaycastResult?) end

local rng = Random.new()
local triggerHeld = false

local state = {
	ammo = W.MagazineSize,
	reserve = W.ReserveAmmo,
	reloading = false,
	reloadStart = 0,
	nextShot = 0,
	lastShot = -math.huge,
	spray = 0, -- Position im Spraymuster
	recoil = Vector2.zero, -- (hoch, rechts) in Grad
	fireInaccuracy = 0,
	inaccuracy = 0,
	equipTime = 0,
	kick = 0, -- kurzer visueller Kamera-Ruck
	shake = Vector2.zero, -- zufälliges Kamera-Zittern pro Schuss
}

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		triggerHeld = true
	elseif not gameProcessed and input.KeyCode == Enum.KeyCode.R then
		WeaponController.reload()
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		triggerHeld = false
	end
end)

Remotes.Ammo.OnClientEvent:Connect(function(ammo: number, reserve: number, reloading: boolean)
	state.ammo = ammo
	state.reserve = reserve
	if reloading and not state.reloading then
		state.reloadStart = os.clock()
	end
	state.reloading = reloading
end)

function WeaponController.reset()
	state.ammo = W.MagazineSize
	state.reserve = W.ReserveAmmo
	state.reloading = false
	state.spray = 0
	state.recoil = Vector2.zero
	state.fireInaccuracy = 0
	state.kick = 0
	state.shake = Vector2.zero
	state.equipTime = os.clock()
	triggerHeld = false
end

function WeaponController.reload()
	if state.reloading or state.ammo >= W.MagazineSize or state.reserve <= 0 then
		return
	end
	state.reloading = true
	state.reloadStart = os.clock()
	Remotes.Reload:FireServer()
end

local function computeInaccuracy(move): number
	local base = I.Stand + (I.Crouch - I.Stand) * move.crouchAlpha
	local threshold = RUN_SPEED * I.AccurateSpeedFraction
	local moveFraction = math.clamp((move.speed - threshold) / (RUN_SPEED - threshold), 0, 1)
	local air = if move.grounded then 0 else I.Air
	return base + I.Move * moveFraction + air + state.fireInaccuracy
end

local function fire(eye: Vector3, camera, char: Model)
	-- 1) Richtung = Blick + Rückstoß + zufällige Streuung
	local aim = camera.getCFrame(eye, state.recoil.X, state.recoil.Y)
	local radius = math.rad(state.inaccuracy) * rng:NextNumber() -- mittig gewichtet
	local angle = rng:NextNumber(0, math.pi * 2)
	local direction = (aim * CFrame.Angles(radius * math.sin(angle), radius * math.cos(angle), 0)).LookVector

	Remotes.Fire:FireServer(eye, direction)

	-- 2) Lokaler Raycast nur für sofortige Effekte
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, workspace.CurrentCamera }
	local result = workspace:Raycast(eye, direction * W.Range, params)
	local hitPos = if result then result.Position else eye + direction * W.Range
	WeaponController.onShot(hitPos, result)

	-- 3) Rückstoß & Ungenauigkeit für den NÄCHSTEN Schuss
	local index = math.min(math.floor(state.spray) + 1, #W.SprayPattern)
	local pattern = W.SprayPattern[index]
	state.recoil += Vector2.new(pattern[1], pattern[2]) * W.RecoilScale
	state.spray += 1
	state.fireInaccuracy = math.min(state.fireInaccuracy + I.PerShot, I.FireMax)
	state.kick = 1
	state.shake += Vector2.new(rng:NextNumber(-0.15, 0.25), rng:NextNumber(-0.35, 0.35))

	state.ammo -= 1
	state.lastShot = os.clock()
end

-- move: MoveInfo, camera: CameraController, canFire: lebt & hat die Waffe
function WeaponController.update(dt: number, move, eye: Vector3, camera, char: Model, canFire: boolean)
	local now = os.clock()

	-- Erholung
	state.fireInaccuracy *= math.exp(-dt / I.RecoveryTime)
	state.kick *= math.exp(-dt * 18)
	state.shake *= math.exp(-dt * 22)
	if now - state.lastShot > W.FireInterval * 1.6 then
		state.recoil *= math.exp(-dt * W.RecoilRecovery)
		state.spray = math.max(0, state.spray - dt * W.SprayResetRate)
	end
	-- Sicherheitsnetz, falls eine Server-Antwort verloren geht
	if state.reloading and now - state.reloadStart > W.ReloadTime + 2 then
		state.reloading = false
	end

	state.inaccuracy = computeInaccuracy(move)

	if canFire and triggerHeld and not state.reloading and now - state.equipTime > W.EquipTime then
		if state.ammo <= 0 then
			WeaponController.reload()
		elseif now >= state.nextShot then
			fire(eye, camera, char)
			-- exakter Takt bei Dauerfeuer (unabhängig von der Framerate)
			state.nextShot = math.max(state.nextShot, now - dt) + W.FireInterval
		end
	end
end

-- Was die Kamera vom Rückstoß zeigt (Grad: hoch, rechts)
function WeaponController.getViewPunch(): Vector2
	return state.recoil * W.ViewPunchScale + Vector2.new(state.kick * 0.6, 0) + state.shake
end

function WeaponController.getState()
	return state
end

return WeaponController
