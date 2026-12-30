$ErrorActionPreference='Stop'
$tokens=$null;$issues=$null
$tree=[Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '../Manage.ps1'),[ref]$tokens,[ref]$issues)
if($issues.Count){throw 'Parse failed'}
foreach($f in $tree.FindAll({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst]},$true)){
 if($f.Name -in @('Test-ConfigText','Read-Descriptor','Write-Config','Assert-MatchingConfig','Get-ResultCode','Invoke-Checked')){
  . ([scriptblock]::Create($f.Extent.Text))
 }
}
function Expect-Failure([scriptblock]$body){
 try{& $body|Out-Null}catch{return}
 throw 'Invalid input was accepted'
}
$cfg=@'
[Interface]
# Fixture, no actual credentials
PrivateKey = test=
Address = 10.1.1.1/32
DNS = 10.64.0.1
[Peer]
PublicKey = test=
Endpoint = 192.0.2.1:51820
AllowedIPs = 0.0.0.0/0, ::/0
'@
if((Test-ConfigText $cfg) -cne $cfg){throw 'Config changed'}
Expect-Failure {Test-ConfigText ($cfg.Replace('DNS','PostUp'))}
Expect-Failure {Test-ConfigText ($cfg.Replace('AllowedIPs','Bad'))}
Expect-Failure {Test-ConfigText ($cfg.Replace('[Peer]','[Interface]'))}
$dir=[IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ('WG test '+[Guid]::NewGuid().ToString('N'))))
try{
 $file=Join-Path $dir.FullName 'eu-lab-wg-001.conf'
 Write-Config $file $cfg
 Assert-MatchingConfig $file $cfg
 Write-Config $file $cfg
 $changed=$cfg.Replace('1.1.1','2.1.1')
 Write-Config $file $changed
 Assert-MatchingConfig $file $changed
 Expect-Failure {Assert-MatchingConfig $file $cfg}
 if(@($dir.GetFiles()).Count -ne 1){throw 'Temporary files left behind'}
}finally{$dir.Delete($true)}
$desc='D:(A;;CCLCSWLOCRRC;;;SY)'
if((Read-Descriptor @('',('   '+$desc+' '))) -cne $desc){throw 'Unexpected descriptor'}
Expect-Failure {Read-Descriptor @('unrecognized')}
Expect-Failure {Read-Descriptor @('O:SY')}
Expect-Failure {Read-Descriptor @($desc,$desc)}
if((Get-ResultCode 16 32 5) -ne 1160320005){throw 'Broken diagnostics'}
function Fixture-Operation { $script:LASTEXITCODE=$script:simulated; 'sensitive text' }
foreach($case in @(@('/installtunnelservice',10),@('config',12),@('sdset',16),@('start',13),@('stop',20))){
 $script:phase=8;$script:native=0;$script:simulated=5
 Expect-Failure {Invoke-Checked 'Fixture-Operation' @($case[0],'sample')}
 if($script:phase -ne $case[1] -or $script:native -ne 5){throw 'Wrong phase or return code'}
 $script:simulated=0;$script:phase=8
 if($null -ne (Invoke-Checked 'Fixture-Operation' @($case[0],'sample')) -or $script:phase -ne 8){throw 'Unexpected command output'}
}
Write-Host 'Config, retry, recovery guard, service ACL parsing and failure codes PASS'

# Exercise the exact registration branch with in-memory stand-ins only.
# No admin token, service manager, registry or native command is involved.
$raw=$tree.Extent.Text
$start=$raw.IndexOf('  if(!$existing){'+"$([char]10)"+'   # Official command')
if($start -lt 0){$raw=$raw.Replace([string][char]13,'');$start=$raw.IndexOf('  if(!$existing){'+"$([char]10)"+'   # Official command')}
$end=$raw.IndexOf('  }elseif($Action -eq ''Enroll'')',$start)
if($start -lt 0 -or $end -lt $start){throw 'Registration branch not located'}
$branch=[scriptblock]::Create(($raw.Substring($start,$end-$start).Replace('exit (Get-ResultCode','return (Get-ResultCode')) + "}" + [char]10 + 'return 0')
function Fixture-Registration {
 $operation=$args[0]
 $script:events+=$operation
 $script:LASTEXITCODE=0
 if($operation -in $script:fault){$script:LASTEXITCODE=5}
}
function Test-OfficialService {return !$script:mismatch}
function Delegate-Service {Invoke-Checked 'Fixture-Registration' @('sdset')}
function Simulate([string[]]$fault,[int]$expected,[string]$trace,[bool]$mismatch=$false){
 $script:events=@()
 $script:mismatch=$mismatch;$script:fault=$fault
 $script:phase=8;$script:native=0
 $wg='Fixture-Registration';$sc=$wg;$svc='test';$Name='test';$dest='stub';$existing=$null
 $result=& $branch
 $actual=if($result -eq 0){0}else{[math]::Floor(($result-1000000000)/10000000)}
 if($actual -ne $expected -or ($script:events -join ',') -ne $trace){throw "Unexpected registration result $result / $script:events"}
 if($expected -ne 0 -and !$mismatch -and ($result % 10000) -ne 5){throw 'Original vendor code lost'}
}
Simulate @() 0 '/installtunnelservice,config,sdset'
Simulate @('/installtunnelservice') 10 '/installtunnelservice'
Simulate @() 9 '/installtunnelservice' $true
Simulate @('config') 12 '/installtunnelservice,config,/uninstalltunnelservice'
Simulate @('sdset') 16 '/installtunnelservice,config,sdset,/uninstalltunnelservice'
Simulate @('sdset','/uninstalltunnelservice') 56 '/installtunnelservice,config,sdset,/uninstalltunnelservice'
Write-Host '6 simulated enrollment and rollback paths PASS'
