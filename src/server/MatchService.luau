-- Steuert Warteschlange, Runden und Punkte.
-- Der aktuelle Zustand wird als Attribute an ReplicatedStorage.MatchState
-- gespiegelt, damit die Clients ihn anzeigen können:
--   State       "Waiting" | "Intro" | "Countdown" | "Round" | "RoundEnd" | "MatchEnd"
--   Message     Text für die Bildschirmmitte
--   Fighter1/2  Anzeigenamen, Fighter1Id/2Id UserIds
--   Score1/2, Round, TimeLeft

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

type ArenaRefs = { SpawnA: BasePart, SpawnB: BasePart }
type WeaponApi = { give: (Player) -> (), take: (Player) -> () }

local MatchService = {}

local stateFolder = Instance.new("Folder")
stateFolder.Name = "MatchState"
stateFolder.Parent = ReplicatedStorage

local state = "Waiting"
local fighters: { Player } = {}
local queue: { Player } = {}
local arena: ArenaRefs
local Weapons: WeaponApi

local function setAttr(name: string, value: any)
	stateFolder:SetAttribute(name, value)
end

local function setState(newState: string, message: string?)
	state = newState
	setAttr("State", newState)
	setAttr("Message", message or "")
end

local function isPresent(player: Player?): boolean
	return player ~= nil and player.Parent == Players
end

local function getHealth(char: Model?): number
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return if hum then hum.Health else 0
end

----------------------------------------------------------------------
-- Öffentliche API (wird von WeaponService genutzt)
----------------------------------------------------------------------

function MatchService.isFighter(player: Player): boolean
	return fighters[1] == player or fighters[2] == player
end

function MatchService.getOpponent(player: Player): Player?
	if fighters[1] == player then
		return fighters[2]
	elseif fighters[2] == player then
		return fighters[1]
	end
	return nil
end

function MatchService.canShoot(player: Player): boolean
	return state == "Round" and MatchService.isFighter(player)
end

function MatchService.addKill(player: Player)
	local stats = player:FindFirstChild("leaderstats")
	local kills = stats and stats:FindFirstChild("Kills") :: IntValue?
	if kills then
		kills.Value += 1
	end
end

----------------------------------------------------------------------
-- Spieler & Warteschlange
----------------------------------------------------------------------

