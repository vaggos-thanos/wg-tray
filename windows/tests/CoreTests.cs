using System.IO;
using System.IO.Compression;
using System.Linq;
using System;
using System.Collections.Generic;
using WGTray;
class CoreTests{
 static int n;
 static void Check(bool v){n++;if(!v)throw new Exception("Check "+n+" failed");}
 static void Reject(Action a){try{a();}catch{Check(true);return;}Check(false);}
 static int Main(){
  using(var rsa=new System.Security.Cryptography.RSACryptoServiceProvider(2048)){
   rsa.PersistKeyInCsp=false;
   var k=rsa.ExportParameters(false);
   string name="WG-Tray-0.5.0-Setup-x64.exe";
   var item=new Feed.Item{name=name,url="https://github.com/vaggos-thanos/wg-tray/releases/download/v0.5.0/"+name,sha256=new string('a',64)};
   var m=new Feed.Document{product="wg-tray",channel="stable",schema=1,version="0.5.0",issued=1000,expires=2000,assets=new Dictionary<string,Feed.Item>{{"windows",item}}};
   Func<byte[]> signed=()=>{
    var js=new System.Web.Script.Serialization.JavaScriptSerializer();
    var data=System.Text.Encoding.UTF8.GetBytes(js.Serialize(m));
    return System.Text.Encoding.UTF8.GetBytes(js.Serialize(new Feed.Envelope{payload=Convert.ToBase64String(data),signature=Convert.ToBase64String(rsa.SignData(data,"SHA256"))}));
   };
   var envelope=signed();
   var expected=Feed.Parse(envelope,k,1100);
   var fresh=Feed.Parse(envelope,k,1100);
   Check(expected.Version=="0.5.0");
   Check(Feed.SameUpdate(expected,fresh,"0.4.5.0",1100));
   Check(!Feed.SameUpdate(expected,fresh,"0.5.0.0",1100));
   Check(!Feed.SameUpdate(expected,fresh,"0.4.5.0",2000));
   fresh.Digest=new string('b',64);
   Check(!Feed.SameUpdate(expected,fresh,"0.4.5.0",1100));
   fresh.Digest=expected.Digest;fresh.Url+=".other";
   Check(!Feed.SameUpdate(expected,fresh,"0.4.5.0",1100));
   Reject(()=>Feed.Parse(envelope,k,2000));
   Reject(()=>Feed.Parse(envelope,k,100));
   envelope[40]^=1; Reject(()=>Feed.Parse(envelope,k,1100));
   item.url="https://example.com/"+name;Reject(()=>Feed.Parse(signed(),k,1100));
  }
 string b="[Interface]\nPrivateKey = test\nAddress = 10.1.0.2/32\n[Peer]\nPublicKey = test\nAllowedIPs = 0.0.0.0/0, ::/0\n";
 Check(Core.Transform(b,"original","",null)==b);
 string a=Core.Transform(b,"networks-include","10.3.0.0/16,2001:db8::/32",null);
 Check(a.Contains("10.3.0.0/16, 2001:db8::/32"));
 var bp=Core.Routes(Core.Transform(b,"networks-bypass","192.168.123.0/24",null));foreach(var p in bp)Check(!p.Overlaps(Prefix.Parse("192.168.123.0/24")));
 Check(Core.Transform(b,"apps-include","",new List<string>{@"C:\Apps\Stremio.exe"}).Contains("#@ws:AllowedApps"));
 Check(Core.Transform(b,"apps-bypass","",new List<string>{@"C:\Apps\Stremio.exe"}).Contains("#@ws:DisallowedApps"));
 Reject(()=>Core.Transform(b,"apps-include","",new List<string>{"C:\\x.exe\nPreUp = x"}));
 Reject(()=>Core.Transform(b.Replace("[Peer]","PreUp = x\n[Peer]"),"original","",null));
 Reject(()=>Core.Transform(b,"networks-bypass","0.0.0.0/0,::/0",null));
 Check(Core.Conflict(a,b));Check(!Core.Conflict(a,Core.Transform(b.Replace("10.1.0.2","10.2.0.2"),"networks-include","192.168.0.0/16",null)));
 Check(Core.ValidName("wg-test"));Check(!Core.ValidName("../test"));Check(!Core.ValidName("CON"));
 Check(Core.ParseWS("Connected to server using profile WGTray-test").Name=="WGTray-test");
 Check(!Core.ParseWS("unknown localized status").Known);Check(Core.ParseWS("Not connected\nNetwork is locked (Kill Switch)").Locked);
 var policy=new Profile{Name="home-vpn",Mode="apps-include",Apps=new List<string>{"a.exe","b.exe"}};
 Check(Logic.Summary(policy)=="2 apps only");
 Check(Logic.ActiveLabel(policy,Logic.Summary(policy))=="2 apps via VPN");
 policy.Mode="apps-bypass";Check(Logic.Summary(policy)=="2 apps bypassed");
 policy.Mode="networks-include";Check(Logic.Summary(policy)=="Selected networks");
 Check(Logic.IsNewer("0.5.0.0","0.4.5.0"));
 Check(!Logic.IsNewer("0.4.5.0","0.5.0.0"));
 Check(Logic.IsNewer("0.4.1.0","0.4.0.0"));
 Check(!Logic.IsNewer("0.4.0.0","0.4.0.0"));
 Check(!Logic.IsNewer("0.3.0.0","0.4.0.0"));
 Check(!Logic.IsNewer("broken","0.4.0.0"));
 Check(!Logic.ValidDigest(null));Check(!Logic.ValidDigest(new string('f',63)));Check(!Logic.ValidDigest(new string('g',64)));
 string digest="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
 using(var data=new System.IO.MemoryStream(System.Text.Encoding.ASCII.GetBytes("abc")))Check(Logic.Matches(data,digest));
 using(var data=new System.IO.MemoryStream(System.Text.Encoding.ASCII.GetBytes("abd")))Check(!Logic.Matches(data,digest));
 Check(Core.ParseWS("Disconnecting from server using profile WGTray-home").Transition);
 Check(Core.ParseWS("Disconnected").Transition);
 Check(!Core.ParseWS("Not connected").Transition);
 Check(Core.ParseWS("Connected to server using profile WGTray-home\r\nExternal address: 203.0.113.1").Name=="WGTray-home");
 int baseline=n;
 var saved=new Profile{Name="home-vpn",Original="keep-this",Mode="apps-include",Login=true,Apps=new List<string>{"stremio.exe"}};
 var old=new List<Profile>{saved};
 var linked=ProfileImport.Link(old,"WG1\nHOME-VPN\noffice\noFFice\nwg+eu=1\n../bad\nNUL");
 Check(linked.Added==2&&linked.Existing==2&&linked.Invalid==2);
 Check(old.Count==1&&linked.Profiles[0]==saved&&saved.Login&&saved.Original=="keep-this");
 Check(linked.Profiles[1].Linked&&linked.Profiles[1].Original==null&&linked.Profiles[1].Apps.Count==0);
 Check(Logic.Summary(linked.Profiles[1])=="WireGuard · linked");
 Check(ProfileImport.OpaqueConflict(linked.Profiles[1],new Profile()));
 Reject(()=>Core.Effective(linked.Profiles[1]));
 Check(Core.ValidName(new string('t',32)));Check(!Core.ValidName(new string('a',33)));
 Check(!Core.ValidName("lPt1.demo"));Check(!Core.ValidName("x\ny"));Check(!Core.ValidName("evil\\x"));
 Check(ProfileImport.Link(linked.Profiles,"WG1\noffice\nWG+EU=1").Added==0);
 Check(ProfileImport.Link(linked.Profiles,"WG1\n").Profiles.Count==3);
 Reject(()=>ProfileImport.Link(old,"untrusted"));
 Reject(()=>ProfileImport.Link(old,"WG1\n"+String.Concat(Enumerable.Repeat("x\n",1025))));
 var dir=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),Guid.NewGuid().ToString("N")));
 try{
  string zipPath=Path.Combine(dir.FullName,"wireguard.zip");
  using(var zip=new ZipArchive(File.Create(zipPath),ZipArchiveMode.Create)){
   foreach(string item in new[]{"office.conf","office.CONF","home-vpn.conf","other.conf","live.conf","bad.conf","../escaped.conf","folder/sub.conf","empty.conf","ignored.txt","huge.conf"}){
    using(var w=new StreamWriter(zip.CreateEntry(item).Open())){
     if(item=="empty.conf")continue;
     w.Write(item=="huge.conf"?new string('x',262145):item=="bad.conf"?b.Replace("[Peer]","PostUp = bad\n[Peer]"):b);
    }
   }
  }
  var before=File.ReadAllBytes(zipPath);
  int protectedCount=0;
  Func<string,string> seal=text=>{protectedCount++;return "protected";};
  var loaded=ProfileImport.Load(linked.Profiles,new[]{"LIVE"},zipPath,seal);
  Check(loaded.Added==1&&loaded.Converted==1&&loaded.Existing==2&&loaded.InUse==1&&loaded.Invalid==5);
  Check(protectedCount==2&&loaded.Profiles.Count==4);
  Check(loaded.Profiles[1].Original=="protected"&&!loaded.Profiles[1].Linked);
  Check(loaded.Profiles[0].Original=="keep-this"&&loaded.Profiles[0].Apps.Count==1);
  Check(linked.Profiles[1].Linked&&linked.Profiles[1].Original==null);
  Check(before.SequenceEqual(File.ReadAllBytes(zipPath))&&Directory.GetFiles(dir.FullName).Length==1);
  Check(ProfileImport.Load(loaded.Profiles,new[]{"live"},zipPath,seal).Added==0);
  string f=Path.Combine(dir.FullName,"office.conf");File.WriteAllText(f,b);
  linked.Profiles[1].InstalledHash="linked";
  Check(ProfileImport.Load(linked.Profiles,new string[0],f,seal).InUse==1);
  Check(ProfileImport.Load(old,new string[0],f,seal).Added==1);
  Reject(()=>ProfileImport.Load(old,new string[0],f,text=>{throw new Exception("Protection unavailable");}));
  Check(old.Count==1);
  File.WriteAllText(zipPath,"invalid");
  Reject(()=>ProfileImport.Load(old,new string[0],zipPath,seal));
 }finally{dir.Delete(true);}
 Console.WriteLine((n-baseline)+" discovery/import checks PASS");
 Check(AdminResult.Launch("Enroll",1223).Message.Contains("UAC cancelled"));
 Check(!AdminResult.Launch("Enroll",5).Message.Contains("cancelled"));
 Check(AdminResult.Exit("Enroll",1).Message.Contains("PowerShell exit 1"));
 Check(AdminResult.Exit("Enroll",1160320005).Message.Contains("E16 L32 / code 5"));
 Check(AdminResult.Exit("Enroll",1560320005).Message.Contains("Rollback unconfirmed"));
 Check(AdminResult.Exit("Enroll",1100320001).Message.Contains("WireGuard install/start"));
 Check(!AdminResult.Exit("Enroll",1100320001).Message.Contains("cancelled"));
 Check(AdminResult.Exit("Recover",1180320000).Message.Contains("Recovery refused"));
 n+=AppEditTests.Run();Console.WriteLine(n+" total core checks PASS");return 0;
 }
}
