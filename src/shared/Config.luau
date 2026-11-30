-- Zentrale Einstellungen für das 1v1-Spiel.
-- Hier kannst du das Balancing anpassen, ohne die Spiellogik anzufassen.

local Config = {
	-- Match
	RoundsToWin = 5, -- Wer zuerst so viele Runden gewinnt, gewinnt das Match
	RoundTime = 60, -- Sekunden pro Runde (danach gewinnt, wer mehr Leben hat)
	IntroTime = 3, -- Anzeige "Spieler A vs Spieler B" vor dem Match
	CountdownTime = 3, -- Countdown vor jeder Runde (Spieler sind eingefroren)
	RoundEndTime = 3, -- Pause nach einer Runde
	MatchEndTime = 6, -- Pause nach dem Match
	RespawnDelay = 3, -- Respawn-Zeit in der Lobby
	WinnerStays = true, -- Gewinner bleibt drin, Verlierer stellt sich hinten an

	-- Spieler
	MaxHealth = 100,
	WalkSpeed = 18,
	FirstPerson = true, -- Ego-Perspektive während des Kampfes erzwingen

	-- Waffe
	Weapon = {
		Name = "Blaster",
		Damage = 20,
		HeadshotMultiplier = 2,
		FireInterval = 0.12, -- Sekunden zwischen zwei Schüssen
		Automatic = true, -- Gedrückt halten = Dauerfeuer
		MagazineSize = 15,
		ReloadTime = 1.6,
		Range = 400,
		Spread = 0.012, -- Streuung in Radiant
		Recoil = 0.6, -- Rückstoß in Grad pro Schuss
		Color = Color3.fromRGB(255, 200, 60),
	},
}

return Config
