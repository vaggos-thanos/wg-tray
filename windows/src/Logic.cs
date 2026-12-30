using System;
using System.Linq;
using System.IO;
using System.Collections.Generic;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
namespace WGTray {
 public static class Logic {
  public static string Summary(Profile p){
   if(p.Linked)return "WireGuard · linked";
   int n=p.Apps.Count;string label=n+" app"+(n==1?"":"s");
   if(p.Mode=="apps-include")return label+" only";
   if(p.Mode=="apps-bypass")return label+" bypassed";
   if(p.Mode=="networks-include")return "Selected networks";
   if(p.Mode=="networks-bypass")return "Network exclusions";
   try{
    var defaults=Core.Routes(Core.Effective(p)).Where(x=>x.Bits==0).Select(x=>x.B.Length).Distinct().ToList();
    if(defaults.Count==2)return "All traffic";
    if(defaults.Count==1)return defaults[0]==4?"IPv4 default":"IPv6 default";
   }catch{return "Check profile";}
   return "Private networks";
  }
  public static string ActiveLabel(Profile p,string label){
   if(p.Mode=="apps-include")return label.Replace(" only"," via VPN");
   if(p.Mode=="apps-bypass")return label;
   return label=="All traffic"?"All traffic via VPN":p.Name+" active";
  }
  public static bool IsNewer(string s,string old){
   Version a,b;return Version.TryParse(s,out a)&&Version.TryParse(old,out b)&&a>b;
  }
  public static bool ValidDigest(string s){return s!=null&&Regex.IsMatch(s,@"\A[0-9a-fA-F]{64}\z");}
  public static bool Matches(Stream input,string expected){
   if(!ValidDigest(expected))return false;
   using(var hash=SHA256.Create())return BitConverter.ToString(hash.ComputeHash(input)).Replace("-","").Equals(expected,StringComparison.OrdinalIgnoreCase);
  }
 }
}
