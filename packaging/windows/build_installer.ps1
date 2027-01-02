# Makes the installer of WxOffice for Windows:
#   apps\office\build\packages\wxoffice-<version>-windows-x64-setup.exe
#
# Usage: powershell -ExecutionPolicy Bypass -File packaging\windows\build_installer.ps1 [-NoBuild]
#
# Needs Inno Setup 6.3 or later, also 7 (https://jrsoftware.org/isdl.php) and what
# "flutter build windows" needs.
param(
  # package the last release build
  [switch]$NoBuild,
  # the bridge library, by default in ..\wx_bridge next to this repository
  [string]$WxDartLib = "",
  # another program for AI agents, by default helper_mcp, which is compiled here
  [string]$WxOfficeMcp = "",
  # the folder with the libraries of MinGW, by default that of g++ in PATH
  [string]$MinGW = ""
)
$ErrorActionPreference = "Stop"

$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$app = "$root\apps\office"
$output = "$app\build\packages"
$stage = "$app\build\installer"
if (-not $WxDartLib) { $WxDartLib = "$root\..\wx_bridge\libwxdart.dll" }
if (-not (Test-Path $WxDartLib)) { throw "No bridge library $WxDartLib (use -WxDartLib, see wx_dart_port\README.md)" }

$iscc = @(
  (Get-Command iscc.exe -ErrorAction SilentlyContinue | ForEach-Object { $_.Source }),
  "$env:ProgramFiles\Inno Setup 7\ISCC.exe",
  "${env:ProgramFiles(x86)}\Inno Setup 7\ISCC.exe",
  "$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe",
  "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
  "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
  "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $iscc) { throw "Inno Setup 6 or 7 is missing: https://jrsoftware.org/isdl.php" }

$version = (Select-String -Path "$app\pubspec.yaml" -Pattern '^version:\s*([^+\s]+)').Matches[0].Groups[1].Value

if (-not $NoBuild) {
  Push-Location $app
  # the port chosen before is chosen again after the build
  $overrides = @{}
  foreach ($folder in $app, "$root\packages\wo_shell", "$root\packages\wo_writer", "$root\packages\wo_paint", "$root\packages\wo_draw") {
    $file = "$folder\pubspec_overrides.yaml"
    $overrides[$file] = if (Test-Path $file) { [IO.File]::ReadAllText($file) } else { $null }
  }
  try {
    dart tool/port.dart native
    if ($LASTEXITCODE -ne 0) { throw "Choosing wxDart Native failed" }
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw "flutter build failed" }
  } finally {
    foreach ($file in $overrides.Keys) {
      if ($null -ne $overrides[$file]) { [IO.File]::WriteAllText($file, $overrides[$file]) }
      elseif (Test-Path $file) { Remove-Item $file }
    }
    flutter pub get | Out-Null
    Pop-Location
  }
}
$built = "$app\build\windows\x64\runner\Release"
if (-not (Test-Path "$built\wxoffice.exe")) { throw "No release build in $built" }

if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force $stage, $output | Out-Null
# Only what the last build installed: libraries of plugins of a build with
# wxDart Flutter stay in the folder.
$files = @(Get-Content "$app\build\windows\x64\install_manifest.txt" | Where-Object { $_ })
if ($files -match 'flutter_angle|desktop_window') {
  throw "The last build has the plugins of wxDart Flutter: build without -NoBuild, or after dart tool/port.dart native"
}
foreach ($file in $files + "$built\wxoffice.exe") {
  $path = [IO.Path]::GetFullPath($file)
  if (-not $path.StartsWith("$built\", "OrdinalIgnoreCase")) { throw "Not in the release build: $path" }
  $to = "$stage\" + $path.Substring($built.Length + 1)
  New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
  Copy-Item $path $to
}
Copy-Item $WxDartLib "$stage\libwxdart.dll"
if (-not $WxOfficeMcp) {
  $WxOfficeMcp = "$root\helper_mcp\build\wxoffice-mcp.exe"
  New-Item -ItemType Directory -Force "$root\helper_mcp\build" | Out-Null
  Push-Location "$root\helper_mcp"
  try {
    dart pub get
    if ($LASTEXITCODE -ne 0) { throw "dart pub get failed in helper_mcp" }
    dart compile exe bin/wxoffice_mcp.dart -o $WxOfficeMcp
    if ($LASTEXITCODE -ne 0) { throw "Compiling helper_mcp failed" }
  } finally {
    Pop-Location
  }
}
Copy-Item $WxOfficeMcp "$stage\wxoffice-mcp.exe"

# The runtime of Visual C++ goes next to the program, so that a PC without
# it can start wxoffice.exe.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$crt = $null
if (Test-Path $vswhere) {
  $studio = & $vswhere -latest -products * -property installationPath | Select-Object -First 1
  if ($studio) {
    $crt = Get-ChildItem "$studio\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory -ErrorAction SilentlyContinue |
      Sort-Object FullName | Select-Object -Last 1
  }
}
if (-not $crt) { throw "The Visual C++ runtime (VC\Redist\MSVC) was not found in Visual Studio" }
foreach ($name in "msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll") {
  Copy-Item "$($crt.FullName)\$name" $stage
}

# The runtime of MinGW: the libraries that libwxdart.dll still needs.
if (-not $MinGW) {
  $gcc = Get-Command g++.exe -ErrorAction SilentlyContinue
  if ($gcc) { $MinGW = Split-Path $gcc.Source }
}
$objdump = if ($MinGW) { "$MinGW\objdump.exe" } else { "" }
if ($objdump -and (Test-Path $objdump)) {
  $todo = @("$stage\libwxdart.dll")
  while ($todo.Count -gt 0) {
    $next = @()
    foreach ($file in $todo) {
      foreach ($line in (& $objdump -p $file | Select-String 'DLL Name:\s*(\S+)')) {
        $name = $line.Matches[0].Groups[1].Value
        if ((Test-Path "$stage\$name") -or -not (Test-Path "$MinGW\$name")) { continue }
        Write-Host "Library in the app: $name"
        Copy-Item "$MinGW\$name" $stage
        $next += "$stage\$name"
      }
    }
    $todo = $next
  }
} else {
  Write-Warning "No MinGW found (-MinGW): if libwxdart.dll needs its libraries, e.g. libgcc_s_seh-1.dll, they are missing in the installer"
}

# The licence in UTF-8 with a byte order mark, without which Inno Setup takes
# it for text in the code page of the system.
$licence = "$app\build\installer-licence.txt"
[IO.File]::WriteAllText($licence, [IO.File]::ReadAllText("$root\LICENSE"), (New-Object Text.UTF8Encoding $true))

& $iscc /Qp "/DVersion=$version" "/DSource=$stage" "/DOutput=$output" "/DLicence=$licence" "$PSScriptRoot\wxoffice.iss"
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed" }
Remove-Item -Recurse -Force $stage
Remove-Item $licence
Write-Host "Done: $output\wxoffice-$version-windows-x64-setup.exe"
