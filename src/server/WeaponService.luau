-- Server-seitige Waffenlogik. Der Server ist die Autorität:
-- Er prüft Feuerrate, Munition und Position und berechnet den Treffer selbst.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local W = Config.Weapon
local MAX_ORIGIN_OFFSET = 8 -- wie weit der Schussursprung vom Kopf entfernt sein darf

local WeaponService = {}

type MatchApi = {
	canShoot: (Player) -> boolean,
	getOpponent: (Player) -> Player?,
	addKill: (Player) -> (),
}
type WeaponData = { ammo: number, reloading: boolean, lastShot: number }

local Match: MatchApi
local data: { [Player]: WeaponData } = {}
local template: Tool

local function createTemplate(): Tool
	local tool = Instance.new("Tool")
	tool.Name = W.Name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = "Linksklick: Schießen  |  R: Nachladen"

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.35, 0.6, 1.8)
	handle.Color = Color3.fromRGB(40, 40, 45)
	handle.Material = Enum.Material.Metal
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	local barrel = Instance.new("Part")
	barrel.Name = "Barrel"
	barrel.Size = Vector3.new(0.2, 0.2, 0.6)
	barrel.Color = W.Color
	barrel.Material = Enum.Material.Neon
	barrel.CanCollide = false
	barrel.Massless = true
	barrel.CFrame = handle.CFrame * CFrame.new(0, 0.1, -1.1)
	barrel.Parent = tool

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = barrel
	weld.Parent = handle

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0.1, -1.4)
	muzzle.Parent = handle

	return tool
end

local function startReload(player: Player)
	local d = data[player]
	if not d or d.reloading or d.ammo >= W.MagazineSize then
		return
	end
	d.reloading = true
	Remotes.Ammo:FireClient(player, d.ammo, true)
	task.delay(W.ReloadTime, function()
		-- Waffe wurde inzwischen neu ausgegeben oder Spieler ist weg
		if data[player] ~= d then
			return
		end
		d.ammo = W.MagazineSize
		d.reloading = false
		Remotes.Ammo:FireClient(player, d.ammo, false)
	end)
end

local function isHeadHit(part: BasePart): boolean
	if part.Name == "Head" then
		return true
	end
	local accessory = part.Parent
	if accessory and accessory:IsA("Accessory") then
		local t = accessory.AccessoryType
		return t == Enum.AccessoryType.Hat or t == Enum.AccessoryType.Hair or t == Enum.AccessoryType.Face
	end
	return false
end

local function onFire(player: Player, origin: any, direction: any)
	-- Eingaben vom Client niemals vertrauen
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	local mag = direction.Magnitude
	if mag ~= mag or mag < 0.5 or mag > 1e4 then -- NaN / ungültig
		return
	end

	local d = data[player]
	if not d or not Match.canShoot(player) then
		return
	end

	local char = player.Character
	local tool = char and char:FindFirstChild(W.Name)
	local head = char and char:FindFirstChild("Head") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and tool and head and hum) or hum.Health <= 0 then
		return
	end

	local now = os.clock()
	if d.reloading or d.ammo <= 0 or now - d.lastShot < W.FireInterval * 0.75 then
		Remotes.Ammo:FireClient(player, d.ammo, d.reloading) -- Client neu synchronisieren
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

	if result then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local targetHum = model and model:FindFirstChildOfClass("Humanoid")
		local targetPlayer = model and Players:GetPlayerFromCharacter(model)
		if targetHum and targetHum.Health > 0 and targetPlayer and targetPlayer == Match.getOpponent(player) then
			local headshot = isHeadHit(result.Instance)
			local damage = W.Damage * (if headshot then W.HeadshotMultiplier else 1)
			-- direkt setzen statt TakeDamage, damit ForceFields nicht blocken
			targetHum.Health = math.max(0, targetHum.Health - damage)
			local killed = targetHum.Health <= 0
			if killed then
				Match.addKill(player)
			end
			Remotes.HitConfirm:FireClient(player, headshot, killed)
		end
	end

	-- Tracer für alle anderen Spieler (der Schütze zeichnet seinen eigenen sofort lokal)
	local handle = tool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle") :: Attachment?
	local from = if muzzle then muzzle.WorldPosition else origin
	for _, other in Players:GetPlayers() do
		if other ~= player then
			Remotes.Tracer:FireClient(other, from, hitPos)
		end
	end

	if d.ammo <= 0 then
		startReload(player)
	end
end

-- Gibt dem Spieler eine frische Waffe (volle Munition) und rüstet sie aus.
function WeaponService.give(player: Player)
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not char or not backpack then
		return
	end
	WeaponService.take(player)

	data[player] = { ammo = W.MagazineSize, reloading = false, lastShot = 0 }
	local tool = template:Clone()
	tool.Parent = backpack
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:EquipTool(tool)
	end
	Remotes.Ammo:FireClient(player, W.MagazineSize, false)
end

-- Entfernt die Waffe des Spielers.
function WeaponService.take(player: Player)
	data[player] = nil
	for _, container in { player.Character, player:FindFirstChildOfClass("Backpack") } do
		local tool = container and container:FindFirstChild(W.Name)
		if tool then
			tool:Destroy()
		end
	end
end

function WeaponService.init(matchApi: MatchApi)
	Match = matchApi
	template = createTemplate()

	Remotes.Fire.OnServerEvent:Connect(onFire)
	Remotes.Reload.OnServerEvent:Connect(startReload)
	Players.PlayerRemoving:Connect(function(player)
		data[player] = nil
	end)
end

return WeaponService
