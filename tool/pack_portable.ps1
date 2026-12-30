$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

flutter build windows --release

$release = Join-Path $root "build\windows\x64\runner\Release"
if (-not (Test-Path (Join-Path $release "BetaTwo.exe"))) {
  throw "Windows release build did not produce BetaTwo.exe"
}

$stage = Join-Path $root "build\portable-stage"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Path $stage | Out-Null
Copy-Item -Path (Join-Path $release "*") -Destination $stage -Recurse
Rename-Item -Path (Join-Path $stage "BetaTwo.exe") -NewName "BetaTwoApp.exe"

$payload = Join-Path $root "build\payload.zip"
if (Test-Path $payload) { Remove-Item $payload -Force }
Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $payload

$dist = Join-Path $root "dist"
if (Test-Path $dist) { Remove-Item $dist -Recurse -Force }
New-Item -ItemType Directory -Path $dist | Out-Null

$csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) {
  $csc = Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe"
}
$launcher = Join-Path $root "tool\portable_launcher.cs"
$outExe = Join-Path $dist "BetaTwo.exe"
& $csc /nologo /target:winexe /optimize+ /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll /r:System.Windows.Forms.dll /resource:$payload,payload.zip /out:$outExe $launcher
if ($LASTEXITCODE -ne 0) { throw "Portable launcher compile failed" }

Copy-Item (Join-Path $root "SETUP_GUIDE.md") (Join-Path $dist "SETUP_GUIDE.md")
Copy-Item (Join-Path $root "GROK_APP_NOTES.md") (Join-Path $dist "GROK_APP_NOTES.md")
Copy-Item (Join-Path $root "README.txt") (Join-Path $dist "README.txt")
$lines = @()
foreach ($name in @("BetaTwo.exe", "SETUP_GUIDE.md", "GROK_APP_NOTES.md", "README.txt")) {
  $hash = (Get-FileHash -Algorithm SHA256 -Path (Join-Path $dist $name)).Hash.ToLower()
  $lines += "$hash  $name"
}
$lines | Set-Content -Encoding ascii (Join-Path $dist "SHA256SUMS.txt")
Write-Host "Packed $outExe"
Write-Host "SHA256 $hash"
