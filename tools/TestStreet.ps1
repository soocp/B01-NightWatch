param([ValidatePattern("^[A-Za-z0-9_-]+$")][string]$Lab=("Street"+(Get-Date -Format yyyyMMddHHmmss)))
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
if(Test-Path "$root\worlds\$Lab"){throw 'Select a fresh lab name. No existing world is overwritten.'}
& "$PSScriptRoot\BuildLab.ps1"
$files=@("$root\build\B01-Street.zip","$root\build\b01lab-qa.jar")
$first=Get-FileHash -LiteralPath $files
& "$PSScriptRoot\BuildLab.ps1"
$second=Get-FileHash -LiteralPath $files
if(Compare-Object $first.Hash $second.Hash){throw 'Non-reproducible build'}
foreach($pass in 'FIRST','REJOIN'){
    & "$PSScriptRoot\CheckClient.ps1" -RunDemo -Lab $Lab
    $code=$LASTEXITCODE
    $log=Get-Content "$root\evidence\lab-$Lab.log" -Raw
    if($code -ne 0 -or $log -notmatch "B01\] PASS $pass" -or
       $log -match 'B01\] FAIL|Display entityNot|Failed to load function|Failed to parse|/FATAL' -or
       $log -notmatch 'All dimensions are saved'){ throw "Review evidence\lab-$Lab.log ($pass)" }
    $dest=New-Item -Path "$root\snapshots\$Lab-$pass" -ItemType Directory
    Copy-Item -LiteralPath "$root\worlds\$Lab\saves\Demo_World" -Destination "$dest\Demo_World" -Recurse
    Copy-Item -LiteralPath (@("$root\evidence\lab-$Lab.log")+$files) -Destination $dest
    "Snapshot $pass => $dest"
}
