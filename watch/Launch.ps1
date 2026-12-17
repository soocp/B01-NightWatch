param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9_-]{1,36}$')][string]$Run,
 [Parameter(Mandatory)][ValidateSet('seed','fork','hold','aid','readHold','readAid','probe')][string]$Step)
$ErrorActionPreference='Stop'
$work="$PSScriptRoot\runs\$Run"
$root=Split-Path $PSScriptRoot
$jdk=$env:JAVA_HOME
$game="$root\client"
$ver='1.20.1-Forge_47.4.28'
$lib="$game\libraries"
$dir="$work\$Step"
$ev="$work\evidence"
if(!(Test-Path "$work\.watch-test" -PathType Leaf)){throw 'Bad workspace'}
if(Test-Path $dir){throw 'Step already exists, use a new run name.'}
$prof=Get-Content "$game\versions\$ver\$ver.json" -Raw|ConvertFrom-Json
if ($prof.id -ne $ver -or $prof.mainClass -ne 'cpw.mods.bootstraplauncher.BootstrapLauncher'){throw 'Profile changed'}
$manifest=Get-Content -LiteralPath "$work\build.json" -Raw|ConvertFrom-Json
foreach($art in $manifest){
    if((Get-FileHash -LiteralPath "$work\bin\$($art.file)").Hash -ne $art.sha256){throw 'Build has changed'}
}
function Test-B01File($path,$sha) {
    if (!$sha -or (Get-FileHash -LiteralPath $path -Algorithm SHA1).Hash -ne $sha) {throw "Mismatch $path"}
}
Test-B01File "$game\versions\$ver\$ver.jar" $prof.downloads.client.sha1
Test-B01File "$game\assets\indexes\5.json" $prof.assetIndex.sha1
$cp=foreach($l in $prof.libraries){
    if($l.rules -and $l.rules.os.name -notcontains 'windows'){continue}
    if($l.name -match 'natives-windows-(x86|arm64)$'){continue}
    $ar=$l.downloads.artifact
    $file=Join-Path $lib $ar.path
    Test-B01File $file $ar.sha1
    $file
}
Write-Output "Windows libraries verified: $($cp.Count)"
$log=$Step
$tmp="$dir\tmp"
New-Item -Path "$dir\mods","$dir\saves",$tmp -ItemType Directory -Force | Out-Null
$base=@{fork='seed';hold='fork';aid='fork';readHold='hold';readAid='aid'}[$Step]
$world="$dir\saves\Demo_World"
function Get-WatchFingerprint($where){
    $names=Get-ChildItem -LiteralPath $where -File -Recurse -Force | Sort-Object FullName
    $lines=foreach($f in $names){
        if($f.Attributes -band [IO.FileAttributes]::ReparsePoint){ throw 'Unexpected link' }
        [IO.Path]::GetRelativePath($where,$f.FullName)+' '+(Get-FileHash -LiteralPath $f.FullName).Hash
    }
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($lines -join [char]10))))
}
if($base){
    $source="$work\$base\saves\Demo_World"
    if(!(Test-Path "$ev\$base.ok") -or !(Test-Path "$source\level.dat")){throw "Unverified base $base"}
    Copy-Item -LiteralPath $source -Destination $world -Recurse
    $hash=Get-WatchFingerprint $world
    if($hash -ne (Get-Content -LiteralPath "$ev\$base.ok" -Raw).Trim()){throw 'Copy mismatch'}
    "$hash" | Set-Content "$ev\$Step.input" -Encoding ascii
} else {
    New-Item -Path "$world\datapacks" -ItemType Directory -Force | Out-Null
    Copy-Item "$work\bin\B01-NightWatch.zip" -Destination "$world\datapacks\B01-NightWatch.zip"
}
if((Get-FileHash "$world\datapacks\B01-NightWatch.zip").Hash -ne (Get-FileHash "$work\bin\B01-NightWatch.zip").Hash){throw 'Data pack changed'}
Copy-Item "$work\bin\watch-qa.jar" -Destination "$dir\mods\watch-qa.jar"
@('onboardAccessibility:false','renderDistance:5','simulationDistance:5','maxFps:30','pauseOnLostFocus:false','soundCategory_master:0.0') | Set-Content "$dir\options.txt" -Encoding ascii
$Step|Set-Content "$dir\.watch-qa" -Encoding ascii
$cp+= "$game\versions\$ver\$ver.jar"
$mp=@($cp | Where-Object { (Split-Path $_ -Leaf) -match '^(bootstraplauncher-|securejarhandler-|asm-.*9\.9\.1|asm-9\.9\.1|JarJarFileSystems-)' })
if($mp.Count -ne 8){throw "Invalid module path: $mp"}
$opts=@('-Xms512M','-Xmx3G',"-Djava.io.tmpdir=$tmp","-Dorg.lwjgl.system.SharedLibraryExtractPath=$tmp",
    "-DlibraryDirectory=$lib",'-DignoreList=bootstraplauncher,securejarhandler,asm-commons,asm-util,asm-analysis,asm-tree,asm,JarJarFileSystems,client-extra,fmlcore,javafmllanguage,lowcodelanguage,mclanguage,forge-,1.20.1-Forge_47.4.28.jar',
    '-DmergeModules=jna-5.10.0.jar,jna-platform-5.10.0.jar','-p',($mp -join ';'),
    '--add-modules','ALL-MODULE-PATH','--add-opens','java.base/java.util.jar=cpw.mods.securejarhandler',
    '--add-opens','java.base/java.lang.invoke=cpw.mods.securejarhandler','--add-exports','java.base/sun.security.util=cpw.mods.securejarhandler',
    '--add-exports','jdk.naming.dns/com.sun.jndi.dns=java.naming','-cp',($cp -join ';'),
    'cpw.mods.bootstraplauncher.BootstrapLauncher','--launchTarget','forgeclient','--fml.mcVersion','1.20.1',
    '--fml.forgeVersion','47.4.28','--fml.forgeGroup','net.minecraftforge','--fml.mcpVersion','20230612.114412',
    '--demo','--disableMultiplayer','--username','B01Demo','--accessToken','0','--version',$ver,'--gameDir',$dir,
    '--assetsDir',"$game\assets",'--assetIndex','5','--width','854','--height','480')
$opts=@("-Db01.disposable=$dir","-Db01.step=$Step")+$opts
$argfile="$tmp\args.txt"
$opts | ForEach-Object {'"'+$_.Replace('\','/')+'"'} | Set-Content -LiteralPath $argfile -Encoding utf8NoBOM
Push-Location $dir
try{
  & "$jdk\bin\java.exe" "@$argfile" *> "$ev\$log.log"
  $exit=$LASTEXITCODE
} finally {Pop-Location}
$content=Get-Content "$ev\$log.log" -Raw
$rows=(Get-Content "$ev\$log.log") | Where-Object { $_ -match '^\[WATCH\]' }
$rows | Set-Content "$ev\$Step.txt" -Encoding utf8NoBOM
$rows | Select-Object -Last 4
if($exit -ne 0 -or !$content.Contains("[WATCH] PASS $Step") -or $content -match 'WATCH\] FAIL|/FATAL|Failed to load function|Failed to parse|Unknown function|Display entityNot|Couldn.t load tag' -or $content -notmatch 'All dimensions are saved' -or !(Test-Path "$world\level.dat")){throw "Review $ev\$Step.log"}
Get-WatchFingerprint $world | Set-Content "$ev\$Step.ok" -Encoding ascii
