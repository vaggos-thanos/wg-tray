#!/bin/bash
set -euo pipefail
mkdir -p dist
mcs -langversion:5 -r:System.Drawing -out:dist/Icon.exe src/Art.cs tests/IconBuild.cs
mono dist/Icon.exe
mcs -langversion:5 -r:System.Drawing -out:dist/Preview.exe src/Art.cs src/Surface.cs tests/Preview.cs
mono dist/Preview.exe
# Require Microsoft reference assemblies; never link a Windows release to Mono's GAC.
: "${NET48_REF:?Set NET48_REF to Microsoft.NETFramework.ReferenceAssemblies.net48/build/.NETFramework/v4.8}"
: "${CECIL:?Set CECIL to Mono.Cecil.dll 0.11.x}"
refs=(-noconfig -nostdlib -langversion:5 -r:"$NET48_REF"/{mscorlib,System,System.Core,System.Drawing,System.Windows.Forms,System.ServiceProcess,System.Security,System.Net.Http,System.IO.Compression,System.Web.Extensions}.dll)
mcs "${refs[@]}" -out:dist/CoreTests.exe src/Core.cs src/Feed.cs src/Logic.cs src/ProfileImport.cs src/AdminResult.cs src/AppEdit.cs tests/AppEditTests.cs tests/CoreTests.cs
mono dist/CoreTests.exe
mcs "${refs[@]}" -platform:x64 -target:winexe -optimize+ -win32icon:WGTray.ico -out:dist/WGTray.exe src/*.cs
mcs -r:"$CECIL" tests/ReferenceAudit.cs -out:dist/Audit.exe
MONO_PATH="$(dirname "$CECIL"):${MONO_PATH:-}" mono dist/Audit.exe "$NET48_REF" dist/WGTray.exe
mono dist/WGTray.exe --self-test
pwsh -NoProfile -File tests/Requirements.Tests.ps1
pwsh -NoProfile -File tests/Discovery.Tests.ps1
pwsh -NoProfile -File tests/Enrollment.Tests.ps1
pwsh -NoProfile -File tests/Update.Tests.ps1
makensis -V2 Setup.nsi
