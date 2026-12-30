using System;
using System.IO;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Collections.Generic;

namespace WGTray {
 public static class Art {
  public static Color Mint=Color.FromArgb(101,235,174), Amber=Color.FromArgb(255,201,83), Red=Color.FromArgb(255,119,124), Gray=Color.FromArgb(179,185,196), Orange=Color.FromArgb(255,153,77);
  // Two angular links. One source for every DPI and state, including the installer.
  public static void Mark(Graphics g,Color c,float x,float y,float w){
   var s=g.Save(); g.TranslateTransform(x,y);g.ScaleTransform(w/40f,w/40f);
   g.SmoothingMode=SmoothingMode.AntiAlias;
   using(var pen=new Pen(c,4.5f)){
    pen.LineJoin=LineJoin.Miter;
    g.DrawLines(pen,new[]{new Point(12,9),new Point(9,6),new Point(4,11),new Point(13,20),new Point(25,11),new Point(20,6),new Point(15,11),new Point(27,20),new Point(36,11),new Point(31,6),new Point(28,9)});
   }g.Restore(s);
  }
  public static void UpdateBadge(Graphics g,float x,float y,float size){
   var saved=g.Save();g.TranslateTransform(x,y);g.ScaleTransform(size/24f,size/24f);
   g.SmoothingMode=SmoothingMode.AntiAlias;
   using(var fill=new SolidBrush(Color.FromArgb(255,206,72)))
   using(var edge=new Pen(Color.FromArgb(20,24,32),1.5f)){
    g.FillEllipse(fill,1,1,22,22);g.DrawEllipse(edge,1,1,22,22);
    g.FillRectangle(Brushes.Black,10,4,4,10);g.FillEllipse(Brushes.Black,10,16,4,4);
   }
   g.Restore(saved);
  }
  public static Bitmap Logo(int n,Color c,bool update=false){
   var b=new Bitmap(n,n,PixelFormat.Format32bppArgb);
   using(var g=Graphics.FromImage(b)){g.Clear(Color.Transparent);Mark(g,c,0,n*.17f,n);if(update)UpdateBadge(g,n*.4f,n*.4f,n*.6f);}return b;
  }
  public static GraphicsPath Round(RectangleF r,float radius){
   var p=new GraphicsPath();float d=Math.Min(Math.Min(r.Width,r.Height),radius*2);
   p.AddArc(r.X,r.Y,d,d,180,90);p.AddArc(r.Right-d,r.Top,d,d,270,90);p.AddArc(r.Right-d,r.Bottom-d,d,d,0,90);p.AddArc(r.X,r.Bottom-d,d,d,90,90);p.CloseFigure();return p;
  }
 }
}
