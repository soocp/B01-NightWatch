param([Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9_-]{1,36}$')][string]$Run)
$ErrorActionPreference='Stop'
$work="$PSScriptRoot\runs\$Run"
$ev="$work\evidence"
$build=Get-Content "$work\build.json" -Raw|ConvertFrom-Json
function Get-WatchFingerprint($where){
    $names=Get-ChildItem -LiteralPath $where -File -Recurse -Force | Sort-Object FullName
    $lines=foreach($f in $names){
        if($f.Attributes -band [IO.FileAttributes]::ReparsePoint){ throw 'Unexpected link' }
        [IO.Path]::GetRelativePath($where,$f.FullName)+' '+(Get-FileHash -LiteralPath $f.FullName).Hash
    }
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($lines -join [char]10))))
}

$phases='seed','fork','hold','aid','readHold','readAid'
$parents=@{fork='seed';hold='fork';aid='fork';readHold='hold';readAid='aid'}
$results=foreach($step in $phases){
    $world="$work\$step\saves\Demo_World"
    $log=Get-Content "$ev\$step.log" -Raw
    $worldHash=(Get-Content "$ev\$step.ok" -Raw).Trim()
    $sourceHash=$null
    if($parents[$step]){
        $sourceHash=(Get-Content "$ev\$step.input" -Raw).Trim()
        if($sourceHash -ne (Get-Content "$ev\$($parents[$step]).ok" -Raw).Trim()){throw "$step came from the wrong parent"}
    }
    if((Get-WatchFingerprint $world) -ne $worldHash){throw "World changed: $step"}
    if((Get-FileHash -LiteralPath "$world\datapacks\B01-NightWatch.zip").Hash -ne ($build | Where-Object file -eq 'B01-NightWatch.zip').sha256){throw "Pack changed: $step"}
    if((Get-FileHash -LiteralPath "$work\$step\mods\watch-qa.jar").Hash -ne ($build | Where-Object file -eq 'watch-qa.jar').sha256){throw "Harness changed: $step"}
    $passed=[regex]::Match($log,"\[WATCH\] PASS $step checks=(\d+)")
    $all=[regex]::Matches($log,'\[WATCH\] CHECK (.+?) actual=(-?\d+) expected=(-?\d+)')
    if(!$passed.Success -or $all.Count -ne [int]$passed.Groups[1].Value -or !$all.Count -or $log -notmatch 'All dimensions are saved' -or $log -match 'WATCH\] FAIL|/FATAL|Failed to load function|Failed to parse|Unknown function|Display entityNot|Couldn.t load tag'){throw "Incomplete test $step"}
    foreach($m in $all){if($m.Groups[2].Value -ne $m.Groups[3].Value){throw "Failed: $($m.Value)"}}
    $metrics=[regex]::Match($log,'MSPT rolling n=(\d+) p50=([\d.]+) p95=([\d.]+) max=([\d.]+)')
    $times=[regex]::Matches($log,'CAMP t=(\d+) dayTime=(\d+) guards=(\d+) guardHP=\[([^\]]*)\] invaders=(\d+) zombieHP=\[([^\]]*)\] status=(-?\d+)')
    $camps=@(foreach($m in $times){[ordered]@{ticks=[int]$m.Groups[1].Value;time=[int]$m.Groups[2].Value;guards=[int]$m.Groups[3].Value;hp=$m.Groups[4].Value;zombies=[int]$m.Groups[5].Value;zombieHP=$m.Groups[6].Value;status=[int]$m.Groups[7].Value}})
    $tags=[regex]::Matches($log,'\[WATCH\] ATTR (\w+) maxHp=([\d.]+) damage=([\d.]+)')
    $attributes=@(foreach($m in $tags){[ordered]@{tag=$m.Groups[1].Value;health=[double]$m.Groups[2].Value;attack=[double]$m.Groups[3].Value}})
    $delay=[regex]::Matches($log,'Running (\d+)ms or (\d+) ticks behind')
    $delays=@(foreach($m in $delay){[int]$m.Groups[2].Value})
    [pscustomobject]@{step=$step;assertions=$all.Count;gameTicks=[int]([regex]::Match($log,'elapsedGameTicks=(\d+)').Groups[1].Value);
        attributes=$attributes;camp=$camps;lagTicks=$delays;sourceHash=$sourceHash;worldHash=$worldHash;
        rolling=[ordered]@{n=[int]$metrics.Groups[1].Value;p50=[double]$metrics.Groups[2].Value;p95=[double]$metrics.Groups[3].Value;max=[double]$metrics.Groups[4].Value}}
}
$sum=($results|Measure-Object assertions -Sum).Sum
$report=[ordered]@{run=$Run;checks=$sum;artifacts=$build;steps=$results}
$report | ConvertTo-Json -Depth 12|Set-Content "$ev\results.json" -Encoding utf8NoBOM
$results|Format-Table step,assertions,gameTicks,lagTicks
"All $sum checks matched and six saved worlds verified."
