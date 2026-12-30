"""Use a real gate process and kernel credentials with simulated platform tools."""
import json
import os
from pathlib import Path
import runpy
import tempfile
import time
from types import SimpleNamespace
from unittest.mock import patch

linux=Path(__file__).resolve().parents[1]/"linux"
launcher=linux/"mint/tools/wg-tray-flatpak"
assert launcher.read_bytes()==(linux/"fedora/tools/wg-tray-flatpak").read_bytes()
launch=runpy.run_path(str(launcher))["launch"]
g=launch.__globals__
app="com.stremio.Stremio"

def scenario(folder, case, mode="apps-include"):
    marker=folder/"ran"
    marker.unlink(missing_ok=True)
    state={}
    inode=folder.stat().st_ino
    def output(args):
        assert not marker.exists()
        if args[1]=="ps":
            return app+"\n" if case=="running" else ""
        if args[1]=="info":
            command="invalid;echo" if case=="metadata" else str(folder/"app")
            return f"[Application]\nname={app}\ncommand={command}\n"
        if args[0]==g["BUSCTL"]:
            assert "StartTransientUnit" in args and "wgtrayapps.slice" in args
            pid=int(args[-2])
            assert b"wg-tray" in Path(f"/proc/{pid}/cmdline").read_bytes()
            state.update(pid=pid,scope=args[args.index("fail")-1])
            return ""
        assert args[-1]=="inspect" and "pid" in state
        state["inspected"]=True
        return json.dumps({"profiles":[dict(name="demo",active=True,managed=True,
            routingUid=str(g["UID"]),appScopeReady=True,routingMode=mode,
            revision="other" if case=="revision" else "one",
            appScopeInode=str(inode+int(case=="inode")))]})
    def group(pid):
        assert state["pid"]==pid
        if case=="placement" or (case=="moved" and state.get("inspected")):
            return "/wrong"
        return g["SLICE"]+"/"+state["scope"]
    g.update(ROOT=folder,FLATPAK=str(folder/"flatpak"),output=output,group=group,
             time=SimpleNamespace(sleep=lambda _:time.sleep(.001)))
    try:
        launch("invalid" if case=="invalid" else app,"demo",mode,"one",inode)
    except g["Refused"]:
        assert case!="ok", case
        if "pid" in state:
            try:
                os.waitpid(state["pid"],0)
            except ChildProcessError:
                pass  # Popen already reaped the failed gate.
        assert not marker.exists()
    else:
        assert case=="ok" and state["inspected"] and marker.read_text()=="ran"

with tempfile.TemporaryDirectory() as temp,patch.dict(os.environ,MARKER=temp+"/ran"):
    folder=Path(temp)
    (folder/"flatpak").write_text("""#!/bin/sh
[ "$1" = run ] && [ "$2" = --command=/bin/sh ] || exit 1
export FLATPAK_ID="$3"
shift 3
exec /bin/sh "$@"
""")
    (folder/"app").write_text('#!/bin/sh\nprintf ran > "$MARKER"\n')
    for f in folder.iterdir():
        f.chmod(0o700)
    if os.getuid()==0:
        try:
            launch(app,"demo","apps-include","one",folder.stat().st_ino)
        except g["Refused"]:
            print("root launch refused, run as normal user to exercise gate")
        else:
            raise AssertionError("root accepted")
    else:
        for case in ("ok","running","metadata","invalid","placement","revision","moved","inode"):
            scenario(folder,case)
        scenario(folder,"ok","apps-bypass")
        print("Flatpak socket gate, simulated placement and profile checks (9 cases) PASS")
