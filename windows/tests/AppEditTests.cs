using System;
using System.Collections.Generic;
using System.Linq;
using WGTray;

internal static class AppEditTests {
 const string One=@"C:\Program Files\Stremio\stremio.exe";
 const string Two=@"C:\Apps\sample.exe";
 const string Config="[Interface]\nPrivateKey = dummy\n[Peer]\nPublicKey = dummy\nAllowedIPs = 0.0.0.0/0, ::/0\n";
 const string Online="Connected to server using profile WGTray-home";
 const string Other="Connected to server using profile unrelated";
 const string Idle="Not connected";
 static int checks;
 static void Check(bool ok){if(!ok)throw new Exception("App edit check "+(checks+1)+" failed");checks++;}
 static string Fails(Action action){
  try{action();}catch(Exception e){return e.Message;}
  throw new Exception("App edit should have failed");
 }
 sealed class Fake {
  internal string State=Online,AfterStop=Idle,Fail="",Imported,Old,Next;
  internal int Polls,Stops,Calls,Saves,Delays;
  internal bool Lock,UsedLock;
  internal Profile P=new Profile{Name="home",Mode="apps-include",Apps=new List<string>{One},Login=true,Original="protected"};
  internal List<string> Trace=new List<string>();
  Core.WSState Read(){
   Polls++;
   return Core.ParseWS(State+(Lock?"\r\nNetwork is locked (Kill Switch)":""));
  }
  void Stop(){
   Stops++;Trace.Add("stop");State=AfterStop;
  }
  void Import(string name){
   Trace.Add(name);
   if(Fail=="both"||Fail=="import"&&name=="new")throw new Exception("import error");
   Imported=name;
  }
  void Connect(bool keep){
   Trace.Add("connect");UsedLock=keep;
   if(Imported=="new"){
    if(Fail=="ending"){State="Disconnected";throw new Exception("connect error");}
    if(Fail=="connect")throw new Exception("connect error");
    if(Fail=="switch"){State=Other;return;}
    if(Fail=="unconfirmed"){State=Idle;return;}
   }
   State=Online;
  }
  void Save(){
   Trace.Add("save");
   if(Fail=="disk")throw new Exception("save error");
   Saves++;
  }
  void Reconnect(string previous,string updated,Action commit){
   Calls++;Old=previous;Next=updated;
   new WireSockRestart("home",Read,Stop,Import,Connect,()=>{
    Delays++;
    if(State=="Disconnected")State=Idle;
   }).Run("old","new",commit);
  }
  internal void Edit(string mode="apps-include",bool active=true,params string[] files){
   AppEdit.Apply(P,mode,files.ToList(),active,()=>Config,Save,Reconnect);
  }
  internal void Add(){Edit("apps-include",true,One,Two);}
  internal string Steps {get{return String.Join(",",Trace);}}
 }
 internal static int Run(){
  var f=new Fake{AfterStop="Disconnected"};
  f.Add();
  Check(f.Steps=="stop,new,connect,save"&&f.Delays==1);
  Check(f.P.Apps.Count==2&&f.P.Login&&f.P.Original=="protected");
  Check(f.Next.Contains("#@ws:AllowedApps = "+One+", "+Two)&&!f.Old.Contains(Two));
  f.Edit("apps-include",true,Two,One.ToUpperInvariant());
  Check(f.Calls==1&&f.Saves==1);
  f.Edit("apps-include",true,Two);
  Check(f.Calls==2&&f.P.Apps.Single()==Two&&!f.Next.Contains(One));
  f.Edit("apps-bypass",true,Two);
  Check(f.Calls==3&&f.Next.Contains("#@ws:DisallowedApps = "+Two));
  f.Edit("apps-bypass",true,One,Two);
  f.Edit("apps-bypass",true,One);
  Check(f.Calls==5&&f.P.Apps.Single()==One&&f.P.Login);
  f=new Fake();
  Fails(()=>f.Edit("apps-include",true));
  Fails(()=>f.Edit("apps-include",true,@"C:\bad,app.exe"));
  Fails(()=>f.Edit("original",true,One));
  Check(f.Calls==0&&f.Saves==0&&f.P.Apps.Single()==One);
  f.Edit("apps-include",false,Two);
  Check(f.Calls==0&&f.Saves==1&&f.P.Login);
  f.P.Linked=true;
  Check(!AppEdit.Eligible(f.P,"apps-include"));
  f=new Fake{Lock=true};f.Add();
  Check(f.UsedLock&&f.P.Login);
  foreach(var initial in new[]{Other,"unrecognized",Idle,"Disconnected","Establishing connection using profile WGTray-home"}){
   f=new Fake{State=initial};Fails(f.Add);
   Check(f.Stops==0&&f.Saves==0);
  }
  foreach(var after in new[]{Other,"unrecognized",Online}){
   f=new Fake{AfterStop=after};Fails(f.Add);
   Check(f.Steps=="stop"&&f.Polls<=33&&f.Saves==0);
  }
  foreach(var failure in new[]{"connect","import","disk","unconfirmed","ending"}){
   f=new Fake{Fail=failure};
   Check(Fails(f.Add).Contains("Previous rules restored"));
   Check(f.Steps.EndsWith("old,connect")&&f.State==Online&&f.Imported=="old");
   Check(f.P.Apps.Single()==One&&f.P.Login&&f.Saves==0);
   Check(f.Stops==(failure=="disk"?2:1));
  }
  f=new Fake{Fail="switch"};
  Check(Fails(f.Add).Contains("Could not confirm recovery")&&f.Steps=="stop,new,connect"&&f.State==Other);
  f=new Fake{Fail="both"};
  Check(Fails(f.Add).Contains("Could not confirm recovery")&&f.Steps=="stop,new,old"&&f.State==Idle);
  Console.WriteLine(checks+" app edit / simulated WireSock checks PASS");
  return checks;
 }
}
