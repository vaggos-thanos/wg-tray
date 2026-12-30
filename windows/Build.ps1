$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$csc=Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if(!(Test-Path $csc)){throw '.NET Framework 4.8 / Windows x64 compiler required'}
New-Item -ItemType Directory -Force dist|Out-Null
foreach($f in @('dist\CoreTests.exe','dist\WGTray.exe')){if(Test-Path -LiteralPath $f){Remove-Item -LiteralPath $f -Force}}
$refs=@('/r:System.dll','/r:System.Core.dll','/r:System.Drawing.dll','/r:System.Windows.Forms.dll','/r:System.ServiceProcess.dll','/r:System.Web.Extensions.dll','/r:System.Security.dll','/r:System.Net.Http.dll','/r:System.IO.Compression.dll')
& $csc /nologo /codepage:65001 /langversion:5 /target:exe /platform:x64 /optimize+ /out:dist\CoreTests.exe @refs src\Core.cs src\Feed.cs src\Logic.cs src\ProfileImport.cs src\AdminResult.cs src\AppEdit.cs tests\AppEditTests.cs tests\CoreTests.cs
if($LASTEXITCODE){throw 'Core test build failed'}
& .\dist\CoreTests.exe
if($LASTEXITCODE){throw 'Core tests failed'}
& $csc /nologo /codepage:65001 /langversion:5 /target:winexe /platform:x64 /optimize+ /out:dist\WGTray.exe @refs /win32icon:WGTray.ico src\*.cs
if($LASTEXITCODE){throw 'GUI build failed'}
$probe=Start-Process -FilePath (Join-Path $PSScriptRoot 'dist\WGTray.exe') -ArgumentList '--self-test' -Wait -PassThru
if($probe.ExitCode -ne 0){throw 'Runtime probe failed'}
Write-Host 'Build OK: dist\WGTray.exe'
& (Join-Path $PSScriptRoot 'tests\Requirements.Tests.ps1')
& (Join-Path $PSScriptRoot 'tests\Discovery.Tests.ps1')
& (Join-Path $PSScriptRoot 'tests\Enrollment.Tests.ps1')
& (Join-Path $PSScriptRoot 'tests\Update.Tests.ps1')
if(Get-Command makensis.exe -ErrorAction SilentlyContinue){
 & makensis.exe Setup.nsi
 if($LASTEXITCODE){throw 'NSIS packaging failed'}
}else{Write-Host 'NSIS 3 is needed only for rebuilding Setup.exe.'}
