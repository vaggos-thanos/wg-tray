# WG Tray one-click setup. Run as the ordinary desktop user.
# Precompiled installer with signed vendor prerequisites.
param([switch]$TrayUpdate)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$guard=New-Object Threading.Mutex($false,'Local\WGTray.Install')
try{$acquired=$guard.WaitOne(0)}catch [Threading.AbandonedMutexException]{$acquired=$true}
if(!$acquired){Add-Type -AssemblyName System.Windows.Forms;[Windows.Forms.MessageBox]::Show('WG Tray setup is already open.')|Out-Null;exit 2}
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$script:busy = $false
$script:exitCode = 2
$script:canInstall = $false
$script:wsPresent = $false
$script:logDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'WGTray\SetupLogs'
$script:log = Join-Path $script:logDir ('setup-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
[IO.Directory]::CreateDirectory($script:logDir) | Out-Null
$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$wg = Join-Path $env:ProgramFiles 'WireGuard\wireguard.exe'
$ws = Join-Path $env:ProgramFiles 'WireSock Secure Connect\command-line\wiresock-connect-cli.exe'
$wgPage = 'https://www.wireguard.com/install/'
$wsPage = 'https://wiresock.net/wiresock-secure-connect/download-wiresock-vpn-client/'

$form = New-Object Windows.Forms.Form
$form.Text = 'WG Tray Setup 0.5.5'
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object Drawing.Size(632, 536)
$form.MinimumSize = $form.Size
$form.MaximizeBox = $false
$form.FormBorderStyle = 'FixedDialog'
$form.Font = New-Object Drawing.Font('Segoe UI', 10)
$form.BackColor = [System.Drawing.Color]::FromArgb(20,24,32)
$form.ForeColor = [System.Drawing.Color]::FromArgb(231,237,242)
$muted = [System.Drawing.Color]::FromArgb(158,174,188)
$green = [System.Drawing.Color]::FromArgb(101,235,174)
$amber = [System.Drawing.Color]::FromArgb(246,188,77)
$red = [System.Drawing.Color]::FromArgb(246,119,119)

function New-Label($text,$x,$y,$w,$h) {
 $l = New-Object Windows.Forms.Label
 $l.Text = $text; $l.SetBounds($x,$y,$w,$h); $l.AutoEllipsis = $true
 $form.Controls.Add($l); return $l
}
function New-Button($text,$x,$y,$w,$h) {
 $b = New-Object Windows.Forms.Button
 $b.Text=$text; $b.SetBounds($x,$y,$w,$h)
 $b.FlatStyle='Flat'; $b.FlatAppearance.BorderColor=[System.Drawing.Color]::FromArgb(75,90,104)
 $b.BackColor=[System.Drawing.Color]::FromArgb(47,57,67); $b.ForeColor=$form.ForeColor
 $form.Controls.Add($b); return $b
}
try{ $form.Icon=[Drawing.Icon]::new((Join-Path $PSScriptRoot 'WGTray.ico'),32,32)
$logo=New-Object Windows.Forms.PictureBox
$logo.Image=([Drawing.Icon]::new($form.Icon,48,48)).ToBitmap()
$logo.SetBounds(18,12,48,48);$form.Controls.Add($logo)
}catch{ $form.Icon=[Drawing.SystemIcons]::Application }
$title = New-Label 'WG Tray' 75 17 490 40
$title.Font = New-Object Drawing.Font('Segoe UI', 20, [System.Drawing.FontStyle]::Bold)
$title.ForeColor=$green
$subtitle = New-Label 'Install / update  |  Windows 10 and 11 x64  |  v0.5.5' 22 58 588 26
$subtitle.ForeColor=$muted

$null = New-Label 'WireGuard for Windows  (required)' 22 101 410 23
$wgStatus = New-Label 'Checking...' 22 125 410 25
$wgLink = New-Button 'Official download' 445 111 164 34
$null = New-Label 'WireSock Secure Connect  (app tunneling)' 22 162 410 23
$wsStatus = New-Label 'Checking...' 22 187 410 25
$wsLink = New-Button 'Official download' 445 174 164 34
$frameworkStatus = New-Label '.NET Framework 4.8: checking...' 22 232 420 24
$recheck = New-Button 'Recheck' 445 226 164 33

$startup = New-Object Windows.Forms.CheckBox
$startup.Text = 'Start WG Tray automatically when I sign in'
$startup.Checked = $true; $startup.SetBounds(22,270,575,26); $form.Controls.Add($startup)
$launch = New-Object Windows.Forms.CheckBox
$launch.Text = 'Launch tray after installation'
$launch.Checked = $true; $launch.SetBounds(22,297,575,26); $form.Controls.Add($launch)

$syncBox=New-Object Windows.Forms.CheckBox
$syncBox.Text='Link existing WireGuard profiles on launch (names only)'
$syncBox.Checked=([Microsoft.Win32.Registry]::GetValue('HKEY_CURRENT_USER\Software\WGTray','OfficialScanV1',0) -ne 1)
$syncBox.SetBounds(22,324,580,26)
$form.Controls.Add($syncBox)
$output = New-Object Windows.Forms.TextBox
$output.Multiline=$true; $output.ReadOnly=$true; $output.ScrollBars='Vertical'; $output.WordWrap=$true
$output.SetBounds(22,365,587,109); $output.BackColor=[System.Drawing.Color]::FromArgb(18,23,29); $output.ForeColor=$muted
$form.Controls.Add($output)
$install = New-Button 'Install WG Tray' 414 492 195 31
$install.BackColor=$green; $install.ForeColor=[System.Drawing.Color]::FromArgb(12,30,20)
$close = New-Button 'Close' 22 492 100 31
$logButton = New-Button 'View setup log' 132 492 150 31
$install.Enabled=$false
$installedExe=Join-Path $env:ProgramFiles 'WG Tray\WGTray.exe'
$oldVersion=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\WGTray' -Name DisplayVersion -ErrorAction SilentlyContinue).DisplayVersion
if(Test-Path -LiteralPath $installedExe){
 $startup.Checked=((Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name WGTray -ErrorAction SilentlyContinue).WGTray -eq ('"'+$installedExe+'" --login'))
 $install.Text=if($oldVersion -eq '0.5.5'){'Repair WG Tray'}else{'Update WG Tray'}
 $subtitle.Text="Installed $oldVersion   →   0.5.5   ·   Profiles and tunnel services are preserved"
}
function Write-Log([string]$message) {
 $line = ('[{0}] {1}' -f (Get-Date -Format HH:mm:ss), $message)
 Add-Content -LiteralPath $script:log -Value $line -Encoding UTF8
 $output.AppendText($line + [Environment]::NewLine)
 $output.SelectionStart=$output.TextLength; $output.ScrollToCaret(); $output.Refresh()
}
function Test-Administrator {
 $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
 return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Test-SignedExe([string]$path) {
 if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return 'Missing' }
 try {
  $sig = Get-AuthenticodeSignature -LiteralPath $path
  if ($sig.Status -eq 'Valid') { return 'Valid' }
  return ('Signature: ' + $sig.Status)
 } catch { return 'Signature check failed' }
}
function Set-State($label,[string]$text,[System.Drawing.Color]$color) {
 $label.Text=$text; $label.ForeColor=$color; $label.Refresh()
}
function Check-Dependencies {
 $install.Enabled=$false; $script:canInstall=$false
 $osMajor = 0
 try { $osMajor = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentMajorVersionNumber).CurrentMajorVersionNumber } catch {}
 $supported = [Environment]::Is64BitOperatingSystem -and [Environment]::Is64BitProcess -and ($env:PROCESSOR_ARCHITECTURE -eq 'AMD64') -and ($osMajor -ge 10)
 $framework = 0
 try { $framework = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -Name Release).Release } catch {}

 $dotnetOk = ($framework -ge 528040)
 if ($dotnetOk -and $supported) { Set-State $frameworkStatus '.NET Framework 4.8 or newer: ready' $green }
 elseif (!$supported) { Set-State $frameworkStatus 'Unsupported Windows / processor architecture' $red }
 else { Set-State $frameworkStatus '.NET Framework 4.8 will be installed' $amber }
 $w = Test-SignedExe $wg
 if ($w -eq 'Valid') { Set-State $wgStatus 'Installed - valid Authenticode signature' $green } elseif ($w -eq 'Missing') { Set-State $wgStatus 'Will install automatically' $amber } else { Set-State $wgStatus $w $red }
 $s = Test-SignedExe $ws
 $script:wsPresent = $s -ne 'Missing'
 if ($s -eq 'Valid') { Set-State $wsStatus 'Installed - CLI signature valid; driver check at install' $green }
 elseif ($s -eq 'Missing') { Set-State $wsStatus 'Will install automatically for app tunneling' $amber }
 else { Set-State $wsStatus $s $red }
 $normal = !(Test-Administrator)
 $script:canInstall = $supported -and ($w -in @('Valid','Missing')) -and (($s -eq 'Valid') -or ($s -eq 'Missing')) -and $normal
 if($oldVersion -and [version]$oldVersion -gt [version]'0.5.5'){$script:canInstall=$false;Write-Log 'A newer WG Tray is already installed. Downgrade blocked.'}
 if ($normal -eq $false) { Write-Log 'Close setup and launch the installer normally, not as administrator.' }
 elseif ($script:canInstall) { Write-Log 'Setup installs missing dependencies and updates incompatible WireSock via WinGet or vendor downloads. By installing, you accept applicable vendor and source agreements.' }
 else { Write-Log 'Install blocked until required checks pass.' }
 $install.Enabled=$script:canInstall
}
function Set-Working([bool]$value) {
 $script:busy=$value
 foreach($control in @($close,$recheck,$wgLink,$wsLink,$startup,$launch,$syncBox,$logButton)) { $control.Enabled=!$value }
 $install.Enabled=(!$value -and $script:canInstall)
 $form.UseWaitCursor=$value
}
function Quote-Arg([string]$value) {
 if ($value.Contains('"') -or $value.EndsWith('\')) { throw 'Invalid installer argument' }
 return ('"' + $value + '"')
}
# Use System.Diagnostics.Process directly: Start-Process -PassThru with
# redirected streams can lose the Windows process handle and return a null ExitCode.
# Hold the actual process object until WaitForExit completes; never treat null as 0.
function Invoke-SetupProcess([string]$arguments,[bool]$elevated=$false) {
 $info=New-Object System.Diagnostics.ProcessStartInfo
 $info.FileName=$ps
 $info.Arguments=$arguments
 $info.WorkingDirectory=$PSScriptRoot
 $info.UseShellExecute=$elevated
 $info.WindowStyle=[System.Diagnostics.ProcessWindowStyle]::Hidden
 if($elevated){
  $info.Verb='runas'
 }else{
  $info.CreateNoWindow=$true
  $info.RedirectStandardOutput=$true
  $info.RedirectStandardError=$true
 }
 $process=New-Object System.Diagnostics.Process
 $process.StartInfo=$info
 try{
  if(!$process.Start()){throw 'Could not start the required process.'}
  if($elevated -and $TrayUpdate){
   # Runas returned successfully. The user has approved UAC and the
   # administrator stage is waiting for the old UI to release its files.
   $evt=[Threading.EventWaitHandle]::OpenExisting('Local\WGTray.RequestExit')
   try { $null=$evt.Set() } finally { $evt.Dispose() }
  }
  # Drain both pipes asynchronously before the wait to prevent a full-pipe deadlock.
  if(!$elevated){
   $stdoutTask=$process.StandardOutput.ReadToEndAsync()
   $stderrTask=$process.StandardError.ReadToEndAsync()
  }
  while(!$process.WaitForExit(80)){[System.Windows.Forms.Application]::DoEvents()}
  $process.WaitForExit()
  $code=$process.ExitCode
  if($null -eq $code){throw 'The operating system did not return a process exit code. Installation stopped.'}
  $stdout='';$stderr=''
  if(!$elevated){$stdout=$stdoutTask.GetAwaiter().GetResult();$stderr=$stderrTask.GetAwaiter().GetResult()}
  return [pscustomobject]@{ExitCode=$code;Stdout=$stdout;Stderr=$stderr}
 }finally{$process.Dispose()}
}
function Test-ProcessExitCodes {
 foreach($expected in @(0,37)){
  $result=Invoke-SetupProcess ('-NoLogo -NoProfile -NonInteractive -Command "exit '+$expected+'"')
  if($result.ExitCode -ne $expected){throw ('Process supervisor self-test failed; expected '+$expected+', received '+$result.ExitCode)}
 }
 Write-Log 'Process exit-code self-test passed (0 and 37).'
}
function Run-Stage([string]$script,[string]$label) {
 Write-Log $label
 $args = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File ' + (Quote-Arg $script)
 $result=Invoke-SetupProcess $args
 foreach($stream in @($result.Stdout,$result.Stderr)){
  foreach($line in ($stream -split '\r?\n')){if($line.Trim()){Write-Log $line}}
 }
 Write-Log ($label+' exit code: '+$result.ExitCode)
 if($result.ExitCode -ne 0){throw "$label failed (exit code $($result.ExitCode)). See setup log."}
}
function Read-ScanFrame($map){
 $v=$map.CreateViewStream(0,65536,[IO.MemoryMappedFiles.MemoryMappedFileAccess]::Read)
 try{
  $reader=[IO.BinaryReader]::new($v)
  $len=$reader.ReadInt32()
  if($len -lt 4 -or $len -gt 65531){throw 'Scan unavailable'}
  $inventory=[Text.Encoding]::ASCII.GetString($reader.ReadBytes($len))
  if(!$inventory.StartsWith("WG1`n")){throw 'Invalid scan response'}
  return $inventory
 }finally{$v.Dispose()}
}
function Test-TrayRuntime([string]$path){
 Write-Log 'Testing WG Tray under the local .NET Framework before replacing any app files.'
 $psi=[Diagnostics.ProcessStartInfo]::new()
 $psi.FileName=$path
 $psi.WorkingDirectory=Split-Path -Parent $path
 $psi.Arguments='--self-test'
 $psi.UseShellExecute=$false
 $psi.RedirectStandardOutput=$true
 $psi.RedirectStandardError=$true
 $psi.CreateNoWindow=$true
 $child=[Diagnostics.Process]::Start($psi)
 try{
  $outTask=$child.StandardOutput.ReadToEndAsync()
  $errTask=$child.StandardError.ReadToEndAsync()
  $clock=[Diagnostics.Stopwatch]::StartNew()
  while(!$child.WaitForExit(80)){
   [Windows.Forms.Application]::DoEvents()
   if($clock.Elapsed.TotalSeconds -gt 30){$child.Kill();throw 'Runtime check timed out. Existing application files unchanged.'}
  }
  $child.WaitForExit()
  $result=$outTask.GetAwaiter().GetResult().Trim()
  $details=$errTask.GetAwaiter().GetResult().Trim()
  if($details){Write-Log $details}
  if($child.ExitCode -ne 0){throw "WG Tray runtime test failed ($($child.ExitCode)). Existing program files unchanged. $details"}
  Write-Log 'WG Tray runtime check passed.'
 }finally{$child.Dispose()}
}
function Start-VerifiedTray([string]$path){
 $token=[Guid]::NewGuid().ToString('N')
 $ready=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,('Local\WGTray.Ready.'+$token))
 $child=$null
 try{
  $psi=[Diagnostics.ProcessStartInfo]::new()
  $psi.FileName=$path
  $psi.WorkingDirectory=Split-Path -Parent $path
  $psi.Arguments=if($TrayUpdate){'--update-ready '+$token}else{'--setup-ready '+$token}
  $psi.UseShellExecute=$false
  $psi.RedirectStandardError=$true
  $psi.CreateNoWindow=$true
  $child=[Diagnostics.Process]::Start($psi)
  $errTask=$child.StandardError.ReadToEndAsync()
  $clock=[Diagnostics.Stopwatch]::StartNew()
  while(!$ready.WaitOne(80)){
   [Windows.Forms.Application]::DoEvents()
   if($child.HasExited){
    $details=$errTask.GetAwaiter().GetResult().Trim()
    throw "Files installed, but tray exited before UI startup (code $($child.ExitCode)). $details"
   }
   if($clock.Elapsed.TotalSeconds -gt 25){throw 'Files installed, but the tray did not confirm UI startup within 25 seconds.'}
  }
  if($child.WaitForExit(500)){throw 'Tray exited immediately after UI startup.'}
  Write-Log 'Tray startup confirmed by the UI message loop.'
 }finally{
  $ready.Dispose()
  if($null -ne $child){$child.Dispose()}
 }
}
$wgLink.Add_Click({ Start-Process $wgPage })
$wsLink.Add_Click({ Start-Process $wsPage })
$recheck.Add_Click({ try { Check-Dependencies } catch { Write-Log $_.Exception.Message } })
$logButton.Add_Click({ if(Test-Path -LiteralPath $script:log) { Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\notepad.exe') -ArgumentList (Quote-Arg $script:log) } })
$close.Add_Click({ $form.Close() })
$form.Add_FormClosing({ param($sender,$eventArgs) if($script:busy){$eventArgs.Cancel=$true} })
function Invoke-Installation {
 if($script:busy) { return }
 try {
  Check-Dependencies
  if(!$script:canInstall){throw 'Setup requirements are not satisfied.'}
  if($TrayUpdate){
   if(!$oldVersion -or [version]$oldVersion -ge [version]'0.5.5' -or !(Test-Path -LiteralPath $installedExe -PathType Leaf)){
    throw 'The installed WG Tray version changed. Check for updates again.'
   }
   $priorHash=(Get-FileHash -LiteralPath $installedExe -Algorithm SHA256).Hash
   $syncBox.Checked=$false
   $launch.Checked=$true
  }
  Set-Working $true
  # Windows PowerShell's own parser validates every operational script before building or elevation.
  foreach($name in @('Setup.ps1','Requirements.ps1','Install.ps1','Manage.ps1','Verify-Dependencies.ps1','Uninstall.ps1')){
   $tokens=$null; $parseErrors=$null
   $null=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot $name),[ref]$tokens,[ref]$parseErrors)
   if($parseErrors.Count -gt 0){throw ('PowerShell syntax check failed in '+$name+': '+(($parseErrors | ForEach-Object {$_.Message}) -join '; '))}
  }
  Write-Log 'PowerShell syntax checks passed.'
  Test-ProcessExitCodes
  if(!$TrayUpdate){Run-Stage (Join-Path $PSScriptRoot 'Requirements.ps1') 'Checking and installing prerequisites'}
  Run-Stage (Join-Path $PSScriptRoot 'Verify-Dependencies.ps1') 'Verifying signed dependencies'
  $candidate=Join-Path $PSScriptRoot 'dist\WGTray.exe'
  $testedHash=(Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash
  Test-TrayRuntime $candidate
  if(!$TrayUpdate -and (Get-Process -Name WGTray -ErrorAction SilentlyContinue)){
   try{
    $evt=[Threading.EventWaitHandle]::OpenExisting('Local\WGTray.RequestExit')
    $null=$evt.Set();$evt.Dispose()
    for($i=0;$i -lt 50;$i++){if(!(Get-Process -Name WGTray -ErrorAction SilentlyContinue)){break};Start-Sleep -Milliseconds 100}
   }catch{}
   if(Get-Process -Name WGTray -ErrorAction SilentlyContinue){
    $null=[Windows.Forms.MessageBox]::Show($form,'Right-click the old WG Tray icon and choose Quit tray. Tunnels stay connected. Click OK when ready.','Close previous tray','OK','Information')
    if(Get-Process -Name WGTray -ErrorAction SilentlyContinue){throw 'Tray is still running or busy. Close it and retry.'}
   }
  }
  Write-Log 'Requesting administrator approval to install program files.'
  $sourceFiles=@('dist\WGTray.exe','Manage.ps1','Verify-Dependencies.ps1','Uninstall.ps1')
  $hashes=@($sourceFiles | ForEach-Object { (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot $_) -Algorithm SHA256).Hash })
  if($hashes[0] -ne $testedHash){throw 'Application changed after the runtime check.'}
  $args = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File ' + (Quote-Arg (Join-Path $PSScriptRoot 'Install.ps1')) + ' -Interactive -ExpectedHashes ' + (Quote-Arg ($hashes -join ','))
  if($TrayUpdate){$args+=" -WaitForTray"}
  $map=$null
  try{
   if($syncBox.Checked){
    try{
     $scanId=[Guid]::NewGuid().ToString('N')
     $map=[IO.MemoryMappedFiles.MemoryMappedFile]::CreateNew(('Local\WGTray.Scan.'+$scanId),65536)
     $args+=' -DiscoveryToken '+$scanId
    }catch{Write-Log 'Profile discovery unavailable. Use Settings > Sync WireGuard.'}
   }
   $adminResult=Invoke-SetupProcess $args $true
   if($adminResult.ExitCode -eq 0 -and $null -ne $map){
    try{
     $inventory=Read-ScanFrame $map
      [Microsoft.Win32.Registry]::SetValue('HKEY_CURRENT_USER\Software\WGTray','PendingNames',$inventory)
      [Microsoft.Win32.Registry]::SetValue('HKEY_CURRENT_USER\Software\WGTray','OfficialScanV1',1)
      $n=@($inventory.Substring(4).Split([char]10) | Where-Object {$_}).Count
      Write-Log "WireGuard discovery: $n profile name(s) queued. No keys copied."
    }catch{Write-Log 'Discovery incomplete. Retry from Settings > Sync WireGuard.'}
   }
  }finally{if($null -ne $map){$map.Dispose()}}
  $code=$adminResult.ExitCode
  Write-Log ('Administrator installation exit code: '+$code)
  if($code -ne 0){throw "Administrator installation did not complete (code $code). No startup changes made."}
  $exe=Join-Path $env:ProgramFiles 'WG Tray\WGTray.exe'
  if(!(Test-Path -LiteralPath $exe -PathType Leaf) -or ((Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash -ne $hashes[0])){throw 'Installed application verification failed.'}
  $runKey='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
  if($TrayUpdate){
   Write-Log "Preserving sign-in settings."
  }elseif($startup.Checked){
   if(!(Test-Path -LiteralPath $runKey)){New-Item -Path $runKey | Out-Null}
   Set-ItemProperty -LiteralPath $runKey -Name 'WGTray' -Value ('"'+$exe+'" --login')
   Write-Log 'Tray sign-in startup enabled for your user.'
  }else{
   if(Test-Path -LiteralPath $runKey){
    $previous=(Get-ItemProperty -LiteralPath $runKey -Name WGTray -ErrorAction SilentlyContinue).WGTray
    if($previous -eq ('"'+$exe+'" --login')){Remove-ItemProperty -LiteralPath $runKey -Name WGTray -ErrorAction Stop}
   }
   Write-Log 'Tray sign-in startup disabled for your user.'
  }
  $complete='WG Tray is installed. Launch it from the Start menu.'
  if($launch.Checked){
   Start-VerifiedTray $exe
   $complete='WG Tray is installed and running in the notification area.'
  }
  Write-Log 'Installation completed. Existing profiles and VPN services were left untouched.'
  if(!$TrayUpdate){[System.Windows.Forms.MessageBox]::Show($form,$complete,'Setup complete','OK','Information') | Out-Null}
  $script:canInstall=$false
  $install.Text='Installed'
  $script:exitCode=0
  $form.Hide()
 }catch{
  $script:exitCode=1
  Write-Log ('ERROR: '+$_.Exception.Message)
  if($TrayUpdate){
   if($priorHash -and !(Get-Process -Name WGTray -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath $installedExe -PathType Leaf)){
    if((Get-FileHash -LiteralPath $installedExe -Algorithm SHA256).Hash -eq $priorHash){Start-Process -FilePath $installedExe}
   }
   if($_.Exception -is [ComponentModel.Win32Exception] -and $_.Exception.NativeErrorCode -eq 1223){$script:exitCode=2}
  }else{
   [System.Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Setup did not finish','OK','Error') | Out-Null
  }
 }finally{ Set-Working $false }
}
if($TrayUpdate){
 Invoke-Installation
}else{
 $install.Add_Click({Invoke-Installation})
 $form.Add_Shown({try{Check-Dependencies}catch{Write-Log $_.Exception.Message}})
 [void]$form.ShowDialog()
}
$form.Dispose()
$guard.ReleaseMutex();$guard.Dispose()
exit $script:exitCode
