using System;
using System.IO;
using System.Diagnostics;
using Microsoft.Win32;
using System.Threading.Tasks;
using System.Windows.Forms;
namespace WGTray {
 public partial class Tray {
  Feed available;
  bool checkingFeed;
  string feedStatus="v0.5.3 installed";
  readonly Timer feedTimer=new Timer{Interval=15*60*1000};
  bool AutomaticChecks {get{return Convert.ToString(Registry.GetValue(Key,"DailyUpdates",1))!="0";}}
  async void CheckFeed(bool manual){
   if(checkingFeed||quitting||updating||(!manual&&!AutomaticChecks))return;
   var prior=available;
   try{
    if(AutomaticChecks){feedTimer.Stop();feedTimer.Start();}
    checkingFeed=true;feedStatus="Checking signature…";Invalidate();
    var result=await Feed.Check();
    if(quitting||IsDisposed)return;
    available=Logic.IsNewer(result.Version+".0","0.5.3.0")?result:null;
    feedStatus=available==null?"v0.5.3 is current":"v"+available.Version+" available";

    if(!manual&&available!=null&&(prior==null||prior.Version!=available.Version))
     tray.ShowBalloonTip(5000,"WG Tray update",feedStatus+" · Open WG Tray to update.",ToolTipIcon.Info);
   }catch{
    if(available!=null&&Feed.Now>=available.Expires)available=null;
    feedStatus="Check failed · try again";
   }finally{
    checkingFeed=false;
    if(!quitting&&!IsDisposed)Present();
   }
  }
  void ToggleChecks(){
   bool on=!AutomaticChecks;
   Registry.SetValue(Key,"DailyUpdates",on?1:0);
   if(on){feedTimer.Start();CheckFeed(false);}else feedTimer.Stop();
   Invalidate();
  }
  bool updating,waitingForSetup,justUpdated;
  int installStep;
  public void ShowUpdateResult(){
   justUpdated=true;screen=Screen.FromPoint(Cursor.Position).WorkingArea;
   Go("update");Show();Activate();
  }
  void UpdatePage(){
   Header("Updates");
   Art.Mark(ui.G,ui.Accent,308,18,34);
   string title=justUpdated?"Update installed":updating?"Installing update":checkingFeed?"Checking…":
    available!=null?"Update available":feedStatus.StartsWith("Check failed")?"Check failed":"WG Tray updates";
   ui.Status(69,title,"WG Tray   0.5.3"+(available==null?"":"   →   "+available.Version),"",ui.Accent,true);
   if(updating||justUpdated){
    string[] steps=justUpdated?new[]{"Package verified","Installed version confirmed","Tray restarted"}:
       new[]{"Download package","Verify signature and SHA-256","Install and restart WG Tray"};
    for(int i=0;i<3;i++){
     int y=164+i*48;
     if(justUpdated||i<installStep)ui.Glyph("check",21,y+12,ui.Accent);
     else ui.Text(i==installStep?"●":"○",20,y,22,44,16,i==installStep?ui.Accent:ui.Muted,true,true);
     ui.Text(steps[i],55,y,288,44,14,justUpdated||i<=installStep?ui.Fg:ui.Muted);ui.Rule(y+47);
    }
    if(justUpdated){Button("Done",349,()=>{justUpdated=false;Go("home");},true);return;}
    ui.Box(18,328,324,6,3,ui.Field,System.Drawing.Color.Transparent);
    ui.Box(18,328,22+installStep*110,6,3,ui.Accent,System.Drawing.Color.Transparent);
    ui.Text(progress,18,345,324,39,14,ui.Muted,false,true);
    return;
   }
   ui.Text("Platform",20,155,122,42,15,ui.Fg);
   ui.Text("Windows · x64",199,155,140,42,14,ui.Muted,false,true);ui.Rule(197);
   ui.Text("Channel",20,198,122,42,15,ui.Fg);
   ui.Text("Stable",199,198,140,42,14,ui.Muted,false,true);ui.Rule(240);
   Entry("Check every 15 minutes",241,ToggleChecks,AutomaticChecks);
   ui.Text(available==null?feedStatus:"Admin approval required. Profiles are kept.",18,298,327,38,13,ui.Muted);
   if(!checkingFeed){
    if(available==null)Button("Check for updates",342,()=>CheckFeed(true),true);
    else Button("Download & install",342,InstallRelease,true);
    ui.Target("manual",18,389,324,36,()=>Go("manual"));
    ui.Text("Advanced · manual installer",18,389,324,36,13,ui.Muted,false,true);
   }
  }
  void Step(int index,string caption){
   installStep=index;progress=caption;Present();
  }
  async void InstallRelease(){
   var expected=available;
   if(busy||checkingFeed||expected==null)return;
   updating=true;busy=true;error="";afterInspect=null;
   string file=null;
   try{
    Step(0,"Checking the signed release…");
    var fresh=await Feed.Check();
    if(!Feed.SameUpdate(expected,fresh,"0.5.3.0",Feed.Now))
     throw new Exception("Release changed. Check for updates again.");
    Step(0,"Downloading package…");
    var data=await Feed.Get(new Uri(fresh.Url),true,16777216);
    Step(1,"Checking the installer…");
    string dir=Path.Combine(b.Root,"Updates");Directory.CreateDirectory(dir);
    file=Path.Combine(dir,Guid.NewGuid().ToString("N")+".exe");
    using(var output=new FileStream(file,FileMode.CreateNew,FileAccess.Write,FileShare.None,8192,true))
     await output.WriteAsync(data,0,data.Length);
    using(var stream=File.OpenRead(file)){
     if(!await Task.Run(()=>Logic.Matches(stream,fresh.Digest)))throw new Exception("Installer checksum mismatch.");
     var v=FileVersionInfo.GetVersionInfo(file);
     if(v.ProductName!="WG Tray Setup"||v.FileVersion!=fresh.Version+".0"||Feed.Now>=fresh.Expires)
      throw new Exception("Installer identity, version or release validity check failed.");
     Step(2,"Verifying setup · approve UAC when asked");
     waitingForSetup=true;
     using(var proc=Process.Start(new ProcessStartInfo(file,"/TrayUpdate"){UseShellExecute=true,WorkingDirectory=dir})){
      if(proc==null)throw new Exception("Could not start the verified installer.");
      // Normal success replaces this process via the existing setup exit handshake.
      int code=await Task.Run(()=>{proc.WaitForExit();return proc.ExitCode;});
      if(!quitting)throw new Exception(code==2?"Update cancelled.":"Update not confirmed. Check SetupLogs.");
     }
    }
   }catch(Exception ex){
    if(!quitting){available=null;feedStatus="Check failed · try again";Warn(ex.Message);}
   }finally{
    if(file!=null)try{File.Delete(file);}catch(IOException){}catch(UnauthorizedAccessException){}
    waitingForSetup=false;updating=false;busy=false;progress="";
    if(!quitting){Present();if(pending){pending=false;Schedule();}}
   }
  }
  void ManualPage(){
   Header("Manual installer");
   ui.Text("Only use an installer and hash you trust.",18,65,324,30,14,ui.Muted);
   ui.Text("Installer",18,101,194,24,13,ui.Muted);
   ui.Text("Browse…",249,98,93,26,14,ui.Accent,true,true);
   ui.Target("browse",248,96,94,30,()=>{var f=Choose("WG Tray installer|*.exe");if(f!=null)url.Text=f;});
   ui.Box(18,126,324,36,7,ui.Field,System.Drawing.Color.Transparent);
   ui.Target("url",18,126,324,36,()=>url.Focus());
   ui.Text("SHA-256 from the trusted release",18,172,321,26,13,ui.Muted);
   ui.Box(18,201,324,36,7,ui.Field,System.Drawing.Color.Transparent);
   ui.Target("hash",18,201,324,36,()=>digest.Focus());
   Entry("Check every 15 minutes",248,ToggleChecks,AutomaticChecks);
   ui.Text("Saved profiles and tunnel services are kept.",18,307,330,26,13,ui.Muted);
   Button("Verify and open installer",353,UpdateRelease,true);
  }
  async void UpdateRelease(){
   string input=url.Text.Trim(),sha=digest.Text.Trim();
   if(!Logic.ValidDigest(sha)){Warn("Paste the 64-character SHA-256 provided with a trusted WG Tray release.");return;}
   if(busy)return;
   busy=true;progress="Checking update…";error="";Present();
   try{
    string dir=Path.Combine(b.Root,"Updates");Directory.CreateDirectory(dir);
    string file=Path.Combine(dir,Guid.NewGuid().ToString("N")+".exe");
    bool started=false;
    try{
     await Task.Run(async()=>{
      using(var target=new FileStream(file,FileMode.CreateNew,FileAccess.Write,FileShare.None)){
       Uri uri;
       if(Uri.TryCreate(input,UriKind.Absolute,out uri)&&uri.Scheme=="https"&&uri.UserInfo==""){
        bool fromFeed=available!=null&&input==available.Url;
        if(fromFeed&&(sha!=available.Digest||Feed.Now>=available.Expires))throw new Exception("Check the signed release again.");
        var bytes=await Feed.Get(uri,fromFeed,33554432);target.Write(bytes,0,bytes.Length);
       }else{
        if(input.Length<4||input[1]!=':'||input[2]!='\\'||!input.EndsWith(".exe",StringComparison.OrdinalIgnoreCase))throw new Exception("Choose a local setup or a direct HTTPS release URL.");
        using(var src=File.OpenRead(input)){if(src.Length>33554432)throw new Exception("Installer too large.");src.CopyTo(target);}
       }
      }
     });
     using(var stream=File.OpenRead(file)){
      if(!Logic.Matches(stream,sha))throw new Exception("Installer checksum mismatch. Update cancelled.");
      var v=FileVersionInfo.GetVersionInfo(file);
      if(v.ProductName!="WG Tray Setup"||!Logic.IsNewer(v.FileVersion,"0.5.3.0"))throw new Exception("This is not a newer WG Tray installer.");
      var proc=Process.Start(new ProcessStartInfo(file){UseShellExecute=true,WorkingDirectory=dir});
      if(proc==null)throw new Exception("Could not start setup.");
      proc.Dispose();started=true;
     }
    }finally{if(!started&&File.Exists(file))File.Delete(file);}
    Hide();
   }catch(Exception ex){Warn(ex.Message);}finally{progress="";busy=false;Present();}
  }
 }
}
