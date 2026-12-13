--!strict
-- Client bootstrap: UI, world interaction, held tools, fishing, music, and
-- atmosphere.

local UIController = require(script.Controllers.UIController)
local InteractionController = require(script.Controllers.InteractionController)
local BuildController = require(script.Controllers.BuildController)
local FishingController = require(script.Controllers.FishingController)
local MusicController = require(script.Controllers.MusicController)
local AtmosphereController = require(script.Controllers.AtmosphereController)
local TravelCameraController = require(script.Controllers.TravelCameraController)
local ShoreWavesController = require(script.Controllers.ShoreWavesController)
local PerspectiveController = require(script.Controllers.PerspectiveController)

UIController.start()
InteractionController.start()
BuildController.start()
FishingController.start()
MusicController.start()
AtmosphereController.start()
TravelCameraController.start()
ShoreWavesController.start()
PerspectiveController.start()
