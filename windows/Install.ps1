# Administrator stage. Triggered by Setup.ps1 after a non-elevated build.
# No driver/service operations; no changes to user profiles or HKCU.
param([switch]$Interactive,[switch]$WaitForTray,[string]$ExpectedHashes='',[string]$DiscoveryToken='')
$ErrorActionPreference='Stop'
Set-Location -LiteralPath $PSScriptRoot
$target=Join-Path $env:ProgramFiles 'WG Tray'
$root=Join-Path $env:ProgramData 'WGTray'
$arp='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\WGTray'
$files=@('WGTray.exe','Manage.ps1','Verify-Dependencies.ps1','Uninstall.ps1')
$sources=@('dist\WGTray.exe','Manage.ps1','Verify-Dependencies.ps1','Uninstall.ps1')
$trustedSids=@('S-1-5-18','S-1-5-32-544','S-1-3-0','S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
$adminSid=New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544')
$systemSid=New-Object Security.Principal.SecurityIdentifier('S-1-5-18')
$userSid=New-Object Security.Principal.SecurityIdentifier('S-1-5-32-545')
function Assert-PlainPath([string]$path,[bool]$directory){
 $item=Get-Item -LiteralPath $path
 if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or ($item.PSIsContainer -ne $directory)){throw "Unsafe path: $path"}
}
function New-PrivateDirectory([string]$path){
 if(Test-Path -LiteralPath $path){
  Assert-PlainPath $path $true
  $acl=Get-Acl -LiteralPath $path
  if(!$acl.AreAccessRulesProtected -or $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -notin @('S-1-5-18','S-1-5-32-544')){throw "Existing private directory was not securely installed: $path"}
  foreach($a in $acl.Access){if($a.AccessControlType -eq 'Allow' -and $a.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value -notin @('S-1-5-18','S-1-5-32-544')){throw "Unsafe existing private directory ACL: $path"}}
  return
 }
 $acl=New-Object Security.AccessControl.DirectorySecurity
 $acl.SetOwner($adminSid);$acl.SetAccessRuleProtection($true,$false)
 foreach($sid in @($adminSid,$systemSid)){
  $rule=New-Object Security.AccessControl.FileSystemAccessRule($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow')
  $acl.AddAccessRule($rule)
 }
 [IO.Directory]::CreateDirectory($path,$acl)|Out-Null
}
function Assert-ProtectedInstall([string]$path,[bool]$directory){
 Assert-PlainPath $path $directory
 $acl=Get-Acl -LiteralPath $path
 $owner=$acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
 if($owner -notin $trustedSids){throw "Untrusted installation owner: $path"}
 # Reject discretionary write/ownership access by non-admin identities.
 $writeMask=2 -bor 4 -bor 16 -bor 64 -bor 256 -bor 65536 -bor 262144 -bor 524288
 foreach($ace in $acl.Access){
  if($ace.AccessControlType -ne 'Allow'){continue}
  if(($ace.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly) -ne 0){continue}
  $sid=$ace.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value
  if($sid -notin $trustedSids -and (([int]$ace.FileSystemRights -band $writeMask) -ne 0)){throw "Non-administrator write permissions detected: $path"}
 }
}
function New-InstallDirectory([string]$path){
 if(Test-Path -LiteralPath $path){Assert-ProtectedInstall $path $true;return}
 $acl=New-Object Security.AccessControl.DirectorySecurity
 $acl.SetOwner($adminSid); $acl.SetAccessRuleProtection($true,$false)
 foreach($sid in @($adminSid,$systemSid)){
  $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow')))
 }
 $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($userSid,'ReadAndExecute','ContainerInherit,ObjectInherit','None','Allow')))
 [IO.Directory]::CreateDirectory($path,$acl)|Out-Null
}
function Write-Arp {
 if(!(Test-Path -LiteralPath $arp)){New-Item -Path $arp -Force | Out-Null}
 $exe=Join-Path $target 'WGTray.exe'; $uninstaller=Join-Path $target 'Uninstall.ps1'
 $powerShell=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
 $values=@{DisplayName='WG Tray';DisplayVersion='0.5.5';Publisher='WG Tray contributors';InstallLocation=$target;DisplayIcon=$exe;UninstallString=('"'+$powerShell+'" -NoLogo -NoProfile -STA -ExecutionPolicy RemoteSigned -File "'+$uninstaller+'"')}
 foreach($key in $values.Keys){New-ItemProperty -LiteralPath $arp -Name $key -Value $values[$key] -PropertyType String -Force | Out-Null}
 foreach($key in @('NoModify','NoRepair')){New-ItemProperty -LiteralPath $arp -Name $key -Value 1 -PropertyType DWord -Force | Out-Null}
}
$stage=$null
$stageCreated=$false
$shortcut=$null
$shortcutExisted=$false
$arpExisted=$false
$metadataTouched=$false
$backups=@{}
$installed=New-Object 'System.Collections.Generic.List[string]'
$success=$false
$rollbackErrors=@()
try {
 $principal=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
 if(!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Administrator approval is required for program installation.'}
 if(!$ExpectedHashes){throw 'Use WG Tray Setup to verify the payload before elevation.'}
 $expected=$ExpectedHashes.Split(',')
 if($expected.Count -ne $sources.Count -or @($expected | Where-Object {$_ -notmatch '^[A-Fa-f0-9]{64}$'}).Count -ne 0){throw 'Invalid installer hash manifest.'}
 if($WaitForTray){
  for($i=0;$i -lt 100;$i++){
   if(!(Get-Process -Name WGTray -ErrorAction SilentlyContinue)){break}
   Start-Sleep -Milliseconds 100
  }
 }
 if(Get-Process -Name WGTray -ErrorAction SilentlyContinue){throw 'Quit WG Tray from its tray menu before updating.'}
 for($i=0;$i -lt $sources.Count;$i++){
  $source=Join-Path $PSScriptRoot $sources[$i]
  Assert-PlainPath $source $false
  if((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $expected[$i]){throw 'Payload changed after the build. Close setup and try again.'}
 }
 $wg=Join-Path $env:ProgramFiles 'WireGuard\wireguard.exe'
 if(!(Test-Path -LiteralPath $wg -PathType Leaf) -or (Get-AuthenticodeSignature -LiteralPath $wg).Status -ne 'Valid'){throw 'Install a valid signed WireGuard from its official website first.'}
 New-PrivateDirectory $root
 New-PrivateDirectory (Join-Path $root 'configs')
 New-InstallDirectory $target
 # Do not overwrite another application's shortcut or uninstall registration.
 $shortcut=Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'WG Tray.lnk'
 $shortcutExisted=Test-Path -LiteralPath $shortcut
 $shell=New-Object -ComObject WScript.Shell
 if($shortcutExisted){
  Assert-PlainPath $shortcut $false
  if($shell.CreateShortcut($shortcut).TargetPath -ne (Join-Path $target 'WGTray.exe')){throw 'WG Tray shortcut already belongs to another installation.'}
 }
 $arpExisted=Test-Path -LiteralPath $arp
 if($arpExisted -and ((Get-ItemProperty -LiteralPath $arp).InstallLocation -ne $target)){throw 'WG Tray uninstall key already belongs to another installation.'}
 if($arpExisted){
  $oldDisplay=(Get-ItemProperty -LiteralPath $arp).DisplayVersion
  if($oldDisplay -and [version]$oldDisplay -gt [version]'0.5.5'){throw 'Downgrade blocked.'}
 }
 # Stage and verify copied bytes in an administrator-protected directory.
 $stage=Join-Path $target ('.setup-'+[Guid]::NewGuid().ToString('N'))
 New-PrivateDirectory $stage
 $stageCreated=$true
 for($i=0;$i -lt $sources.Count;$i++){
  $candidate=Join-Path $stage $files[$i]; $source=Join-Path $PSScriptRoot $sources[$i]
  Copy-Item -LiteralPath $source -Destination $candidate
  if((Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash -ne $expected[$i]){throw 'Copied payload verification failed.'}
  $dest=Join-Path $target $files[$i]
  if(Test-Path -LiteralPath $dest){Assert-ProtectedInstall $dest $false}
 }
 # Backup existing application files. Never copy or replace VPN configuration files.
 for($i=0;$i -lt $files.Count;$i++){
  $dest=Join-Path $target $files[$i];$candidate=Join-Path $stage $files[$i]
  if(Test-Path -LiteralPath $dest){
   $backup=Join-Path $stage ($files[$i]+'.previous')
   [IO.File]::Move($dest,$backup);$backups[$dest]=$backup
  }
  [IO.File]::Move($candidate,$dest)
  $installed.Add($dest)
  # A same-volume move can retain private staging ACLs. Explicit access for users
  # is read + execute only, so the elevated helper cannot be modified by them.
  $acl=New-Object Security.AccessControl.FileSecurity
  $acl.SetOwner($adminSid);$acl.SetAccessRuleProtection($true,$false)
  foreach($sid in @($adminSid,$systemSid)){
   $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($sid,'FullControl','Allow')))
  }
  $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($userSid,'ReadAndExecute','Allow')))
  Set-Acl -LiteralPath $dest -AclObject $acl
  Assert-ProtectedInstall $dest $false
  if((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne $expected[$i]){throw 'Installed payload verification failed.'}
 }
 $metadataTouched=$true
 $link=$shell.CreateShortcut($shortcut)
 $link.TargetPath=Join-Path $target 'WGTray.exe';$link.WorkingDirectory=$target;$link.Save()
 Write-Arp
 $success=$true
 if($DiscoveryToken){
  try{
   $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
   & (Join-Path $target 'Manage.ps1') -Action Discover -Name scan -UserSid $sid -ScanToken $DiscoveryToken
  }catch{Write-Warning 'WireGuard discovery unavailable. Retry from the tray.'}
 }
 Write-Host 'WG Tray program installed. Profiles, services and vendor drivers unchanged.'
}catch{
 $reason=$_.Exception.Message
 $rollbackErrors=@()
 # Roll back only our application files; preserve existing private configs and services.
 foreach($dest in $installed){try{if(Test-Path -LiteralPath $dest){Remove-Item -LiteralPath $dest -Force}}catch{$rollbackErrors+= $_.Exception.Message}}
 foreach($dest in $backups.Keys){try{if(!(Test-Path -LiteralPath $dest)){[IO.File]::Move($backups[$dest],$dest)}}catch{$rollbackErrors+= $_.Exception.Message}}
 if($metadataTouched){
  if($arpExisted -and $oldDisplay){try{Set-ItemProperty -LiteralPath $arp -Name DisplayVersion -Value $oldDisplay}catch{$rollbackErrors+= $_.Exception.Message}}
  if(!$shortcutExisted -and $shortcut -and (Test-Path -LiteralPath $shortcut)){try{Remove-Item -LiteralPath $shortcut -Force}catch{$rollbackErrors+= $_.Exception.Message}}
  if(!$arpExisted -and (Test-Path -LiteralPath $arp)){try{Remove-Item -LiteralPath $arp -Force}catch{$rollbackErrors+= $_.Exception.Message}}
 }
 if($rollbackErrors.Count -gt 0){$reason += ' Rollback needs administrator attention: '+($rollbackErrors -join '; ')}
 [Console]::Error.WriteLine($reason)
 if($Interactive){Add-Type -AssemblyName System.Windows.Forms;[Windows.Forms.MessageBox]::Show($reason,'WG Tray administrator setup','OK','Error')|Out-Null}
}finally{
 # Preserve backups if rollback was incomplete.
 if($stageCreated -and $stage -and (Test-Path -LiteralPath $stage) -and ($success -or $rollbackErrors.Count -eq 0)){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}
}
if($success){exit 0};exit 1
