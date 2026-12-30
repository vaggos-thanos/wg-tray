using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Collections.Generic;
using System.Linq;

namespace WGTray {
 public class Hit {
  public string Key;public Rectangle Bounds;public Action Click;
 }
 // Logical pixels. This is also the renderer used by the headless layout tests.
 public class Surface {
  public const int W=360;
  public Color Bg,Fg,Muted,Line,Field,Accent,Ink;
  public bool Light;
  public List<Hit> Targets=new List<Hit>();
  public string Hover="",Focus="";
  public Graphics G;
  public Surface(bool light){
   Light=light;Bg=C(light?0xf8f9fc:0x141820);Fg=C(light?0x151d27:0xf6f7fb);
   Muted=C(light?0x505b69:0xbac1cb);Line=C(light?0xd4dae1:0x323944);
   Field=C(light?0xe9edf2:0x222934);Accent=light?C(0x08754c):Art.Mint;Ink=light?Color.White:C(0x0d211d);
  }
  static Color C(int rgb){return Color.FromArgb(unchecked((int)0xff000000)|rgb);}
  public void Box(float x,float y,float w,float h,float r,Color fill,Color edge){
   using(var p=Art.Round(new RectangleF(x,y,w,h),r)){
    using(var b=new SolidBrush(fill))G.FillPath(b,p);
    if(edge.A!=0)using(var pen=new Pen(edge))G.DrawPath(pen,p);
   }
  }
  public void Text(string value,int x,int y,int w,int h,float size,Color color,bool bold=false,bool center=false){
   using(var font=new Font("Segoe UI",size,bold?FontStyle.Bold:FontStyle.Regular,GraphicsUnit.Pixel))
   using(var b=new SolidBrush(color))using(var f=new StringFormat()){
    f.FormatFlags=StringFormatFlags.NoWrap;f.Trimming=StringTrimming.EllipsisCharacter;
    f.LineAlignment=StringAlignment.Center;if(center)f.Alignment=StringAlignment.Center;
    G.DrawString(value,font,b,new RectangleF(x-1,y,w+1,h),f);
   }
  }
  public void Rule(int y){using(var p=new Pen(Line))G.DrawLine(p,18,y,W-18,y);}
  public void Target(string key,int x,int y,int w,int h,Action click){
   Targets.Add(new Hit{Key=key,Bounds=new Rectangle(x,y,w,h),Click=click});
   if(Hover==key||Focus==key)Box(x+1,y+1,w-2,h-2,7,Color.FromArgb(15,Fg),Focus==key?Accent:Color.Transparent);
  }
  public void Glyph(string name,int x,int y,Color color){
   var saved=G.Save();G.TranslateTransform(x,y);using(var p=new Pen(color,1.7f)){
    p.StartCap=p.EndCap=LineCap.Round;p.LineJoin=LineJoin.Round;
    if(name=="back"){G.DrawLine(p,3,11,21,11);G.DrawLines(p,new[]{new Point(10,4),new Point(3,11),new Point(10,18)});}
    else if(name=="next"){G.DrawLines(p,new[]{new Point(8,5),new Point(14,11),new Point(8,17)});}
    else if(name=="plus"){G.DrawLine(p,3,11,19,11);G.DrawLine(p,11,3,11,19);}
    else if(name=="gear"){
     G.DrawEllipse(p,7,7,8,8);G.TranslateTransform(11,11);
     var a=new List<PointF>();for(int i=0;i<32;i++){double t=(i+.5)*Math.PI/16;float r=(i%4==0||i%4==3)?10:8;a.Add(new PointF(r*(float)Math.Cos(t),r*(float)Math.Sin(t)));}G.DrawPolygon(p,a.ToArray());
    }else if(name=="home"){
     G.DrawPolygon(p,new[]{new Point(2,10),new Point(11,2),new Point(20,10),new Point(20,20),new Point(14,20),new Point(14,13),new Point(8,13),new Point(8,20),new Point(2,20)});
    }else if(name=="apps"){
     for(int i=0;i<4;i++)G.DrawRectangle(p,2+i%2*11,2+i/2*11,7,7);
    }else if(name=="net"){
     G.DrawRectangle(p,8,1,6,6);G.DrawRectangle(p,1,15,6,6);G.DrawRectangle(p,15,15,6,6);
     G.DrawLine(p,11,7,11,11);G.DrawLines(p,new[]{new Point(4,15),new Point(4,11),new Point(18,11),new Point(18,15)});
    }else if(name=="check"){G.DrawLines(p,new[]{new Point(5,11),new Point(9,15),new Point(17,6)});}
    else if(name=="globe"){G.DrawEllipse(p,1,1,20,20);G.DrawEllipse(p,6,1,10,20);G.DrawLine(p,1,11,21,11);}
   }G.Restore(saved);
  }
  public void Switch(int x,int y,bool on,Color color){
   Box(x,y,44,24,12,on?color:(Light?C(0xc5cbd4):C(0x464d59)),Color.Transparent);
   using(var b=new SolidBrush(on?Color.White:(Light?Color.White:C(0xdce1ea))))G.FillEllipse(b,x+(on?23:3),y+3,18,18);
  }
  public void Status(int y,string title,string sub,string city,Color color,bool details=false){
   int h=details?78:106;Box(14,y,332,h,11,Color.FromArgb(Light?18:24,color),Color.FromArgb(54,color));
   var state=G.Save();using(var path=Art.Round(new RectangleF(14,y,332,h),11))G.SetClip(path,CombineMode.Intersect);
   for(int i=0;i<12;i++){
    using(var p=new Pen(Color.FromArgb(12+i*3,color),.8f)){
     G.DrawBezier(p,215+i*7,y+h+16,250+i*7,y+44,277+i*7,y+100,284+i*7,y-14);
    }
   }G.Restore(state);
   using(var b=new SolidBrush(color))G.FillEllipse(b,30,y+20,12,12);
   Text(title,51,y+8,details?279:244,34,19,Fg,true);
   Text(sub,29,y+42,details?303:270,25,15,Muted);
   if(!details){
    int x=29;
    if(city.EndsWith(", GR")||city=="GR"){
     using(var a=new SolidBrush(C(0x287ce3)))using(var b=new SolidBrush(Color.White)){
      G.FillRectangle(a,30,y+75,23,15);for(int i=1;i<9;i+=2)G.FillRectangle(b,30,y+75+15*i/9f,23,1.6f);
      G.FillRectangle(a,30,y+75,9,9);G.FillRectangle(b,34,y+75,1.7f,9);G.FillRectangle(b,30,y+79,9,1.7f);
     }x=61;
    }else if(city.Length>0){Glyph("globe",29,y+72,Muted);x=60;}
    Text(city,x,y+69,335-x,26,15,Fg);
   }
  }
  public void Tunnel(int y,string id,string title,string hint,bool active,string glyph,List<Icon> icons,Action open,Action change,Color tone){
   Target(id,12,y+2,252,62,open);Target(id+"-switch",265,y+3,57,60,change);Target(id+"-more",324,y+3,30,60,open);
   Glyph(glyph,23,y+22,active?Accent:Muted);Text(title,59,y+7,200,26,16,Fg,true);
   int x=59;if(icons!=null)foreach(var icon in icons){G.DrawIcon(icon,new Rectangle(x,y+36,17,17));x+=22;}
   Text(hint,x,y+32,264-x,24,13.5f,Muted);
   Switch(271,y+21,active,tone);Glyph("next",327,y+22,Muted);Rule(y+65);
  }
 }
}
