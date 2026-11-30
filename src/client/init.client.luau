--!strict
-- Phase 1 client bootstrap.

local UIController = require(script.Controllers.UIController)
local InteractionController = require(script.Controllers.InteractionController)
local BuildController = require(script.Controllers.BuildController)

UIController.start()
InteractionController.start()
BuildController.start()
