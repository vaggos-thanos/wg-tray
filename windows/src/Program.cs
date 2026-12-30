using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using System.Threading;
using System.Threading.Tasks;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using Microsoft.Win32;

[assembly:System.Reflection.AssemblyVersion("0.5.3.0")]
[assembly:System.Reflection.AssemblyFileVersion("0.5.3.0")]
[assembly:System.Reflection.AssemblyProduct("WG Tray")]
[assembly:System.Reflection.AssemblyTitle("WG Tray")]
[assembly:System.Reflection.AssemblyCompany("WG Tray contributors")]
[assembly:System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8")]
namespace WGTray {
 static class Program {
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  [STAThread] static int Main(string[] args){
   bool check=args.Contains("--self-test"),setup=args.Length==2&&(args[0]=="--setup-ready"||args[0]=="--update-ready");
   try{
    if(check)return Probe();
    return Run(args,setup);
   }catch(Exception e){
    string msg=e.GetType().Name+": "+e.Message;
    if(check||setup)Console.Error.WriteLine(msg);
    else MessageBox.Show(msg,"WG Tray",MessageBoxButtons.OK,MessageBoxIcon.Error);
    return 1;
   }
  }
  // Keep the entry point independent of the GUI so loader errors reach the wizard.
  [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.NoInlining)]
  static int Probe(){
   foreach(var type in typeof(Program).Assembly.GetTypes())
    type.GetFields(System.Reflection.BindingFlags.Instance|System.Reflection.BindingFlags.NonPublic|System.Reflection.BindingFlags.Public);
   var links=ProfileImport.Link(new Profile[0],"WG1\nhome-vpn\nHOME-VPN");
   if(links.Added!=1||links.Existing!=1||!links.Profiles[0].Linked)throw new Exception("Profile sync check failed");
   double rx,tx;
   var start=new TrafficSample{Id="test",Tick=1};
   var end=new TrafficSample{Id="test",Tick=1+System.Diagnostics.Stopwatch.Frequency,Rx=90,Tx=75};
   if(!end.Delta(start,out rx,out tx)||rx!=90||tx!=75||start.Delta(end,out rx,out tx)||
      TrafficSample.Latest("a 2\nb 3\nc 0")!=3||TrafficSample.Latest("invalid")!=-1)
    throw new Exception("Traffic calculation check failed");
   using(var lookup=new GeoLookup()){
    lookup.Pause();lookup.Resume();
   }
   if(!Core.ParseWS("Not connected").Known||Core.Parse("10.0.0.1/32").Count!=1)throw new Exception("Core startup check failed");
   using(var icon=Art.Logo(32,Art.Gray,true)){
    if(icon.GetPixel(18,23).R<190)throw new Exception("Update badge check failed");
   }
   using(var bmp=new Bitmap(360,291))using(var g=Graphics.FromImage(bmp)){
    var surface=new Surface(false){G=g};surface.Status(60,"Disconnected","Desktop IP","",Art.Gray);
    Art.Mark(g,Art.Mint,17,17,38);
   }
   Console.WriteLine("Runtime check passed: types, IP lookup, routing and renderer.");
   return 0;
  }
  [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.NoInlining)]
  static int Run(string[] args,bool setup){
   bool first;
   using(var mutex=new Mutex(true,@"Local\WGTray-0.3",out first)){
    if(!first)return setup?3:0;
    SetProcessDPIAware();Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
    using(var t=new Tray(args.Contains("--login"))){
     if(setup){
      Guid token=Guid.ParseExact(args[1],"N");
      t.Shown+=(s,e)=>t.BeginInvoke(new Action(()=>{
       if(args[0]=="--update-ready")t.ShowUpdateResult();
       try{using(var ev=EventWaitHandle.OpenExisting(@"Local\WGTray.Ready."+token.ToString("N")))ev.Set();}
       catch(WaitHandleCannotBeOpenedException){}
      }));
     }
     Application.Run(t);
    }
    return 0;
   }
  }
 }
 public partial class Tray:Form {
  const string Key=@"HKEY_CURRENT_USER\Software\WGTray",RunKey=@"Software\Microsoft\Windows\CurrentVersion\Run";
  readonly Backend b=new Backend();
  readonly NotifyIcon tray=new NotifyIcon();
  readonly System.Windows.Forms.Timer debounce=new System.Windows.Forms.Timer{Interval=420};
  readonly GeoLookup location=new GeoLookup();
  readonly EventWaitHandle exitSignal=new EventWaitHandle(false,EventResetMode.AutoReset,@"Local\WGTray.RequestExit");
  readonly Dictionary<string,Icon> appIcons=new Dictionary<string,Icon>(StringComparer.OrdinalIgnoreCase);
  readonly Dictionary<string,string> labels=new Dictionary<string,string>();
  List<Profile> rows=new List<Profile>();
  Surface ui;
  RegisteredWaitHandle exitWait;
  Hit afterInspect;
  bool busy,quitting,pending,dialog,geoOn,initialized,skipClick;
  string page="home",theme,ip="Desktop IP   Checking…",city="",error="",progress="",state="Checking…",lastState="";
  int offset,retries,height,capacity;
  Color tone=Art.Gray;
  float zoom;
  Icon dynamicIcon;
  Rectangle screen;
  Profile current;
  delegate void RouteCallback(IntPtr context,IntPtr row,int kind);
  RouteCallback routeCallback;
  IntPtr routeHandle;
  [DllImport("iphlpapi.dll")] static extern uint NotifyRouteChange2(ushort family,RouteCallback callback,IntPtr data,[MarshalAs(UnmanagedType.U1)]bool first,out IntPtr handle);
  [DllImport("iphlpapi.dll")] static extern uint CancelMibChangeNotify2(IntPtr h);
  [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
  [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd,int attr,ref int value,int size);
  static string StartupCommand {get{return "\""+Application.ExecutablePath+"\" --login";}}
  static bool AtLogin(){using(var key=Registry.CurrentUser.OpenSubKey(RunKey))return key!=null&&Convert.ToString(key.GetValue("WGTray"))==StartupCommand;}
  static void SetLogin(bool enabled){
   using(var key=Registry.CurrentUser.CreateSubKey(RunKey)){
    if(enabled)key.SetValue("WGTray",StartupCommand);else if(AtLogin())key.DeleteValue("WGTray",false);
   }
  }
  public Tray(bool login){
   Text="WG Tray";FormBorderStyle=FormBorderStyle.None;StartPosition=FormStartPosition.Manual;
   ShowInTaskbar=false;TopMost=true;DoubleBuffered=true;AutoScaleMode=AutoScaleMode.None;KeyPreview=true;
   Location=new Point(-16000,-16000);ClientSize=new Size(2,2);
   using(var g=CreateGraphics())zoom=g.DpiX/96f;
   theme=Convert.ToString(Registry.GetValue(Key,"Theme","System")??"System");
   geoOn=Convert.ToInt32(Registry.GetValue(Key,"PublicIP",1)??1)!=0;
   maskIp=Convert.ToInt32(Registry.GetValue(Key,"MaskIP",0)??0)!=0;
   meter.Tick+=(s,e)=>Sample();
   VisibleChanged+=(s,e)=>SetMeter();
   SetupInputs();Theme();SetIcon(Art.Gray,"Checking…");
   var menu=new ContextMenuStrip();
   menu.Items.Add("Open WG Tray",null,(s,e)=>OpenPanel());
   menu.Items.Add("Settings",null,(s,e)=>{OpenPanel();Go("settings");});
   menu.Items.Add("Quit tray (keep tunnels)",null,(s,e)=>Quit());
   tray.ContextMenuStrip=menu;tray.Visible=true;
   tray.MouseClick+=(s,e)=>{if(updating){Show();Activate();return;}if(e.Button==MouseButtons.Left){if(skipClick){skipClick=false;return;}if(Visible){afterInspect=null;Hide();}else OpenPanel();}};
   Deactivate+=(s,e)=>{if(dialog||quitting||updating)return;afterInspect=null;Hide();skipClick=true;var t=new System.Windows.Forms.Timer{Interval=200};t.Tick+=(sender,args)=>{t.Dispose();skipClick=false;};t.Start();};
   debounce.Tick+=async(s,e)=>{debounce.Stop();await Inspect(true);};
   location.Changed+=value=>Post(()=>{if(!geoOn)return;var a=value.Split('\n');ip=a[0];city=a.Length>1?a[1]:"";if(page=="home")Invalidate();});
   NetworkChange.NetworkAddressChanged+=Network;
   NetworkChange.NetworkAvailabilityChanged+=Availability;
   SystemEvents.UserPreferenceChanged+=Preference;SystemEvents.PowerModeChanged+=Power;
   routeCallback=(c,r,k)=>Network(null,EventArgs.Empty);
   NotifyRouteChange2(0,routeCallback,IntPtr.Zero,false,out routeHandle);
   exitWait=ThreadPool.RegisterWaitForSingleObject(exitSignal,(obj,timeout)=>Post(()=>{if(waitingForSetup){quitting=true;Close();}else if(!busy&&!dialog)Quit();}),null,-1,false);
   Shown+=async(s,e)=>{
    Hide();
    feedTimer.Tick+=(sender,tick)=>CheckFeed(false);
    if(AutomaticChecks){feedTimer.Start();CheckFeed(false);}
    int round=2;try{DwmSetWindowAttribute(Handle,33,ref round,4);}catch{}
    string scan=null;
    try{scan=Backend.PendingScan();}catch(Exception ex){Warn(ex.Message);}
    if(scan!=null){
     ImportResult result=null;
     bool done=await Work(()=>{result=b.Sync(scan);Backend.ClearPending();},"Linking WireGuard…",true);
     if(done&&result!=null&&(result.Added>0||result.Invalid>0))
      tray.ShowBalloonTip(4500,"WireGuard profiles",result.Added+" linked, "+result.Existing+" already present, "+result.Invalid+" skipped.",ToolTipIcon.Info);
    }else await Inspect(true);
    if(login&&!quitting){
     var p=b.Profiles.FirstOrDefault(q=>q.Login&&Core.IsApps(q.Mode));
     if(p!=null&&!b.Active(p))try{
      string overlap=b.Conflict(p,false);
      if(overlap!="")Warn("Startup skipped. Conflict with "+overlap);
      else await Change(p,true);
     }catch(Exception ex){Warn(ex.Message);}
    }
   };
   FormClosing+=(s,e)=>{
    if(!quitting&&e.CloseReason==CloseReason.UserClosing){e.Cancel=true;Hide();return;}
    quitting=true;feedTimer.Dispose();meter.Dispose();debounce.Dispose();exitWait.Unregister(null);exitSignal.Dispose();
    NetworkChange.NetworkAddressChanged-=Network;NetworkChange.NetworkAvailabilityChanged-=Availability;
    SystemEvents.UserPreferenceChanged-=Preference;SystemEvents.PowerModeChanged-=Power;
    if(routeHandle!=IntPtr.Zero)CancelMibChangeNotify2(routeHandle);
    location.Dispose();tray.Visible=false;tray.Dispose();menu.Dispose();
    if(dynamicIcon!=null)dynamicIcon.Dispose();ClearIcons();
   };
  }
  void Quit(){if(dialog||busy&&progress!="")return;quitting=true;Close();}
  void Post(Action a){if(!quitting&&IsHandleCreated)try{BeginInvoke(new Action(()=>{if(!quitting)a();}));}catch(InvalidOperationException){}}
  void Network(object o,EventArgs e){Post(()=>{retries=0;Schedule();});}
  void Power(object o,PowerModeChangedEventArgs e){if(e.Mode==PowerModes.Resume)Network(o,e);}
  void Availability(object o,NetworkAvailabilityEventArgs e){Network(o,e);}
  void Preference(object o,UserPreferenceChangedEventArgs e){Post(()=>{Theme();Present();});}
  void Schedule(){debounce.Stop();debounce.Start();}
  void Theme(){
   bool light=theme=="Light"||(theme=="System"&&Convert.ToInt32(Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize","AppsUseLightTheme",0))==1);
   ui=new Surface(light);BackColor=ui.Bg;ForeColor=ui.Fg;
   foreach(Control c in Controls){c.BackColor=ui.Field;c.ForeColor=ui.Fg;}
  }
  bool badgeShown;
  void SetIcon(Color color,string caption){
   bool badge=available!=null;
   if(badge)caption="Update "+available.Version+" · "+caption;
   string t="WG Tray · "+caption;tray.Text=t.Substring(0,Math.Min(t.Length,63));
   if(dynamicIcon!=null&&color==tone&&badge==badgeShown)return;
   badgeShown=badge;
   tone=color;
   using(var bm=Art.Logo(Math.Max(16,ScalePx(16)),color,badge)){
    IntPtr h=bm.GetHicon();try{
     using(var ico=Icon.FromHandle(h)){var old=dynamicIcon;dynamicIcon=(Icon)ico.Clone();tray.Icon=dynamicIcon;if(old!=null)old.Dispose();}
    }finally{DestroyIcon(h);}
   }
  }
  void OpenPanel(){
   if(updating){Show();Activate();return;}
   justUpdated=false;
   screen=Screen.FromPoint(Cursor.Position).WorkingArea;
   Go("home");Show();Activate();Post(async()=>await Inspect(false));
  }
  void RequestIP(bool now){
   if(!geoOn)return;
   location.Resume();
   if(now){ip="Desktop IP   Checking…";city="";Invalidate();}
   location.Request(now);
  }
  AdminResult lastAdminFailure;
  void Warn(string message){
   if(lastAdminFailure!=null&&message!=lastAdminFailure.Message)lastAdminFailure=null;
   error=message;Present();
   if(!Visible)tray.ShowBalloonTip(4500,"WG Tray",message,ToolTipIcon.Warning);
  }
  async Task Inspect(bool network){
   if(busy){pending|=network;return;}
   await Work(null,"",network);
  }
  async Task<bool> Work(Action a,string title,bool route=false){
   if(busy)return false;
   busy=true;progress=title;if(a!=null){error="";lastAdminFailure=null;}Present();
   bool ok=true;string previous=lastState;
   try{
    if(a!=null)try{await Task.Run(a);}catch(Exception ex){ok=false;lastAdminFailure=ex as AdminResult;Warn(ex.Message);}
    if(route&&a!=null&&!quitting)RequestIP(true);
    try{
     await Task.Run(()=>b.Refresh());
     initialized=true;rows=b.Profiles.ToList();
     if(a!=null||labels.Count!=rows.Count){labels.Clear();foreach(var p in rows)labels[p.Name]=Logic.Summary(p);}
     lastState=String.Join("|",b.NativeActive.OrderBy(n=>n))+"#"+b.WSState.Name+"#"+b.WSState.Transition+"#"+b.WSState.Known+"#"+b.WSState.Locked;
     if((b.WSState.Transition||b.Changing.Count>0)&&++retries<12)Schedule();
    }catch(Exception ex){if(ok&&error=="")Warn(ex.Message);ok=false;initialized=false;}
   }finally{
    busy=false;progress="";
    if(!quitting){
     if(a==null)RequestIP(route||lastState!=previous);
     else if(!route&&lastState!=previous)RequestIP(true);
     if(pending){pending=false;Schedule();}
     Present();
     var hit=afterInspect;afterInspect=null;
     if(ok&&hit!=null&&Visible)Post(()=>{if(Visible&&!busy)InvokeHit(hit);});
    }
   }
   return ok;
  }
  string Hint(Profile p){string text;return labels.TryGetValue(p.Name,out text)?text:"Profile";}
  void Present(){
   if(quitting)return;
   var active=rows.Where(p=>b.Active(p)).ToList();
   Color c=Art.Gray;state="Disconnected";
   if(active.Count>0){c=Art.Mint;state=active.Count==1?Logic.ActiveLabel(active[0],Hint(active[0])):active.Count+" tunnels active";}
   if(b.NativeActive.Count>active.Count(p=>!Core.IsApps(p.Mode))||(b.WSState.Name!=""&&!active.Any(p=>Core.IsApps(p.Mode)))){state="External tunnel active";c=Art.Mint;}
   if(!initialized){state="Checking…";c=Art.Gray;}
   else if(!b.WSState.Known){state="WireSock status unknown";c=Art.Orange;}
   else if(b.WSState.Locked&&b.WSState.Name==""){state="Network locked";c=Art.Orange;}
   else if(b.WSState.Transition||b.Changing.Count>0){state="Changing route…";c=Art.Amber;}
   if(page=="conflict"){state="Routing conflict";c=Art.Orange;}
   if(error!=""){state="Action failed";c=Art.Red;}
   if(progress!=""){state=progress;c=Art.Amber;}
   SetIcon(c,state);SetMeter();LayoutPage();Invalidate();
  }
  void Go(string next){
   if(updating&&next!="update")return;
   afterInspect=null;page=next;offset=0;ui.Hover=ui.Focus="";ui.Targets.Clear();
   if(next!="routing"){search.Hide();rules.Hide();if(next!="details"){all=null;ClearIcons();}}
   if(next!="manual"){digest.Hide();url.Hide();}
   if(next=="home")current=null;
   Present();
  }
  void Details(Profile p){current=p;Go("details");}
  void Confirm(string text,Action yes){
   dialog=true;
   bool accept;try{accept=MessageBox.Show(this,text,"WG Tray",MessageBoxButtons.YesNo,MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)==DialogResult.Yes;}finally{dialog=false;}
   if(accept)yes();
  }
  string Choose(string filter){
   dialog=true;try{using(var f=new OpenFileDialog{Filter=filter,CheckFileExists=true,RestoreDirectory=true})return f.ShowDialog(this)==DialogResult.OK?f.FileName:null;}finally{dialog=false;}
  }
  void Import(){
   string f=Choose("WireGuard profile or exported ZIP|*.conf;*.zip|WireGuard profile|*.conf|WireGuard export|*.zip");
   if(f==null)return;
   if(rows.Any(x=>x.Linked))
    Confirm("Import editable copies? Matching inactive links will become local profiles. Existing local profiles and WireGuard originals are kept.",()=>Merge(f));
   else Merge(f);
  }
  async void Merge(string file){
   ImportResult report=null;
   dialog=true;
   try{
    bool ok=await Work(()=>{report=file==null?b.Sync(null):b.ImportFile(file);},file==null?"Syncing WireGuard…":"Importing…");
    if(ok&&report!=null){
     Go("home");
     if(Visible){Activate();MessageBox.Show(this,report.Summary(),file==null?"WireGuard sync":"Import profiles",MessageBoxButtons.OK,MessageBoxIcon.Information);}
     else tray.ShowBalloonTip(5000,"WG Tray",report.Summary(),ToolTipIcon.Info);
    }
   }finally{dialog=false;}
  }
  void SyncProfiles(){Merge(null);}
  void RemoveProfile(){
   var p=current;if(p==null)return;
   Confirm(p.Linked?"Unlink "+p.Name+"? The official profile is kept. Only a service created by WG Tray for this link will be removed.":"Remove "+p.Name+" from WG Tray? The original .conf is kept.",async()=>{if(await Work(()=>b.Remove(p),"Removing…"))Go("home");});
  }
  async void Startup(){
   var p=current;if(p==null)return;
   bool apps=Core.IsApps(p.Mode),on=!(apps?p.Login:p.Boot);
   try{
    if(on){string warning=b.Conflict(p,true);if(warning!=""){Warn("Startup conflict with "+warning+". Disable its startup first.");return;}}
    await Work(()=>{b.Startup(p,on);if(on&&apps&&!AtLogin())SetLogin(true);},"Saving startup…");
   }catch(Exception e){Warn(e.Message);}
  }
  Profile previousTunnel;
  string overlap;
  async void Toggle(Profile p){
   if(busy)return;
   try{
    bool on=!b.Active(p);
    if(p.Linked&&p.InstalledHash!="linked"&&b.NativeExisting.Contains(p.Name)){
     Warn("This service belongs to WireGuard. Deactivate it in the official app first. No changes were made.");return;
    }
    if(on){
     overlap=b.Conflict(p,false);
     if(overlap!=""){
      previousTunnel=rows.FirstOrDefault(q=>b.Active(q)&&q.Name==overlap&&
       (Core.IsApps(q.Mode)||!String.IsNullOrEmpty(q.InstalledHash)));
      current=p;Go("conflict");return;
     }
    }
    await Change(p,on);
   }catch(Exception e){Warn(e.Message);}
  }
  Task<bool> Change(Profile p,bool on){
   return Work(()=>{
    if(on){b.Refresh();var warning=b.Conflict(p,false);if(warning!="")throw new Exception("Routing changed. Conflict with "+warning);}
    b.Toggle(p,on);
   },on?"Connecting…":"Disconnecting…",true);
  }
  async void SwitchTunnel(){
   var old=previousTunnel;var next=current;Go("home");
   if(old==null||next==null)return;
   if(await Change(old,false)){
    if(!await Change(next,true))Warn("Could not switch. "+old.Name+" was disconnected. "+error);
   }
  }
 }
}
