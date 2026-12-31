"""Desktop entry integration in an isolated XDG home. No VPN or real apps."""
import json
import os
from pathlib import Path
import runpy
import tempfile
from unittest.mock import patch

tool=Path(__file__).resolve().parents[1]/"linux/mint/tools/wg-tray-flatpak"
g=runpy.run_path(str(tool))["desktop"].__globals__
app="com.google.Chrome"
key=app+".desktop"
example=f"""[Desktop Entry]
Type=Application
Name=Example
Name[el]=Δοκιμή
Icon={app}
X-Flatpak={app}
DBusActivatable=true
Exec=/usr/bin/flatpak run --branch=stable --arch=x86_64 --command=chrome --file-forwarding {app} @@u %U @@
Actions=Private;

[Desktop Action Private]
Name=Private
Exec=/usr/bin/flatpak run --command=chrome {app} --incognito
"""

def refuse(func,*args):
    try:
        func(*args)
    except g["Refused"]:
        return
    raise AssertionError("unexpected launch")

with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ,XDG_CURRENT_DESKTOP="Test"):
    root=Path(tmp)
    user=root/"applications"
    source=root/key
    source.write_text(example)
    path=user/key
    state=root/"wg-tray/launchers.json"
    g.update(DATA=root,APPS=user,STATE=state,ROOT=root)
    sync,desktop=g["sync"],g["desktop"]
    spec=dict(profiles=["home","work"],source=str(source),flatpak=app)
    assert sync({key:spec})==[]
    data=path.read_text()
    assert data.count("Exec="+g["LAUNCHER"]+" --desktop "+key)==2
    assert "DBusActivatable=false" in data and "Name[el]=Δοκιμή" in data and "@@u %U @@" in data
    stamp=path.stat().st_mtime_ns
    assert sync({key:spec})==[] and stamp==path.stat().st_mtime_ns
    assert source.read_text()==example
    profile=dict(name="work",routingUid=str(g["UID"]),active=True,managed=True,
                 appScopeReady=True,revision="v",appScopeInode=str(root.stat().st_ino))
    calls=[]
    g.update(inspect_profiles=lambda:[profile],launch=lambda *args:calls.append(args))
    url="https://example.org/a%20b?q=1&n=2"
    args=["/usr/bin/flatpak","run","--branch=stable","--command=chrome","--file-forwarding",app,"@@u",url,"@@"]
    for mode in ["apps-include","apps-bypass"]:
        profile["routingMode"]=mode
        desktop(key,args)
        assert calls[-1]==(app,"work",mode,"v",root.stat().st_ino,args[2:5],args[6:])
    refuse(desktop,key,["flatpak","run","--filesystem=host",app])
    for field,bad in [("routingUid","-1"),("appScopeReady",False),("blocked",True),
                      ("routingError","problem"),("appScopeInode","0"),("managed",False)]:
        with patch.dict(profile,{field:bad}):
            refuse(desktop,key,args)
    assert len(calls)==2
    with patch.object(os,"execvp") as execute:
        profile["active"]=False
        desktop(key,args)
        execute.assert_called_once_with(args[0],args)
        profile["active"]=True
    g.update(output=lambda _:app+" 42",group=lambda pid:"/app.slice/other")
    refuse(g["command_for"],app,[])
    g.update(output=lambda a:app+" 42" if a[1]=="ps" else f"[Application]\nname={app}\ncommand=chrome\n",
             group=lambda pid:g["SLICE"]+"/child.scope")
    assert g["command_for"](app,["--command=chrome"])=="chrome"
    refuse(g["command_for"],app,["--command=other"])
    source.write_text("[Desktop Entry]\nType=Application\nName=Test\nExec=/usr/bin/true %U\n")
    spec["flatpak"]=""
    assert sync({key:spec})==[]
    with patch.object(os,"execv") as execute:
        desktop(key,["/usr/bin/true",url])
        assert execute.call_args.args[1][-4:]==["--slice=wgtrayapps.slice","--","/usr/bin/true",url]
    assert sync({})==[] and not path.exists()
    assert json.loads(state.read_text())=={}
    path.write_text("custom")
    assert sync({key:spec})==[key] and path.read_text()=="custom"
    path.unlink()
    path.symlink_to(source)
    assert sync({key:spec})==[key] and path.is_symlink()
    path.unlink()
    assert sync({key:spec})==[]
    path.write_text("custom edit")
    assert sync({})==[key] and path.read_text()=="custom edit"
    refuse(desktop,key,args)
    assert sync({"../invalid.desktop":spec}) and not (root/"invalid.desktop").exists()
print("Desktop launch, profile selection, active/off, actions, URLs, reuse, conflicts and restoration PASS")
