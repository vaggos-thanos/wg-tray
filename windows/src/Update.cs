using System;
using System.IO;
using System.Diagnostics;
using System.Net.Http;
using System.Threading.Tasks;
using System.Windows.Forms;
namespace WGTray {
 public partial class Tray {
  void UpdatePage(){
   Header("Update WG Tray");
   ui.Text("Select a newer setup or enter its HTTPS URL.",18,69,330,28,14,ui.Fg);
   ui.Text("Installer",18,101,194,24,13,ui.Muted);
   ui.Text("Browse…",249,98,93,26,14,ui.Accent,true,true);
   ui.Target("browse",248,96,94,30,()=>{var f=Choose("WG Tray installer|*.exe");if(f!=null)url.Text=f;});
   ui.Box(18,126,324,36,7,ui.Field,System.Drawing.Color.Transparent);
   ui.Target("url",18,126,324,36,()=>url.Focus());
   ui.Text("SHA-256 from the trusted release",18,172,321,26,13,ui.Muted);
   ui.Box(18,201,324,36,7,ui.Field,System.Drawing.Color.Transparent);
   ui.Target("hash",18,201,324,36,()=>digest.Focus());
   ui.Text("Installed version   0.4.4",18,248,324,28,14,ui.Fg,true);
   ui.Text("Saved profiles and tunnel services are kept.",18,276,330,26,13,ui.Muted);
   Button("Verify and open installer",318,UpdateRelease,true);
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
        using(var client=new HttpClient(new HttpClientHandler{AllowAutoRedirect=false}){MaxResponseContentBufferSize=33554432,Timeout=TimeSpan.FromSeconds(90)}){
         var bytes=await client.GetByteArrayAsync(uri);target.Write(bytes,0,bytes.Length);
        }
       }else{
        if(input.Length<4||input[1]!=':'||input[2]!='\\'||!input.EndsWith(".exe",StringComparison.OrdinalIgnoreCase))throw new Exception("Choose a local setup or a direct HTTPS release URL.");
        using(var src=File.OpenRead(input)){if(src.Length>33554432)throw new Exception("Installer too large.");src.CopyTo(target);}
       }
      }
     });
     using(var stream=File.OpenRead(file)){
      if(!Logic.Matches(stream,sha))throw new Exception("Installer checksum mismatch. Update cancelled.");
      var v=FileVersionInfo.GetVersionInfo(file);
      if(v.ProductName!="WG Tray Setup"||!Logic.IsNewer(v.FileVersion,"0.4.4.0"))throw new Exception("This is not a newer WG Tray installer.");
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
