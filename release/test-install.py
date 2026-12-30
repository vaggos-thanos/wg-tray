"""Offline update transaction tests. No root, network, or real package manager."""
import base64, hashlib, io, json, os, runpy, subprocess, tempfile, time
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

def reject(action):
    try:
        action()
    except (ValueError, subprocess.CalledProcessError):
        return
    raise AssertionError("Invalid transaction accepted")

def scenarios(target,folder,private,public):
    script=Path(__file__).resolve().parents[1]/"linux"/target/"tools/wg-tray-update-check"
    check=runpy.run_path(str(script))["check"]
    g=check.__globals__
    assert g["TARGET"]==target
    old=g["CURRENT"]
    v=old.rsplit(".",1)[0]+"."+str(int(old.split(".")[-1])+1)
    item="rpm" if target=="fedora" else "deb"
    filename=f"wg-tray-{v}.fc44.x86_64.rpm" if item=="rpm" else f"wg-tray-mint_{v}_amd64.deb"
    data=b"test bytes for "+item.encode()
    asset={"url":f"https://github.com/vaggos-thanos/wg-tray/releases/download/v{v}/{filename}",
           "name":filename,"sha256":hashlib.sha256(data).hexdigest()}
    manifest={"schema":1,"product":"wg-tray","channel":"stable","version":v,
              "issued":int(time.time()),"expires":int(time.time())+600,"assets":{item:asset}}
    def sign():
        raw=json.dumps(manifest).encode()
        sig=subprocess.check_output(["openssl","dgst","-sha256","-sign",private],input=raw)
        return json.dumps({"payload":base64.b64encode(raw).decode(),"signature":base64.b64encode(sig).decode()}).encode()
    envelope=sign()
    stages=[]
    state={"version":old,"mode":"ok","calls":0}
    def execute(command,**kwargs):
        if command[0]=="/usr/bin/openssl":
            return real_run(command,**kwargs)
        if command[0]=="/usr/bin/pkexec":
            assert command==["/usr/bin/pkexec","--disable-internal-agent",g["PROGRAM"],"--apply",v]
            if state["mode"]=="cancel":
                return SimpleNamespace(returncode=126)
            frame=kwargs["input"]
            if state["mode"]=="tamper":
                frame+=b"!"
            with patch.object(os,"geteuid",return_value=0),patch.object(os,"umask"),patch.object(g["signal"],"alarm"):
                g["apply_stdin"](io.BytesIO(frame),v)
            return SimpleNamespace(returncode=0)
        assert command[0]==("/usr/bin/dnf" if target=="fedora" else "/usr/bin/apt-get")
        package=Path(command[-1])
        assert package.name==filename and package.read_bytes()==data
        assert package.parent.stat().st_mode & 0o077==0
        assert kwargs["check"] and "shell" not in kwargs
        state["calls"]+=1
        if state["mode"]=="failure":
            raise subprocess.CalledProcessError(1,command)
        if state["mode"]=="ok":
            state["version"]=v
        return SimpleNamespace(returncode=0)
    real_run=subprocess.run
    temp=tempfile.TemporaryDirectory
    g.update(PUBLIC=public,Path=lambda p:public if str(p)=="/usr/share/wg-tray/release-public.pem" else Path(p),
             event=stages.append,native_version=lambda t:state["version"],
             open=lambda p,mode:(folder/"test.lock").open(mode),
             fetch=lambda address,limit:envelope if address.endswith("stable.json") else data)
    install=lambda:check(folder,target,install=v)
    assert check(folder,target)["stage"]=="available"
    with patch.object(subprocess,"run",side_effect=execute),patch.object(tempfile,"TemporaryDirectory",side_effect=lambda **kw:temp(dir=folder)):
        reject(lambda:check(folder,target,install=old))
        reject(lambda:g["apply_package"](envelope,data,old,target))
        reject(lambda:g["apply_package"](envelope,b"wrong",v,target))
        reject(lambda:g["apply_package"](envelope,data,v,"mint" if target=="fedora" else "fedora"))
        state["mode"]="cancel"
        assert install()["stage"]=="error"
        state["mode"]="tamper"
        reject(install)
        assert state["calls"]==0
        state["mode"]="failure"
        reject(install)
        state["mode"]="no-change"
        reject(install)
        stages.clear()
        state["mode"]="ok"
        assert install()["stage"]=="installed"
        assert stages==["download","verify","approval","installing"]
        reject(install)
        assert state["calls"]==3
        assert not list(folder.rglob(filename))
    print(target,"verified package transfer, cancellation, tampering, failure, post-install version and replay checks PASS")

def main():
    with tempfile.TemporaryDirectory() as tmp:
        folder=Path(tmp)
        private=folder/"test.key"
        public=folder/"test.pub"
        subprocess.run(["openssl","genpkey","-algorithm","RSA","-pkeyopt","rsa_keygen_bits:2048","-out",private],check=True,stderr=subprocess.DEVNULL)
        subprocess.run(["openssl","pkey","-in",private,"-pubout","-out",public],check=True)
        for t in ("mint","fedora"):
            scenarios(t,folder,private,public)

if __name__=="__main__":
    main()
