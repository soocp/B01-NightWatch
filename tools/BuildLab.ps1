$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$bin=(Join-Path $env:JAVA_HOME bin)
$lib="$root\client\libraries"
$files=Get-ChildItem $lib -Filter '*.jar' -Recurse -File
$cp=(@(($files | Where-Object Name -eq 'forge-1.20.1-47.4.28-client.jar').FullName) + $files.FullName) -join ';'
& node.exe "$root\tools\street.cjs"
if($LASTEXITCODE){throw 'Street generation failed'}
$lab="$root\dev\qa"
$out="$root\build"
New-Item -ItemType Directory -Force -Path "$out\classes" | Out-Null
& "$bin\javac.exe" --release 17 -proc:none -encoding UTF-8 -cp $cp -d "$out\classes" "$lab\src\b01\LocalTest.java"
if($LASTEXITCODE){throw 'JDK compile failed'}
$fixed='2026-12-17T00:00:00Z'

if(Test-Path "$root\dev\street\pack.mcmeta"){
    & "$bin\jar.exe" --create --file "$out\B01-Street.zip" --no-manifest "--date=$fixed" -C "$root\dev\street" .
    if($LASTEXITCODE){throw 'pack failed'}

}
& "$bin\jar.exe" --create --file "$out\b01lab-qa.jar" --no-manifest "--date=$fixed" -C "$out\classes" . -C "$lab\resources" META-INF -C "$lab\resources" pack.mcmeta
if($LASTEXITCODE){throw 'lab jar failed'}
Get-ChildItem "$out\*" -File | Get-FileHash | Format-Table Hash,Path
