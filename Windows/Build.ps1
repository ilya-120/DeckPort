$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$nsis = Join-Path "${env:ProgramFiles(x86)}" 'NSIS\makensis.exe'
if (!(Test-Path $nsis)) { $nsis = (Get-Command makensis.exe -ErrorAction Stop).Source }
New-Item -ItemType Directory -Force ..\dist | Out-Null
dotnet build DeckPort.csproj --configuration Release
if ($LASTEXITCODE) { throw 'DeckPort build failed' }
& $nsis /INPUTCHARSET UTF8 Setup.nsi
if ($LASTEXITCODE) { throw 'NSIS packaging failed' }
Get-FileHash ..\dist\DeckPort-1.2-Windows-x64-Setup.exe -Algorithm SHA256
