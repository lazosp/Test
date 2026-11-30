-- HUD: dynamisches Fadenkreuz (zeigt die echte Streuung), Munition, Leben,
-- Tempo, Hitmarker, Treffer-Liste und Schadens-Flash.

local Debris = game:GetService("Debris")

local HUD = {}

local LINE_LENGTH = 7
local LINE_THICKNESS = 2

local gui: ScreenGui
local crossLines: { Frame } = {}
local hitLines: { Frame } = {}
local ammoLabel: TextLabel
local reserveLabel: TextLabel
local healthLabel: TextLabel
local speedLabel: TextLabel
local feed: Frame
local damageFlash: Frame
local deathLabel: TextLabel
local hitToken = 0

local function outlinedLabel(props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.new(1, 1, 1)
	for key, value in props do
		(label :: any)[key] = value
	end
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Transparency = 0.3
	stroke.Parent = label
	label.Parent = gui
	return label
end

local function line(color: Color3): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1
	stroke.Transparency = 0.5
	stroke.Parent = f
	f.Parent = gui
	return f
end

function HUD.create(playerGui: Instance)
	gui = Instance.new("ScreenGui")
	gui.Name = "FPSHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	damageFlash = Instance.new("Frame")
	damageFlash.Size = UDim2.fromScale(1, 1)
	damageFlash.BackgroundColor3 = Color3.fromRGB(180, 0, 0)
	damageFlash.BackgroundTransparency = 1
	damageFlash.BorderSizePixel = 0
	damageFlash.Parent = gui

	-- Fadenkreuz: oben, unten, links, rechts
	for i = 1, 4 do
		local l = line(Color3.fromRGB(120, 255, 140))
		l.Size = if i <= 2
			then UDim2.fromOffset(LINE_THICKNESS, LINE_LENGTH)
			else UDim2.fromOffset(LINE_LENGTH, LINE_THICKNESS)
		crossLines[i] = l
	end

	-- Hitmarker: vier diagonale Striche
	for i = 1, 4 do
		local l = line(Color3.new(1, 1, 1))
		l.Size = UDim2.fromOffset(8, 2)
		l.Rotation = if i % 2 == 1 then 45 else -45
		l.Visible = false
		hitLines[i] = l
	end

	healthLabel = outlinedLabel({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 30, 1, -24),
		Size = UDim2.fromOffset(200, 50),
		TextSize = 40,
		Font = Enum.Font.GothamBlack,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	ammoLabel = outlinedLabel({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -110, 1, -24),
		Size = UDim2.fromOffset(120, 50),
		TextSize = 44,
		Font = Enum.Font.GothamBlack,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	reserveLabel = outlinedLabel({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -30, 1, -28),
		Size = UDim2.fromOffset(75, 36),
		TextSize = 24,
		TextColor3 = Color3.fromRGB(200, 200, 200),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	speedLabel = outlinedLabel({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(200, 22),
		TextSize = 16,
		TextColor3 = Color3.fromRGB(210, 210, 210),
	})
	deathLabel = outlinedLabel({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(600, 60),
		TextSize = 40,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 80, 80),
		Text = "Du bist gestorben",
		Visible = false,
	})

	feed = Instance.new("Frame")
	feed.AnchorPoint = Vector2.new(0.5, 1)
	feed.Position = UDim2.new(0.5, 0, 1, -50)
	feed.Size = UDim2.fromOffset(320, 140)
	feed.BackgroundTransparency = 1
	feed.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = feed
end

local feedOrder = 0
function HUD.showHit(damage: number, group: string, killed: boolean, targetName: string)
	hitToken += 1
	local token = hitToken
	local color = if killed then Color3.fromRGB(255, 60, 60) elseif group == "Kopf" then Color3.fromRGB(255, 210, 80) else Color3.new(1, 1, 1)
	for _, l in hitLines do
		l.BackgroundColor3 = color
		l.Visible = true
	end
	task.delay(if killed then 0.35 else 0.12, function()
		if hitToken == token then
			for _, l in hitLines do
				l.Visible = false
			end
		end
	end)

	feedOrder += 1
	local entry = Instance.new("TextLabel")
	entry.LayoutOrder = feedOrder
	entry.BackgroundTransparency = 1
	entry.Size = UDim2.fromOffset(320, 22)
	entry.Font = Enum.Font.GothamBold
	entry.TextSize = 17
	entry.TextColor3 = color
	entry.Text = string.format("-%d  %s  (%s)%s", damage, group, targetName, if killed then "  ✖" else "")
	local stroke = Instance.new("UIStroke")
	stroke.Transparency = 0.4
	stroke.Parent = entry
	entry.Parent = feed
	Debris:AddItem(entry, 3)
end

function HUD.flashDamage()
	damageFlash.BackgroundTransparency = 0.75
end

-- inaccuracyDeg: aktueller Streukegel in Grad
function HUD.update(dt: number, inaccuracyDeg: number, weaponState, health: number, speed: number, hasWeapon: boolean)
	local camera = workspace.CurrentCamera
	local viewport = camera.ViewportSize
	local center = viewport / 2

	-- Lücke im Fadenkreuz = echte Streuung auf dem Bildschirm
	local spreadPixels = math.tan(math.rad(inaccuracyDeg)) / math.tan(math.rad(camera.FieldOfView / 2)) * (viewport.Y / 2)
	local gap = 3 + spreadPixels + LINE_LENGTH / 2
	local offsets = { Vector2.new(0, -gap), Vector2.new(0, gap), Vector2.new(-gap, 0), Vector2.new(gap, 0) }
	for i, l in crossLines do
		local p = center + offsets[i]
		l.Position = UDim2.fromOffset(p.X, p.Y)
		l.Visible = hasWeapon and health > 0
	end
	local diag = { Vector2.new(-9, -9), Vector2.new(9, -9), Vector2.new(9, 9), Vector2.new(-9, 9) }
	for i, l in hitLines do
		local p = center + diag[i]
		l.Position = UDim2.fromOffset(p.X, p.Y)
	end

	healthLabel.Text = "+ " .. math.max(0, math.ceil(health))
	healthLabel.TextColor3 = if health <= 25 then Color3.fromRGB(255, 80, 80) else Color3.new(1, 1, 1)

	ammoLabel.Visible = hasWeapon
	reserveLabel.Visible = hasWeapon
	if weaponState.reloading then
		ammoLabel.Text = "..."
	else
		ammoLabel.Text = tostring(weaponState.ammo)
	end
	ammoLabel.TextColor3 = if weaponState.ammo <= 5 then Color3.fromRGB(255, 80, 80) else Color3.new(1, 1, 1)
	reserveLabel.Text = "/ " .. weaponState.reserve

	speedLabel.Text = string.format("Tempo %.1f", speed)
	deathLabel.Visible = health <= 0

	damageFlash.BackgroundTransparency = math.min(1, damageFlash.BackgroundTransparency + dt * 2.5)
end

return HUD