local function setupLeaderstats(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local wins = Instance.new("IntValue")
	wins.Name = "Siege"
	wins.Parent = stats
	local kills = Instance.new("IntValue")
	kills.Name = "Kills"
	kills.Parent = stats
	stats.Parent = player
end

local function addWin(player: Player)
	local stats = player:FindFirstChild("leaderstats")
	local wins = stats and stats:FindFirstChild("Siege") :: IntValue?
	if wins then
		wins.Value += 1
	end
end

local function removeFromQueue(player: Player)
	local index = table.find(queue, player)
	if index then
		table.remove(queue, index)
	end
end

local function rotateQueue(winner: Player?, p1: Player, p2: Player)
	removeFromQueue(p1)
	removeFromQueue(p2)
	if Config.WinnerStays and winner and isPresent(winner) then
		table.insert(queue, 1, winner)
	end
	for _, p in { p1, p2 } do
		if not table.find(queue, p) and isPresent(p) then
			table.insert(queue, p)
		end
	end
end

----------------------------------------------------------------------
-- Runden-Ablauf
----------------------------------------------------------------------

local function spawnFighter(player: Player, spawnPart: BasePart): Model?
	if not isPresent(player) then
		return nil
	end
	local ok = pcall(function()
		player:LoadCharacter()
	end)
	local char = player.Character
	if not ok or not char then
		return nil
	end
	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
	local root = char:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not hum or not root then
		return nil
	end

	for _, child in char:GetChildren() do
		if child:IsA("ForceField") then
			child:Destroy()
		end
	end
	hum.MaxHealth = Config.MaxHealth
	hum.Health = Config.MaxHealth
	hum.WalkSpeed = Config.WalkSpeed
	char:PivotTo(spawnPart.CFrame + Vector3.new(0, 3, 0))
	root.Anchored = true -- eingefroren bis der Countdown vorbei ist
	return char
end

-- Gibt (Gewinner oder nil, abgebrochen?) zurück
local function runRound(p1: Player, p2: Player): (Player?, boolean)
	setState("Countdown", "Mach dich bereit...")
	setAttr("TimeLeft", Config.RoundTime)

	local c1 = spawnFighter(p1, arena.SpawnA)
	local c2 = spawnFighter(p2, arena.SpawnB)
	if not c1 or not c2 then
		return nil, true
	end

	local loser: Player? = nil
	local connections = {}
	for _, pair in { { p1, c1 }, { p2, c2 } } do
		local player, char = pair[1] :: Player, pair[2] :: Model
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			table.insert(
				connections,
				hum.Died:Connect(function()
					if not loser then
						loser = player
					end
				end)
			)
		end
	end
	local function cleanup()
		for _, conn in connections do
			conn:Disconnect()
		end
	end

	for i = Config.CountdownTime, 1, -1 do
		setAttr("Message", tostring(i))
		task.wait(1)
		if not isPresent(p1) or not isPresent(p2) then
			cleanup()
			return nil, true
		end
	end

	for _, char in { c1, c2 } do
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.Anchored = false
		end
	end
	setState("Round", "KÄMPFT!")
	Weapons.give(p1)
	Weapons.give(p2)

	local deadline = os.clock() + Config.RoundTime
	while not loser and os.clock() < deadline and isPresent(p1) and isPresent(p2) do
		setAttr("TimeLeft", math.max(0, math.ceil(deadline - os.clock())))
		task.wait(0.1)
	end
	cleanup()
	Weapons.take(p1)
	Weapons.take(p2)

	if not isPresent(p1) or not isPresent(p2) then
		return nil, true
	end
	if loser then
		return (if loser == p1 then p2 else p1), false
	end

	-- Zeit abgelaufen: wer mehr Leben hat, gewinnt
	local h1, h2 = getHealth(c1), getHealth(c2)
	if h1 > h2 then
		return p1, false
	elseif h2 > h1 then
		return p2, false
	end
	return nil, false
end

local function runMatch(p1: Player, p2: Player): Player?
	fighters = { p1, p2 }
	setAttr("Fighter1", p1.DisplayName)
	setAttr("Fighter2", p2.DisplayName)
	setAttr("Fighter1Id", p1.UserId)
	setAttr("Fighter2Id", p2.UserId)
	setAttr("Score1", 0)
	setAttr("Score2", 0)
	setAttr("Round", 0)

	setState("Intro", p1.DisplayName .. "  vs  " .. p2.DisplayName)
	task.wait(Config.IntroTime)

	local scores = { 0, 0 }
	local round = 0
	local matchWinner: Player? = nil

	while true do
		round += 1
		setAttr("Round", round)
		local winner, aborted = runRound(p1, p2)

		if aborted then
			if isPresent(p1) and not isPresent(p2) then
				matchWinner = p1
			elseif isPresent(p2) and not isPresent(p1) then
				matchWinner = p2
			end
			if matchWinner then
				setState("MatchEnd", "Gegner hat das Spiel verlassen – " .. matchWinner.DisplayName .. " gewinnt!")
			else
				setState("MatchEnd", "Match abgebrochen")
			end
			break
		end

		if winner then
			local index = if winner == p1 then 1 else 2
			scores[index] += 1
			setAttr("Score" .. index, scores[index])
			if scores[index] >= Config.RoundsToWin then
				matchWinner = winner
				setState("MatchEnd", winner.DisplayName .. " gewinnt das Match!")
				break
			end
			setState("RoundEnd", winner.DisplayName .. " gewinnt Runde " .. round .. "!")
		else
			setState("RoundEnd", "Unentschieden!")
		end
		task.wait(Config.RoundEndTime)
	end

	if matchWinner then
		addWin(matchWinner)
	end
	task.wait(Config.MatchEndTime)

	-- Zurück in die Lobby
	fighters = {}
	setAttr("Fighter1Id", 0)
	setAttr("Fighter2Id", 0)
	for _, p in { p1, p2 } do
		if isPresent(p) then
			pcall(function()
				p:LoadCharacter()
			end)
		end
	end
	return matchWinner
end

local function gameLoop()
	while true do
		for i = #queue, 1, -1 do
			if not isPresent(queue[i]) then
				table.remove(queue, i)
			end
		end

		if #queue >= 2 then
			local p1, p2 = queue[1], queue[2]
			local winner = runMatch(p1, p2)
			rotateQueue(winner, p1, p2)
		else
			setState("Waiting", "Warte auf einen Gegner... (" .. #queue .. "/2)")
			task.wait(1)
		end
	end
end

----------------------------------------------------------------------
-- Start
----------------------------------------------------------------------

function MatchService.start(arenaRefs: ArenaRefs, weaponApi: WeaponApi)
	arena = arenaRefs
	Weapons = weaponApi

	-- Wir spawnen Spieler selbst, damit Kämpfer nach dem Tod nicht in der Lobby landen
	Players.CharacterAutoLoads = false

	local function onPlayerAdded(player: Player)
		setupLeaderstats(player)
		table.insert(queue, player)

		player.CharacterAdded:Connect(function(char)
			local hum = char:WaitForChild("Humanoid") :: Humanoid
			hum.Died:Connect(function()
				task.wait(Config.RespawnDelay)
				-- Kämpfer werden von der Runde gespawnt, alle anderen in der Lobby
				if isPresent(player) and player.Character == char and not MatchService.isFighter(player) then
					player:LoadCharacter()
				end
			end)
		end)

		player:LoadCharacter()
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(removeFromQueue)

	task.spawn(gameLoop)
end

return MatchService
