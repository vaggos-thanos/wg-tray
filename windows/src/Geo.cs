using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Drawing;
using System.Windows.Forms;
using System.Threading;
using System.Threading.Tasks;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Http;
using System.Web.Script.Serialization;
using Microsoft.Win32;

namespace WGTray {
 public sealed class GeoLookup:IDisposable {
  public event Action<string> Changed;
  readonly object gate=new object();readonly Queue<DateTime> attempts=new Queue<DateTime>();readonly HttpClient http=new HttpClient(new HttpClientHandler{UseProxy=false}){Timeout=TimeSpan.FromSeconds(9)};DateTime blocked=DateTime.MinValue,last=DateTime.MinValue;bool running,pending,disposed,paused;System.Threading.Timer retry;
  void Publish(string value){lock(gate){if(!pending&&!disposed&&!paused&&Changed!=null)Changed(value);}}
  public void Request(bool immediate){
   lock(gate){if(disposed||paused)return;var now=DateTime.UtcNow;if(!immediate&&now-last<TimeSpan.FromSeconds(60))return;if(running){pending|=immediate;return;}while(attempts.Count>0&&now-attempts.Peek()>=TimeSpan.FromSeconds(60))attempts.Dequeue();DateTime due=blocked;if(attempts.Count>=40&&attempts.Peek().AddSeconds(60)>due)due=attempts.Peek().AddSeconds(60);if(due>now){if(retry!=null)retry.Dispose();retry=new System.Threading.Timer(_=>Request(true),null,due-now,Timeout.InfiniteTimeSpan);return;}if(retry!=null){retry.Dispose();retry=null;}running=true;last=now;attempts.Enqueue(now);}
   Task.Run(async()=>{try{using(var r=await http.GetAsync("http://ip-api.com/json/?fields=status,query,country,countryCode,city")){int remaining=-1,ttl=60;IEnumerable<string> values;int val;if(r.Headers.TryGetValues("X-Rl",out values)&&int.TryParse(values.FirstOrDefault(),out val))remaining=val;if(r.Headers.TryGetValues("X-Ttl",out values)&&int.TryParse(values.FirstOrDefault(),out val))ttl=Math.Min(3600,Math.Max(1,val));if((int)r.StatusCode==429||remaining==0)lock(gate){blocked=DateTime.UtcNow.AddSeconds((double)ttl+1);}
    if(!r.IsSuccessStatusCode)throw new Exception();var v=new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(await r.Content.ReadAsStringAsync());if(!v.ContainsKey("status")||Convert.ToString(v["status"])!="success")throw new Exception();string ip=Convert.ToString(v["query"]);IPAddress parsed;if(!IPAddress.TryParse(ip,out parsed))throw new Exception();string city=Convert.ToString(v["city"]),cc=Convert.ToString(v["countryCode"]);
    string text="Desktop IP   "+ip+"\n"+(String.IsNullOrWhiteSpace(city)?cc:city+", "+cc);
    Publish(text);
   }}catch{Publish("Desktop IP unavailable\nWill retry on network change");}finally{bool again;lock(gate){running=false;again=pending;pending=false;}if(again)Request(true);}});
  }
  public void Resume(){lock(gate){paused=false;}}
  public void Pause(){lock(gate){paused=true;pending=false;if(retry!=null){retry.Dispose();retry=null;}}}
  public void Dispose(){lock(gate){disposed=true;if(retry!=null)retry.Dispose();http.Dispose();}}
 }
}
