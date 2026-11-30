# Live-sync the latest source into an open Studio place.
# In Studio: Plugins -> Rojo -> Connect (localhost:34872), then press Play.
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    Write-Host "Starting Rojo live sync on localhost:34872" -ForegroundColor Cyan
    Write-Host "Then connect the Rojo Studio plugin and press Play." -ForegroundColor Yellow
    & ".\.tools\rojo\rojo.exe" serve
} finally {
    Pop-Location
}
