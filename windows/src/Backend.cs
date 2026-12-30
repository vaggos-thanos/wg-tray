using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Diagnostics;
using System.ServiceProcess;
using System.Security.Principal;
using System.Threading;
using System.Threading.Tasks;
using System.Text;
using System.Web.Script.Serialization;
using Microsoft.Win32;

namespace WGTray {
 public sealed partial class Backend {
  public readonly string Root=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"WGTray");
  public readonly string WireGuard=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"WireGuard","wireguard.exe");
  public readonly string WS=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"WireSock Secure Connect","command-line","wiresock-connect-cli.exe");
  public List<Profile> Profiles=new List<Profile>();
  public HashSet<string> NativeActive=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
  public HashSet<string> NativeExisting=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
  public Core.WSState WSState=new Core.WSState();
  static JavaScriptSerializer Serializer(){return new JavaScriptSerializer{MaxJsonLength=33554432};}
  public Backend(){Directory.CreateDirectory(Root);var f=Path.Combine(Root,"profiles.json");if(File.Exists(f)){Profiles=Serializer().Deserialize<List<Profile>>(File.ReadAllText(f));if(Profiles==null||Profiles.Any(p=>p==null||!Core.ValidName(p.Name)||p.Apps==null||(p.Linked&&(p.Mode!="original"||!String.IsNullOrEmpty(p.Original))))||Profiles.Select(p=>p.Name).Distinct(StringComparer.OrdinalIgnoreCase).Count()!=Profiles.Count)throw new Exception("Invalid profile store");}}
  public void Save(){SaveList(Profiles);}
  void SaveList(List<Profile> list){
   string f=Path.Combine(Root,"profiles.json"),tmp=f+"."+Guid.NewGuid().ToString("N")+".new";
   try{
    File.WriteAllText(tmp,Serializer().Serialize(list));
    if(File.Exists(f))File.Replace(tmp,f,null);else File.Move(tmp,f);
   }finally{if(File.Exists(tmp))File.Delete(tmp);}
  }
  public static string Quote(string s){if(s.Contains("\"")||s.EndsWith("\\"))throw new Exception("Invalid command argument");return "\""+s+"\"";} // file paths never end in a slash; arguments validated separately
  public static Tuple<int,string> Run(string file,params string[] args){
   if(!File.Exists(file))throw new Exception("Required dependency is not installed: "+Path.GetFileName(file));
   var si=new ProcessStartInfo(file,String.Join(" ",args.Select(Quote))){UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true,RedirectStandardError=true};
   using(var p=Process.Start(si)){var output=p.StandardOutput.ReadToEndAsync();var err=p.StandardError.ReadToEndAsync();if(!p.WaitForExit(45000)){try{p.Kill();}catch{}throw new Exception("Operation timed out; inspect actual tunnel state.");}Task.WaitAll(output,err);return Tuple.Create(p.ExitCode,output.Result);}
  }
  static string PowerShell=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),"WindowsPowerShell","v1.0","powershell.exe");
  public static string Sc=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),"sc.exe");
  public HashSet<string> Changing=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
  public void Refresh(){
   var changing=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
   var active=new HashSet<string>(StringComparer.OrdinalIgnoreCase);var existing=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
   foreach(var s in ServiceController.GetServices()){using(s){if(!s.ServiceName.StartsWith("WireGuardTunnel$",StringComparison.OrdinalIgnoreCase))continue;string n=s.ServiceName.Substring("WireGuardTunnel$".Length);existing.Add(n);if(s.Status==ServiceControllerStatus.Running)active.Add(n);else if(s.Status!=ServiceControllerStatus.Stopped)changing.Add(n);}}
   Changing=changing;NativeActive=active;NativeExisting=existing;
   foreach(var link in Profiles.Where(x=>x.Linked&&!NativeExisting.Contains(x.Name)))link.Boot=false;
   foreach(var p in Profiles.Where(p=>!Core.IsApps(p.Mode)&&NativeExisting.Contains(p.Name)))try{using(var key=Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Services\WireGuardTunnel$"+p.Name)){if(key!=null)p.Boot=Convert.ToInt32(key.GetValue("Start"))==2;}}catch{}
   if(!File.Exists(WS)){WSState=new Core.WSState{Known=!Profiles.Any(x=>Core.IsApps(x.Mode))};return;}
   var r=Run(WS,"status");WSState=r.Item1==0?Core.ParseWS(r.Item2):new Core.WSState();
  }
  public bool Active(Profile p){return Core.IsApps(p.Mode)?WSState.Known&&!WSState.Transition&&WSState.Name=="WGTray-"+p.Name:NativeActive.Contains(p.Name);}
  public string State(Profile p){if(Core.IsApps(p.Mode)&&!WSState.Known)return "Unknown (WireSock CLI status)";if(Core.IsApps(p.Mode)&&WSState.Transition)return "WireSock transition";return Active(p)?"ON":"OFF";}
  public string Conflict(Profile p,bool startup){
   var names=new List<string>();
   foreach(var q in Profiles){if(q==p)continue;if(startup?!(q.Boot||q.Login):!Active(q))continue;if(ProfileImport.OpaqueConflict(p,q)||Core.Conflict(Core.Effective(p),Core.Effective(q)))names.Add(q.Name);}
   if(!startup){foreach(string n in NativeActive)if(!Profiles.Any(p2=>p2.Name.Equals(n,StringComparison.OrdinalIgnoreCase)))names.Add(n+" (external)");if(!String.IsNullOrEmpty(WSState.Name)&&WSState.Name!="WGTray-"+p.Name&&!Profiles.Any(q=>Core.IsApps(q.Mode)&&"WGTray-"+q.Name==WSState.Name))names.Add(WSState.Name+" (external)");}
   return String.Join(", ",names.Distinct());
  }
  string TempConfig(string name,string content){string dir=Path.Combine(Root,"staging",Guid.NewGuid().ToString("N"));Directory.CreateDirectory(dir);string f=Path.Combine(dir,name+".conf");try{File.WriteAllText(f,content,new UTF8Encoding(false));return f;}catch{EraseTemp(f);throw;}}
  static void EraseTemp(string f){try{File.Delete(f);Directory.Delete(Path.GetDirectoryName(f));}catch{}}
  void Elevated(string action,string name,string path=""){
   // Fixed script in admin-protected Program Files; never execute a user-supplied script.
   string script=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"Manage.ps1");
   string sid=WindowsIdentity.GetCurrent().User.Value;
   var args=new List<string>{"-NoProfile","-NonInteractive","-ExecutionPolicy","RemoteSigned","-File",script,"-Action",action,"-Name",name,"-UserSid",sid};if(!String.IsNullOrEmpty(path)){args.Add("-Source");args.Add(path);}
   var si=new ProcessStartInfo(PowerShell,String.Join(" ",args.Select(Quote))){UseShellExecute=true,Verb="runas",WindowStyle=ProcessWindowStyle.Hidden};
   Process child;
   try{child=Process.Start(si);}catch(System.ComponentModel.Win32Exception ex){throw AdminResult.Launch(action,ex.NativeErrorCode);}
   using(child){
    if(child==null||!child.WaitForExit(90000))throw AdminResult.Timeout(action);
    if(child.ExitCode!=0)throw AdminResult.Exit(action,child.ExitCode);
   }
  }
  void Enroll(Profile p,string action,string config){
   string f=TempConfig(p.Name,config);
   try{Elevated(action,p.Name,f);p.InstalledHash=Core.Hash(config);Save();}
   finally{EraseTemp(f);}
  }
  public void Toggle(Profile p,bool on){
   Refresh();if(Changing.Count>0)throw new Exception("Native tunnel is changing. Try again shortly.");if(!WSState.Known||WSState.Transition)throw new Exception("WireSock status unknown or transitioning; open vendor app and resolve before changing tunnels.");
   if(p.Linked){
    if(Active(p)==on)return;
    if(on&&(WSState.Locked||WSState.Name!=""||NativeActive.Count!=0))throw new Exception("Disconnect other tunnels before starting a linked profile.");
    if(NativeExisting.Contains(p.Name)){
     if(p.InstalledHash!="linked")throw new Exception("Managed by the official WireGuard app. Deactivate that tunnel there before using it here.");
     if(Run(Sc,on?"start":"stop","WireGuardTunnel$"+p.Name).Item1!=0)throw new Exception("WireGuard service changed or access denied. Check the official app.");
    }else if(on){
     Elevated("Link",p.Name);
     p.InstalledHash="linked";Save();
    }
    using(var service=new ServiceController("WireGuardTunnel$"+p.Name))
     service.WaitForStatus(on?ServiceControllerStatus.Running:ServiceControllerStatus.Stopped,TimeSpan.FromSeconds(20));
    return;
   }
   if(on){
    if(WSState.Locked)throw new Exception("WireSock network lock is active. Unlock deliberately in its app before connecting.");
    if(Active(p))return;
    if(Core.IsApps(p.Mode)){
     if(NativeActive.Count>0||WSState.Name!="")throw new Exception("Conflict: WireSock permits one app tunnel; disconnect other WireGuard/WireSock tunnels first.");
     if(NativeExisting.Contains(p.Name))throw new Exception("Remove the old native service before switching backend.");
     VerifyWireSock();
     string f=TempConfig("WGTray-"+p.Name,Core.Effective(p));
     try{ImportWireSock(f);}finally{EraseTemp(f);}
     ConnectWireSock("WGTray-"+p.Name,false);
    }else{
     if(WSState.Name!="")throw new Exception("Conflict: disconnect the active WireSock app tunnel first.");
     var config=Core.Effective(p);string hash=Core.Hash(config);
     if(!NativeExisting.Contains(p.Name)||p.InstalledHash!=hash){
      bool interrupted=NativeExisting.Contains(p.Name)&&String.IsNullOrEmpty(p.InstalledHash);
      Enroll(p,interrupted?"Recover":"Enroll",config);
     }else{
      var r=Run(Sc,"start","WireGuardTunnel$"+p.Name);if(r.Item1!=0)throw AdminResult.Exit("Connect",1130000000+Math.Min(9999,Math.Max(0,r.Item1)));
     }
     using(var s=new ServiceController("WireGuardTunnel$"+p.Name)){s.WaitForStatus(ServiceControllerStatus.Running,TimeSpan.FromSeconds(20));}
    }
   }else{
    if(Core.IsApps(p.Mode)){
     if(WSState.Name!="WGTray-"+p.Name)throw new Exception("Selected profile is not the active WireSock connection.");
     Run(WS,"disconnect"); // vendor returns 2 even on success; verify state below
     for(int i=0;i<15;i++){Thread.Sleep(400);Refresh();if(WSState.Known&&!WSState.Transition&&WSState.Name=="")return;}
     throw new Exception("Unable to confirm WireSock disconnect.");
    }else{
     if(!NativeActive.Contains(p.Name))return;
     if(String.IsNullOrEmpty(p.InstalledHash))Enroll(p,"RecoverStop",Core.Effective(p));
     else{var stopped=Run(Sc,"stop","WireGuardTunnel$"+p.Name);if(stopped.Item1!=0)throw AdminResult.Exit("Disconnect",1200000000+Math.Min(9999,Math.Max(0,stopped.Item1)));}
     using(var s=new ServiceController("WireGuardTunnel$"+p.Name)){s.WaitForStatus(ServiceControllerStatus.Stopped,TimeSpan.FromSeconds(20));}
    }
   }
   Refresh();if(Active(p)!=on)throw new Exception("Tunnel state not confirmed");
  }
  public void Startup(Profile p,bool on){
   if(Core.IsApps(p.Mode)){
    if(on&&Profiles.Any(q=>q!=p&&q.Login))throw new Exception("Only one WireSock app tunnel can start at login.");
    p.Login=on;Save();return;
   }
   if(!NativeExisting.Contains(p.Name)||p.InstalledHash=="")throw new Exception("Connect once to enroll its official WireGuard service, then set startup.");
   Elevated(on?"Enable":"Disable",p.Name);p.Boot=on;Save();
  }
  void VerifyWireSock(){
   if(!File.Exists(WS))throw new Exception("Install WireSock Secure Connect with its signed driver.");
   if(Run(PowerShell,"-NoProfile","-NonInteractive","-ExecutionPolicy","RemoteSigned","-File",Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"Verify-Dependencies.ps1")).Item1!=0)
    throw new Exception("Dependency signature verification failed.");
  }
  void ImportWireSock(string file){
   int code=Run(WS,"import",file,"-on-conflict","replace").Item1;
   if(code!=0)throw new Exception("WireSock import failed ("+code+"). Check the profile and CLI version (3.9.6+).");
  }
  void ConnectWireSock(string name,bool keepLock){
   var args=new List<string>{"connect",name,"-log-level","warning","-exit"};
   // Otherwise use the vendor's current policy. Never turn off or reset a lock.
   if(keepLock)args.AddRange(new[]{"-network-lock","on"});
   int code=Run(WS,args.ToArray()).Item1;
   if(code!=0)throw new Exception("WireSock connection failed ("+code+"). Check WireSock status.");
  }
  void RestartApps(Profile p,string previous,string next,Action commit){
   VerifyWireSock();
   string name="WGTray-"+p.Name;
   string oldFile=TempConfig(name,previous);
   try{
    string newFile=TempConfig(name,next);
    try{
     var restart=new WireSockRestart(p.Name,()=>{
      Refresh();
      if(NativeActive.Count!=0 || Changing.Count!=0 || NativeExisting.Contains(p.Name))
       throw new Exception("A native tunnel conflicts with this edit.");
      return WSState;
     },()=>{Run(WS,"disconnect");},ImportWireSock,keep=>ConnectWireSock(name,keep),()=>Thread.Sleep(250));
     restart.Run(oldFile,newFile,commit);
    }finally{EraseTemp(newFile);}
   }finally{EraseTemp(oldFile);}
  }
  public void SaveRouting(Profile p,string mode,string rules,List<string> apps,bool expectActive){
   if(p.Linked)throw new Exception("Import a WireGuard export to edit routing.");
   Refresh();
   if(!WSState.Known||WSState.Transition)throw new Exception("Cannot safely verify WireSock state.");
   if(Active(p)!=expectActive)throw new Exception("Connection changed. Review the current state and try again.");
   if(AppEdit.Eligible(p,mode)){
    if(NativeExisting.Contains(p.Name))throw new Exception("A native service has the same name. Check WireGuard.");
    AppEdit.Apply(p,mode,apps,expectActive,()=>Core.Unprotect(p.Original),Save,
      (previous,next,commit)=>RestartApps(p,previous,next,commit));
    return;
   }
   if(Active(p)||p.Boot||p.Login)throw new Exception("Disconnect and disable startup before changing routing type.");
   Core.Transform(Core.Unprotect(p.Original),mode,rules,apps);
   if(NativeExisting.Contains(p.Name)&&NativeActive.Contains(p.Name))throw new Exception("Disconnect native service before changing routing");
   if(NativeExisting.Contains(p.Name)&&String.IsNullOrEmpty(p.InstalledHash))throw new Exception("External native service not owned by WG Tray.");
   if(NativeExisting.Contains(p.Name)&&Core.IsApps(mode)){Elevated("Remove",p.Name);p.InstalledHash="";}
   if(NativeExisting.Contains(p.Name)&&!Core.IsApps(mode)){string text=Core.Transform(Core.Unprotect(p.Original),mode,rules,apps);string f=TempConfig(p.Name,text);try{Elevated("Update",p.Name,f);p.InstalledHash=Core.Hash(text);}finally{EraseTemp(f);}}
   p.Mode=mode;p.Rules=rules;p.Apps=apps;Save();Refresh();
  }
  public void Remove(Profile p){
   if(p.Linked){
    Refresh();
    if(p.InstalledHash=="linked"){
     if(Active(p)||p.Boot||Changing.Contains(p.Name))throw new Exception("Disable startup and disconnect before unlinking.");
     Elevated("Unlink",p.Name);
    }
    var kept=Profiles.Where(x=>x!=p).ToList();SaveList(kept);Profiles=kept;return;
   }
   Refresh();if(Active(p)||p.Boot||p.Login||!WSState.Known||WSState.Transition)throw new Exception("Disconnect, resolve status and disable startup first.");
   if(NativeExisting.Contains(p.Name)){if(p.InstalledHash=="")throw new Exception("External native service not owned by WG Tray.");Elevated("Remove",p.Name);}
   if(Core.IsApps(p.Mode)&&File.Exists(WS))Run(WS,"delete","WGTray-"+p.Name);
   Profiles.Remove(p);Save();Refresh();
  }
  public string NativeStats(Profile p){
   if(Core.IsApps(p.Mode))return "WireSock driver · see vendor diagnostics for handshake / byte counters";
   if(!Active(p))return "Disconnected";
   string wg=Path.Combine(Path.GetDirectoryName(WireGuard),"wg.exe");
   var r=Run(wg,"show",p.Name,"transfer");if(r.Item1!=0)return "Counters unavailable to current user";
   ulong rx=0,tx=0;foreach(string line in r.Item2.Split('\n')){var w=line.Split(new[]{' ','\t','\r'},StringSplitOptions.RemoveEmptyEntries);ulong a,b;if(w.Length==3&&ulong.TryParse(w[1],out a)&&ulong.TryParse(w[2],out b)){rx+=a;tx+=b;}}
   return "↓ "+(rx/1048576.0).ToString("F1")+" MiB  ↑ "+(tx/1048576.0).ToString("F1")+" MiB";
  }
 }
}
