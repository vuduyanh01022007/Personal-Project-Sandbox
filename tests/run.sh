#!/bin/sh
# Runs the plain-Luau test suite.
#
# The standalone luau CLI resolves `require("./X")` relative to the script's own
# directory and has no file I/O, so the runner:
#   1. copies the shared module next to the specs,
#   2. extracts the numeric flight config values into a generated Lua table.
# Both are removed afterwards to keep the tree clean.
set -eu

cd "$(dirname "$0")"

GENERATED="FlightMath.luau BodyMath.luau BodyPoses.luau Validation.luau ConfigNumbers.luau WrappedModules.luau"

cleanup() {
	rm -f $GENERATED
}
trap cleanup EXIT INT TERM

cp ../src/shared/Utils/FlightMath.luau FlightMath.luau
cp ../src/shared/Utils/BodyMath.luau BodyMath.luau
cp ../src/shared/Config/BodyPoses.luau BodyPoses.luau
cp ../src/shared/Utils/Validation.luau Validation.luau

# Roblox modules are rewritten into plain functions so the luau CLI can run
# them with stubbed globals (see wrap_modules.py).
python3 wrap_modules.py WrappedModules.luau \
	TreeModels=../src/shared/Models/TreeModels.luau \
	CityConfig=../src/shared/Config/CityConfig.luau \
	CityBuilder=../src/server/Services/CityBuilder.luau

# Turn `FlightConfig.Key = 12.5` and `FlightConfig.Key = math.rad(58)` lines
# into table entries. This lets the specs assert the real tuning values instead
# of a hand-copied mirror.
{
	echo "--!nolint"
	echo "return {"
	sed -n \
		-e 's/^FlightConfig\.\([A-Za-z0-9_]*\)[[:space:]]*=[[:space:]]*\([0-9][0-9.]*\)[[:space:]]*$/\1 = \2,/p' \
		-e 's/^FlightConfig\.\([A-Za-z0-9_]*\)[[:space:]]*=[[:space:]]*math\.rad(\([0-9][0-9.]*\))[[:space:]]*$/\1 = math.rad(\2),/p' \
		../src/shared/Config/FlightConfig.luau
	echo "}"
} > ConfigNumbers.luau

status=0
for spec in *.spec.luau; do
	echo "== $spec"
	luau "$spec" || status=1
done

exit "$status"
