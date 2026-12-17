param([switch]$RunDemo,[switch]$Assets,[ValidatePattern("^[A-Za-z0-9_-]+$")][string]$Lab)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$jdk=$env:JAVA_HOME
$game="$root\client"
$ver='1.20.1-Forge_47.4.28'
$dir="$game\versions\$ver"
$lib="$game\libraries"
$ev="$root\evidence"
$prof=Get-Content -LiteralPath "$dir\$ver.json" -Raw | ConvertFrom-Json
if ($prof.id -ne $ver -or $prof.javaVersion.majorVersion -ne 17 -or $prof.mainClass -ne 'cpw.mods.bootstraplauncher.BootstrapLauncher') { throw 'Unexpected profile' }
function Test-B01File($path,$sha) {
    if (!$sha -or (Get-FileHash -LiteralPath $path -Algorithm SHA1).Hash -ne $sha) {throw "Mismatch $path"}
}
Test-B01File "$dir\$ver.jar" $prof.downloads.client.sha1
Test-B01File "$game\assets\indexes\5.json" $prof.assetIndex.sha1
if ($Assets) {
    $idx=Get-Content -LiteralPath "$game\assets\indexes\5.json" -Raw | ConvertFrom-Json -AsHashtable
    $hashes=$idx.objects.Values.hash | Sort-Object -Unique
    foreach($hash in $hashes) { Test-B01File "$game\assets\objects\$($hash.Substring(0,2))\$hash" $hash }
    Write-Output "Assets verified: $($hashes.Count)"
}
$cp=foreach($l in $prof.libraries){
    if($l.rules -and $l.rules.os.name -notcontains 'windows'){continue}
    if($l.name -match 'natives-windows-(x86|arm64)$'){continue}
    $ar=$l.downloads.artifact
    $file=Join-Path $lib $ar.path
    Test-B01File $file $ar.sha1
    $file
}
Write-Output "Windows libraries verified: $($cp.Count)"
$forgeJars=Get-ChildItem "$lib\net\minecraftforge\forge" -Recurse -Filter '*.jar' -File
@("$dir\$ver.jar","$dir\$ver.json","$root\dev\mdk\gradle\wrapper\gradle-wrapper.jar") + $forgeJars.FullName + $cp | ForEach-Object {
   [pscustomobject]@{file=[IO.Path]::GetRelativePath($root,$_);sha256=(Get-FileHash -LiteralPath $_).Hash}
} | Export-Csv "$ev\client-files.csv"
if(!$RunDemo){return}
$log="forge-demo"
if($Lab) {
   $dir="$root\worlds\$Lab"
   $log="lab-$Lab"
   if(!(Test-Path $dir)){
      New-Item -Path "$dir\mods" -ItemType Directory -Force | Out-Null
      New-Item -Path "$dir\saves\Demo_World\datapacks" -ItemType Directory -Force | Out-Null
      Copy-Item "$root\build\B01-Street.zip" "$dir\saves\Demo_World\datapacks\B01-Street.zip"
      'Local test only' | Set-Content "$dir\.b01-qa"
      @('onboardAccessibility:false','renderDistance:5','simulationDistance:5','maxFps:30','pauseOnLostFocus:false','soundCategory_master:0.0') | Set-Content "$dir\options.txt" -Encoding ascii
   }
   if(!(Test-Path "$dir\.b01-qa") -or (Get-ChildItem "$dir\mods" -File | Where-Object Name -ne 'b01lab-qa.jar')) {throw 'Not a B01 lab'}
   if((Get-FileHash "$root\build\B01-Street.zip").Hash -ne (Get-FileHash "$dir\saves\Demo_World\datapacks\B01-Street.zip").Hash){throw 'Lab pack changed'}
   Copy-Item "$root\build\b01lab-qa.jar" "$dir\mods\b01lab-qa.jar"
   if(Test-Path "$ev\$log.log"){ Copy-Item "$ev\$log.log" "$ev\$log-$(Get-Date -Format yyyyMMddHHmmssfff).log" }
}
if(!$Lab -and (Get-ChildItem -LiteralPath "$dir\mods" -File)){throw 'Pure Forge only'}
if(Test-Path "$dir\logs\latest.log"){Copy-Item -LiteralPath "$dir\logs\latest.log" -Destination "$ev\previous-$(Get-Date -Format yyyyMMddHHmmssfff).log"}
$tmp="$root\isolated-tmp"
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
if($Lab){$opts=@("-Db01.disposable=$dir")+$opts}
$argfile="$tmp\$log.args"
$opts | ForEach-Object {'"'+$_.Replace('\','/')+'"'} | Set-Content -LiteralPath $argfile -Encoding utf8NoBOM
Push-Location $dir
try {
    & "$jdk\bin\java.exe" "@$argfile" *> "$ev\$log.log"
    Get-Content "$ev\$log.log" -Tail 10
    exit $LASTEXITCODE
} finally {Pop-Location}
