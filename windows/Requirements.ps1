# Runs as the signed-in user. Only vendor installers request elevation.
[CmdletBinding()]
param([switch]$PlanOnly)
$ErrorActionPreference='Stop'
function Get-WGPlan([bool]$framework,[bool]$wireguard,[bool]$wireSock,[bool]$modern){
 if(!$framework){ 'Framework' }
 if(!$wireguard){ 'WireGuard.WireGuard' }
 if(!$wireSock){ 'NTKERNEL.WireSockVPNClient' }elseif(!$modern){ 'UpgradeWireSock' }
}
function Test-WGVendor([string]$Path,[string]$Vendor){
 $sig=Get-AuthenticodeSignature -LiteralPath $Path
 if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName,$false) -ne $Vendor){throw "Invalid signature or unexpected publisher for $Path. Setup stopped."}
}
function Invoke-WGVendor([string]$Uri,[string]$Name,[string]$Vendor,[string]$Options,[string]$Digest=''){
 $dir=Join-Path ([IO.Path]::GetTempPath()) ('wg-dep-'+[Guid]::NewGuid().ToString('N'))
 $null=[IO.Directory]::CreateDirectory($dir)
 $path=Join-Path $dir $Name
 try{
  Write-Host "Downloading $Name from the publisher"
  [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
  $ProgressPreference='SilentlyContinue'
  Invoke-WebRequest -Uri $Uri -UseBasicParsing -OutFile $path -TimeoutSec 300
  if($Digest -and (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $Digest){throw "Vendor download checksum failed for $Name"}
  Test-WGVendor $path $Vendor
  $psi=New-Object Diagnostics.ProcessStartInfo
  $psi.FileName=$path
  $psi.Arguments=$Options
  if($Name.EndsWith('.msi')){
   $psi.FileName=Join-Path $env:SystemRoot 'System32\msiexec.exe'
   $psi.Arguments='/i "'+$path+'" '+$Options
  }
  $psi.UseShellExecute=$true
  $psi.Verb='runas'
  $proc=[Diagnostics.Process]::Start($psi)
  try{$proc.WaitForExit();$code=$proc.ExitCode}finally{$proc.Dispose()}
  if($code -in @(3010,1641)){throw 'Restart Windows and run WG Tray setup again to complete the installation.'}
  if($null -eq $code -or $code -ne 0){throw "$Name did not finish (exit $code)"}
 }finally{
  if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue}
  try{[IO.Directory]::Delete($dir,$false)}catch{Write-Warning "Unable to clean $dir"}
 }
}
function Get-WGInstallArguments([ValidateSet('WireGuard.WireGuard','NTKERNEL.WireSockVPNClient')][string]$Id,[bool]$Upgrade){
 $verb=if($Upgrade){'upgrade'}else{'install'}
 $params=@($verb,'--id',$Id,'--exact','--source','winget','--silent','--accept-package-agreements','--accept-source-agreements','--disable-interactivity')
 if(!$Upgrade){$params+='--no-upgrade'}
 return $params
}
function Install-WGDependency([string]$Id,[string]$Path,[bool]$Upgrade){
 $winget=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Microsoft\WindowsApps\winget.exe'
 if(Test-Path -LiteralPath $winget -PathType Leaf){
  $params=@(Get-WGInstallArguments $Id $Upgrade)
  Write-Host "WinGet $($params[0]) $Id"
  & $winget @params
  $code=$LASTEXITCODE
  if($code -eq 0){return}
  if($code -in @(-1978335216,1223,1602,3010,1641)){throw "Installation cancelled or restart required ($code). Check WinGet output."}
  if(Test-Path -LiteralPath $Path){throw "$Id upgrade did not finish ($code). Verify the WinGet log."}
  throw "WinGet could not install $Id (exit $code). See output above. No second installer started."
 }
 Write-Host 'WinGet unavailable. Using the signed x64 installer from the vendor.'
 if($Id -eq 'WireGuard.WireGuard'){
  Invoke-WGVendor 'https://download.wireguard.com/windows-client/wireguard-amd64-1.1.1.msi' 'wireguard.msi' 'WireGuard LLC' '/qn /norestart DO_NOT_LAUNCH=1'
 }else{
  Invoke-WGVendor 'https://wiresock.net/_api/download-release.php?platform=windows_x64&product=wiresock-secure-connect&version=3.10.1.0' 'wiresock.exe' 'The Anti-Cloud Corporation' '/quiet /norestart' 'A33016C42B909EDEF7C646CBF436A2F6133D700D98709BB531309634EAF4808C'
 }
}
function Test-WGModern([string]$path){
 if(!(Test-Path -LiteralPath $path)){return $false}
 $info=[Diagnostics.FileVersionInfo]::GetVersionInfo($path)
 $v=[version]::new($info.FileMajorPart,$info.FileMinorPart,$info.FileBuildPart,$info.FilePrivatePart)
 if($v -ge [version]'3.9.6.0' -and $v.Major -eq 3){return $true}
 # App hosts sometimes report their .NET runtime version instead of the product version.
 $helpText=(& $path | Out-String)
 return $helpText.Contains('-on-conflict')
}
if($MyInvocation.InvocationName -eq '.'){return}
$wg=Join-Path $env:ProgramFiles 'WireGuard\wireguard.exe'
$ws=Join-Path $env:ProgramFiles 'WireSock Secure Connect\command-line\wiresock-connect-cli.exe'
$netKey='HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full'
$net=(Get-ItemProperty -LiteralPath $netKey -Name Release -ErrorAction SilentlyContinue).Release -ge 528040
$hasWg=Test-Path -LiteralPath $wg -PathType Leaf
$hasWs=Test-Path -LiteralPath $ws -PathType Leaf
if($hasWg){Test-WGVendor $wg 'WireGuard LLC'}
if($hasWs){Test-WGVendor $ws 'The Anti-Cloud Corporation'}
$plan=@(Get-WGPlan $net $hasWg $hasWs (Test-WGModern $ws))
if($PlanOnly){$plan;return}
foreach($item in $plan){
 switch($item){
  'Framework' {Invoke-WGVendor 'https://go.microsoft.com/fwlink/?linkid=2088631' 'dotnet48.exe' 'Microsoft Corporation' '/q /norestart'}
  'WireGuard.WireGuard' {Install-WGDependency $item $wg $false}
  'NTKERNEL.WireSockVPNClient' {Install-WGDependency $item $ws $false}
  'UpgradeWireSock' {
   $status=& $ws status
   if($LASTEXITCODE -ne 0 -or ($status -join [Environment]::NewLine).Trim() -ne 'Not connected'){throw 'Disconnect WireSock and resolve any network lock before upgrading the driver.'}
   Install-WGDependency 'NTKERNEL.WireSockVPNClient' $ws $true
  }
 }
}
if((Get-ItemProperty -LiteralPath $netKey -Name Release).Release -lt 528040){throw 'Framework installation needs a restart. Rerun setup after restarting.'}
Test-WGVendor $wg 'WireGuard LLC'
Test-WGVendor $ws 'The Anti-Cloud Corporation'
if(!(Test-WGModern $ws)){throw 'WireSock Secure Connect CLI 3.9.6 or newer required. Check for restart or pending updates.'}
Write-Host 'All runtime requirements present.'
exit 0
