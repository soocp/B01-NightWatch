# B01. Every invocation uses a new work folder. ContinueFrom only copies fully saved steps.
param(
  [ValidatePattern('^[A-Za-z0-9_-]{1,36}$')][string]$Run=("Watch"+(Get-Date -Format yyyyMMddHHmmss)),
  [ValidatePattern('^[A-Za-z0-9_-]{1,36}$')][string]$ContinueFrom
)
$ErrorActionPreference='Stop'
$work="$PSScriptRoot\runs\$Run"
if($ContinueFrom){
    $old="$PSScriptRoot\runs\$ContinueFrom"
    if(!(Test-Path -LiteralPath "$old\.watch-test") -or $Run -eq $ContinueFrom){throw 'Supply an existing base and a new, different run name.'}
}
& "$PSScriptRoot\Build.ps1" -Run $Run
& node.exe "$PSScriptRoot\CheckPack.cjs" $Run
if($LASTEXITCODE){throw 'CheckPack failed'}
if($ContinueFrom -and (Compare-Object (Get-Content "$old\build.json") (Get-Content "$work\build.json"))){
    throw 'The data pack or the tester changed. Run fresh without -ContinueFrom.'
}
$parents=@{fork='seed';hold='fork';aid='fork';readHold='hold';readAid='aid'}
$ready=@{}
$copied=@{}
foreach($step in 'seed','fork','hold','aid','readHold','readAid'){
    $parent=$parents[$step]
    if($parent -and !$ready[$parent]){Write-Warning "No verified $parent for $step"; continue}
    try {
        if($ContinueFrom -and (!$parent -or $copied[$parent]) -and (Test-Path -LiteralPath "$old\evidence\$step.ok")){
            $prev=Get-Content "$old\evidence\$step.log" -Raw
            if(!$prev.Contains("[WATCH] PASS $step") -or !$prev.Contains('All dimensions are saved')){throw 'Incomplete log'}
            if($parent -and (Get-Content "$old\evidence\$step.input" -Raw).Trim() -ne (Get-Content "$work\evidence\$parent.ok" -Raw).Trim()){throw 'Snapshot chain mismatch'}
            if((Get-FileHash "$old\$step\mods\watch-qa.jar").Hash -ne (Get-FileHash "$work\bin\watch-qa.jar").Hash){throw 'Tester mismatch'}
            $tree=Get-ChildItem -LiteralPath "$old\$step\saves\Demo_World" -Force -Recurse
            if($tree | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }){throw 'Unexpected link in backup'}
            New-Item -Path "$work\$step\saves","$work\$step\mods" -ItemType Directory -Force | Out-Null
            Copy-Item -LiteralPath "$old\$step\saves\Demo_World" -Destination "$work\$step\saves\Demo_World" -Recurse
            Copy-Item -LiteralPath "$work\bin\watch-qa.jar" -Destination "$work\$step\mods"
            foreach($ext in 'log','txt','input'){
                if(Test-Path -LiteralPath "$old\evidence\$step.$ext"){
                    Copy-Item -LiteralPath "$old\evidence\$step.$ext" -Destination "$work\evidence"
                }
            }
            Copy-Item -LiteralPath "$old\evidence\$step.ok" -Destination "$work\evidence"
            $copied[$step]=$true
            "$step reused from $ContinueFrom" | Add-Content "$work\evidence\resume.txt" -Encoding utf8
        } else {
            & "$PSScriptRoot\Launch.ps1" -Run $Run -Step $step
        }
        & node.exe "$PSScriptRoot\ReadSaves.cjs" $Run $step
        if($LASTEXITCODE){throw "On-disk validation failed for $step"}
        $ready[$step]=$true
    } catch {
        Write-Warning "Failed step $step. $($_.Exception.Message)"
    }
}
if($ready.Count -ne 6){throw "Incomplete. Retained evidence in $work\evidence"}
& "$PSScriptRoot\Verify.ps1" -Run $Run
& node.exe "$PSScriptRoot\ReadSaves.cjs" $Run
if($LASTEXITCODE){throw 'Cross-world verification failed'}
