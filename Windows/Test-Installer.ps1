# Run only on a fresh CI runner. Never replace an existing user installation.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$folder = Join-Path $env:LOCALAPPDATA 'Programs\DeckPort'
if (Test-Path $folder) { throw 'Existing installation, refusing to run installer test' }
$env:DECKPORT_TEST_LOG = Join-Path $env:TEMP "DeckPort-check-$PID.txt"
function Invoke-CheckedProgram([string]$File, [string]$Arguments) {
    $process = Start-Process -FilePath $File -ArgumentList $Arguments -PassThru
    if (!$process.WaitForExit(90000)) { $process.Kill(); throw "Timed out on $File $Arguments" }
    if ($process.ExitCode -ne 0) { throw "Exit $($process.ExitCode) on $File $Arguments" }
}
Invoke-CheckedProgram '..\dist\DeckPort-1.2-Windows-x64-Setup.exe' '/S'
try {
    Invoke-CheckedProgram "$folder\DeckPort.exe" '--self-test'
    Invoke-CheckedProgram "$folder\DeckPort.exe" '--smoke'
} finally {
    if (Test-Path $env:DECKPORT_TEST_LOG) { Get-Content $env:DECKPORT_TEST_LOG }
    Invoke-CheckedProgram "$folder\Uninstall.exe" '/S'
    for ($i=0; $i -lt 40 -and (Test-Path $folder); $i++) { Start-Sleep -Milliseconds 250 }
    if (Test-Path $folder) { throw 'Uninstall left files behind' }
}
