using System;
using System.IO;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Collections.Generic;

namespace WGTray {
 public sealed class Feed {
  const string Modulus="mp4sPNP58gIovGn9YubGL4IzB/aI9Zc/VGz4rHd1/KQJV9cnYBUsMJJ7PldTbCAtpIOngv8r81YjlVIRW0/yX1UpIc0ssvJ8R6Jr9oBDcRSeTiKcRpb8a5EaLtcq1qqGSaS1JCGdiD+16P/szMDwtdTJwbHy62QmKn8JRDumS5hjjU9dn0KyUgCA41oxCctrvJ4j5hmdSbH+4bUjlkfC0RM/GOKx7G259xNNHaSARwgtr2PbcR8IOiirhGDV0L6bzHUv+2EkfJZ9EABplPjNBvGfFPy3lVTTYPUbzpg+sCi9sX6RYY2v3duGjImm2BP3314wn8MJb2R7liUbHcvt1baBXKGqVMgvfutgr7Bam+beZNaicOh3plL1OiDkDxuGAVHxVIjiKz7QXxOHvq1Vd/BewSCjHcDKqmJyukUS9ayehsnawKuQAkGOmaXrh6FwJS473zv6fOEN4hUmIkEB2/2yFwVYI8Y4byFV2015Vyy7IdfI64+6x2UmY7sAOxE3";
  public string Version,Url,Digest;
  public long Expires;
  public static long Now {get{return DateTimeOffset.UtcNow.ToUnixTimeSeconds();}}
  public class Envelope { public string payload {get;set;} public string signature {get;set;} }
  public class Item { public string name {get;set;} public string url {get;set;} public string sha256 {get;set;} }
  public class Document {
   public string product {get;set;} public string channel {get;set;} public int schema {get;set;}
   public long issued {get;set;} public long expires {get;set;} public string version {get;set;}
   public Dictionary<string,Item> assets {get;set;}
  }
  static void Require(bool ok){if(!ok)throw new InvalidDataException("Release verification failed.");}
  internal static Feed Parse(byte[] raw,RSAParameters key,long now){
   Require(raw.Length<=65536);
   var json=new JavaScriptSerializer {MaxJsonLength=65536,RecursionLimit=10};
   var e=json.Deserialize<Envelope>(Encoding.UTF8.GetString(raw));
   var data=Convert.FromBase64String(e.payload);
   using(var rsa=new RSACryptoServiceProvider()){
    rsa.PersistKeyInCsp=false;
    rsa.ImportParameters(key);
    Require(rsa.VerifyData(data,"SHA256",Convert.FromBase64String(e.signature)));
   }
   var m=json.Deserialize<Document>(Encoding.UTF8.GetString(data));
   Require(m.schema==1&&m.product=="wg-tray"&&m.channel=="stable"&&m.issued>0&&m.issued<=now+300&&m.expires>now&&m.expires<=m.issued+93*86400);
   Require(Regex.IsMatch(m.version,@"\A(0|[1-9][0-9]{0,5})(\.(0|[1-9][0-9]{0,5})){2}\z"));
   var item=m.assets["windows"];
   var name="WG-Tray-"+m.version+"-Setup-x64.exe";
   Require(item.name==name&&item.url=="https://github.com/vaggos-thanos/wg-tray/releases/download/v"+m.version+"/"+name&&Logic.ValidDigest(item.sha256));
   return new Feed {Version=m.version,Url=item.url,Digest=item.sha256,Expires=m.expires};
  }
  public static bool SameUpdate(Feed expected,Feed fresh,string current,long now){
   return expected!=null&&fresh!=null&&fresh.Expires>now&&expected.Version==fresh.Version&&
    expected.Url==fresh.Url&&expected.Digest==fresh.Digest&&Logic.IsNewer(fresh.Version+".0",current);
  }
  public static async Task<Feed> Check(){
   var raw=await Get(new Uri("https://updates.vaggos.dev/stable.json"),false,65536);
   return Parse(raw,new RSAParameters {Modulus=Convert.FromBase64String(Modulus),Exponent=new byte[]{1,0,1}},Now);
  }
  public static async Task<byte[]> Get(Uri uri,bool release,int limit){
   using(var client=new HttpClient(new HttpClientHandler{AllowAutoRedirect=false,UseCookies=false}){
     MaxResponseContentBufferSize=limit,Timeout=TimeSpan.FromSeconds(release?90:15)}){
    client.DefaultRequestHeaders.UserAgent.ParseAdd("WG-Tray/0.5.4 (+https://wgtray.vaggos.dev/)");
    for(int hop=0;hop<=3;hop++){
     Require(uri.Scheme=="https"&&uri.UserInfo=="");
     using(var r=await client.GetAsync(uri)){
      if((int)r.StatusCode==200)return await r.Content.ReadAsByteArrayAsync();
      Require(release&&(int)r.StatusCode>=300&&(int)r.StatusCode<400&&r.Headers.Location!=null);
      uri=new Uri(uri,r.Headers.Location);
      Require(uri.IsDefaultPort && (uri.Host=="github.com"||uri.Host=="release-assets.githubusercontent.com"||uri.Host=="objects.githubusercontent.com"));
     }
    }
   }
   throw new InvalidDataException("Too many redirects.");
  }
 }
}
