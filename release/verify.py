"""Verify one local release file against the signed feed and pinned public key."""
import argparse, base64, hashlib, json, re, subprocess, tempfile, time
from pathlib import Path
from urllib.request import Request, urlopen

PUBLIC=Path(__file__).with_name('public-key.pub')
CHANNEL='https://updates.vaggos.dev/stable.json'

def verify(envelope):
    msg=base64.b64decode(envelope['payload'],validate=True)
    with tempfile.TemporaryDirectory() as d:
        sig=Path(d)/'signature'
        sig.write_bytes(base64.b64decode(envelope['signature'],validate=True))
        subprocess.run(['openssl','dgst','-sha256','-verify',PUBLIC,'-signature',sig],input=msg,check=True)
    m=json.loads(msg)
    if not (m['schema']==1 and m['product']=='wg-tray' and m['channel']=='stable'
            and re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+',m['version'])
            and 0<m['issued']<=time.time()+300 and time.time()<m['expires']<=m['issued']+93*86400):
        raise ValueError('Wrong channel, version or release lifetime')
    return m

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('file',type=Path)
    parser.add_argument('--manifest',type=Path,help='Local stable.json from the same release')
    args=parser.parse_args()
    if args.manifest:
        data=args.manifest.read_bytes()
    else:
        with urlopen(Request(CHANNEL,headers={'User-Agent':'WG-Tray-Updates'}),timeout=15) as r:
            data=r.read(65536)
    manifest=verify(json.loads(data))
    if not (0<args.file.stat().st_size<=16777216):
        parser.error('Invalid package size')
    sha=hashlib.sha256(args.file.read_bytes()).hexdigest()
    if not any(item['name']==args.file.name and item['sha256']==sha for item in manifest['assets'].values()):
        parser.error('Filename or checksum mismatch')
    print('Verified WG Tray',manifest['version'],args.file.name,sha)
