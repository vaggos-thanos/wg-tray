using System;
using System.Collections.Generic;
using System.Linq;

namespace WGTray {
 internal static class AppEdit {
  public static bool Eligible(Profile p,string mode){
   return !p.Linked && Core.IsApps(p.Mode) && Core.IsApps(mode);
  }
  public static bool Changed(Profile p,string mode,IEnumerable<string> paths){
   return p.Mode!=mode || !new HashSet<string>(p.Apps,StringComparer.OrdinalIgnoreCase).SetEquals(paths);
  }
  public static void Apply(Profile p,string mode,List<string> apps,bool live,Func<string> original,
                           Action save,Action<string,string,Action> reconnect){
   if(!Eligible(p,mode))throw new InvalidOperationException("This change needs an app tunnel.");
   if(!Changed(p,mode,apps))return;
   var next=apps.Distinct(StringComparer.OrdinalIgnoreCase).ToList();
   if(next.Count==0)throw new Exception("Keep at least one app. An empty list could route all traffic through the VPN.");
   string source=original();
   string config=Core.Transform(source,mode,p.Rules,next);
   var prevApps=p.Apps;
   string prevMode=p.Mode;
   Action commit=()=>{
    p.Mode=mode;p.Apps=next;
    try{save();}catch{p.Mode=prevMode;p.Apps=prevApps;throw;}
   };
   if(live)reconnect(Core.Transform(source,prevMode,p.Rules,prevApps),config,commit);
   else commit();
  }
 }

 // WireSock disconnect is global. Check identity before every disconnect,
 // including rollback. Only a stable, known idle state permits replacement.
 internal sealed class WireSockRestart {
  readonly string profile;
  readonly Func<Core.WSState> status;
  readonly Action disconnect,delay;
  readonly Action<string> import;
  readonly Action<bool> connect;
  bool keepLock;
  public WireSockRestart(string name,Func<Core.WSState> status,Action disconnect,Action<string> import,
                         Action<bool> connect,Action delay){
   profile="WGTray-"+name;this.status=status;this.disconnect=disconnect;
   this.import=import;this.connect=connect;this.delay=delay;
  }
  Core.WSState Read(){
   var state=status();
   if(!state.Known || (state.Name!="" && state.Name!=profile))
    throw new Exception("WireSock status changed or another profile is active. Check WireSock.");
   keepLock|=state.Locked;
   return state;
  }
  void Check(bool online){
   var s=Read();
   if(s.Transition||s.Name!=(online?profile:""))throw new Exception("WireSock state changed. Check the tunnel before retrying.");
  }
  void Wait(bool online){
   for(int i=0;i<32;i++){
    var s=Read();
    if(!s.Transition && s.Name==(online?profile:""))return;
    if(i<31)delay();
   }
   throw new Exception("Could not confirm WireSock "+(online?"connection.":"disconnect."));
  }
  void Stop(){
   Check(true);
   disconnect();
   Wait(false);
  }
  void Replace(string file){
   Check(false);
   import(file);
   Check(false);
   connect(keepLock);
   Wait(true);
  }
  public void Run(string previous,string updated,Action commit){
   // No attempt to disconnect again if the initial stop was not confirmed.
   Stop();
   bool connected=false;
   try{
    Replace(updated);
    connected=true;
    commit();
   }catch(Exception first){
    try{
     if(connected)Stop();
     else if(Read().Transition)Wait(false);
     Replace(previous);
    }catch{
     throw new Exception("App changes not saved. Could not confirm recovery. Check WireSock before using the network. "+first.Message,first);
    }
    throw new Exception("App changes not saved. Previous rules restored and reconnected. "+first.Message,first);
   }
  }
 }
}
