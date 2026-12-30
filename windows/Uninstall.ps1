# Removes WG Tray program files only. Does not remove drivers, VPN services or configs.
param([switch]$Elevated)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
$target=Join-Path $env:ProgramFiles 'WG Tray'
$exe=Join-Path $target 'WGTray.exe'
$runKey='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
function Clear-UserStartup {
 if(Test-Path -LiteralPath $runKey){
  $old=(Get-ItemProperty -LiteralPath $runKey -Name WGTray -ErrorAction SilentlyContinue).WGTray
  if($old -eq ('"'+$exe+'" --login')){Remove-ItemProperty -LiteralPath $runKey -Name WGTray -ErrorAction Stop}
 }
}
function Is-Admin {
 $p=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
 return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
try{
 if(!$Elevated){
  $answer=[Windows.Forms.MessageBox]::Show('Disconnect your WG Tray and WireSock tunnels, disable their startup, and delete enrolled native tunnels from WG Tray first. This removes the tray program only; your saved profiles and both VPN dependencies stay. Continue?','Uninstall WG Tray','YesNo','Question')
  if($answer -ne 'Yes'){exit 0}
  if(!(Is-Admin)){
   $ps=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
   $arg='-NoLogo -NoProfile -STA -ExecutionPolicy RemoteSigned -File "'+$PSCommandPath+'" -Elevated'
   $info=New-Object System.Diagnostics.ProcessStartInfo
   $info.FileName=$ps;$info.Arguments=$arg;$info.UseShellExecute=$true;$info.Verb='runas'
   $info.WindowStyle=[System.Diagnostics.ProcessWindowStyle]::Hidden
   $p=[System.Diagnostics.Process]::Start($info)
   if($null -eq $p){throw 'Unable to start administrator uninstaller.'}
   try{$p.WaitForExit();$code=$p.ExitCode;if($null -eq $code -or $code -ne 0){throw 'Administrator uninstall did not complete.'}}finally{$p.Dispose()}
   Clear-UserStartup
   [Windows.Forms.MessageBox]::Show('WG Tray removed. Profiles and third-party VPN software are preserved.','WG Tray','OK','Information')|Out-Null
   exit 0
  }
 }
 if(!(Is-Admin)){throw 'Administrator approval required'}
 if(Get-Process -Name WGTray -ErrorAction SilentlyContinue){throw 'Quit WG Tray from its tray icon before uninstalling.'}
 $tunnels='HKLM:\SOFTWARE\WGTray\Tunnels'
 if((Test-Path -LiteralPath $tunnels) -and @(Get-ChildItem -LiteralPath $tunnels).Count -gt 0){throw 'WG Tray still owns enrolled native WireGuard tunnels. Delete those profiles from WG Tray after disconnecting and disabling boot startup, then retry.'}
 if(Test-Path -LiteralPath $target){
  $dir=Get-Item -LiteralPath $target
  if($dir.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unsafe install directory'}
  foreach($name in @('WGTray.exe','Manage.ps1','Verify-Dependencies.ps1','Uninstall.ps1')){
   $file=Join-Path $target $name
   if(Test-Path -LiteralPath $file){
    if((Get-Item -LiteralPath $file).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unsafe installed file'}
   }
  }
  foreach($name in @('WGTray.exe','Manage.ps1','Verify-Dependencies.ps1','Uninstall.ps1')){
   $file=Join-Path $target $name
   if(Test-Path -LiteralPath $file){Remove-Item -LiteralPath $file -Force}
  }
  if(@(Get-ChildItem -LiteralPath $target -Force).Count -eq 0){Remove-Item -LiteralPath $target}
 }
 $shortcut=Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'WG Tray.lnk'
 if(Test-Path -LiteralPath $shortcut){
  $shell=New-Object -ComObject WScript.Shell
  if($shell.CreateShortcut($shortcut).TargetPath -eq $exe){Remove-Item -LiteralPath $shortcut -Force}
 }
 $arp='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\WGTray'
 if(Test-Path -LiteralPath $arp){Remove-Item -LiteralPath $arp -Force}
 if(!$Elevated){Clear-UserStartup;[Windows.Forms.MessageBox]::Show('WG Tray removed. Profiles and third-party VPN software are preserved.','WG Tray','OK','Information')|Out-Null}
 exit 0
}catch{
 [Windows.Forms.MessageBox]::Show($_.Exception.Message,'WG Tray uninstall','OK','Error')|Out-Null
 exit 1
}
