-- Server-seitige Waffenlogik. Der Server ist die Autorität:
-- Er prüft Feuerrate, Munition und Schussursprung und berechnet Treffer & Schaden.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local AK47Model = require(Shared:WaitForChild("AK47Model"))

local W = Config.Weapon
local MAX_ORIGIN_OFFSET = 8 -- erlaubter Abstand Schussursprung <-> Kopf (Lag-Toleranz)

local WeaponService = {}

type WeaponData = { ammo: number, reserve: number, reloading: boolean, lastShot: number }
local data: { [Player]: WeaponData } = {}
local template: Tool

-- Zuordnung Körperteil -> Trefferzone (R15 und R6)
local HIT_GROUPS: { [string]: string } = {
	Head = "Head",
	UpperTorso = "Chest",
	Torso = "Chest",
	HumanoidRootPart = "Chest",
	LowerTorso = "Stomach",
	LeftUpperArm = "Arm", LeftLowerArm = "Arm", LeftHand = "Arm",
	RightUpperArm = "Arm", RightLowerArm = "Arm", RightHand = "Arm",
	["Left Arm"] = "Arm", ["Right Arm"] = "Arm",
	LeftUpperLeg = "Leg", LeftLowerLeg = "Leg", LeftFoot = "Leg",
	RightUpperLeg = "Leg", RightLowerLeg = "Leg", RightFoot = "Leg",
	["Left Leg"] = "Leg", ["Right Leg"] = "Leg",
}

local GROUP_NAMES_DE = { Head = "Kopf", Chest = "Brust", Stomach = "Bauch", Arm = "Arm", Leg = "Bein" }

local function getHitGroup(part: BasePart): string
	-- Eigene Teile (z. B. Handschuhe am Block-Avatar) können ihre Zone per Attribut angeben
	local override = part:GetAttribute("HitGroup")
	if type(override) == "string" and W.HitGroups[override] then
		return override
	end
	local accessory = part.Parent
	if accessory and accessory:IsA("Accessory") then
		local t = accessory.AccessoryType
		if t == Enum.AccessoryType.Hat or t == Enum.AccessoryType.Hair or t == Enum.AccessoryType.Face then
			return "Head"
		end
		return "Chest"
	end
	return HIT_GROUPS[part.Name] or "Chest"
end

local function createTemplate(): Tool
	local tool = Instance.new("Tool")
	tool.Name = W.Name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	local model = AK47Model.build(false)
	for _, child in model:GetChildren() do
		child.Parent = tool
	end
	model:Destroy()
	return tool
end

local function sendAmmo(player: Player, d: WeaponData)
	Remotes.Ammo:FireClient(player, d.ammo, d.reserve, d.reloading)
end

local function startReload(player: Player)
	local d = data[player]
	if not d then
		return
	end
	if d.reloading or d.ammo >= W.MagazineSize or d.reserve <= 0 then
		sendAmmo(player, d) -- Client neu synchronisieren
		return
	end
	d.reloading = true
	sendAmmo(player, d)
	task.delay(W.ReloadTime, function()
		if data[player] ~= d then
			return -- inzwischen gestorben / neue Waffe
		end
		local take = math.min(W.MagazineSize - d.ammo, d.reserve)
		d.ammo += take
		d.reserve -= take
		d.reloading = false
		sendAmmo(player, d)
	end)
end

local function onFire(player: Player, origin: any, direction: any)
	-- Eingaben vom Client niemals vertrauen
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	local mag = direction.Magnitude
	if mag ~= mag or mag < 0.5 or mag > 1e4 then
		return
	end

	local d = data[player]
	local char = player.Character
	local tool = char and char:FindFirstChild(W.Name)
	local head = char and char:FindFirstChild("Head") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (d and char and tool and head and hum) or hum.Health <= 0 then
		return
	end

	local now = os.clock()
	if d.reloading or d.ammo <= 0 or now - d.lastShot < W.FireInterval * 0.7 then
		sendAmmo(player, d)
		return
	end
	if (origin - head.Position).Magnitude > MAX_ORIGIN_OFFSET then
		origin = head.Position
	end

	d.lastShot = now
	d.ammo -= 1

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local ray = direction.Unit * W.Range
	local result = workspace:Raycast(origin, ray, params)
	local hitPos = if result then result.Position else origin + ray
	local hitCharacter = false

	if result then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local targetHum = model and model:FindFirstChildOfClass("Humanoid")
		if model and targetHum and targetHum.Health > 0 then
			hitCharacter = true
			local group = getHitGroup(result.Instance)
			local distance = (hitPos - origin).Magnitude
			local falloff = W.RangeModifier ^ (distance / W.RangeUnit)
			local damage = math.floor(W.Damage * W.HitGroups[group] * falloff)
			if group == "Head" and W.HeadshotKills then
				damage = math.max(damage, math.ceil(targetHum.Health)) -- Kopfschuss = sofort tot
			end

			-- direkt setzen statt TakeDamage, damit Spawn-ForceFields nicht blocken
			targetHum.Health = math.max(0, targetHum.Health - damage)
			local killed = targetHum.Health <= 0

			local targetPlayer = Players:GetPlayerFromCharacter(model)
			local targetName = if targetPlayer then targetPlayer.DisplayName else model.Name
			Remotes.HitConfirm:FireClient(player, damage, GROUP_NAMES_DE[group], killed, targetName)
			if targetPlayer and not killed then
				Remotes.Tagged:FireClient(targetPlayer)
			end
		end
	end

	-- Effekte für alle anderen Spieler (der Schütze zeichnet seine sofort lokal)
	local muzzle = AK47Model.getMuzzle(tool)
	local from = if muzzle then muzzle.WorldPosition else origin
	local normal = if result then result.Normal else nil
	for _, other in Players:GetPlayers() do
		if other ~= player then
			Remotes.Tracer:FireClient(other, player, from, hitPos, normal, hitCharacter)
		end
	end

	if d.ammo <= 0 then
		startReload(player) -- automatisch nachladen, wenn leer
	end
end

-- Gibt dem Spieler eine frische AK (volles Magazin) und rüstet sie aus.
function WeaponService.give(player: Player)
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not char or not backpack then
		return
	end
	for _, container in { char, backpack } do
		local old = container:FindFirstChild(W.Name)
		if old then
			old:Destroy()
		end
	end

	local d = { ammo = W.MagazineSize, reserve = W.ReserveAmmo, reloading = false, lastShot = 0 }
	data[player] = d
	local tool = template:Clone()
	tool.Parent = backpack
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:EquipTool(tool)
	end
	sendAmmo(player, d)
end

function WeaponService.init()
	template = createTemplate()
	Remotes.Fire.OnServerEvent:Connect(onFire)
	Remotes.Reload.OnServerEvent:Connect(startReload)
	Players.PlayerRemoving:Connect(function(player)
		data[player] = nil
	end)
end

return WeaponService
