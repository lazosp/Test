-- Bewegungsphysik im Stil klassischer Taktik-Shooter:
--  * Beschleunigung statt sofortiger Höchstgeschwindigkeit
--  * Reibung beim Loslassen -> "Counter-Strafing" (Gegenrichtung drücken) stoppt schneller
--  * kaum Lenkung in der Luft, Schwung bleibt erhalten
--  * Shift = langsam gehen, Strg/C = ducken
--
-- Wir berechnen die Geschwindigkeit selbst und geben sie dem Humanoid
-- über WalkSpeed + Move() vor (Robloxs Standardsteuerung ist deaktiviert).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local M = Config.Movement

export type MoveInfo = {
	speed: number, -- tatsächliche horizontale Geschwindigkeit
	grounded: boolean,
	crouching: boolean,
	walking: boolean,
	crouchAlpha: number, -- 0 = stehend, 1 = ganz geduckt
}

local MovementController = {}

local humanoid: Humanoid? = nil
local rootPart: BasePart? = nil
local velocity = Vector3.zero
local crouchAlpha = 0
local tagFactor = 1
local jumpPressedAt = -1

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function isDown(key: Enum.KeyCode): boolean
	return UserInputService:IsKeyDown(key)
end

-- Quake/Source-artige Beschleunigung
local function accelerate(vel: Vector3, wishDir: Vector3, wishSpeed: number, accel: number, dt: number, accelBase: number): Vector3
	if wishDir.Magnitude == 0 then
		return vel
	end
	local current = vel:Dot(wishDir)
	local add = wishSpeed - current
	if add <= 0 then
		return vel
	end
	local amount = math.min(accel * accelBase * dt, add)
	return vel + wishDir * amount
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not gameProcessed and input.KeyCode == Enum.KeyCode.Space then
		jumpPressedAt = os.clock()
	end
end)

function MovementController.reset(hum: Humanoid, root: BasePart)
	humanoid = hum
	rootPart = root
	velocity = Vector3.zero
	crouchAlpha = 0
	tagFactor = 1
end

-- Getroffen werden verlangsamt kurz ("Tagging")
function MovementController.tag()
	tagFactor = M.TagSlowdown
end

function MovementController.update(dt: number, yaw: number, alive: boolean): MoveInfo
	local info: MoveInfo = { speed = 0, grounded = true, crouching = false, walking = false, crouchAlpha = crouchAlpha }
	local hum, root = humanoid, rootPart
	if not hum or not root then
		return info
	end

	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	local actual = flat(root.AssemblyLinearVelocity)
	info.speed = actual.Magnitude
	info.grounded = grounded

	if not alive then
		hum:Move(Vector3.zero)
		return info
	end

	-- Eingabe (nicht während man in ein Textfeld tippt)
	local typing = UserInputService:GetFocusedTextBox() ~= nil
	local forwardInput, sideInput = 0, 0
	local crouching, walking = false, false
	if not typing then
		forwardInput = (if isDown(Enum.KeyCode.W) then 1 else 0) - (if isDown(Enum.KeyCode.S) then 1 else 0)
		sideInput = (if isDown(Enum.KeyCode.D) then 1 else 0) - (if isDown(Enum.KeyCode.A) then 1 else 0)
		crouching = isDown(Enum.KeyCode.LeftControl) or isDown(Enum.KeyCode.C)
		walking = isDown(Enum.KeyCode.LeftShift)
	end

	-- Ducken weich ein-/ausblenden
	local crouchTarget = if crouching then 1 else 0
	local step = dt / M.CrouchTime
	crouchAlpha = if crouchAlpha < crouchTarget
		then math.min(crouchTarget, crouchAlpha + step)
		else math.max(crouchTarget, crouchAlpha - step)

	tagFactor += (1 - tagFactor) * math.min(1, dt * M.TagRecovery)

	local maxSpeed = M.RunSpeed * tagFactor
	if crouching then
		maxSpeed *= M.CrouchSpeedMultiplier
	elseif walking then
		maxSpeed *= M.WalkSpeedMultiplier
	end

	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
	local wishDir = forward * forwardInput + right * sideInput
	if wishDir.Magnitude > 0 then
		wishDir = wishDir.Unit
	end

	-- Gegen eine Wand gelaufen? Dann übernehmen wir die echte Geschwindigkeit.
	if actual.Magnitude + 4 < velocity.Magnitude then
		velocity = actual
	end

	if grounded then
		-- Reibung
		local speed = velocity.Magnitude
		if speed > 0 then
			local control = math.max(speed, M.StopSpeed)
			local newSpeed = math.max(speed - control * M.Friction * dt, 0)
			velocity *= newSpeed / speed
		end
		velocity = accelerate(velocity, wishDir, maxSpeed, M.Acceleration, dt, maxSpeed)
	else
		-- Luft: Lenkung stark begrenzt, Schwung bleibt erhalten
		velocity = accelerate(velocity, wishDir, math.min(maxSpeed, M.AirMaxWishSpeed), M.AirAcceleration, dt, maxSpeed)
	end

	local speed = velocity.Magnitude
	if speed < 0.05 then
		velocity = Vector3.zero
		hum:Move(Vector3.zero, false)
	else
		hum.WalkSpeed = speed
		hum:Move(velocity / speed, false)
	end

	-- Springen: Leertaste muss jedes Mal neu gedrückt werden
	if grounded and os.clock() - jumpPressedAt < 0.12 then
		hum.Jump = true
		jumpPressedAt = -1
	end

	info.crouching = crouching
	info.walking = walking
	info.crouchAlpha = crouchAlpha
	return info
end

return MovementController
