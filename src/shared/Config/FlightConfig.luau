--!strict
-- Every number that shapes how flight feels lives here. The client controller
-- and the server speed guard both read from this module so they agree on the
-- envelope.

local FlightConfig = {}

-- Input
FlightConfig.ToggleKey = Enum.KeyCode.F
FlightConfig.BoostKey = Enum.KeyCode.LeftShift
FlightConfig.AltBoostKey = Enum.KeyCode.RightShift
FlightConfig.AscendKey = Enum.KeyCode.Space
FlightConfig.DescendKey = Enum.KeyCode.LeftControl

-- Ground movement, restored whenever the player lands.
FlightConfig.WalkSpeed = 20
FlightConfig.JumpPower = 52

-- Speed envelope, in studs per second.
FlightConfig.CruiseSpeed = 105
FlightConfig.BoostSpeed = 245
FlightConfig.HardSpeedCap = 285
FlightConfig.AscendSpeed = 72
FlightConfig.DescendSpeed = 96

-- Exponential approach rates, in 1/seconds. Higher snaps to the target faster.
FlightConfig.Acceleration = 4.6
FlightConfig.BoostAcceleration = 3.2
FlightConfig.BrakeRate = 2.4

-- Takeoff impulse.
FlightConfig.LaunchForward = 28
FlightConfig.LaunchUp = 44
-- Seconds of automatic climb after takeoff, so the landing probe cannot
-- immediately cancel a launch from the ground.
FlightConfig.TakeoffAssist = 0.45
FlightConfig.LandGrace = 0.7

-- Body orientation.
FlightConfig.TurnResponsiveness = 24
FlightConfig.MaxRoll = math.rad(58)
FlightConfig.RollGain = 3.2
FlightConfig.RollResponse = 9

-- Camera.
FlightConfig.GroundFov = 70
FlightConfig.CruiseFov = 78
FlightConfig.BoostFov = 104
FlightConfig.FovResponse = 4.5
FlightConfig.CameraRollShare = 0.35

-- Sonic boom.
FlightConfig.SonicBoomSpeed = 195
FlightConfig.SonicBoomRearm = 0.72
FlightConfig.SonicBoomCooldown = 0.9

-- Landing.
FlightConfig.LandProbeDistance = 4.5
FlightConfig.LandSpeed = 24

return FlightConfig
