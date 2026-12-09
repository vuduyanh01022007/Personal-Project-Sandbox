-- Plain Luau test for Validation. Run with ./tests/run.sh
--
-- The luau CLI has no Vector3 datatype, so vectors are plain tables here;
-- the module reads X, Y and Z the same way in both environments.

local Validation = require("./Validation")

local passed = 0
local failed = 0

local function check(name: string, condition: boolean)
	if condition then
		passed += 1
	else
		failed += 1
		print(`FAIL  {name}`)
	end
end

check("finite vector passes", Validation.isFiniteVector({ X = 1, Y = 2, Z = 3 }))
check("zero vector passes", Validation.isFiniteVector({ X = 0, Y = 0, Z = 0 }))
check("nan rejected", not Validation.isFiniteVector({ X = 0 / 0, Y = 0, Z = 0 }))
check("nan in y rejected", not Validation.isFiniteVector({ X = 0, Y = 0 / 0, Z = 0 }))
check("infinity rejected", not Validation.isFiniteVector({ X = math.huge, Y = 0, Z = 0 }))
check("negative infinity rejected", not Validation.isFiniteVector({ X = 0, Y = -math.huge, Z = 0 }))
check("string rejected", not Validation.isFiniteVector("1,2,3"))
check("number rejected", not Validation.isFiniteVector(5))
check("nil rejected", not Validation.isFiniteVector(nil))
check("table without components rejected", not Validation.isFiniteVector({}))
check("non-number components rejected", not Validation.isFiniteVector({ X = "1", Y = 2, Z = 3 }))

print(("Validation: %d passed, %d failed"):format(passed, failed))
if failed > 0 then
	error("Validation spec failed")
end