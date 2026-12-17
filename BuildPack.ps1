# Offline player pack only. No Minecraft or Forge installation required.
param([ValidatePattern('^[A-Za-z0-9_-]{1,36}$')][string]$Run=("Pack"+(Get-Date -Format yyyyMMddHHmmss)))
$ErrorActionPreference='Stop'
$w=Join-Path $PSScriptRoot watch
$work="$w\runs\$Run"
if(Test-Path -LiteralPath $work){throw 'Choose an unused run name.'}
$jar=Join-Path $env:JAVA_HOME 'bin\jar.exe'
if(!(Test-Path -LiteralPath $jar)){throw 'Set JAVA_HOME to a JDK 17 directory.'}
New-Item -Path "$work\source\tools","$work\bin" -ItemType Directory -Force | Out-Null
Copy-Item -LiteralPath "$PSScriptRoot\tools\street.cjs" -Destination "$work\source\tools"
& node.exe "$work\source\tools\street.cjs"
if($LASTEXITCODE){throw 'Street generation failed'}
$fixed='--date=2026-12-17T00:00:00Z'
& $jar --create --file "$work\bin\B01-Street.zip" --no-manifest $fixed -C "$work\source\dev\street" .
if($LASTEXITCODE){throw 'Baseline build failed'}
Expand-Archive -LiteralPath "$work\bin\B01-Street.zip" -DestinationPath "$work\pack"
& node.exe "$w\watch.cjs" "$work\pack"
if($LASTEXITCODE){throw 'Night Watch generation failed'}
& node.exe "$w\CheckPack.cjs" $Run
if($LASTEXITCODE){throw 'Structure checks failed'}
& $jar --create --file "$work\bin\B01-NightWatch.zip" --no-manifest $fixed -C "$work\pack" .
if($LASTEXITCODE){throw 'Player pack build failed'}
foreach($file in "$PSScriptRoot\build\B01-Street.zip","$w\B01-NightWatch.zip"){
    $name=Split-Path $file -Leaf
    $built=Get-FileHash -LiteralPath "$work\bin\$name"
    "$name SHA-256 $($built.Hash)"
    if($built.Hash -ne (Get-FileHash -LiteralPath $file).Hash){throw "Differs from shipped version. Review $($built.Path)."}
}
"Both ZIPs match. Player file $work\bin\B01-NightWatch.zip"
