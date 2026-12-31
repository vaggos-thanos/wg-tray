"""Offline release checks with an ephemeral key and a fake HTTPS transport."""
import json, tempfile, subprocess, runpy, sys, time, base64
from pathlib import Path
here=Path(__file__).resolve().parent
def reject(fn):
    try:fn()
    except (ValueError,FileExistsError):return
    raise AssertionError('unsafe update accepted')
def run(*args,**options):
    subprocess.run(args,check=True,stderr=subprocess.DEVNULL,**options)
with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    public=root/'release-public.pem'
    key=root/'test.pem'
    assets=root/'assets'
    assets.mkdir()
    run('openssl','genpkey','-algorithm','RSA','-pkeyopt','rsa_keygen_bits:2048','-out',key)
    run('openssl','pkey','-in',key,'-pubout','-out',public)
    feed="https://updates.example.org/stable.json"
    (root/'feed-url').write_text(feed)
    for name in ['wg-tray-0.5.7.tar.gz','wg-tray-mint-0.5.7.tar.gz']:
        (assets/name).write_bytes(('dummy '+name).encode())
    run(sys.executable,here/'sign-release.py','0.5.7','https://example.org/files',assets,key)
    for script in sys.argv[1:] or [here/'wg-tray-update-check']:
        d=runpy.run_path(str(script))
        check=d['check'];url=d['url']
        for target in ['mint','fedora']:
            payload=(assets/'stable.json').read_bytes()
            def mock(address,limit):
                url(address)
                return payload if address==feed else (assets/address.rsplit('/',1)[1]).read_bytes()
            check.__globals__['fetch']=mock
            assert check(root,target)['version']=='0.5.7'
            dest=root/'downloads'
            grab=lambda:check(root,target,(dest,'0.5.7'))
            reject(lambda:check(root,target,(dest,'0.5.8')))
            assert 'Verified' in grab()['message']
            reject(grab)
            for x in dest.iterdir():x.unlink()
            check.__globals__['fetch']=lambda address,limit:payload if address==feed else b'corrupt'
            reject(grab)
            assert not list(dest.iterdir())
            e=json.loads(payload)
            e['signature']=base64.b64encode(b'wrong').decode()
            payload=json.dumps(e)
            reject(grab)
            reject(lambda:url('http://example.org'))
            payload=(assets/'stable.json').read_bytes()
            before=time.time
            try:
                time.time=lambda:before()+94*86400
                reject(grab)
            finally:time.time=before
            check.__globals__['CURRENT']='0.5.7'
            assert 'version' not in check(root,target)
            check.__globals__['CURRENT']='0.5.6'
            print(target,'verified download, version, overwrite, signature, digest, HTTPS and expiry guards PASS')

runpy.run_path(str(here/"test-install.py"),run_name="__main__")
runpy.run_path(str(here/"test-flatpak.py"),run_name="__main__")
runpy.run_path(str(here/"test-desktop.py"),run_name="__main__")
