-- Setting ease of use variables for studio functions for later use
local players = game:GetService("Players")

-- Grabbing modules and assigning to variables
local player_defaults = require(script.JoinedPlayerDefaults)

-- Sets default POV for players upon connecting to game
players.PlayerAdded:Connect(function(player)
	player_defaults.defaultpov(player)
end)