using WGTray;
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
class Preview{
 static void Main(){
  foreach(bool light in new[]{false,true})foreach(int n in new[]{1,3}){
   var s=new Surface(light);int h=225+n*66;
   using(var b=new Bitmap(540,h*3/2))using(var g=Graphics.FromImage(b)){
    g.ScaleTransform(1.5f,1.5f);g.SmoothingMode=SmoothingMode.AntiAlias;g.Clear(s.Bg);s.G=g;
    Art.Mark(g,s.Accent,17,17,38);s.Text("WG Tray",66,9,230,41,20,s.Fg,true);s.Glyph("gear",318,19,s.Fg);
    s.Status(60,"2 apps via VPN","Desktop IP   203.0.113.24","Dublin, IE",s.Accent);
    s.Text("Tunnels",18,174,201,40,17,s.Fg,true);s.Glyph("plus",318,184,s.Fg);s.Rule(214);
    for(int i=0;i<n;i++)s.Tunnel(215+i*66,"row"+i,new[]{"home-vpn","office","nl-exit"}[i],new[]{"2 apps only","Private networks","All traffic"}[i],i==0,new[]{"home","net","globe"}[i],null,null,null,s.Accent);
    foreach(var a in s.Targets)if(a.Bounds.Bottom>h||a.Bounds.Right>360)throw new Exception("Overflow");
    b.Save("dist/preview-"+n+"-"+light+".png");
   }
  }
 }
}
