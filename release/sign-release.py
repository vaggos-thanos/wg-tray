#!/usr/bin/env python3
"""Run on the release owner's trusted workstation. Only the envelope is published."""
import argparse,base64,hashlib,json,re,subprocess,time
from pathlib import Path
from urllib.parse import urlsplit
p=argparse.ArgumentParser()
p.add_argument('version')
p.add_argument('base_url',help='HTTPS release download directory, including version tag')
p.add_argument('asset_directory',type=Path)
p.add_argument('private_key',type=Path)
args=p.parse_args()
v=args.version
base=args.base_url.rstrip('/')
u=urlsplit(base)
if not re.fullmatch(r'(?:0|[1-9]\d{0,5})(?:\.(?:0|[1-9]\d{0,5})){2}',v,re.ASCII) or u.scheme!='https' or not u.hostname or u.username or u.password or u.query or u.fragment:
    p.error('Check version and HTTPS base URL')
if args.private_key.resolve().is_relative_to(args.asset_directory.resolve()):
    p.error('Keep private keys away from release assets')
now=int(time.time())
manifest=dict(schema=1,product='wg-tray',channel='stable',version=v,issued=now,expires=now+90*86400,assets={})
for target,name in [('fedora',f'wg-tray-{v}.tar.gz'),('mint',f'wg-tray-mint-{v}.tar.gz'),('windows',f'WG-Tray-{v}-Setup-x64.exe')]:
    path=args.asset_directory/name
    if target=='windows' and not path.exists():continue
    data=path.read_bytes()
    if not 0<len(data)<=16*1024*1024: p.error('Invalid asset size')
    manifest['assets'][target]=dict(name=name,url=base+'/'+name,sha256=hashlib.sha256(data).hexdigest())
payload=json.dumps(manifest,sort_keys=True,separators=(',',':')).encode()
sig=subprocess.run(['openssl','dgst','-sha256','-sign',str(args.private_key)],input=payload,stdout=subprocess.PIPE,check=True).stdout
output=args.asset_directory/'stable.json'
envelope=dict(payload=base64.b64encode(payload).decode(),signature=base64.b64encode(sig).decode())
output.write_text(json.dumps(envelope)+'\n')
print('Created',output)
