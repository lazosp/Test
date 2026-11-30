-- Anzeige für Punktestand, Rundentimer und Ansagen.
-- Schaltet außerdem für die Kämpfer in die Ego-Perspektive.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local matchState = ReplicatedStorage:WaitForChild("MatchState")

local player = Players.LocalPlayer

local RED = Color3.fromRGB(230, 70, 70)
local BLUE = Color3.fromRGB(70, 130, 240)

----------------------------------------------------------------------
-- UI
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "MatchHUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function label(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	for key, value in props do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

local top = Instance.new("Frame")
top.AnchorPoint = Vector2.new(0.5, 0)
top.Position = UDim2.new(0.5, 0, 0, 8)
top.Size = UDim2.fromOffset(460, 74)
top.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
top.BackgroundTransparency = 0.25
top.Parent = gui
Instance.new("UICorner").Parent = top

local name1 = label(top, {
	Position = UDim2.fromOffset(12, 6),
	Size = UDim2.fromOffset(160, 36),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = RED,
	TextScaled = true,
})
local name2 = label(top, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 6),
	Size = UDim2.fromOffset(160, 36),
	TextXAlignment = Enum.TextXAlignment.Right,
	TextColor3 = BLUE,
	TextScaled = true,
})
local score = label(top, {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 2),
	Size = UDim2.fromOffset(120, 44),
	Font = Enum.Font.GothamBlack,
	TextSize = 38,
})
local info = label(top, {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -4),
	Size = UDim2.new(1, -20, 0, 22),
	TextSize = 18,
	TextColor3 = Color3.fromRGB(200, 200, 210),
})

local center = label(gui, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.32),
	Size = UDim2.new(0.9, 0, 0, 80),
	Font = Enum.Font.GothamBlack,
	TextSize = 56,
	Visible = false,
})
local centerStroke = Instance.new("UIStroke")
centerStroke.Thickness = 3
centerStroke.Parent = center

----------------------------------------------------------------------
-- Logik
----------------------------------------------------------------------

local function attr(name: string): any
	return matchState:GetAttribute(name)
end

local function formatTime(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function isFighter(): boolean
	return attr("Fighter1Id") == player.UserId or attr("Fighter2Id") == player.UserId
end

local centerToken = 0
local function showCenter(text: string, duration: number?)
	centerToken += 1
	local token = centerToken
	center.Text = text
	center.Visible = text ~= ""
	if duration then
		task.delay(duration, function()
			if centerToken == token then
				center.Visible = false
			end
		end)
	end
end

local function updateCamera()
	local st = attr("State")
	local fighting = st == "Countdown" or st == "Round" or st == "RoundEnd"
	local wantFirstPerson = Config.FirstPerson and fighting and isFighter()
	local mode = if wantFirstPerson then Enum.CameraMode.LockFirstPerson else Enum.CameraMode.Classic
	if player.CameraMode ~= mode then
		player.CameraMode = mode
		if not wantFirstPerson then
			-- Kamera nach dem Kampf wieder herauszoomen
			player.CameraMinZoomDistance = 10
			task.delay(0.2, function()
				player.CameraMinZoomDistance = 0.5
			end)
		end
	end
end

local function refresh()
	local st = attr("State") or "Waiting"
	local inMatch = st ~= "Waiting"

	name1.Visible = inMatch
	name2.Visible = inMatch
	score.Visible = inMatch
	name1.Text = attr("Fighter1") or ""
	name2.Text = attr("Fighter2") or ""
	score.Text = (attr("Score1") or 0) .. " : " .. (attr("Score2") or 0)

	if not inMatch then
		info.Text = attr("Message") or ""
	else
		local text = "Erster mit " .. Config.RoundsToWin .. " Siegen"
		local round = attr("Round") or 0
		if round > 0 then
			text = "Runde " .. round .. "  •  " .. formatTime(attr("TimeLeft") or 0)
		end
		if not isFighter() then
			text ..= "  •  Zuschauer"
		end
		info.Text = text
	end

	updateCamera()
end

local function refreshCenter()
	local st = attr("State") or "Waiting"
	local message = attr("Message") or ""
	if st == "Waiting" then
		showCenter("")
	elseif st == "Round" then
		showCenter(message, 1)
	else
		showCenter(message)
	end
end

matchState.AttributeChanged:Connect(function(name)
	refresh()
	if name == "Message" or name == "State" then
		refreshCenter()
	end
end)
refresh()
refreshCenter()
