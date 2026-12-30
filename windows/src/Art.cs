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
  public static Bitmap Logo(int n,Color c){
   var b=new Bitmap(n,n,PixelFormat.Format32bppArgb);
   using(var g=Graphics.FromImage(b)){g.Clear(Color.Transparent);Mark(g,c,0,n*.17f,n);}return b;
  }
  public static GraphicsPath Round(RectangleF r,float radius){
   var p=new GraphicsPath();float d=Math.Min(Math.Min(r.Width,r.Height),radius*2);
   p.AddArc(r.X,r.Y,d,d,180,90);p.AddArc(r.Right-d,r.Top,d,d,270,90);p.AddArc(r.Right-d,r.Bottom-d,d,d,0,90);p.AddArc(r.X,r.Bottom-d,d,d,90,90);p.CloseFigure();return p;
  }
 }
}
