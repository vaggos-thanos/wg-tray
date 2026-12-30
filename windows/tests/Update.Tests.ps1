# Exercise the actual setup controller with process and filesystem boundaries mocked.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$issues=$null;$tokens=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'Setup.ps1'),[ref]$tokens,[ref]$issues)
if($issues.Count){throw 'Setup parser failed'}
$fn=$ast.Find({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-Installation'},$true)
if(!$fn){throw 'Missing installer entry point'}
$controller=$fn.Extent.Text.Replace('$PSScriptRoot','$root').Replace('$env:ProgramFiles','$root')
. ([scriptblock]::Create($controller))
function Check-Dependencies {$script:canInstall=$true}
function Write-Log($text){$script:lastLog=$text}
function Set-Working($value){$script:busy=$value}
function Test-ProcessExitCodes {}
function Test-TrayRuntime($path){$script:tested=$true}
function Run-Stage($file,$label){$script:stages+=@(Split-Path -Leaf $file)}
function Test-Path($LiteralPath,$PathType){return $true}
function Get-FileHash($LiteralPath,$Algorithm){
 if($scenario -eq 'bad-copy' -and $LiteralPath -like '*WG Tray*WGTray.exe' -and $script:requested){return @{Hash='bad'}}
 return @{Hash='good'}
}
function Get-Process {return $true}
function Start-Process {throw 'Unexpected process launch'}
function Quote-Arg($path){return $path}
function Set-ItemProperty {throw 'Unexpected registry change'}
function Remove-ItemProperty {throw 'Unexpected registry change'}
function Invoke-SetupProcess($arguments,$elevated){
 $script:requested=$true
 if(!$elevated -or !$script:tested -or $arguments -notmatch ' -WaitForTray' -or $arguments -match 'DiscoveryToken'){throw 'Invalid handoff'}
 if($scenario -eq 'cancel'){throw [ComponentModel.Win32Exception]::new(1223)}
 return @{ExitCode=if($scenario -eq 'failed'){1}else{0}}
}
function Start-VerifiedTray($file){$script:restarted=$true}
$TrayUpdate=$true;$installedExe='simulated';$install=@{}
$form=[pscustomobject]@{}
$form|Add-Member -MemberType ScriptMethod -Name Hide -Value {}
foreach($scenario in @('ok','cancel','failed','bad-copy','downgrade')){
 $script:stages=@();$script:tested=$false;$script:requested=$false;$script:busy=$false
 $script:restarted=$false;$script:exitCode=99
 $syncBox=@{Checked=$true};$launch=@{Checked=$false}
 $oldVersion=if($scenario -eq 'downgrade'){'99.0.0'}else{'0.5.0'}
 Invoke-Installation
 $expected=if($scenario -eq 'ok'){0}elseif($scenario -eq 'cancel'){2}else{1}
 if($exitCode -ne $expected -or $busy -or ($restarted -ne ($expected -eq 0))){throw "$scenario returned $exitCode. $lastLog"}
 if($scenario -eq 'downgrade'){if($requested){throw 'Downgrade requested'}}
 elseif(!$requested -or $syncBox.Checked -or ($stages -join ',') -ne 'Verify-Dependencies.ps1'){throw "Incorrect update actions in $scenario. $lastLog"}
}
Write-Host '5 in-app setup scenarios PASS'
