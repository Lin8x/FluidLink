# Installs or updates FluidLink for this user on Windows (no admin needed):
#   irm https://raw.githubusercontent.com/Lin8x/FluidLink/main/install.ps1 | iex
# To remove it: & ([scriptblock]::Create((irm https://raw.githubusercontent.com/Lin8x/FluidLink/main/install.ps1))) -Uninstall
# The installer is checked against SHA256SUMS. If gpg is installed (Gpg4win), the signature of
# SHA256SUMS by the FluidLink release key is checked too.
param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$repo = 'Lin8x/FluidLink'
$fpr = 'D7B0166C24E82FD955689BE1F5C0C909943FE987'
$base = "https://github.com/$repo/releases/latest/download"
if ($Uninstall) {
  $u = Join-Path $env:LOCALAPPDATA 'Programs\FluidLink\unins000.exe'
  if (Test-Path $u) { Start-Process $u -ArgumentList '/VERYSILENT' -Wait; 'FluidLink removed.' } else { 'FluidLink is not installed.' }
  return
}
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("fluidlink-" + [guid]::NewGuid())
New-Item -ItemType Directory $tmp | Out-Null
try {
  $file = 'FluidLink-Windows-x64-Setup.exe'
  'Downloading FluidLink...'
  foreach ($f in @($file, 'SHA256SUMS', 'SHA256SUMS.asc')) { Invoke-WebRequest "$base/$f" -OutFile (Join-Path $tmp $f) -UseBasicParsing }
  $want = (Get-Content (Join-Path $tmp 'SHA256SUMS') | Where-Object { $_ -match " $([regex]::Escape($file))$" }) -split '\s+' | Select-Object -First 1
  $got = (Get-FileHash (Join-Path $tmp $file) -Algorithm SHA256).Hash.ToLower()
  if ($got -ne $want) { throw 'Checksum mismatch. Stopping.' }
  if (Get-Command gpg -ErrorAction SilentlyContinue) {
    Invoke-WebRequest "https://raw.githubusercontent.com/$repo/main/docs/release-key.asc" -OutFile (Join-Path $tmp 'key.asc') -UseBasicParsing
    $env:GNUPGHOME = Join-Path $tmp 'gnupg'; New-Item -ItemType Directory $env:GNUPGHOME | Out-Null
    gpg --batch --quiet --import (Join-Path $tmp 'key.asc') 2>$null
    $st = gpg --batch --status-fd 1 --verify (Join-Path $tmp 'SHA256SUMS.asc') (Join-Path $tmp 'SHA256SUMS') 2>$null
    if (-not ($st -match "VALIDSIG $fpr")) { throw "The release isn't signed by the FluidLink key. Stopping." }
    'Signature and checksum OK.'
  } else { 'Checksum OK. (Install Gpg4win to check the signature too.)' }
  Start-Process (Join-Path $tmp $file) -ArgumentList '/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait
  'FluidLink is installed. Open it from the Start menu.'
} finally { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
