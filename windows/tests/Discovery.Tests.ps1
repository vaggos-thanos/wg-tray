$ErrorActionPreference='Stop'
# Import only the pure helpers, without executing the desktop or admin stages.
foreach($scriptName in @('Manage.ps1','Setup.ps1')){
 $tokens=$null;$issues=$null
 $tree=[Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot "../$scriptName"),[ref]$tokens,[ref]$issues)
 if($issues.Count){throw 'Parse failed'}
 foreach($f in $tree.FindAll({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst]},$true)){
  if($f.Name -in @('Get-ProfileFilenames','Write-ScanFrame','Read-ScanFrame','Test-OfficialService')){
   . ([scriptblock]::Create($f.Extent.Text))
  }
 }
}
$dir=[IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString('N'))))
try{
 $files=@('home-vpn.conf.dpapi','test-2.conf.dpapi','skip.conf','other.conf.dpapi.bak','bad name.conf.dpapi')
 foreach($file in $files){[IO.File]::WriteAllText((Join-Path $dir.FullName $file),'opaque test fixture')}
 $names=@(Get-ProfileFilenames $dir | Sort-Object)
 if(($names -join ',') -cne 'home-vpn,test-2'){throw "Unexpected scan: $names"}
 foreach($file in $files){if([IO.File]::ReadAllText((Join-Path $dir.FullName $file)) -ne 'opaque test fixture'){throw 'Changed storage'}}
 $map=[IO.MemoryMappedFiles.MemoryMappedFile]::CreateNew([System.Management.Automation.Language.NullString]::Value,65536)
 try{
  $accepted=$false
  try{$null=Read-ScanFrame $map;$accepted=$true}catch{}
  if($accepted){throw 'Unwritten frame accepted'}
  foreach($text in @("WG1`n",("WG1`n"+($names -join "`n")),("WG1`n"+('a'*32)))){
   Write-ScanFrame $map ([Text.Encoding]::ASCII.GetBytes($text))
   if((Read-ScanFrame $map) -cne $text){throw 'Broken discovery frame'}
  }
 }finally{$map.Dispose()}
}finally{$dir.Delete($true)}
function Get-ItemProperty([string]$LiteralPath,[string]$Name){return [pscustomobject]@{ImagePath=$script:command}}
$exe='C:\Program Files\WireGuard\wireguard.exe'
$conf='C:\Program Files\WireGuard\Data\Configurations\home-vpn.conf.dpapi'
$script:command='"'+$exe+'" /tunnelservice "'+$conf+'"'
if(!(Test-OfficialService 'test' $exe $conf)){throw 'Valid service rejected'}
$script:command+=' anything'
if(Test-OfficialService 'test' $exe $conf){throw 'Unexpected arguments accepted'}
$script:command='"'+$exe+'" /tunnelservice "C:\different.conf"'
if(Test-OfficialService 'test' $exe $conf){throw 'External service accepted'}
Write-Host 'Read-only discovery, memory handoff and service matching PASS'

$local='C:\ProgramData\WGTray\configs\eu-lab-wg-001.conf'
$script:command='"'+$exe+'" /tunnelservice '+$local
if(!(Test-OfficialService 'test' $exe $local)){throw 'Local service rejected'}
$script:command=$exe+' /tunnelservice '+$local
if(Test-OfficialService 'test' $exe $local){throw 'Ambiguous service command accepted'}
$script:command='"'+$exe+'" /tunnelservice "'+$conf+'"'
if(Test-OfficialService 'test' $exe $local){throw 'Different profile store accepted'}
