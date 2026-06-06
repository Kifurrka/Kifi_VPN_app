$ErrorActionPreference = "Stop"

$RootDir = Split-Path -Parent $PSScriptRoot
$BinDir = Join-Path $RootDir "native/windows/bin"
$Version = if ($env:HIDDIFY_CORE_VERSION) { $env:HIDDIFY_CORE_VERSION } else { "v4.1.0" }
$Url = "https://github.com/hiddify/hiddify-core/releases/download/$Version/hiddify-lib-windows-amd64.tar.gz"
$TmpDir = Join-Path $env:TEMP ("kifi-vpn-libs-" + [guid]::NewGuid().ToString())

New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

try {
  $Archive = Join-Path $TmpDir "hiddify-lib-windows-amd64.tar.gz"
  Write-Host "Downloading Hiddify core $Version..."
  Invoke-WebRequest -Uri $Url -OutFile $Archive
  tar -xzf $Archive -C $TmpDir

  $wanted = @("hiddify-core.dll", "libcore.dll", "wintun.dll", "libcronet.dll", "HiddifyCli.exe")
  Get-ChildItem -Path $TmpDir -Recurse -File | ForEach-Object {
    if ($wanted -contains $_.Name) {
      Copy-Item $_.FullName (Join-Path $BinDir $_.Name) -Force
      Write-Host "Installed $($_.Name)"
    }
  }

  $coreDll = Join-Path $BinDir "hiddify-core.dll"
  $legacyDll = Join-Path $BinDir "libcore.dll"
  if (-not (Test-Path $coreDll) -and (Test-Path $legacyDll)) {
    Copy-Item $legacyDll $coreDll
    Write-Host "Created hiddify-core.dll alias from libcore.dll"
  }

  if (-not (Test-Path $coreDll)) {
    throw "hiddify-core.dll not found after extraction"
  }

  Write-Host "Windows native libs ready in $BinDir"
}
finally {
  Remove-Item -Recurse -Force $TmpDir
}
