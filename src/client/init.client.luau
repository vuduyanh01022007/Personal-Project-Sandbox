--!strict
-- Client bootstrap: settings, audio mixer, UI, world feedback, interaction,
-- held tools, fishing, music, and atmosphere.

-- Settings first: every controller below reads its initial state from here.
local SettingsController = require(script.Controllers.SettingsController)
-- The mixer must exist before UI/music/atmosphere build any Sound instances.
local SoundController = require(script.Controllers.SoundController)
local FeedbackController = require(script.Controllers.FeedbackController)
local UIController = require(script.Controllers.UIController)
local InteractionController = require(script.Controllers.InteractionController)
local BuildController = require(script.Controllers.BuildController)
local FishingController = require(script.Controllers.FishingController)
local MusicController = require(script.Controllers.MusicController)
local AtmosphereController = require(script.Controllers.AtmosphereController)
local TravelCameraController = require(script.Controllers.TravelCameraController)
local TravelTransitionController = require(script.Controllers.TravelTransitionController)
local ShoreWavesController = require(script.Controllers.ShoreWavesController)
local BoatController = require(script.Controllers.BoatController)
local PerspectiveController = require(script.Controllers.PerspectiveController)
local BikeRideController = require(script.Controllers.BikeRideController)
local PromptUiController = require(script.Controllers.PromptUiController)
local ForestLightingController = require(script.Controllers.ForestLightingController)

SettingsController.start()
SoundController.start()
UIController.start()
-- Feedback only listens to remotes; starting it before the gameplay
-- controllers keeps the first WorldFeedback events from being missed.
FeedbackController.start()
InteractionController.start()
BuildController.start()
FishingController.start()
MusicController.start()
AtmosphereController.start()
TravelCameraController.start()
-- Travel fades sit above everything else; they only listen and detect jumps.
TravelTransitionController.start()
ShoreWavesController.start()
BoatController.start()
PerspectiveController.start()
BikeRideController.start()
PromptUiController.start()
ForestLightingController.start()
