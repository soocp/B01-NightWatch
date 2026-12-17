param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9_-]{1,36}$')][string]$Run)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$jdk=(Join-Path $env:JAVA_HOME bin)
$work="$PSScriptRoot\runs\$Run"
if(Test-Path $work){throw 'Run name already used. Use a new one.'}
$out="$work\bin"
New-Item -ItemType Directory -Path $work,"$work\evidence",$out,"$work\classes" -Force|Out-Null
$lib="$root\client\libraries"
$files=Get-ChildItem $lib -Filter '*.jar' -Recurse -File
$cp=(@(($files | Where-Object Name -eq 'forge-1.20.1-47.4.28-client.jar').FullName) + $files.FullName) -join ';'
$fixed='2026-12-17T00:00:00Z'
$qa="$PSScriptRoot\qa"
if((Get-FileHash "$root\build\B01-Street.zip").Hash -ne '0249A801E96955CF3B178126EFE3D387FD3C93BF232E9B85AD3CBEE585FD799D'){throw 'Street baseline changed'}
Expand-Archive -LiteralPath "$root\build\B01-Street.zip" -DestinationPath "$work\pack"
if(Test-Path "$PSScriptRoot\watch.cjs"){
    & node.exe "$PSScriptRoot\watch.cjs" "$work\pack"
    if($LASTEXITCODE){throw 'Failed to prepare datapack'}
}
& "$jdk\javac.exe" --release 17 -proc:none -encoding UTF-8 -cp $cp -d "$work\classes" "$qa\WatchTest.java"
if($LASTEXITCODE){throw 'Compilation failed'}
& "$jdk\jar.exe" --create --file "$out\B01-NightWatch.zip" --no-manifest "--date=$fixed" -C "$work\pack" .
if($LASTEXITCODE){throw 'Pack build failed'}
& "$jdk\jar.exe" --create --file "$out\watch-qa.jar" --no-manifest "--date=$fixed" -C "$work\classes" . -C "$qa" META-INF -C "$qa" pack.mcmeta
if($LASTEXITCODE){throw 'Test JAR build failed'}
$artifacts=Get-ChildItem -LiteralPath $out -File| Sort-Object Name | ForEach-Object {
 [pscustomobject]@{file=$_.Name;sha256=(Get-FileHash -LiteralPath $_.FullName).Hash}
}
$artifacts | ConvertTo-Json | Set-Content "$work\build.json" -Encoding utf8NoBOM
$artifacts|Format-Table
'isolated' |Set-Content "$work\.watch-test"
