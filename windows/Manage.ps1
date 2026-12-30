# Administrator-only, installed under Program Files. Only standard WireGuard config fields.
param(
 [Parameter(Mandatory=$true)][ValidateSet('Enroll','Recover','RecoverStop','Update','Enable','Disable','Remove','Discover','Link','Unlink')][string]$Action,
 [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9_=+-][A-Za-z0-9_=+.-]{0,31}$')][string]$Name,
 [Parameter(Mandatory=$true)][ValidatePattern('\AS-1-(5-21|12-1)-([0-9]+-){3}[0-9]+\z')][string]$UserSid,
 [string]$ScanToken='',
 [string]$Source=''
)
$ErrorActionPreference='Stop'
function Check-Admin {
 $p=[Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()
 if(-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Administrator approval required'}
}
# Only an integer crosses the UAC boundary. Do not output exception text or configuration.
function Get-ResultCode([int]$phase,[int]$line,[int]$native) {
 if($line -lt 0 -or $line -gt 999){$line=0}
 if($native -lt 0 -or $native -gt 9999){$native=9999}
 return [int](1000000000 + $phase*10000000 + $line*10000 + $native)
}
function Invoke-Checked([string]$file,[string[]]$arguments) {
 $before=$script:phase
 $script:phase=switch($arguments[0]){
  '/installtunnelservice'{10}
  '/uninstalltunnelservice'{11}
  'config'{12}
  'start'{13}
  'sdset'{16}
  'stop'{20}
  default{19}
 }
 & $file @arguments | Out-Null
 if($LASTEXITCODE -ne 0){$script:native=$LASTEXITCODE;throw 'Vendor command failed'}
 $script:phase=$before
}
function Write-Config([string]$dest,[string]$text){
 $temp=Join-Path ([IO.Path]::GetDirectoryName($dest)) ([Guid]::NewGuid().ToString('N')+'.tmp')
 try{
  [IO.File]::WriteAllText($temp,$text,[Text.UTF8Encoding]::new($false))
  if(Test-Path -LiteralPath $dest){
   # Ordinary PowerShell $null can bind to the empty backup filename.
   [IO.File]::Replace($temp,$dest,[System.Management.Automation.Language.NullString]::Value)
  }else{[IO.File]::Move($temp,$dest)}
 }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}}
}
function Assert-MatchingConfig([string]$dest,[string]$text){
 $item=Get-Item -LiteralPath $dest -Force
 if($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.Length -gt 262144 -or
   ![string]::Equals([IO.File]::ReadAllText($item.FullName),$text,[StringComparison]::Ordinal)){throw 'Service configuration mismatch'}
}
function SafeConfig([string]$path){
 if($path -notmatch '^[A-Za-z]:\\' -or [IO.Path]::GetFileName($path) -ne ($Name+'.conf')){throw 'Local source config required'}
 $f=Get-Item -LiteralPath $path
 if($f.PSIsContainer -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $f.Length -gt 262144){throw 'Unsafe or oversized config'}
 $text=[IO.File]::ReadAllText($f.FullName)
 if($text.Contains([char]0) -or [Text.Encoding]::UTF8.GetByteCount($text) -gt 262144){throw 'Unsafe config'}
 return Test-ConfigText $text
}
function Test-ConfigText([string]$text){
 $sect='';$interfaces=0;$peers=0;$allowed=0
 foreach($raw in $text -split "\r?\n"){
  if($raw.Trim().StartsWith('#@ws:',[StringComparison]::OrdinalIgnoreCase)){throw 'WireSock extension cannot be passed to native service'}
  $line=($raw -split '#',2)[0].Trim();if(!$line){continue}
  if($line.StartsWith('[')){
   if($line -ieq '[Interface]'){if(++$interfaces -ne 1 -or $peers){throw 'Invalid Interface'};$sect='interface'}
   elseif($line -ieq '[Peer]'){if($interfaces -ne 1){throw 'Missing Interface'};$peers++;$sect='peer'}
   else{throw 'Unknown config section'}
   continue
  }
  $parts=$line -split '=',2;if($parts.Count -ne 2 -or !$parts[1].Trim()){throw 'Invalid config field'}
  $key=$parts[0].Trim().ToLowerInvariant()
  if($sect -eq 'interface'){if($key -notin @('privatekey','address','dns','listenport','mtu')){throw 'Unsupported Interface field'}}
  elseif($sect -eq 'peer'){if($key -notin @('publickey','presharedkey','endpoint','allowedips','persistentkeepalive')){throw 'Unsupported Peer field'};if($key -eq 'allowedips'){$allowed++}}
  else{throw 'Config section missing'}
 }
 if($interfaces -ne 1 -or !$peers -or !$allowed){throw 'Incomplete config'}
 return $text
}
function Read-Descriptor([string[]]$lines){
 $values=@($lines | ForEach-Object {$_.Trim()} | Where-Object {$_ -match '^(D|O|G|S):'})
 if($values.Count -ne 1 -or $values[0] -notmatch 'D:'){throw 'Missing service DACL'}
 return $values[0]
}
function Delegate-Service([string]$service,[string]$sid){
 $before=$script:phase
 $script:phase=14
 $lines=& $sc sdshow $service
 if($LASTEXITCODE -ne 0){$script:native=$LASTEXITCODE;throw 'Cannot read service ACL'}
 $script:phase=15
 $sddl=Read-Descriptor $lines
 $desc=[Security.AccessControl.CommonSecurityDescriptor]::new($false,$false,$sddl)
 $sec=[Security.Principal.SecurityIdentifier]::new($sid)
 # Query status, start, stop only. Do not rewrite the SACL, owner or group.
 $desc.DiscretionaryAcl.AddAccess([Security.AccessControl.AccessControlType]::Allow,$sec,0x34,[Security.AccessControl.InheritanceFlags]::None,[Security.AccessControl.PropagationFlags]::None)
 $dacl=$desc.GetSddlForm([Security.AccessControl.AccessControlSections]::Access)
 Invoke-Checked $sc @('sdset',$service,$dacl)
 $script:phase=$before
}
# Name-only inventory. Do not open files, change permissions, or read keys.
function Get-OfficialNames {
 $folder=[Environment]::GetFolderPath('ProgramFiles')
 foreach($part in @('WireGuard','Data','Configurations')){
  $folder=Join-Path $folder $part
  if(!(Test-Path -LiteralPath $folder -PathType Container)){return}
  $dir=[IO.DirectoryInfo]::new($folder)
  if($dir.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unsupported WireGuard storage path.'}
 }
 Get-ProfileFilenames $dir
}
function Get-ProfileFilenames([IO.DirectoryInfo]$dir){
 $count=0
 foreach($file in $dir.EnumerateFiles('*.conf.dpapi',[IO.SearchOption]::TopDirectoryOnly)){
  if(($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or !$file.Name.EndsWith('.conf.dpapi',[StringComparison]::OrdinalIgnoreCase)){continue}
  $n=$file.Name.Substring(0,$file.Name.Length-11)
  if($n -cnotmatch '\A[A-Za-z0-9_=+.-]{1,32}\z'){continue}
  if(++$count -gt 1024){throw 'Too many profiles'}
  $n
 }
}
function Send-OfficialNames([string]$token){
 if($token -cnotmatch '\A[a-f0-9]{32}\z'){throw 'Bad scan token'}
 $names=@(Get-OfficialNames | Sort-Object -Unique)
 $data=[Text.Encoding]::ASCII.GetBytes("WG1`n"+($names -join "`n"))
 $map=[IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting(('Local\WGTray.Scan.'+$token),[IO.MemoryMappedFiles.MemoryMappedFileRights]::Write)
 try{Write-ScanFrame $map $data}finally{$map.Dispose()}
}
function Write-ScanFrame($map,[byte[]]$data){
 $view=$map.CreateViewStream(0,65536,[IO.MemoryMappedFiles.MemoryMappedFileAccess]::Write)
 try{
  $view.Position=4
  $view.Write($data,0,$data.Length)
  $view.Position=0
  $view.Write([BitConverter]::GetBytes([int]$data.Length),0,4)
  $view.Flush()
 }finally{$view.Dispose()}
}
function Test-OfficialService([string]$service,[string]$exe,[string]$config){
 $value=(Get-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Services\'+$service) -Name ImagePath).ImagePath
 $exeArg='"'+[regex]::Escape($exe)+'"'
 $cfgArg='"'+[regex]::Escape($config)+'"'
 if($exe -notmatch '\s'){$exeArg='(?:'+$exeArg+'|'+[regex]::Escape($exe)+')'}
 if($config -notmatch '\s'){$cfgArg='(?:'+$cfgArg+'|'+[regex]::Escape($config)+')'}
 $pattern='\A'+$exeArg+'\s+(?:"/tunnelservice"|/tunnelservice)\s+'+$cfgArg+'\z'
 return $value -match $pattern
}
if($Action -eq 'Discover'){
 Check-Admin
 Send-OfficialNames $ScanToken
 return
}
$script:phase=1
$script:native=0
try{
 Check-Admin
 if($Name.EndsWith('.') -or $Name.Contains('..') -or $Name -match '^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)'){throw 'Invalid tunnel name'}
 $script:phase=2
 $base=Join-Path $env:ProgramData 'WGTray'
 $dir=Join-Path $base 'configs'
 foreach($path in @($base,$dir)){
  $item=Get-Item -LiteralPath $path
  if(!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Unsafe config directory'}
  $acl=Get-Acl -LiteralPath $path
  $owner=$acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
  if($owner -notin @('S-1-5-18','S-1-5-32-544') -or !$acl.AreAccessRulesProtected){throw 'Unsafe privileged directory ACL'}
  foreach($ace in $acl.Access){if($ace.AccessControlType -eq 'Allow' -and $ace.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value -notin @('S-1-5-18','S-1-5-32-544')){throw 'Unsafe privileged directory access'}}
 }
 $script:phase=3
 $wg=Join-Path $env:ProgramFiles 'WireGuard\wireguard.exe'
 if(!(Test-Path -LiteralPath $wg) -or (Get-AuthenticodeSignature -LiteralPath $wg).Status -ne 'Valid'){throw 'Install the authentic signed WireGuard for Windows first'}
 $script:phase=4
 $sc=Join-Path $env:SystemRoot 'System32\sc.exe'
 $svc='WireGuardTunnel$'+$Name
 $dest=Join-Path $dir ($Name+'.conf')
 $reg='HKLM:\SOFTWARE\WGTray\Tunnels\'+$Name
 $existing=Get-Service -Name $svc -ErrorAction SilentlyContinue
 $owned=Test-Path -LiteralPath $reg
 if($existing -and !$owned){throw 'Refusing to modify external tunnel service'}
 if($owned){
  $ownerSid=(Get-ItemProperty -LiteralPath $reg).OwnerSid
  if($ownerSid -ne $UserSid){throw 'Profile belongs to another Windows user'}
 }
 # A link has a reserved service registration and no WG Tray .conf file.
 $isLink=$owned -and ((Get-ItemProperty -LiteralPath $reg).Linked -eq 1)
 $official=Join-Path ([Environment]::GetFolderPath('ProgramFiles')) ('WireGuard\Data\Configurations\'+$Name+'.conf.dpapi')
 $script:phase=17
 if($Action -eq 'Link'){
  if($existing -or ($owned -and !$isLink)){throw 'An existing service already owns this name.'}
  if(@(Get-OfficialNames) -cnotcontains $Name){throw 'Official profile no longer available. Sync again.'}
  if((Get-AuthenticodeSignature -LiteralPath $wg).SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName,$false) -ne 'WireGuard LLC'){throw 'Unexpected WireGuard publisher.'}
  # The vendor client, not this script, opens the protected configuration.
  $created=$false
  try{
   Invoke-Checked $wg @('/installtunnelservice',$official)
   $created=$true
   if(!(Test-OfficialService $svc $wg $official)){throw 'Unexpected tunnel service path.'}
   Invoke-Checked $sc @('config',$svc,'start=','demand')
   if(!$owned){New-Item -Path $reg -Force|Out-Null}
   New-ItemProperty -LiteralPath $reg -Name OwnerSid -Value $UserSid -PropertyType String -Force|Out-Null
   New-ItemProperty -LiteralPath $reg -Name Linked -Value 1 -PropertyType DWord -Force|Out-Null
   Delegate-Service $svc $UserSid
  }catch{
   if($created -and (Test-OfficialService $svc $wg $official)){
    Invoke-Checked $wg @('/uninstalltunnelservice',$Name)
    if(!$owned -and (Test-Path -LiteralPath $reg)){Remove-Item -LiteralPath $reg -Force}
   }
   throw
  }
  exit 0
 }
 if($Action -eq 'Unlink'){
  if(!$owned -or !$isLink){throw 'This is not a WG Tray link.'}
  if($existing){
   if($existing.Status -ne 'Stopped' -or !(Test-OfficialService $svc $wg $official)){throw 'Cannot release a changed or active service.'}
   if((Get-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Services\'+$svc)).Start -eq 2){throw 'Disable startup before unlinking.'}
   Invoke-Checked $wg @('/uninstalltunnelservice',$Name)
  }
  Remove-Item -LiteralPath $reg -Force
  exit 0
 }
 if($isLink -and ($Action -notin @('Enable','Disable') -or !$existing -or !(Test-OfficialService $svc $wg $official))){throw 'Cannot change a linked configuration.'}
 $script:phase=4
 # Never take over a service merely because the registry marker or the name exists.
 if($existing -and !$isLink -and !(Test-OfficialService $svc $wg $dest)){throw 'External service path'}
 if($Action -in @('Recover','RecoverStop')){
  $script:phase=18
  if(!$existing -or !$owned -or $isLink){throw 'No recoverable registration'}
  $text=SafeConfig $Source
  Assert-MatchingConfig $dest $text
  if($Action -eq 'RecoverStop'){
   if($existing.Status -ne 'Running'){throw 'Service state changed'}
  }elseif($existing.Status -ne 'Stopped'){throw 'Service state changed'}
  Delegate-Service $svc $UserSid
  if($Action -eq 'RecoverStop'){Invoke-Checked $sc @('stop',$svc)}
  else{Invoke-Checked $sc @('start',$svc)}
  exit 0
 }
 if($Action -eq 'Enroll' -or $Action -eq 'Update'){
  if($existing -and $existing.Status -ne 'Stopped'){throw 'Disconnect first'}
  if($Action -eq 'Update' -and !$existing){throw 'Service not enrolled'}
  if($existing -and (Get-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Services\'+$svc)).Start -eq 2){throw 'Disable boot startup first'}
  $script:phase=5
  $text=SafeConfig $Source
  $script:phase=6
  if(Test-Path -LiteralPath $dest){
   if(!$owned){throw 'Unregistered file exists'}
   $item=Get-Item -LiteralPath $dest -Force
   if($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Unsafe destination'}
  }
  # Persist ownership first. A failed install must permit a retry by this user.
  if(!$owned){
   $script:phase=7
   New-Item -Path $reg -Force | Out-Null
   try{New-ItemProperty -LiteralPath $reg -Name OwnerSid -Value $UserSid -PropertyType String -Force | Out-Null}
   catch{Remove-Item -LiteralPath $reg -Force;throw}
  }
  $script:phase=8
  Write-Config $dest $text
  if(!$existing){
   # Official command installs AND starts service. Only undo our own verified creation.
   $created=$false
   try{
    Invoke-Checked $wg @('/installtunnelservice',$dest)
    $script:phase=9
    if(!(Test-OfficialService $svc $wg $dest)){throw 'Unexpected tunnel service path'}
    $created=$true
    Invoke-Checked $sc @('config',$svc,'start=','demand')
    Delegate-Service $svc $UserSid
   }catch{
    $original=$_
    $failedPhase=$script:phase
    $failedNative=$script:native
    if($created){
     try{
      if(!(Test-OfficialService $svc $wg $dest)){throw 'Changed service'}
      Invoke-Checked $wg @('/uninstalltunnelservice',$Name)
     }catch{$failedPhase+=40}
    }
    exit (Get-ResultCode $failedPhase $original.InvocationInfo.ScriptLineNumber $failedNative)
   }
  }elseif($Action -eq 'Enroll'){
   Delegate-Service $svc $UserSid
   Invoke-Checked $sc @('start',$svc)
  }
 }elseif($Action -eq 'Enable' -or $Action -eq 'Disable'){
  if(!$owned -or !$existing){throw 'Service not enrolled'}
  $type=if($Action -eq 'Enable'){'auto'}else{'demand'}
  Invoke-Checked $sc @('config',$svc,'start=',$type)
 }elseif($Action -eq 'Remove'){
  if(!$owned){throw 'Service not owned'}
  if($existing -and $existing.Status -ne 'Stopped'){throw 'Disconnect first'}
  if($existing -and (Get-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Services\'+$svc)).Start -eq 2){throw 'Disable boot startup first'}
  if($existing){Invoke-Checked $wg @('/uninstalltunnelservice',$Name)}
  if(Test-Path -LiteralPath $dest){Remove-Item -LiteralPath $dest -Force}
  Remove-Item -LiteralPath $reg -Force
 }
 exit 0
}catch{
 $failure=$_
 if(!$script:native){
  $cause=$failure.Exception.GetBaseException()
  if($cause -is [ComponentModel.Win32Exception]){$script:native=$cause.NativeErrorCode}
  elseif($cause -is [UnauthorizedAccessException]){$script:native=5}
 }
 exit (Get-ResultCode $script:phase $failure.InvocationInfo.ScriptLineNumber $script:native)
}
