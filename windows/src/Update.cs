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
  string feedStatus="v0.4.5 installed";
  bool Daily {get{return Convert.ToString(Registry.GetValue(Key,"DailyUpdates",1))!="0";}}
  void FillRelease(){
   if(available==null||page!="update"||url.TextLength>0||digest.TextLength>0)return;
   url.Text=available.Url;digest.Text=available.Digest;
  }
  async void CheckFeed(bool manual){
   if(checkingFeed||quitting)return;
   try{
    long last;
    if(!manual&&(!Daily||(long.TryParse(Convert.ToString(Registry.GetValue(Key,"LastUpdateCheck","0")),out last)&&last<=Feed.Now&&Feed.Now-last<86400)))return;
    checkingFeed=true;feedStatus="Checking signature…";Invalidate();
    Registry.SetValue(Key,"LastUpdateCheck",Feed.Now,RegistryValueKind.QWord);
    var result=await Feed.Check();
    if(quitting||IsDisposed)return;
    available=Logic.IsNewer(result.Version+".0","0.4.5.0")?result:null;
    feedStatus=available==null?"v0.4.5 is current":"v"+available.Version+" available";
    FillRelease();
    if(!manual&&available!=null)tray.ShowBalloonTip(5000,"WG Tray update",feedStatus+" · Open Settings to review.",ToolTipIcon.Info);
   }catch{feedStatus="Check failed · try again";}
   finally{checkingFeed=false;if(!IsDisposed)Invalidate();}
  }
  void UpdatePage(){
   Header("Update WG Tray");
   ui.Text(feedStatus,18,69,212,28,14,ui.Fg);
   ui.Text("Check now",234,69,108,28,14,ui.Accent,true,true);
   ui.Target("check",234,67,108,30,()=>CheckFeed(true));
   ui.Text("Installer",18,101,194,24,13,ui.Muted);
   ui.Text("Browse…",249,98,93,26,14,ui.Accent,true,true);
   ui.Target("browse",248,96,94,30,()=>{var f=Choose("WG Tray installer|*.exe");if(f!=null)url.Text=f;});
   ui.Box(18,126,324,36,7,ui.Field,System.Drawing.Color.Transparent);
   ui.Target("url",18,126,324,36,()=>url.Focus());
   ui.Text("SHA-256 from the trusted release",18,172,321,26,13,ui.Muted);
   ui.Box(18,201,324,36,7,ui.Field,System.Drawing.Color.Transparent);
   ui.Target("hash",18,201,324,36,()=>digest.Focus());
   Entry("Daily check on open",248,()=>{Registry.SetValue(Key,"DailyUpdates",Daily?0:1);Invalidate();},Daily);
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
      if(v.ProductName!="WG Tray Setup"||!Logic.IsNewer(v.FileVersion,"0.4.5.0"))throw new Exception("This is not a newer WG Tray installer.");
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
