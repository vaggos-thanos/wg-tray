"""Optional post-build verification. Requires pefile and 7-Zip."""
import os,subprocess,tempfile
from pathlib import Path
import pefile
base=Path(__file__).resolve().parents[1]
installer=base/'dist/WG-Tray-0.5.6-Setup-x64.exe'
for path,product,machine in [(installer,b'WG Tray Setup',0x14c),(base/'dist/WGTray.exe',b'WG Tray',0x8664)]:
    pe=pefile.PE(str(path))
    assert pe.FILE_HEADER.Machine==machine and pe.OPTIONAL_HEADER.Subsystem==2
    table=next(i.StringTable[0].entries for z in pe.FileInfo for i in z if hasattr(i,'StringTable'))
    assert table[b'FileVersion']==b'0.5.6.0' and table[b'ProductName']==product
    assert {3,14,16}.issubset({i.id for i in pe.DIRECTORY_ENTRY_RESOURCE.entries})
    print('PE OK',path.name)
with tempfile.TemporaryDirectory() as d:
    subprocess.run([os.environ.get('SEVENZIP','7z'),'x','-y','-o'+d,str(installer)],check=True,stdout=subprocess.DEVNULL)
    root=Path(d)/'$PLUGINSDIR'
    expected={'Setup.ps1','Requirements.ps1','Verify-Dependencies.ps1','Manage.ps1','Install.ps1','Uninstall.ps1','WGTray.ico','LICENSE','dist/WGTray.exe'}
    actual={p.relative_to(root).as_posix() for p in root.rglob('*') if p.is_file()}
    assert actual==expected|{'System.dll'},actual
    for name in sorted(expected):
        assert (root/name).read_bytes()==(base/name).read_bytes(),name
        print('Payload OK',name)
