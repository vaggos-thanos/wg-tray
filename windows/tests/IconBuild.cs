using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Collections.Generic;
using WGTray;
class IconBuild {
 static void Main(){
  var sizes=new[]{16,20,24,32,40,48,64,128};
  var data=new List<byte[]>();using(var f=new BinaryWriter(File.Create("WGTray.ico"))){
   f.Write((short)0);f.Write((short)1);f.Write((short)sizes.Length);
   int pos=6+16*sizes.Length;
   foreach(int n in sizes){
    using(var b=Art.Logo(n,Art.Mint))using(var stream=new MemoryStream()){
     var dib=new BinaryWriter(stream);
     int stride=((n+31)/32)*4;
     dib.Write(40);dib.Write(n);dib.Write(2*n);dib.Write((short)1);dib.Write((short)32);
     dib.Write(0);dib.Write(n*n*4);for(int i=0;i<4;i++)dib.Write(0);
     byte[] mask=new byte[n*stride];
     for(int y=0;y<n;y++)for(int x=0;x<n;x++){
      Color c=b.GetPixel(x,n-1-y);dib.Write(c.ToArgb());
      if(c.A==0)mask[y*stride+x/8]|=(byte)(128>>(x%8));
     }
     dib.Write(mask);dib.Flush();var bytes=stream.ToArray();data.Add(bytes);
     f.Write((byte)n);f.Write((byte)n);f.Write((short)0);f.Write((short)1);f.Write((short)32);f.Write(bytes.Length);f.Write(pos);pos+=bytes.Length;
    }
   }foreach(var a in data)f.Write(a);
  }
  foreach(int n in sizes)using(var icon=new Icon("WGTray.ico",n,n))using(var bmp=icon.ToBitmap()){
   if(bmp.Width!=n||bmp.Height!=n)throw new Exception("Invalid icon at "+n);
  }
  Console.WriteLine("8 icon sizes PASS");
 }
}
