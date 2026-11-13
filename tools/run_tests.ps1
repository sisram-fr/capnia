# Compile et exécute la suite de tests Capnia (unitaires + bout en bout) dans le simulateur.
# Usage : pwsh tools/run_tests.ps1 [-Device fenix7]      Code retour : 0 = tout vert, 1 = échec.
param([string]$Device = "fenix7")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$sdk = (Get-Content "$env:APPDATA\Garmin\ConnectIQ\current-sdk.cfg").Trim()
$bin = Join-Path $sdk "bin"
$prg = Join-Path $root "bin\test-$Device.prg"
$out = Join-Path $root "bin\test-$Device.txt"
New-Item -ItemType Directory -Force (Join-Path $root "bin") | Out-Null

Push-Location $root
& (Join-Path $bin "monkeyc.bat") --unit-test -f "monkey.jungle;test.jungle" -d $Device -o $prg -y .keys\developer_key.der -l 3
$build = $LASTEXITCODE
Pop-Location
if ($build -ne 0) { Write-Host "BUILD FAILED"; exit 1 }

if (-not (Get-Process simulator -ErrorAction SilentlyContinue)) {
    Start-Process (Join-Path $bin "simulator.exe")
    Start-Sleep -Seconds 6
}

$monkeydo = Join-Path $bin "monkeydo.bat"
$job = Start-Job { param($m, $p, $d) & $m $p $d /t 2>&1 } -ArgumentList $monkeydo, $prg, $Device
if (-not (Wait-Job $job -Timeout 240)) { Stop-Job $job; Write-Host "TIMEOUT"; exit 1 }
Receive-Job $job | Out-File -Encoding utf8 $out

$log = Get-Content $out
$log | Select-String -Pattern "ASSERTION FAILED|Exception:|^test\w+\s+(PASS|FAIL|ERROR)|^Ran |^(PASSED|FAILED)" |
    ForEach-Object { $_.Line }
if ($log -match "^PASSED") { exit 0 } else { exit 1 }
