# libvpx for the Windows app (native/screen), built by vcpkg. Prints its folder and, on GitHub,
# hands it to the next steps as FL_VPX. Run once before "flutter build windows":
#   $env:FL_VPX = ./scripts/windows-vpx.ps1
$ErrorActionPreference = 'Stop'
$root = if ($env:VCPKG_INSTALLATION_ROOT) { $env:VCPKG_INSTALLATION_ROOT } elseif ($env:VCPKG_ROOT) { $env:VCPKG_ROOT } else { throw 'Install vcpkg first and set VCPKG_ROOT' }
$dir = Join-Path $root 'installed\x64-windows-static'
if (-not (Test-Path (Join-Path $dir 'include\vpx\vpx_encoder.h'))) {
  & (Join-Path $root 'vcpkg.exe') install libvpx:x64-windows-static | Out-Host
  if ($LASTEXITCODE) { throw 'vcpkg could not build libvpx' }
}
if ($env:GITHUB_ENV) { "FL_VPX=$dir" | Out-File -Append -Encoding utf8 $env:GITHUB_ENV }
$dir
