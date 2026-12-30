"""Publish only the five artifacts from the same trusted Actions run."""
import base64, hashlib, json, os, re, subprocess, tempfile, time
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.parse import quote

REPO='vaggos-thanos/wg-tray'
SIGN='https://updates.vaggos.dev/sign'
PUB=Path('release/public-key.pub')
OUT=Path('artifacts')
def require(test,reason):
    if not test: raise RuntimeError(reason)

def gh(*args):
    return subprocess.check_output(['gh',*args],text=True).strip()

def verify(envelope,version,hashes):
    data=base64.b64decode(envelope['payload'],validate=True)
    with tempfile.TemporaryDirectory() as d:
        sig=Path(d)/'sig'
        sig.write_bytes(base64.b64decode(envelope['signature'],validate=True))
        subprocess.run(['openssl','dgst','-sha256','-verify',PUB,'-signature',sig],input=data,check=True)
    m=json.loads(data)
    require((m['version'],m['product'],m['schema'],m['channel'])==(version,'wg-tray',1,'stable'),'wrong feed')
    require(time.time()-600<m['issued']<=time.time()+300 and m['expires']==m['issued']+90*86400,'invalid lifetime')
    require({x['name']:x['sha256'] for x in m['assets'].values()}==hashes,'digest mismatch')
    for item in m['assets'].values():
        require(item['url']==f"https://github.com/{REPO}/releases/download/v{version}/"+item['name'],'unexpected URL')

def sign(version,hashes):
    body=json.dumps(dict(version=version,hashes=hashes),sort_keys=True,separators=(',',':')).encode()
    aud=SIGN+'/'+hashlib.sha256(body).hexdigest()
    request=Request(os.environ['ACTIONS_ID_TOKEN_REQUEST_URL']+'&audience='+quote(aud,safe=''),
                    headers={'Authorization':'Bearer '+os.environ['ACTIONS_ID_TOKEN_REQUEST_TOKEN']})
    with urlopen(request,timeout=20) as r:
        token=json.load(r)['value']
    print('::add-mask::'+token,flush=True)
    request=Request(SIGN,data=body,headers={'Content-Type':'application/json','User-Agent':'WG-Tray-Release/1.0 (+https://github.com/vaggos-thanos/wg-tray)','Authorization':'Bearer '+token})
    with urlopen(request,timeout=30) as r:
        envelope=json.loads(r.read(65536))
    verify(envelope,version,hashes)
    return envelope

def main():
    v=Path('release/VERSION').read_text().strip()
    require(re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+',v),'invalid version')
    sha=os.environ['GITHUB_SHA']
    require(os.environ['GITHUB_REPOSITORY']==REPO and os.environ['GITHUB_REF']=='refs/heads/main','wrong repository or branch')
    tag='v'+v
    existing=json.loads(gh('api',f'repos/{REPO}/releases?per_page=100'))
    if any(r['tag_name']==tag and not r['draft'] for r in existing):
        print(tag,'already published. Keeping all assets unchanged.')
        return
    require(not any(r['tag_name']==tag for r in existing),'inspect existing draft before publishing')
    require(not gh('api',f'repos/{REPO}/git/matching-refs/tags/{tag}','--jq',f'.[] | select(.ref=="refs/tags/{tag}") | .ref'),'tag exists')
    names=[f'WG-Tray-{v}-Setup-x64.exe',f'wg-tray-{v}.fc44.x86_64.rpm',f'wg-tray-mint_{v}_amd64.deb',f'wg-tray-{v}.tar.gz',f'wg-tray-mint-{v}.tar.gz']
    require(sorted(names)==sorted(p.name for p in OUT.iterdir()),'wrong build outputs')
    hashes={}
    for name in names:
        p=OUT/name
        require(not p.is_symlink() and p.is_file() and 0<p.stat().st_size<=16777216,'invalid asset')
        hashes[name]=hashlib.sha256(p.read_bytes()).hexdigest()
    envelope=sign(v,hashes)
    (OUT/'stable.json').write_text(json.dumps(envelope)+'\n')
    (OUT/'SHA256SUMS').write_text(''.join(f'{h}  {n}\n' for n,h in hashes.items()))
    require(gh('api',f'repos/{REPO}/commits/main','--jq','.sha')==sha,'new commit on main')
    print(gh('release','create',tag,'--repo',REPO,'--target',sha,'--latest','--title','WG Tray '+v,
             '--notes-file','release/NOTES.md',*sorted(OUT.iterdir())))
    with tempfile.TemporaryDirectory() as d:
        gh('release','download',tag,'--repo',REPO,'--dir',d)
        for p in OUT.iterdir():
            require((Path(d)/p.name).read_bytes()==p.read_bytes(),'published asset mismatch')
    print('All seven published assets verified.')
if __name__=='__main__':main()
