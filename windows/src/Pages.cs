using System;
using System.IO;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.Win32;

namespace WGTray {
 public partial class Tray {
  readonly TextBox rules=new TextBox(),search=new TextBox(),url=new TextBox(),digest=new TextBox();
  readonly HashSet<string> chosen=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
  List<AppEntry> all;
  string mode="original";
  int ScalePx(int n){return (int)Math.Round(n*zoom);}
  void SetupInputs(){
   foreach(var t in new[]{rules,search,url,digest}){
    t.Font=new Font("Segoe UI",14*zoom,FontStyle.Regular,GraphicsUnit.Pixel);
    t.BorderStyle=BorderStyle.None;t.Visible=false;Controls.Add(t);
   }
   search.AccessibleName="Find an application";rules.AccessibleName="IP addresses or CIDRs";
   digest.AccessibleName="Trusted SHA-256";url.AccessibleName="Release installer URL or file";
   rules.Multiline=true;rules.ScrollBars=ScrollBars.Vertical;
   search.TextChanged+=(s,e)=>{offset=0;Invalidate();};
  }
  void Field(TextBox t,int x,int y,int w,int h){
   t.SetBounds(ScalePx(x+9),ScalePx(y+8),ScalePx(w-18),ScalePx(h-14));t.Show();
  }
  int rowCount;
  void LayoutPage(){
   if(screen.Width==0)return;
   int room=(int)((screen.Height-20)/zoom);
   int footer=error==""?0:66;
   int baseHeight=available==null?261:331;
   capacity=Math.Max(1,Math.Min(6,(room-baseHeight-footer)/66));
   int appHeight=292+(LiveApps()?28:0);
   rowCount=Math.Max(1,Math.Min(6,(room-appHeight-footer)/42));
   height=page=="home"?baseHeight+Math.Min(capacity,Math.Max(1,rows.Count))*66:
    page=="settings"?545:page=="routing"?(mode=="original"?304:Core.IsApps(mode)?appHeight+rowCount*42:410):
    page=="conflict"?375:(page=="update"||page=="manual")?436:526;
   if(page=="routing"){
    search.Visible=Core.IsApps(mode);rules.Visible=mode.StartsWith("networks");
    if(Core.IsApps(mode))Field(search,18,181,245,35);
    if(mode.StartsWith("networks"))Field(rules,18,207,324,121);
   }
   if(page=="manual"){Field(url,18,126,324,36);Field(digest,18,201,324,36);}
   height+=footer;
   Size size=new Size(ScalePx(360),ScalePx(height));
   var pt=new Point(Math.Max(screen.Left,screen.Right-size.Width-10),Math.Max(screen.Top,screen.Bottom-size.Height-10));
   if(ClientSize!=size||Location!=pt){SetBounds(pt.X,pt.Y,size.Width,size.Height);}
  }
  void ClearIcons(){foreach(var ico in appIcons.Values)ico.Dispose();appIcons.Clear();}
  Icon GetIcon(string path){
   Icon ico;if(appIcons.TryGetValue(path,out ico))return ico;
   try{if(File.Exists(path))ico=Icon.ExtractAssociatedIcon(path);}catch{}
   if(ico==null)ico=(Icon)SystemIcons.Application.Clone();
   if(appIcons.Count>=96){
    string first=appIcons.Keys.First();appIcons[first].Dispose();appIcons.Remove(first);
   }
   appIcons[path]=ico;return ico;
  }
  Hit HitAt(Point pt){
   var p=new Point((int)(pt.X/zoom),(int)(pt.Y/zoom));
   return ui.Targets.LastOrDefault(x=>x.Bounds.Contains(p));
  }
  protected override void OnMouseMove(MouseEventArgs e){
   base.OnMouseMove(e);if(ui==null)return;
   var hit=HitAt(e.Location);var k=hit==null?"":hit.Key;
   if(k!=ui.Hover){ui.Hover=k;Cursor=hit==null?Cursors.Default:Cursors.Hand;Invalidate();}
  }
  void InvokeHit(Hit h){
   if(h==null||dialog)return;
   if(busy){if(progress==""&&afterInspect==null)afterInspect=h;return;}
   try{h.Click();}catch(Exception ex){Warn(ex.Message);}
  }
  protected override void OnMouseClick(MouseEventArgs e){base.OnMouseClick(e);if(e.Button==MouseButtons.Left)InvokeHit(HitAt(e.Location));}
  void ScrollList(int by){offset=Math.Max(0,offset+by);ui.Focus="";Invalidate();}
  protected override void OnMouseWheel(MouseEventArgs e){base.OnMouseWheel(e);ScrollList(e.Delta>0?-1:1);}
  void Back(){if(page=="home"){afterInspect=null;Hide();}else if(page=="routing")Go("details");else if(page=="manual")Go("update");else if(page=="update"){justUpdated=false;Go("settings");}else Go("home");}
  protected override bool ProcessCmdKey(ref Message msg,Keys key){
   if(key==Keys.Escape){if(!busy){if(error!=""){error="";Present();}else Back();}return true;}
   if(key==Keys.PageDown||key==Keys.PageUp){ScrollList(key==Keys.PageUp?-1:1);return true;}
   if(key==Keys.Tab||key==(Keys.Shift|Keys.Tab)){
    int n=ui.Targets.Count;if(n>0){
     int i=ui.Targets.FindIndex(t=>t.Key==ui.Focus);int j=(i+(key==Keys.Tab?1:-1)+n)%n;
     ActiveControl=null;ui.Focus=ui.Targets[j].Key;Invalidate();return true;
    }
   }
   if((key==Keys.Enter||key==Keys.Space)&&ActiveControl==null){
    InvokeHit(ui.Targets.FirstOrDefault(t=>t.Key==ui.Focus));return true;
   }
   return base.ProcessCmdKey(ref msg,key);
  }
  void Button(string caption,int y,Action action,bool primary=false,int x=18,int w=324,Color? ink=null){
   ui.Box(x,y,w,40,8,primary?ui.Accent:ui.Field,Color.Transparent);
   ui.Target(caption,x,y,w,40,action);ui.Text(caption,x+3,y,w-6,40,15,ink??(primary?ui.Ink:ui.Fg),true,true);
  }
  void Entry(string name,int y,Action a,bool? enabled=null,string value=""){
   ui.Target(name,13,y,334,52,a);ui.Text(name,21,y,215,52,15,ui.Fg,true);
   if(enabled.HasValue)ui.Switch(295,y+14,enabled.Value,ui.Accent);
   else{ui.Glyph("next",319,y+15,ui.Muted);if(value!="")ui.Text(value,232,y,84,52,14,ui.Muted,false,true);}
   ui.Rule(y+51);
  }
  void Header(string title){
   if(page=="home"){
    Art.Mark(ui.G,DisplayTone(),17,17,38);ui.Glyph("gear",318,19,ui.Fg);ui.Target("settings",302,6,48,46,()=>Go("settings"));
   }else{ui.Glyph("back",19,19,ui.Fg);ui.Target("back",7,6,44,46,Back);ui.Rule(57);}
   ui.Text(title,page=="home"?66:56,9,240,41,20,ui.Fg,true);
  }
  Color DisplayTone(){return ui.Light?(tone==Art.Mint?ui.Accent:tone==Art.Gray?ui.Muted:tone==Art.Red?Color.Firebrick:Color.DarkGoldenrod):tone;}
  protected override void OnPaint(PaintEventArgs e){
   if(ui==null||screen.Width==0)return;
   var g=e.Graphics;g.ScaleTransform(zoom,zoom);g.SmoothingMode=SmoothingMode.AntiAlias;g.TextRenderingHint=System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
   ui.G=g;ui.Targets.Clear();
   if(page=="home")Home();
   else if(page=="details")ProfilePage();
   else if(page=="settings")SettingsPage();
   else if(page=="routing")RoutingPage();
   else if(page=="conflict")ConflictPage();
   else if(page=="update")UpdatePage();
   else if(page=="manual")ManualPage();
   if(error!=""){
    ui.Box(10,height-65,340,56,8,ui.Field,Art.Red);
    ui.Text("Action failed · click for details",20,height-63,310,25,14,ui.Light?Color.Firebrick:Art.Red,true);
    ui.Text(error,20,height-39,311,23,13,ui.Fg);
    ui.Target("error",10,height-65,340,56,()=>{
     dialog=true;
     try{
      var report=lastAdminFailure;
      if(report!=null&&error==report.Message){
       if(MessageBox.Show(this,report.Message+"\r\n\r\nCopy these details to the clipboard?","WG Tray",MessageBoxButtons.YesNo,MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)==DialogResult.Yes){
        try{Clipboard.SetText(report.Message);}
        catch(System.Runtime.InteropServices.ExternalException){MessageBox.Show(this,report.Message,"Cannot access clipboard");}
       }
      }else MessageBox.Show(this,error,"WG Tray",MessageBoxButtons.OK,MessageBoxIcon.Warning);
     }finally{dialog=false;error="";lastAdminFailure=null;Present();}
    });
   }else if(progress!=""&&page!="home"&&!updating){
    ui.Box(12,height-60,336,50,8,ui.Field,Art.Amber);ui.Text(progress,20,height-60,320,50,15,ui.Fg,true,true);
   }
   using(var pen=new Pen(ui.Line))g.DrawRectangle(pen,0,0,359,height-1);
  }
  void Bar(int y,int count,int visible,int each){
   offset=Math.Min(offset,Math.Max(0,count-visible));
   if(count<=visible)return;
   int track=visible*each,thumb=Math.Max(12,track*visible/count);
   ui.Box(354,y+(track-thumb)*offset/(count-visible),3,thumb,1.5f,ui.Muted,Color.Transparent);
  }
  void Home(){
   Header("WG Tray");
   ui.Status(60,state,!geoOn?"Public IP disabled":maskIp?"Desktop IP   ••••••••":ip,geoOn&&!maskIp?city:"",DisplayTone());
   if(geoOn){
    ui.Text("↻",294,69,42,33,21,ui.Muted,true,true);
    ui.Target("refresh-ip",294,69,42,33,()=>RequestIP(true));
   }
   System.Net.IPAddress address;
   if(geoOn&&!maskIp&&ip.StartsWith("Desktop IP   ")&&System.Net.IPAddress.TryParse(ip.Substring(13),out address)){
    string copy=address.ToString();
    using(var pen=new Pen(ui.Muted,1.4f)){
     ui.G.DrawRectangle(pen,309,107,10,12);ui.G.DrawRectangle(pen,313,111,10,12);
    }
    ui.Target("copy-ip",291,98,46,34,()=>{if(!maskIp&&geoOn&&ip.EndsWith(copy))Clipboard.SetText(copy);});
   }
   int extra=available==null?0:70;
   if(available!=null){
    ui.Box(14,176,332,58,10,Color.FromArgb(30,Art.Amber),Color.FromArgb(128,Art.Amber));
    Art.UpdateBadge(ui.G,24,192,26);
    ui.Text("Update available",59,181,173,25,16,ui.Fg,true);
    ui.Text("v0.5.4  →  v"+available.Version,59,205,173,22,13,ui.Muted);
    ui.Box(240,188,94,34,10,Art.Amber,Color.Transparent);
    ui.Text("Update",240,188,94,34,14,Color.Black,true,true);
    var offer=available;
    ui.Target("quick-update",238,182,100,46,()=>{
     if(offer!=available)return;
     Go("update");if(!checkingFeed)InstallRelease();
    });
   }
   int bottom=219+extra+Math.Min(capacity,Math.Max(1,rows.Count))*66;
   ui.Rule(bottom);ui.Text(rates,18,bottom+1,258,36,13,ui.Muted);
   ui.Text("v0.5.4",278,bottom+1,65,36,13,ui.Muted,false,true);
   ui.Text("Tunnels",18,174+extra,201,40,17,ui.Fg,true);ui.Glyph("plus",318,184+extra,ui.Fg);ui.Target("import",305,172+extra,46,40,Import);ui.Rule(214+extra);
   if(rows.Count==0){Button("Import .conf or WireGuard ZIP",229+extra,Import,true);return;}
   Bar(215+extra,rows.Count,capacity,66);
   int y=215+extra;
   foreach(var row in rows.Skip(offset).Take(capacity)){
    var p=row;bool app=Core.IsApps(p.Mode);string hint=Hint(p);
    if(app&&appIcons.Count>93)ClearIcons();
    var icons=app?p.Apps.Take(2).Select(GetIcon).ToList():null;
    string glyph=p.Name.ToLowerInvariant().Contains("home")?"home":app?"apps":hint.Contains("network")?"net":"globe";
    bool moving=(b.Changing.Contains(p.Name)||(app&&b.WSState.Transition&&b.WSState.Name=="WGTray-"+p.Name));
    bool uncertain=app&&!b.WSState.Known;
    ui.Tunnel(y,"row/"+p.Name,p.Name,moving?"Changing…":uncertain?"Status unknown":hint,b.Active(p),glyph,icons,()=>Details(p),()=>Toggle(p),ui.Accent);y+=66;
   }
  }
  void SettingsPage(){
   Header("Settings");
   Entry("Launch at sign-in",61,()=>{
    if(AtLogin()&&rows.Any(q=>q.Login))throw new Exception("Disable app tunnel sign-in first.");
    SetLogin(!AtLogin());Invalidate();
   },AtLogin());
   Entry("Theme",114,()=>{theme=theme=="System"?"Dark":theme=="Dark"?"Light":"System";Registry.SetValue(Key,"Theme",theme);Theme();Present();},null,theme);
   Entry("Show public IP",167,()=>{
    geoOn=!geoOn;Registry.SetValue(Key,"PublicIP",geoOn?1:0);
    if(geoOn)RequestIP(true);else location.Pause();Invalidate();
   },geoOn);
   ui.Text("Location from ip-api.com over HTTP",21,220,319,30,13,ui.Muted);
   Entry("Hide IP on screen",254,()=>{maskIp=!maskIp;Registry.SetValue(Key,"MaskIP",maskIp?1:0);Invalidate();},maskIp);
   Entry("Sync WireGuard",307,SyncProfiles);Entry("Import .conf or ZIP",360,Import);Entry("Update WG Tray",413,()=>{Go("update");if(available==null)CheckFeed(true);},null,available==null?"v0.5.4":"New");
   Button("Diagnostics",490,Diagnostics,false,18,142);
   Button("Quit · keep tunnels",490,Quit,false,168,174);
  }
  void Diagnostics(){
   dialog=true;
   try{
    string info="WG Tray 0.5.4\r\nProfiles · "+rows.Count+"\r\nWireGuard · "+b.NativeActive.Count+" active"+
     "\r\nWireSock · "+(!b.WSState.Known?"Unknown":b.WSState.Transition?"Changing":b.WSState.Locked?"Locked":b.WSState.Name==""?"Idle":"Active")+
     "\r\nIP lookup · "+(geoOn?"Enabled":"Off")+"\r\nUpdates · "+feedStatus;
    MessageBox.Show(this,info,"Diagnostics",MessageBoxButtons.OK,MessageBoxIcon.Information);
   }finally{dialog=false;}
  }
  void ProfilePage(){
   var p=current;Header(p.Name);bool app=Core.IsApps(p.Mode);
   ui.Status(72,b.Active(p)?"Active":b.State(p)=="OFF"?"Disconnected":"Check status",p.Linked?"Official WireGuard profile":(app?"WireSock":"WireGuard")+" · "+Hint(p),b.State(p),b.Active(p)?ui.Accent:ui.Muted,true);
   ui.Switch(286,88,b.Active(p),ui.Accent);ui.Target("switch",276,79,63,41,()=>Toggle(p));
   DrawTraffic();
   if(p.Linked){
    bool owned=p.InstalledHash=="linked";
    if(owned)Entry("Start at boot",274,Startup,p.Boot);
    else ui.Text(b.NativeExisting.Contains(p.Name)?"Controlled by the official WireGuard app.":"First connection requires admin approval.",19,276,322,46,14,ui.Muted);
    Entry("Import editable copy",327,Import);
    ui.Text("Routing stays with WireGuard. To edit it,",19,387,324,24,14,ui.Muted);
    ui.Text(owned?"unlink first, then import the exported ZIP.":"import the official ZIP while disconnected.",19,412,324,24,14,ui.Muted);
    Button("Unlink profile",468,RemoveProfile,false,18,324,ui.Light?Color.Firebrick:Art.Red);return;
   }
   Entry(app?"Start at sign-in":"Start at boot",274,Startup,app?p.Login:p.Boot);
   Entry("Routing",327,Edit,null,app?"Apps":p.Mode=="original"?"Original":"Networks");
   if(app){
    int i=0;foreach(var path in p.Apps.Take(2)){
     ui.G.DrawIcon(GetIcon(path),new Rectangle(23,390+i*32,22,22));
     ui.Text(Path.GetFileNameWithoutExtension(path),58,387+i*32,265,30,14,ui.Fg);i++;
    }
   }else ui.Text(b.Active(p)?"Traffic shows the selected adapter.":"First activation needs administrator approval.",21,389,319,44,13,ui.Muted);
   if(b.Active(p)&&(app||!String.IsNullOrEmpty(p.InstalledHash)))
    Button("Reconnect",468,()=>Reconnect(p));
   else Button("Remove profile",468,RemoveProfile,false,18,324,ui.Light?Color.Firebrick:Art.Red);
  }
  void ConflictPage(){
   Header("Routing conflict");ui.Status(75,"Check existing routes",overlap,"",DisplayTone(),true);
   ui.Text("The requested tunnel overlaps another",20,167,325,24,15,ui.Fg);
   ui.Text("route or requires exclusive access.",20,191,325,24,15,ui.Fg);
   if(previousTunnel!=null){
    ui.Text("Switching disconnects "+previousTunnel.Name+" first.",20,222,325,35,14,ui.Muted);
    Button("Switch to "+current.Name,267,SwitchTunnel,true);
   }else ui.Text("Resolve the other tunnels first.",20,227,320,32,14,ui.Muted);
   Button("Cancel",318,()=>Go("home"));
  }
  void Edit(){
   mode=current.Mode;chosen.Clear();foreach(var path in current.Apps)chosen.Add(path);
   rules.Text=current.Rules;search.Clear();Go("routing");if(Core.IsApps(mode))Scan();
  }
  bool scanning;
  async void Scan(){
   if(all!=null||scanning)return;
   scanning=true;try{
    var list=await Task.Run(()=>Apps.Scan());
    if(page=="routing"){all=list;foreach(var path in chosen)AddApp(path);Invalidate();}
   }catch(Exception e){Warn(e.Message);}finally{scanning=false;}
  }
  void AddApp(string file){
   if(all!=null&&!all.Any(a=>a.Path.Equals(file,StringComparison.OrdinalIgnoreCase)))all.Insert(0,new AppEntry{Name=Path.GetFileNameWithoutExtension(file),Path=file});
  }
  void BrowseApp(){var file=Choose("Windows executable|*.exe");if(file==null)return;chosen.Add(file);AddApp(file);offset=0;search.Clear();Invalidate();}
  bool LiveApps(){
   return page=="routing"&&current!=null&&AppEdit.Eligible(current,mode)&&b.Active(current);
  }
  async void SaveRouting(){
   var p=current;var m=mode;string value=rules.Text;var apps=chosen.ToList();
   bool editingApps=AppEdit.Eligible(p,m),active=b.Active(p);
   if(editingApps){
    if(!AppEdit.Changed(p,m,apps)){error="";Go("details");return;}
    if(apps.Count==0){Warn("Select at least one app before applying. Existing rules are unchanged.");return;}
   }else if(p.Boot||p.Login||active){Warn("Disconnect and disable startup before changing routing type.");return;}
   if(await Work(()=>b.SaveRouting(p,m,value,apps,active),active?"Reconnecting WireSock…":"Saving routing…",true)
      &&page=="routing"&&current==p)Go("details");
  }
  void RoutingPage(){
   Header("Routing");
   string[] tabs={"Original","Networks","Apps"};
   int index=mode=="original"?0:Core.IsApps(mode)?2:1;
   ui.Box(18,73,324,39,9,ui.Field,Color.Transparent);
   for(int i=0;i<3;i++){
    int j=i,x=18+108*i;
    if(i==index)ui.Box(x,73,108,39,8,ui.Accent,Color.Transparent);
    ui.Text(tabs[i],x,73,108,39,14,i==index?ui.Ink:ui.Fg,true,true);
    ui.Target(tabs[i],x,73,108,39,()=>{if(index==j)return;mode=new[]{"original","networks-include","apps-include"}[j];offset=0;Present();if(j==2)Scan();});
   }
   if(index==0){
    ui.Text("Use the profile’s original AllowedIPs.",20,137,319,31,15,ui.Fg,true);
    ui.Text("This may be a full or a split tunnel.",20,168,319,30,14,ui.Muted);
   }else{
    for(int i=0;i<2;i++){
     int x=18+i*165;string option=(index==2?"apps":"networks")+(i==0?"-include":"-bypass");
     ui.Box(x,127,159,37,8,mode==option?ui.Accent:ui.Field,Color.Transparent);
     ui.Text(i==0?"Include in VPN":"Bypass VPN",x,127,159,37,14,mode==option?ui.Ink:ui.Fg,true,true);
     ui.Target(option,x,127,159,37,()=>{mode=option;Present();});
    }
    if(index==1){
     ui.Text("IP addresses / CIDR · one per line",18,181,322,25,13,ui.Muted);
     ui.Box(18,207,324,121,7,ui.Field,Color.Transparent);
     ui.Target("edit-rules",18,207,324,121,()=>rules.Focus());
    }else{
     ui.Box(18,181,245,35,7,ui.Field,Color.Transparent);
     ui.Target("find",18,181,245,35,()=>search.Focus());
     ui.Text("Browse",269,181,72,35,14,ui.Accent,true,true);ui.Target("browse",269,181,72,35,BrowseApp);
     ui.Text(scanning?"Finding apps…":chosen.Count+" selected · filter by name or path",19,218,320,22,12,ui.Muted);
     if(all!=null){
      var list=all.Where(a=>(a.Name+" "+a.Path).IndexOf(search.Text,StringComparison.OrdinalIgnoreCase)>=0).OrderByDescending(a=>chosen.Contains(a.Path)).ToList();
      Bar(240,list.Count,rowCount,42);
      int y=240;
      foreach(var item in list.Skip(offset).Take(rowCount)){
       var a=item;bool yes=chosen.Contains(a.Path);
       ui.Target(a.Path,16,y,328,41,()=>{if(!chosen.Remove(a.Path))chosen.Add(a.Path);Invalidate();});
       ui.G.DrawIcon(GetIcon(a.Path),new Rectangle(22,y+8,24,24));ui.Text(a.Name,55,y,245,22,14,ui.Fg,true);ui.Text(a.Path,55,y+20,248,20,11,ui.Muted);
       ui.Box(317,y+11,19,19,4,yes?ui.Accent:ui.Bg,yes?ui.Accent:ui.Muted);if(yes)ui.Glyph("check",315,y+9,ui.Ink);ui.Rule(y+41);y+=42;
      }
     }
    }
   }
   int buttonY=height-51-(error==""?0:66);
   bool live=LiveApps(),unchanged=AppEdit.Eligible(current,mode)&&!AppEdit.Changed(current,mode,chosen);
   if(live)ui.Text(unchanged?"No changes · VPN stays connected":"Traffic may bypass VPN while reconnecting.",18,buttonY-28,324,26,13,unchanged?ui.Muted:(ui.Light?Color.DarkGoldenrod:Art.Amber));
   Button(unchanged?"Done":live?"Apply & reconnect":"Save changes",buttonY,SaveRouting,true);
  }
 }
}
