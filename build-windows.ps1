param(
    [string]$QtPath
)

$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$src = Join-Path $root "src"
$build = Join-Path $root "build"
$dist = Join-Path $root "dist"

if (-not $QtPath) {
    $foundQmake = Get-ChildItem "C:\Qt" -File -Recurse -Filter "qmake.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending |
        Select-Object -First 1
    if ($foundQmake) {
        $QtPath = Split-Path $foundQmake.DirectoryName -Parent
    }
}

if (-not $QtPath) {
    throw "Qt was not found. Install Qt 5.15.2 for Windows with MinGW/MSVC and pass -QtPath C:\Qt\5.15.2\mingw81_64."
}

if ((Split-Path $QtPath -Leaf) -eq "bin") {
    $QtPath = Split-Path $QtPath -Parent
}

$bin = Join-Path $QtPath "bin"
$qmake = Join-Path $bin "qmake.exe"
$deployQt = Join-Path $bin "windeployqt.exe"
$toolchainBin = $null
$mingwMake = Get-ChildItem $QtPath -Recurse -Filter "mingw32-make.exe" -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $mingwMake) {
    $mingwMake = Get-ChildItem "C:\Qt\Tools" -Recurse -Filter "mingw32-make.exe" -ErrorAction SilentlyContinue |
        Select-Object -First 1
}
if (-not $mingwMake) {
    $mingwMakeCommand = Get-Command mingw32-make.exe -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($mingwMakeCommand) {
        $mingwMake = [PSCustomObject]@{ FullName = $mingwMakeCommand.Source }
    }
}
if ($mingwMake) {
    $toolchainBin = Split-Path $mingwMake.FullName -Parent
    $env:PATH = "$bin;$toolchainBin;$env:PATH"
}

if (-not (Test-Path $qmake)) {
    throw "qmake.exe was not found under $QtPath."
}
if (-not (Test-Path (Join-Path $src "3rdparty\qzxing\src\QZXing.pri"))) {
    $git = Get-Command git.exe -ErrorAction SilentlyContinue
    if ($git) {
        New-Item -ItemType Directory -Force (Join-Path $src "3rdparty") | Out-Null
        & $git.Source -c http.version=HTTP/1.1 clone --depth 1 https://github.com/ftylitak/qzxing.git (Join-Path $src "3rdparty\qzxing")
        if ($LASTEXITCODE -ne 0) { throw "QZXing download failed. Restore src\3rdparty\qzxing manually." }
    } else {
        throw "Missing src\3rdparty\qzxing and Git is unavailable."
    }
}

New-Item -ItemType Directory -Force $build | Out-Null
New-Item -ItemType Directory -Force $dist | Out-Null

Push-Location $build
try {
    & $qmake (Join-Path $src "V2Ray-Desktop.pro")
    if ($LASTEXITCODE -ne 0) { throw "qmake failed." }

    $make = $null
    if ($mingwMake) {
        $make = $mingwMake.FullName
        & $make -j1
    } else {
        $nmakeCommand = Get-Command nmake.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $nmakeCommand) {
            throw "No supported build tool was found. Add mingw32-make.exe or nmake.exe to PATH."
        }
        & $nmakeCommand.Source
    }
    if ($LASTEXITCODE -ne 0) { throw "Build failed." }
}
finally {
    Pop-Location
}

$exe = Join-Path $build "release\XAnouar-V2ray.exe"
if (-not (Test-Path $exe)) {
    $exe = Join-Path $build "XAnouar-V2ray.exe"
}
if (-not (Test-Path $exe)) { throw "XAnouar-V2ray.exe was not produced." }

Copy-Item $exe $dist -Force
& $deployQt "--release" "--qmldir" (Join-Path $src "ui") (Join-Path $dist "XAnouar-V2ray.exe")
if ($LASTEXITCODE -ne 0) {
    Write-Warning "windeployqt reported an issue; copying the Qt runtime manually."
}

Copy-Item (Join-Path $bin "*.dll") $dist -Force -ErrorAction SilentlyContinue
if ($toolchainBin) {
    Copy-Item (Join-Path $toolchainBin "*.dll") $dist -Force -ErrorAction SilentlyContinue
}
Copy-Item (Join-Path $QtPath "plugins") $dist -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item (Join-Path $QtPath "qml") $dist -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "Built: $(Join-Path $dist 'XAnouar-V2ray.exe')" -ForegroundColor Green
