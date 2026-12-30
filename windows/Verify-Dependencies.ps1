$ErrorActionPreference='Stop'
$wg=Join-Path $env:ProgramFiles 'WireGuard\wireguard.exe'
$ws=Join-Path $env:ProgramFiles 'WireSock Secure Connect\command-line\wiresock-connect-cli.exe'
foreach($p in @($wg,$ws)){
 if(!(Test-Path -LiteralPath $p)){throw "Required dependency missing: $p"}
 $sig=Get-AuthenticodeSignature -LiteralPath $p
 Write-Host "$([IO.Path]::GetFileName($p)): $($sig.Status) / $($sig.SignerCertificate.Subject)"
 $expected=if($p -eq $wg){'WireGuard LLC'}else{'The Anti-Cloud Corporation'}
 if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName,$false) -ne $expected){throw 'Dependency signature is not Valid'}
}
# Require a signed packet-filter/WireSock driver, not just a valid executable signature.
if(Test-Path -LiteralPath $ws){
 $drivers=Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.DeviceName -match 'WireGuard|WireSock|Packet Filter|WinpkFilter|NDISRD' }
 $drivers | Select-Object DeviceName,DriverProviderName,DriverVersion,IsSigned,Signer | Format-Table -AutoSize
 $packet=@($drivers | Where-Object { $_.DeviceName -match 'WireSock|Packet Filter|WinpkFilter|NDISRD' -and $_.IsSigned })
 $signed=$packet.Count -gt 0
 if(!$signed){
  $services=Get-CimInstance Win32_SystemDriver | Where-Object { $_.Name -match 'ndisrd|winpkfilter|wiresock' }
  foreach($d in $services){
   $p=([string]$d.PathName).Trim('"')
   if($p.StartsWith('\??\')){$p=$p.Substring(4)}
   if($p.StartsWith('\SystemRoot\',[StringComparison]::OrdinalIgnoreCase)){$p=Join-Path $env:SystemRoot $p.Substring(12)}
   elseif($p.StartsWith('System32\',[StringComparison]::OrdinalIgnoreCase)){$p=Join-Path $env:SystemRoot $p}
   if((Test-Path -LiteralPath $p) -and (Get-AuthenticodeSignature -LiteralPath $p).Status -eq 'Valid'){$signed=$true}
  }
 }
 if(!$signed){throw 'Could not verify an installed signed WireSock/Windows Packet Filter driver. Do not disable driver-signature enforcement.'}
}

exit 0
