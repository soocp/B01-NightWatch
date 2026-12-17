param([switch]$SelfTest)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$lib="$root\client\libraries"
$jdk=(Join-Path $env:JAVA_HOME bin)
$cp=@("$root\build\audit","$lib\com\electronwill\night-config\core\3.6.4\core-3.6.4.jar","$lib\com\electronwill\night-config\toml\3.6.4\toml-3.6.4.jar","$lib\com\google\code\gson\gson\2.10\gson-2.10.jar") -join ';'
New-Item -Path "$root\build\audit" -ItemType Directory -Force | Out-Null
& "$jdk\javac.exe" --release 17 -proc:none -encoding UTF-8 -cp $cp -d "$root\build\audit" "$PSScriptRoot\Inspect.java"
if($LASTEXITCODE){throw 'Audit compile failed'}
function Read-B01Jar([string]$Path) {
    $data=& "$jdk\java.exe" '-Dfile.encoding=UTF-8' -cp $cp Inspect $Path
    if($LASTEXITCODE){throw "Bad metadata: $Path"}
    return ($data|ConvertFrom-Json)
}
if($SelfTest) {
   $qa=Read-B01Jar "$root\build\b01lab-qa.jar"
   if($qa.mods[0].id -ne 'b01lab' -or $qa.mods[0].deps.Count -ne 2){throw 'Self-test failed'}
   $qa|ConvertTo-Json -Depth 10 | Set-Content "$root\evidence\audit-selftest.json"
}
$plan=Get-Content "$root\candidates.json" -Raw -Encoding utf8|ConvertFrom-Json
if($plan.Count -ne 20 -or ($plan.file|Sort-Object -Unique).Count -ne 20){throw 'Candidate manifest mismatch'}
$result=foreach($p in $plan) {
  if($p.file -notmatch '^[a-zA-Z0-9_.+-]+\.jar$'){throw 'Invalid name'}
  $path=Join-Path "$root\inbox" $p.file
  $state='missing';$hash=$null;$meta=$null;$actual=$null
  if(Test-Path -LiteralPath $path -PathType Leaf){
    $item=Get-Item -LiteralPath $path
    if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Links not allowed'}
    $hash=(Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash
    $actual=$item.Name
    try {$meta=Read-B01Jar $path;$state='metadata-only: verify origin, versions and sides'}
    catch {$state='invalid or missing Forge metadata'}
  }
  [pscustomobject]@{order=$p.order;name=$p.name;group=$p.group;candidate=$p.file;planSide=$p.side;source=$p.source;actualFile=$actual;sha256=$hash;metadata=$meta;status=$state;test='not run'}
}
$result|ConvertTo-Json -Depth 14|Set-Content -Encoding utf8NoBOM "$root\evidence\inventory.json"
$result|Group-Object status | Select-Object Count,Name
Get-ChildItem "$root\inbox" -File -Filter '*.jar' | Where-Object {$_.Name -notin $plan.file} | ForEach-Object {Write-Warning "Unlisted file ignored: $($_.Name)"}
if(Get-ChildItem "$root\server\mods" -Filter 'MouseTweaks*.jar'){throw 'Mouse Tweaks is client-only'}
