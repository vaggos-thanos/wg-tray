"""Check the real distribution route without installing any software."""
import base64, hashlib, json, os, runpy, tempfile, subprocess, time
from pathlib import Path
from urllib.request import Request, urlopen

def get(url):
    req=Request(url,headers={'User-Agent':'WG-Tray-Updates'})
    with urlopen(req,timeout=20) as r:
        return r.read(65536)

def check():
    origin='https://updates.vaggos.dev/'
    assert get(origin+'release-public.pem')==Path('release/public-key.pub').read_bytes()
    data=get(origin+'stable.json')
    envelope=json.loads(data)
    msg=base64.b64decode(envelope['payload'],validate=True)
    with tempfile.TemporaryDirectory() as d:
        sig=Path(d)/'signature'
        sig.write_bytes(base64.b64decode(envelope['signature'],validate=True))
        subprocess.run(['openssl','dgst','-sha256','-verify','release/public-key.pub','-signature',sig],input=msg,check=True)
        record=json.loads(msg)
        version=Path('release/VERSION').read_text().strip()
        assert record['version']==version and record['issued']<=time.time()+300<record['expires']
        html=get('https://wgtray.vaggos.dev/').decode()
        for key in ['windows','rpm','deb']:
            item=record['assets'][key]
            assert item['url'] in html and item['url'].startswith('https://github.com/vaggos-thanos/wg-tray/releases/download/v'+version+'/')
            assert hashlib.sha256(get_binary(item['url'])).hexdigest()==item['sha256']
            print(item['name'],item['sha256'])
        for target in ['mint','fedora']:
            checker=runpy.run_path('linux/'+target+'/tools/wg-tray-update-check')['check']
            checker.__globals__['CURRENT']='0.4.5'
            checker.__globals__['Path']=lambda p:Path('release/public-key.pub') if str(p)=='/usr/share/wg-tray/release-public.pem' else Path(p)
            root=Path(d)/target
            result=checker(root,target,(root,version))
            assert result['message'].startswith('Verified and saved')
        print('Live site links, trust key, signed feed and all three installers verified.')

def get_binary(url):
    with urlopen(Request(url,headers={'User-Agent':'WG-Tray-Updates'}),timeout=30) as r:
        data=r.read(16777217)
        assert 0<len(data)<=16777216
        return data

if __name__=='__main__':
    for attempt in range(6):
        try:
            check()
            break
        except Exception as e:
            if attempt==5: raise
            print(type(e).__name__,'waiting for the published feed',flush=True)
            time.sleep(40)
