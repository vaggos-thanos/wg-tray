import {equal,throws,deepEqual} from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
const code=execFileSync('python3',['web/bundle.py'],{encoding:'utf8'});
const alg={name:'RSASSA-PKCS1-v1_5',hash:'SHA-256'};
const generate=()=>crypto.subtle.generateKey({...alg,modulusLength:2048,publicExponent:new Uint8Array([1,0,1])},true,['sign','verify']);
const b64=x=>Buffer.from(x).toString('base64');
const b64url=x=>Buffer.from(x).toString('base64url');
const oidc=await generate(),key=await generate();
const env={RELEASE_RSA:b64(await crypto.subtle.exportKey('pkcs8',key.privateKey))};
const pem=b64(await crypto.subtle.exportKey('spki',key.publicKey));
const {default:w,manifest}=await import('data:text/javascript;base64,'+b64(code.replace(/^const pem=.*$/m,'const pem="'+pem+'";')));
const iss='https://token.actions.githubusercontent.com',endpoint='https://updates.vaggos.dev/sign';
const jwk=await crypto.subtle.exportKey('jwk',oidc.publicKey);
let published=null;
globalThis.fetch=async u=>{
 if(u===iss+'/.well-known/openid-configuration')return Response.json({issuer:iss,jwks_uri:iss+'/keys'});
 if(u===iss+'/.well-known/jwks')return Response.json({keys:[{...jwk,kid:'test'}]});
 if(u.endsWith('/stable.json'))return Response.json(published);
 return new Response(null,{status:404});
};
const hashes={};
for(const name of ['WG-Tray-0.4.5-Setup-x64.exe','wg-tray-0.4.5.fc44.x86_64.rpm','wg-tray-mint_0.4.5_amd64.deb','wg-tray-0.4.5.tar.gz','wg-tray-mint-0.4.5.tar.gz']) hashes[name]='a'.repeat(64);
const input={version:'0.4.5',hashes};
const body=JSON.stringify(input);
const aud=endpoint+'/'+Buffer.from(await crypto.subtle.digest('SHA-256',Buffer.from(body))).toString('hex');
const now=Math.floor(Date.now()/1000),repo='vaggos-thanos/wg-tray';
const claims={repository:repo,repository_id:'1518056560',repository_owner_id:'56397268',event_name:'push',ref:'refs/heads/main',
 workflow_ref:repo+'/.github/workflows/build.yml@refs/heads/main',runner_environment:'github-hosted',iss,iat:now,nbf:now,exp:now+300,aud};
async function submit(changes={},payload=body,signer=oidc){
 const token=b64url(JSON.stringify({alg:'RS256',kid:'test'}))+'.'+b64url(JSON.stringify({...claims,...changes}));
 const signature=b64url(await crypto.subtle.sign(alg,signer.privateKey,Buffer.from(token)));
 return w.fetch(new Request(endpoint,{method:'POST',headers:{Authorization:'Bearer '+token+'.'+signature,'Content-Length':String(payload.length)},body:payload}),env);
}
for(const changes of [{event_name:'pull_request'},{repository_id:'1'},{ref:'refs/heads/other'},{runner_environment:'self-hosted'},{exp:now-1},{workflow_ref:'other'},{aud:'other'}]){
 equal((await submit(changes)).status,403);
}
equal((await submit({},body+' ')).status,403);
equal((await submit({},body,key)).status,403);
throws(()=>manifest({...input,version:'../'},now));
throws(()=>manifest({...input,hashes:{}},now));
const signed=await submit();
equal(signed.status,200);
published=await signed.json();
const read=()=>w.fetch(new Request('https://updates.vaggos.dev/stable.json'),env);
deepEqual(await (await read()).json(),published);
const page=await (await w.fetch(new Request('https://wgtray.vaggos.dev/'),env)).text();
for(const name of Object.keys(hashes).slice(0,3))equal(page.includes('/download/v0.4.5/'+name),true);
published.signature='invalid';
equal((await read()).status,503);
console.log('OIDC policy, body binding, RSA verification, status and download links PASS');
async function envelope(m){
 const payload=Buffer.from(JSON.stringify(m));
 return {payload:b64(payload),signature:b64(await crypto.subtle.sign(alg,key.privateKey,payload))};
}
const old=await envelope(manifest(input,now-91*86400));
let renewal=await envelope(manifest(input,now));
globalThis.fetch=async u=>Response.json(u.endsWith('/renewal.json')?renewal:old);
deepEqual(await (await read()).json(),renewal);
renewal=await envelope(manifest({...input,hashes:{...hashes,[Object.keys(hashes)[0]]:'b'.repeat(64)}},now));
equal((await read()).status,503);
renewal=old;
equal((await read()).status,503);
console.log('Supplemental renewal, modified assets and expiry guards PASS');
