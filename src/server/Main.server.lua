--!nolint
-- Phase 1 server bootstrap: build the court. No scoring/AI/lobby yet.

local CourtBuilder = require(script.Parent.CourtBuilder)

CourtBuilder.build()

print("[Phase1] Court built.")
