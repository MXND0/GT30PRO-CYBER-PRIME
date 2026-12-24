# Lightweight zero-Gradle Android APK builder for Cyber Prime Companion App (v2.0.0)
$ErrorActionPreference = "Stop"

$ROOT = Split-Path -Parent $MyInvocation.MyCommand.Path
$REPO = Split-Path -Parent $ROOT
$SDK = "C:\Android\Sdk"
$BT = "$SDK\build-tools\36.0.0"
$PLAT = "$SDK\platforms\android-36\android.jar"
$BUILD = Join-Path $env:TEMP "cyber_prime_apk_build"
$DIST = Join-Path $REPO "dist"
$OUT_APK = Join-Path $DIST "CyberPrime-v2.0.0.apk"

if (Test-Path $BUILD) { Remove-Item -Recurse -Force $BUILD }
New-Item -ItemType Directory -Force -Path "$BUILD\compiled_res","$BUILD\gen","$BUILD\classes","$BUILD\dex",$DIST | Out-Null

Write-Host "[1/6] Compiling resources (aapt2)..."
& "$BT\aapt2.exe" compile --dir "$ROOT\res" -o "$BUILD\compiled_res\res.zip"
if ($LASTEXITCODE -ne 0) { throw "aapt2 compile failed" }

Write-Host "[2/6] Linking resources & generating R.java (aapt2)..."
& "$BT\aapt2.exe" link -o "$BUILD\unsigned.apk" -I $PLAT --manifest "$ROOT\AndroidManifest.xml" --java "$BUILD\gen" --auto-add-overlay "$BUILD\compiled_res\res.zip"
if ($LASTEXITCODE -ne 0) { throw "aapt2 link failed" }

Write-Host "[3/6] Compiling Java sources (javac JDK 17 -> Java 11 bytecode)..."
$javaFiles = @(Get-ChildItem -Recurse -Filter "*.java" "$ROOT\src","$BUILD\gen" | ForEach-Object { $_.FullName })
& javac -source 11 -target 11 -encoding UTF-8 -cp $PLAT -d "$BUILD\classes" $javaFiles
if ($LASTEXITCODE -ne 0) { throw "javac failed" }

Write-Host "[4/6] Dexing bytecode (d8)..."
$classFiles = @(Get-ChildItem -Recurse -Filter "*.class" "$BUILD\classes" | ForEach-Object { $_.FullName })
& "$BT\d8.bat" --release --lib $PLAT --output "$BUILD\dex" $classFiles
if ($LASTEXITCODE -ne 0) { throw "d8 failed" }

Write-Host "[5/6] Adding classes.dex & aligning APK..."
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$za = [System.IO.Compression.ZipFile]::Open("$BUILD\unsigned.apk", [System.IO.Compression.ZipArchiveMode]::Update)
[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($za, "$BUILD\dex\classes.dex", "classes.dex", [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
$za.Dispose()

& "$BT\zipalign.exe" -f 4 "$BUILD\unsigned.apk" "$BUILD\aligned.apk"
if ($LASTEXITCODE -ne 0) { throw "zipalign failed" }

Write-Host "[6/6] Signing APK (debug keystore)..."
$ks = Join-Path $env:TEMP "cyber_prime_debug.jks"
if (-not (Test-Path $ks)) {
  & keytool -genkeypair -v -keystore $ks -storepass android -alias cyberprime -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=CYBERxEVO, O=CyberPrime, C=MX" | Out-Null
}
& "$BT\apksigner.bat" sign --ks $ks --ks-pass pass:android --key-pass pass:android --out $OUT_APK "$BUILD\aligned.apk"
if ($LASTEXITCODE -ne 0) { throw "apksigner failed" }

Remove-Item -Recurse -Force $BUILD -ErrorAction SilentlyContinue
Get-Item $OUT_APK | Select-Object FullName, Length
