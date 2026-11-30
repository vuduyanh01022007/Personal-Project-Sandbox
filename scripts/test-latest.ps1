# Build the latest Rojo source into a clean place file and open it in Studio.
# This avoids stale runtime objects from an earlier saved Play session.
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$place = Join-Path $root "SaltpineCove.rbxlx"

Push-Location $root
try {
    & ".\.tools\rojo\rojo.exe" build -o "SaltpineCove.rbxlx"
    if ($LASTEXITCODE -ne 0) {
        throw "Rojo build failed with exit code $LASTEXITCODE"
    }

    Write-Host ""
    Write-Host "Built latest source: $place" -ForegroundColor Green
    Write-Host "Opening Roblox Studio..." -ForegroundColor Cyan
    Start-Process -FilePath $place
    Write-Host "Press Play (F5) once Studio opens." -ForegroundColor Yellow
} finally {
    Pop-Location
}
