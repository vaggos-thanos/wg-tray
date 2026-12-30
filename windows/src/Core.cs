using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.IO;
using System.Security.Cryptography;

namespace WGTray {
 public class Profile {
  public string Name {get;set;}
  public bool Linked {get;set;}
  public string Original {get;set;} // DPAPI ciphertext, never plaintext in profile metadata
  public string Mode {get;set;}
  public string Rules {get;set;}
  public List<string> Apps {get;set;}
  public string InstalledHash {get;set;}
  public bool Boot {get;set;}
  public bool Login {get;set;}
  public Profile(){Mode="original";Rules="";Apps=new List<string>();InstalledHash="";}
 }
 public sealed class Prefix {
  public byte[] B; public int Bits;
  public Prefix(byte[] b,int bits){B=(byte[])b.Clone();Bits=bits;for(int i=bits;i<B.Length*8;i++)B[i/8]&=(byte)~(128>>(i%8));}
  public static Prefix Parse(string value){
   string[] w=value.Split('/'); IPAddress a; int bits;
   if(w.Length>2||!IPAddress.TryParse(w[0],out a)||a.IsIPv4MappedToIPv6||w[0].Contains("%")||(!w[0].Contains(":")&&!Regex.IsMatch(w[0],@"^\d{1,3}(\.\d{1,3}){3}$")))throw new Exception("Invalid IP/CIDR: "+value);
   byte[] b=a.GetAddressBytes();bits=b.Length*8;
   if(w.Length==2&&(!int.TryParse(w[1],out bits)||bits<0||bits>b.Length*8))throw new Exception("Invalid prefix: "+value);
   return new Prefix(b,bits);
  }
  public bool Contains(Prefix other){if(B.Length!=other.B.Length||Bits>other.Bits)return false;for(int i=0;i<Bits;i++)if((B[i/8]&(128>>(i%8)))!=(other.B[i/8]&(128>>(i%8))))return false;return true;}
  public bool Overlaps(Prefix p){return Contains(p)||p.Contains(this);}
  public Prefix Child(bool right){byte[] b=(byte[])B.Clone();if(right)b[Bits/8]|=(byte)(128>>(Bits%8));return new Prefix(b,Bits+1);}
  public override string ToString(){return new IPAddress(B)+"/"+Bits;}
 }
 public static class Core {
  public static bool ValidName(string n){return n!=null&&Regex.IsMatch(n,@"\A[A-Za-z0-9_=+-][A-Za-z0-9_=+.-]{0,31}\z")&&!n.EndsWith(".")&&!n.Contains("..")&&!Regex.IsMatch(n,@"\A(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)",RegexOptions.IgnoreCase);}
  public static bool IsApps(string s){return s=="apps-include"||s=="apps-bypass";}
  public static List<Prefix> Parse(string s){return s.Split(new[]{',',' ','\r','\n','\t'},StringSplitOptions.RemoveEmptyEntries).Select(Prefix.Parse).ToList();}
  static void Add(List<Prefix> a,Prefix p){if(a.Count>=2048)throw new Exception("Too many generated prefixes");a.Add(p);}
  static void Subtract(Prefix a,Prefix b,List<Prefix> output){if(!a.Overlaps(b)){Add(output,a);return;}if(b.Contains(a))return;Subtract(a.Child(false),b,output);Subtract(a.Child(true),b,output);}
  public static List<Prefix> SubtractAll(List<Prefix> a,List<Prefix> b){foreach(var p in b){var next=new List<Prefix>();foreach(var x in a)Subtract(x,p,next);a=next;}return a;}
  static List<Prefix> Intersect(List<Prefix> a,List<Prefix> b){var result=new List<Prefix>();foreach(var x in a)foreach(var y in b){if(x.Contains(y))Add(result,y);else if(y.Contains(x))Add(result,x);}return result;}
  static string Bare(string l){return l.Split('#')[0].Trim();}
  static string Key(string l){int i=l.IndexOf('=');return i<0?"":l.Substring(0,i).Trim().ToLowerInvariant();}
  static string Value(string l){int i=l.IndexOf('=');return i<0?"":l.Substring(i+1).Trim();}
  public static List<Prefix> Routes(string s,string field="allowedips"){var a=new List<Prefix>();foreach(string raw in s.Split('\n')){var l=Bare(raw);if(Key(l)==field)foreach(var p in Parse(Value(l)))Add(a,p);}return a;}
  public static void Validate(string s){
   if(String.IsNullOrEmpty(s)||Encoding.UTF8.GetByteCount(s)>262144||s.Contains("\0"))throw new Exception("Invalid config size");
   string section="";int interfaces=0,peers=0;bool allowed=false;
   foreach(string raw in s.Split('\n')){
    if(raw.Trim().StartsWith("#@ws:",StringComparison.OrdinalIgnoreCase))throw new Exception("Import standard WireGuard config, without WireSock extensions");
    string l=Bare(raw);if(l=="")continue;
    if(l.StartsWith("[")){switch(l.ToLowerInvariant()){case "[interface]":if(++interfaces!=1||peers>0)throw new Exception("Invalid Interface");section="interface";break;case "[peer]":if(interfaces!=1)throw new Exception("Missing Interface");peers++;section="peer";allowed=false;break;default:throw new Exception("Unknown section");}continue;}
    string k=Key(l);if(Value(l)=="")throw new Exception("Empty or invalid config field");
    if(section=="interface"){if(!new[]{"privatekey","address","dns","mtu","listenport"}.Contains(k))throw new Exception("Unsupported Interface field: "+k);}
    else if(section=="peer"){if(!new[]{"publickey","presharedkey","endpoint","allowedips","persistentkeepalive"}.Contains(k))throw new Exception("Unsupported Peer field: "+k);if(k=="allowedips"){if(allowed)throw new Exception("Repeated AllowedIPs");allowed=true;}}
    else throw new Exception("Missing section");
   }
   if(interfaces!=1||peers==0||Routes(s).Count==0)throw new Exception("Missing Interface, Peer or AllowedIPs");
   Routes(s,"address");
  }
  public static string Transform(string s,string mode,string rules,List<string> apps){
   Validate(s);if(mode=="original")return s;
   var original=Routes(s);
   if(IsApps(mode)){
    if(apps==null||apps.Count<1||apps.Count>128)throw new Exception("Select 1–128 executable paths");
    if(s.Split('\n').Count(l=>Bare(l).Equals("[peer]",StringComparison.OrdinalIgnoreCase))!=1)throw new Exception("App routing requires one peer");
    foreach(string a in apps)if(!Regex.IsMatch(a,@"\A[A-Za-z]:\\[^,\r\n#;\x00]+\.exe\z",RegexOptions.IgnoreCase))throw new Exception("Use full executable paths (no commas or config separators)");
    if(mode=="apps-bypass"&&!original.Any(p=>p.Bits==0))throw new Exception("App bypass requires an original default route");
    return s.TrimEnd('\r','\n')+"\r\n#@ws:"+(mode=="apps-include"?"AllowedApps":"DisallowedApps")+" = "+String.Join(", ",apps)+"\r\n";
   }
   if(mode!="networks-include"&&mode!="networks-bypass")throw new Exception("Unknown routing mode");
   var selected=Parse(rules);if(selected.Count==0||selected.Count>128)throw new Exception("Add 1–128 IP/CIDR rules");
   if(mode=="networks-include"&&SubtractAll(selected,original).Count!=0)throw new Exception("Include networks must be within original AllowedIPs");
   int count=0;var lines=new List<string>();
   foreach(var raw in s.Split('\n')){string l=Bare(raw);if(Key(l)!="allowedips"){lines.Add(raw);continue;}
    var a=Parse(Value(l));var b=mode=="networks-include"?Intersect(a,selected):SubtractAll(a,selected);count+=b.Count;
    if(count>2048)throw new Exception("Too many generated routes");if(b.Count>0)lines.Add("AllowedIPs = "+String.Join(", ",b));
   }
   if(count==0)throw new Exception("Rules remove every route");
   string result=String.Join("\n",lines);if(Encoding.UTF8.GetByteCount(result)>262144)throw new Exception("Generated config too large");return result;
  }
  public static bool Conflict(string a,string b){foreach(string f in new[]{"allowedips","address"})if(Routes(a,f).Any(x=>Routes(b,f).Any(y=>x.Overlaps(y))))return true;return false;}
  public static string Hash(string s){using(var h=SHA256.Create())return Convert.ToBase64String(h.ComputeHash(Encoding.UTF8.GetBytes(s)));}
  public static string Protect(string s){return Convert.ToBase64String(ProtectedData.Protect(Encoding.UTF8.GetBytes(s),null,DataProtectionScope.CurrentUser));}
  public static string Unprotect(string s){return Encoding.UTF8.GetString(ProtectedData.Unprotect(Convert.FromBase64String(s),null,DataProtectionScope.CurrentUser));}
  public static string Effective(Profile p){if(p.Linked)throw new InvalidOperationException("Linked profile routes are managed by WireGuard.");return Transform(Unprotect(p.Original),p.Mode,p.Rules,p.Apps);}
  public class WSState { public bool Known,Transition,Locked;public string Name=""; }
  public static WSState ParseWS(string output){var s=new WSState();foreach(string raw in output.Split('\n')){string l=raw.Trim();if(l=="Not connected")s.Known=true;else if(l.StartsWith("Connected to server using profile ")){s.Known=true;s.Name=l.Substring("Connected to server using profile ".Length);}else if(l.StartsWith("Establishing connection using profile ")||l.StartsWith("Disconnecting from server using profile ")){s.Known=true;s.Transition=true;s.Name=l.Substring(l.IndexOf("profile ")+8);}else if(l=="Disconnected"){s.Known=true;s.Transition=true;}else if(l=="Network is locked (Kill Switch)")s.Locked=true;}return s;}
 }
}
