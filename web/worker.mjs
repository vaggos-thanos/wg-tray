import html from './index.html';
import pem from '../release/public-key.pub';
const repo = 'vaggos-thanos/wg-tray';
const origin = 'https://github.com/' + repo + '/releases';
const issuer = 'https://token.actions.githubusercontent.com';
const audience = 'https://updates.vaggos.dev/sign/';
const rsa = {name:'RSASSA-PKCS1-v1_5', hash:'SHA-256'};
const bytes = s => new TextEncoder().encode(s);
const from64 = s => Uint8Array.from(atob(s.replace(/-/g,'+').replace(/_/g,'/')), c=>c.charCodeAt(0));
const to64 = b => btoa(String.fromCharCode(...new Uint8Array(b)));
const parse = s => JSON.parse(new TextDecoder().decode(from64(s)));
const now = () => Math.floor(Date.now()/1000);
function assert(ok) { if (!ok) throw Error('Rejected'); }
let cachedKeys, validUntil=0;
async function authorize(token, body) {
  const [h,p,s,...extra]=token.split('.');
  assert(!extra.length && s && token.length<16384);
  const header=parse(h), claims=parse(p);
  assert(header.alg==='RS256' && typeof header.kid==='string' && claims.iss===issuer);
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256',bytes(body)));
  const hex = Array.from(digest,x=>x.toString(16).padStart(2,'0')).join('');
  assert(claims.aud===audience+hex && claims.repository===repo &&
    String(claims.repository_id)==='1518056560' && String(claims.repository_owner_id)==='56397268' &&
    claims.ref==='refs/heads/main' && claims.runner_environment==='github-hosted' &&
    claims.workflow_ref===repo+'/.github/workflows/build.yml@refs/heads/main' &&
    ['push','workflow_dispatch','schedule'].includes(claims.event_name) &&
    Number.isInteger(claims.exp) && claims.exp>now() && claims.nbf<=now()+30 &&
    claims.iat>=now()-600 && claims.iat<=now()+30);
  if (!cachedKeys || now()>=validUntil) {
    const response=await fetch(issuer+'/.well-known/jwks',{
      headers:{'User-Agent':'WG-Tray-Release/1.0 (+https://github.com/vaggos-thanos/wg-tray)','Accept':'application/json'},
      redirect:'manual'
    });
    assert(response.ok);
    cachedKeys=(await response.json()).keys;
    validUntil=now()+600;
  }
  const jwk=cachedKeys.find(k=>k.kid===header.kid && k.kty==='RSA');
  assert(jwk);
  const key=await crypto.subtle.importKey('jwk',jwk,rsa,false,['verify']);
  assert(await crypto.subtle.verify(rsa,key,from64(s),bytes(h+'.'+p)));
}
export function manifest({version:v,hashes},issued) {
  assert(typeof v==='string' && /^(0|[1-9]\d{0,5})(\.(0|[1-9]\d{0,5})){2}$/.test(v));
  const names={windows:'WG-Tray-'+v+'-Setup-x64.exe',mint:'wg-tray-mint-'+v+'.tar.gz',
    fedora:'wg-tray-'+v+'.tar.gz',deb:'wg-tray-mint_'+v+'_amd64.deb',rpm:'wg-tray-'+v+'.fc44.x86_64.rpm'};
  const assets={};
  for (const [platform,name] of Object.entries(names)) {
    const sha256=hashes[name];
    assert(typeof sha256==='string' && /^[a-f0-9]{64}$/.test(sha256));
    assets[platform]={name,url:origin+'/download/v'+v+'/'+name,sha256};
  }
  assert(Object.keys(hashes).length===5);
  return {schema:1,product:'wg-tray',channel:'stable',version:v,issued,expires:issued+90*86400,assets};
}
async function sign(req,env) {
  assert(req.headers.get('Authorization')?.startsWith('Bearer '));
  const length=Number(req.headers.get('content-length'));
  assert(length>0 && length<4096);
  const input=await req.text();
  await authorize(req.headers.get('Authorization').slice(7),input);
  const data=bytes(JSON.stringify(manifest(JSON.parse(input),now())));
  const key=await crypto.subtle.importKey('pkcs8',from64(env.RELEASE_RSA),rsa,false,['sign']);
  const signature=await crypto.subtle.sign(rsa,key,data);
  return Response.json({payload:to64(data),signature:to64(signature)},{headers:{'Cache-Control':'no-store'}});
}
async function readEnvelope(path) {
  const r=await fetch(origin+path,{redirect:'follow',cf:{cacheTtl:180,cacheEverything:true}});
  assert(r.ok && Number(r.headers.get('content-length'))<65536);
  const e=await r.json();
  const key=await crypto.subtle.importKey('spki',from64(pem.replace(/-----.*-----|\s/g,'')),rsa,false,['verify']);
  assert(await crypto.subtle.verify(rsa,key,from64(e.signature),from64(e.payload)));
  const m=parse(e.payload);
  assert(m.issued<=now()+300 && m.product==='wg-tray' && m.channel==='stable' &&
     m.schema===1 && m.expires===m.issued+90*86400 && /^[0-9]+\.[0-9]+\.[0-9]+$/.test(m.version));
  return {e,m};
}
const headers={'X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer',
 'Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'; img-src data:; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
 'Cache-Control':'public, max-age=120'};
async function latest() {
  const original=await readEnvelope('/latest/download/stable.json');
  if (original.m.expires<=now()+45*86400) {
    try {
      const fresh=await readEnvelope('/download/v'+original.m.version+'/renewal.json');
      assert(fresh.m.version===original.m.version && fresh.m.expires>now() &&
        fresh.m.expires>original.m.expires && JSON.stringify(fresh.m.assets)===JSON.stringify(original.m.assets));
      return fresh;
    } catch { /* The original is usable only while unexpired. */ }
  }
  assert(original.m.expires>now());
  return original;
}
export default {
 async fetch(req,env) {
  const {hostname,pathname}=new URL(req.url);
  const update=hostname==='updates.vaggos.dev';
  if(update && pathname==='/sign' && req.method==='POST') {
    try {return await sign(req,env);} catch {return new Response('Forbidden',{status:403});}
  }
  if(!['GET','HEAD'].includes(req.method))return new Response(null,{status:405});
  if(update && pathname==='/release-public.pem')return new Response(pem,{headers:{...headers,'Content-Type':'text/plain'}});
  if(update && ['/stable.json','/wg-tray/stable.json','/'].includes(pathname)) {
    try {return Response.json((await latest()).e,{headers});}
    catch {return Response.json({error:'No verified release available'},{status:503,headers:{'Cache-Control':'no-store'}});}
  }
  if(hostname==='wgtray.vaggos.dev' && pathname==='/') {
    let v='';
    try {v=(await latest()).m.version;}catch {}
    const page=html.replaceAll('@@version@@',v?'v'+v:'Source preview')
      .replace(/@@(windows|rpm|deb)@@/g,(_,id)=>v?origin+'/download/v'+v+'/'+({
        windows:'WG-Tray-'+v+'-Setup-x64.exe',rpm:'wg-tray-'+v+'.fc44.x86_64.rpm',deb:'wg-tray-mint_'+v+'_amd64.deb'})[id]:'https://github.com/'+repo+'#get-started-from-source')
      .replaceAll('@@cta@@',v?'Download':'Build guide');
    return new Response(page,{headers:{...headers,'Content-Type':'text/html; charset=utf-8'}});
  }
  return new Response('Not found',{status:404});
 }
};
