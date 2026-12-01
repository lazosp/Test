-- Zentrale Einstellungen. Alle Werte in Studs, Sekunden und Grad.
-- (Faustregel: 1 Stud ≈ 0,28 m)

local Config = {
	MaxHealth = 100,
	RespawnTime = 3,

	Camera = {
		FieldOfView = 75, -- vertikales Sichtfeld
		Sensitivity = 0.16, -- Grad pro Pixel Mausbewegung
		EyeHeight = 1.5, -- Augenhöhe über dem HumanoidRootPart
		CrouchEyeDrop = 1.3, -- so weit geht die Kamera beim Ducken runter
	},

	Movement = {
		RunSpeed = 19, -- Höchstgeschwindigkeit mit der AK (~5,3 m/s)
		WalkSpeedMultiplier = 0.52, -- Shift: leise & langsamer
		CrouchSpeedMultiplier = 0.34, -- Strg / C: ducken
		Acceleration = 5.5, -- wie schnell man auf Tempo kommt
		Friction = 5.2, -- wie schnell man abbremst (Counter-Strafing!)
		StopSpeed = 9, -- unter diesem Tempo bremst Reibung besonders stark
		AirAcceleration = 12, -- Luftkontrolle
		AirMaxWishSpeed = 2.7, -- begrenzt, wie stark man in der Luft lenken kann
		JumpHeight = 4,
		CrouchTime = 0.15, -- Sekunden bis man ganz geduckt ist
		TagSlowdown = 0.45, -- getroffen werden bremst auf 45 % ab ...
		TagRecovery = 4, -- ... und erholt sich mit dieser Rate
	},

	Weapon = {
		Name = "AK-47",
		Damage = 36,
		-- Trefferzonen-Multiplikatoren
		HitGroups = {
			Head = 4, -- 144 Schaden = One-Tap-Kopfschuss
			Chest = 1,
			Stomach = 1.25,
			Arm = 1,
			Leg = 0.75,
		},
		HeadshotKills = true, -- Kopftreffer tötet immer sofort
		RangeModifier = 0.98, -- Schaden x 0.98 ...
		RangeUnit = 45, -- ... pro 45 Studs Distanz
		Range = 800,

		FireInterval = 0.1, -- 600 Schuss/Minute
		MagazineSize = 30,
		ReserveAmmo = 90,
		ReloadTime = 2.45,
		EquipTime = 0.6,

		-- Ungenauigkeit (Radius des Streukegels in Grad)
		Inaccuracy = {
			Stand = 0.12,
			Crouch = 0.08,
			Move = 6.5, -- zusätzlich bei voller Laufgeschwindigkeit
			AccurateSpeedFraction = 0.34, -- unter 34 % des Maximaltempos gilt man als "stehend"
			Air = 12, -- zusätzlich in der Luft
			PerShot = 0.35, -- jeder Schuss macht die nächsten ungenauer ...
			FireMax = 3, -- ... bis maximal so viel
			RecoveryTime = 0.3, -- Erholungszeit
		},

		-- Rückstoß: Spraymuster (Grad nach oben, Grad nach rechts) NACH jedem Schuss.
		-- Die ersten Kugeln steigen, danach zieht die Waffe links, dann rechts.
		SprayPattern = {
			{ 0.35, 0.02 }, { 0.55, 0.05 }, { 0.75, 0.0 }, { 0.85, -0.08 }, { 0.9, 0.1 },
			{ 0.85, 0.15 }, { 0.75, 0.1 }, { 0.6, 0.05 }, { 0.35, -0.45 }, { 0.25, -0.55 },
			{ 0.15, -0.6 }, { 0.1, -0.5 }, { 0.05, -0.35 }, { 0.05, -0.2 }, { 0.05, 0.55 },
			{ 0.0, 0.65 }, { 0.05, 0.6 }, { 0.0, 0.55 }, { 0.05, 0.4 }, { 0.05, 0.2 },
			{ 0.0, -0.35 }, { 0.05, -0.45 }, { 0.0, -0.4 }, { 0.05, -0.3 }, { 0.0, 0.25 },
			{ 0.05, 0.35 }, { 0.0, 0.3 }, { 0.0, 0.2 }, { 0.0, 0.0 }, { 0.0, 0.0 },
		},
		RecoilScale = 1,
		ViewPunchScale = 0.5, -- Kamera zeigt nur die Hälfte des Rückstoßes (Kugeln gehen weiter hoch)
		RecoilRecovery = 5, -- wie schnell sich der Rückstoß nach dem Loslassen erholt
		SprayResetRate = 12, -- "Schüsse pro Sekunde", um die das Spraymuster zurückgesetzt wird
	},

	-- Blut bei Treffern (Spritzer + Flecken an Wand/Boden)
	Blood = {
		Enabled = true,
		Droplets = 10, -- Tropfen pro Treffer
		SplatLifetime = 12, -- Sekunden, bis Flecken verschwinden
		MaxSplats = 60,
	},

	-- Sound-IDs aus dem Creator Store eintragen, z. B. "rbxassetid://123456".
	-- Leere Strings = kein Sound.
	Sounds = {
		Fire = "",
		Reload = "",
		Hit = "",
		Headshot = "",
	},
}

return Config
