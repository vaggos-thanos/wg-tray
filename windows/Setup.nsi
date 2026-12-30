Unicode true
!include "x64.nsh"
!include "FileFunc.nsh"
!include "LogicLib.nsh"
Name "WG Tray"
OutFile "dist/WG-Tray-0.5.4-Setup-x64.exe"
RequestExecutionLevel user
ManifestDPIAware true
SilentInstall silent
SetCompressor /SOLID lzma
Icon "WGTray.ico"
VIProductVersion "0.5.4.0"
VIAddVersionKey "ProductName" "WG Tray Setup"
VIAddVersionKey "FileDescription" "WG Tray installer and updater"
VIAddVersionKey "CompanyName" "WG Tray contributors"
VIAddVersionKey "FileVersion" "0.5.4.0"
VIAddVersionKey "ProductVersion" "0.5.4.0"
VIAddVersionKey "LegalCopyright" "WG Tray contributors 2026"
Section
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "WG Tray requires Windows x64."
    SetErrorLevel 1
    Quit
  ${EndIf}
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File Setup.ps1
  File Install.ps1
  File Requirements.ps1
  File Verify-Dependencies.ps1
  File Manage.ps1
  File Uninstall.ps1
  File WGTray.ico
  File LICENSE
  SetOutPath "$PLUGINSDIR\dist"
  File dist\WGTray.exe
  SetOutPath "$PLUGINSDIR"
  ${GetParameters} $1
  StrCpy $2 ""
  ${If} $1 == "/TrayUpdate"
    StrCpy $2 " -TrayUpdate"
  ${EndIf}
  ClearErrors
  ExecWait '"$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "$PLUGINSDIR\Setup.ps1"$2' $0
  IfErrors failed
  StrCmp $0 0 ok
  StrCmp $0 2 cancelled
  failed:
    MessageBox MB_ICONSTOP "Setup could not finish. Check %LOCALAPPDATA%\WGTray\SetupLogs and Windows script policy."
    SetErrorLevel 1
    Quit
  cancelled:
    SetErrorLevel 2
    Quit
  ok:
    SetErrorLevel 0
SectionEnd
