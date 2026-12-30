"""Refresh the signed lifetime of an unchanged release. Leave original files intact."""
import json, os, tempfile, time
from pathlib import Path
from publish import gh, sign, require, REPO
from verify import verify

def renew():
    require(os.environ.get('GITHUB_REPOSITORY')==REPO and os.environ.get('GITHUB_REF')=='refs/heads/main','wrong branch')
    latest=json.loads(gh('api',f'repos/{REPO}/releases/latest'))
    v=Path('release/VERSION').read_text().strip()
    tag='v'+v
    require(latest['tag_name']==tag,'latest release differs from VERSION')
    names={a['name'] for a in latest['assets']}
    previous='renewal.json' if 'renewal.json' in names else 'stable.json'
    with tempfile.TemporaryDirectory() as folder:
        gh('release','download',tag,'--repo',REPO,'--dir',folder,'--pattern',previous)
        current=verify(json.loads((Path(folder)/previous).read_bytes()))
        require(current['version']==v,'wrong version')
        if current['expires']-time.time()>45*86400:
            print('Feed valid for more than 45 days.')
            return
        hashes={a['name']:a['sha256'] for a in current['assets'].values()}
        for name,digest in hashes.items():
            obj=next(a for a in latest['assets'] if a['name']==name)
            require(obj['digest']=='sha256:'+digest,'release asset changed')
        updated=sign(v,hashes)
        require(verify(updated)['assets']==current['assets'],'renewal modified the asset list')
        extra=Path(folder)/'renewal.json'
        extra.write_text(json.dumps(updated)+'\n')
        args=['release','upload',tag,'--repo',REPO,extra]
        if previous==extra.name:args.append('--clobber')
        gh(*args)
        print('Renewed authenticated metadata for',tag)

if __name__=='__main__':renew()
