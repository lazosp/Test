-- Baut automatisch eine Lobby und eine symmetrische 1v1-Arena.
-- Willst du deine eigene Map bauen: Erstelle in Workspace ein Model "Arena"
-- mit zwei Parts "SpawnA" und "SpawnB". Dann wird nichts generiert.

local ArenaBuilder = {}

local ARENA_CENTER = Vector3.new(0, 150, 600) -- weit weg von der Lobby, damit Zuschauer nicht hineinlaufen
local ARENA_X = 140
local ARENA_Z = 100
local WALL_HEIGHT = 24

local RED = Color3.fromRGB(230, 70, 70)
local BLUE = Color3.fromRGB(70, 130, 240)

local function makePart(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function hasSpawnLocation(): boolean
	for _, inst in workspace:GetDescendants() do
		if inst:IsA("SpawnLocation") then
			return true
		end
	end
	return false
end

local function buildLobby()
	local lobby = Instance.new("Model")
	lobby.Name = "Lobby"

	makePart(lobby, "Floor", Vector3.new(80, 1, 80), CFrame.new(0, 0.5, 0), Color3.fromRGB(60, 63, 70), Enum.Material.Concrete)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.new(0, 1.5, 0)
	spawn.Duration = 0 -- kein ForceField
	spawn.Neutral = true
	spawn.Color = Color3.fromRGB(90, 200, 120)
	spawn.Material = Enum.Material.Neon
	spawn.Parent = lobby

	local sign = makePart(lobby, "Sign", Vector3.new(30, 10, 1), CFrame.new(0, 6, -30), Color3.fromRGB(25, 25, 30))
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Back
	surface.PixelsPerStud = 40
	surface.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = "1v1 ARENA\nWarte hier, bis du dran bist!"
	label.Parent = surface

	lobby.Parent = workspace
end

local function buildArena(name: string): Model
	local arena = Instance.new("Model")
	arena.Name = name
	local c = ARENA_CENTER

	local floorColor = Color3.fromRGB(70, 72, 80)
	local wallColor = Color3.fromRGB(40, 42, 50)
	local coverColor = Color3.fromRGB(150, 150, 160)

	-- Boden
	makePart(arena, "Floor", Vector3.new(ARENA_X, 2, ARENA_Z), CFrame.new(c - Vector3.new(0, 1, 0)), floorColor, Enum.Material.Concrete)

	-- Wände
	local h = WALL_HEIGHT
	makePart(arena, "Wall", Vector3.new(ARENA_X + 4, h, 2), CFrame.new(c + Vector3.new(0, h / 2, ARENA_Z / 2 + 1)), wallColor)
	makePart(arena, "Wall", Vector3.new(ARENA_X + 4, h, 2), CFrame.new(c + Vector3.new(0, h / 2, -ARENA_Z / 2 - 1)), wallColor)
	makePart(arena, "Wall", Vector3.new(2, h, ARENA_Z), CFrame.new(c + Vector3.new(ARENA_X / 2 + 1, h / 2, 0)), wallColor)
	makePart(arena, "Wall", Vector3.new(2, h, ARENA_Z), CFrame.new(c + Vector3.new(-ARENA_X / 2 - 1, h / 2, 0)), wallColor)

	-- Farbige Leuchtstreifen pro Seite
	for _, side in { -1, 1 } do
		local color = side < 0 and RED or BLUE
		for _, z in { ARENA_Z / 2 - 0.05, -ARENA_Z / 2 + 0.05 } do
			makePart(arena, "Stripe", Vector3.new(ARENA_X / 2, 0.6, 0.1), CFrame.new(c + Vector3.new(side * ARENA_X / 4, 3, z)), color, Enum.Material.Neon)
		end
	end
	makePart(arena, "CenterLine", Vector3.new(0.4, 0.05, ARENA_Z), CFrame.new(c + Vector3.new(0, 0.03, 0)), Color3.new(1, 1, 1), Enum.Material.Neon)

	-- Deckung (spiegelsymmetrisch, damit beide Seiten fair sind)
	local function cover(size: Vector3, x: number, z: number)
		makePart(arena, "Cover", size, CFrame.new(c + Vector3.new(x, size.Y / 2, z)), coverColor)
	end
	cover(Vector3.new(4, 8, 18), 0, 0) -- Mittelwand
	for _, s in { -1, 1 } do
		cover(Vector3.new(8, 6, 8), 25 * s, 22)
		cover(Vector3.new(8, 6, 8), 25 * s, -22)
		cover(Vector3.new(2, 4, 20), 42 * s, 0) -- halbhohe Mauer vor dem Spawn
		cover(Vector3.new(6, 14, 6), 12 * s, 36) -- Säulen
		cover(Vector3.new(6, 14, 6), 12 * s, -36)
		cover(Vector3.new(6, 5, 6), 52 * s, 32) -- Kisten
		cover(Vector3.new(6, 5, 6), 52 * s, -32)
	end

	-- Spawns
	local function spawnPad(spawnName: string, x: number, color: Color3)
		local pos = c + Vector3.new(x, 0, 0)
		makePart(arena, spawnName .. "Pad", Vector3.new(8, 0.2, 8), CFrame.new(pos + Vector3.new(0, 0.1, 0)), color, Enum.Material.Neon)
		local marker = makePart(arena, spawnName, Vector3.new(1, 1, 1), CFrame.lookAt(pos, pos + Vector3.new(-x, 0, 0)), color)
		marker.Transparency = 1
		marker.CanCollide = false
		marker.CanQuery = false
		marker.CanTouch = false
	end
	spawnPad("SpawnA", -62, RED)
	spawnPad("SpawnB", 62, BLUE)

	arena.Parent = workspace
	return arena
end

export type ArenaRefs = { SpawnA: BasePart, SpawnB: BasePart, Center: Vector3? }

function ArenaBuilder.build(): ArenaRefs
	if not hasSpawnLocation() then
		buildLobby()
	end

	local generated = false
	local arena = workspace:FindFirstChild("Arena")
	if not (arena and arena:FindFirstChild("SpawnA") and arena:FindFirstChild("SpawnB")) then
		if arena then
			warn("[1v1] Workspace.Arena hat kein SpawnA/SpawnB – erstelle 'GeneratedArena'.")
			arena = buildArena("GeneratedArena")
		else
			arena = buildArena("Arena")
		end
		generated = true
	end

	return {
		SpawnA = (arena :: Instance):FindFirstChild("SpawnA") :: BasePart,
		SpawnB = (arena :: Instance):FindFirstChild("SpawnB") :: BasePart,
		Center = if generated then ARENA_CENTER else nil, -- nur bei generierter Arena (für Übungspuppen)
	}
end

return ArenaBuilder
