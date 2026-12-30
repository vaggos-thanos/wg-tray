$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../Requirements.ps1')
foreach($n in 0..15){
 $net=[bool]($n -band 1);$wg=[bool]($n -band 2);$ws=[bool]($n -band 4);$modern=[bool]($n -band 8)
 $p=@(Get-WGPlan $net $wg $ws $modern)
 if(($p -contains 'Framework') -ne (!$net) -or ($p -contains 'WireGuard.WireGuard') -ne (!$wg) -or ($p -contains 'NTKERNEL.WireSockVPNClient') -ne (!$ws) -or ($p -contains 'UpgradeWireSock') -ne ($ws -and !$modern)){throw "Wrong plan $n"}
}
Write-Host '16 prerequisite plans PASS'
Get-ChildItem (Join-Path $PSScriptRoot '..') -Filter '*.ps1' | ForEach-Object {
 $tokens=$null;$issues=$null
 $null=[Management.Automation.Language.Parser]::ParseFile($_.FullName,[ref]$tokens,[ref]$issues)
 if($issues.Count){throw "$($_.Name) $issues"}
 Write-Host "Parser OK $($_.Name)"
}

foreach($id in @('WireGuard.WireGuard','NTKERNEL.WireSockVPNClient')){
 foreach($update in @($false,$true)){
  $argv=@(Get-WGInstallArguments $id $update)
  $verb=if($update){'upgrade'}else{'install'}
  if($argv[0] -ne $verb -or $argv[2] -cne $id -or $argv[5] -cne 'winget' -or ($argv -contains '--no-upgrade') -eq $update){throw 'Wrong WinGet operation'}
  foreach($flag in @('--exact','--source','--id','--silent','--accept-source-agreements','--accept-package-agreements','--disable-interactivity')){
   if($argv -notcontains $flag){throw "Missing $flag"}
  }
 }
}
Write-Host '4 WinGet command plans PASS'
