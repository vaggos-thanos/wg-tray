using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net.NetworkInformation;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace WGTray {
 internal sealed class TrafficSample {
  internal long Rx,Tx,Tick;
  internal string Id;
  internal static TrafficSample Read(string[] names){
   try{
    var adapters=NetworkInterface.GetAllNetworkInterfaces();
    var sample=new TrafficSample();
    foreach(string name in names){
     var adapter=adapters.SingleOrDefault(x=>x.OperationalStatus==OperationalStatus.Up &&
        x.Name.Equals(name,StringComparison.OrdinalIgnoreCase) &&
        x.Description.IndexOf("WireGuard",StringComparison.OrdinalIgnoreCase)>=0);
     if(adapter==null)return null;
     var stats=adapter.GetIPStatistics();
     sample.Id+="|"+adapter.Id;
     sample.Rx+=stats.BytesReceived;sample.Tx+=stats.BytesSent;
    }
    sample.Tick=Stopwatch.GetTimestamp();
    return sample;
   }catch{return null;}
  }
  internal bool Delta(TrafficSample before,out double rx,out double tx){
   rx=tx=0;
   if(before==null||before.Id!=Id||Tick<=before.Tick||Rx<before.Rx||Tx<before.Tx)return false;
   double seconds=(Tick-before.Tick)/(double)Stopwatch.Frequency;
   if(seconds>12)return false;
   rx=(Rx-before.Rx)/seconds;tx=(Tx-before.Tx)/seconds;
   return true;
  }
  internal static long Latest(string output){
   long last=-1;
   foreach(string line in output.Split('\n')){
    var fields=line.Trim().Split(new[]{' ','\t'},StringSplitOptions.RemoveEmptyEntries);
    long at;
    if(fields.Length==2&&long.TryParse(fields[1],out at)&&at>=0)last=Math.Max(last,at);
   }
   return last;
  }
  internal static long Handshake(string exe,string name){
   try{
    var result=Backend.Run(Path.Combine(Path.GetDirectoryName(exe),"wg.exe"),"show",name,"latest-handshakes");
    if(result.Item1==0)return Latest(result.Item2);
   }catch{}
   return -1;
  }
 }
 public partial class Tray {
  readonly Timer meter=new Timer{Interval=2000};
  readonly List<float> history=new List<float>();
  TrafficSample previousSample;
  bool sampling,maskIp;
  string meterKey=null,rates="";
  int epoch;
  long latest=-1;
  DateTime nextHandshake;
  void SetMeter(){
   if(quitting)return;
   bool details=page=="details"&&current!=null;
   var profiles=Visible&&initialized&&(page=="home"||details)&&progress==""?
    (details?new[]{current}:rows.ToArray()).Where(p=>b.Active(p)).ToArray():new Profile[0];
   bool app=profiles.Any(p=>Core.IsApps(p.Mode));
   var names=profiles.Select(p=>p.Name).OrderBy(n=>n).ToArray();
   string key=names.Length==0?"":app?"WireSock":page+"/"+String.Join("|",names);
   if(meterKey==key)return;
   meter.Stop();epoch++;meterKey=key;previousSample=null;history.Clear();
   latest=-1;nextHandshake=DateTime.MinValue;
   rates=key==""?(!initialized?"Checking…":b.NativeActive.Count!=0&&page=="home"?"External counters unavailable":"No active tunnel"):app?"WireSock · counters unavailable":"Reading counters…";
   if(app||key=="")return;
   meter.Tag=names;meter.Start();Sample();
  }
  static string Rate(double n){
   return n<1024?n.ToString("0")+" B/s":n<1048576?(n/1024).ToString("0.#")+" KiB/s":(n/1048576).ToString("0.#")+" MiB/s";
  }
  async void Sample(){
   if(!meter.Enabled||sampling||quitting)return;
   int generation=epoch;var names=(string[])meter.Tag;
   bool handshake=page=="details"&&DateTime.UtcNow>=nextHandshake;
   sampling=true;
   try{
    var sample=await Task.Run(()=>TrafficSample.Read(names));
    if(generation!=epoch||quitting)return;
    double down,up;
    if(sample!=null&&sample.Delta(previousSample,out down,out up)){
     rates="↓ "+Rate(down)+"     ↑ "+Rate(up);
     history.Add((float)(down+up));if(history.Count>40)history.RemoveAt(0);
    }else{
     history.Clear();rates=sample==null?"Counters unavailable":"Reading counters…";
    }
    previousSample=sample;Invalidate();
    if(handshake){
     long at=await Task.Run(()=>TrafficSample.Handshake(b.WireGuard,names[0]));
     if(generation!=epoch||quitting)return;
     latest=at;nextHandshake=at<0?DateTime.MaxValue:DateTime.UtcNow.AddSeconds(15);Invalidate();
    }
   }finally{sampling=false;}
  }
  void DrawTraffic(){
   ui.Box(14,158,332,105,10,ui.Field,Color.Transparent);
   ui.Text(rates,25,159,309,29,14,ui.Fg,true);
   if(history.Count>1){
    float max=Math.Max(1f,history.Max());
    var points=history.Select((v,i)=>new PointF(26+306f*i/(history.Count-1),229-37*v/max)).ToArray();
    using(var pen=new Pen(ui.Accent,1.8f))ui.G.DrawLines(pen,points);
   }else ui.Text("Traffic · download + upload",25,190,309,34,13,ui.Muted);
   long age=DateTimeOffset.UtcNow.ToUnixTimeSeconds()-latest;
   string value=latest<0||age<0?"Unavailable":latest==0?"Never":(age<60?age+" s":age<3600?age/60+" min":age/3600+" h")+" ago";
   ui.Text("Last handshake",25,232,153,29,13,ui.Muted);
   ui.Text(value,179,232,155,29,13,ui.Fg,true,true);
  }
  void Reconnect(Profile p){
   Confirm("Reconnect "+p.Name+"? Traffic may use the regular network during restart. If reconnect fails the tunnel may remain off.",async()=>{
    await Work(()=>{
     b.Refresh();
     if(!b.Active(p)||!b.Profiles.Contains(p)||p.Linked||(!Core.IsApps(p.Mode)&&String.IsNullOrEmpty(p.InstalledHash))||b.WSState.Locked)
      throw new Exception("Check tunnel ownership, connection and network lock before restarting.");
     string warning=b.Conflict(p,false);
     if(warning!="")throw new Exception("Conflict with "+warning);
     b.Toggle(p,false);
     b.Refresh();
     warning=b.Conflict(p,false);
     if(warning!=""||b.Active(p))throw new Exception("State changed during restart. Check active routes. "+warning);
     b.Toggle(p,true);
    },"Reconnecting…",true);
   });
  }
 }
}
