using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Drawing;
using System.Windows.Forms;
using Microsoft.Win32;
using System.Reflection;
using System.Runtime.InteropServices;
namespace WGTray {
 public class AppEntry {public string Name,Path;public override string ToString(){return Name;}}
 public static class Apps {
  public static List<AppEntry> Scan(){
   var items=new Dictionary<string,AppEntry>(StringComparer.OrdinalIgnoreCase);
   Action<string,string> add=(name,path)=>{try{path=Environment.ExpandEnvironmentVariables(path.Trim().Trim('"'));if(File.Exists(path)&&path.EndsWith(".exe",StringComparison.OrdinalIgnoreCase)&&!items.ContainsKey(path))items.Add(path,new AppEntry{Name=name,Path=path});}catch{}};
   object shell=null;
   try{
    Type t=Type.GetTypeFromProgID("WScript.Shell");shell=Activator.CreateInstance(t);
    foreach(var dir in new[]{Environment.GetFolderPath(Environment.SpecialFolder.StartMenu),Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu)}){
     if(!Directory.Exists(dir))continue;
     foreach(string link in Directory.GetFiles(dir,"*.lnk",SearchOption.AllDirectories).Take(1500)){object shortcut=null;try{shortcut=t.InvokeMember("CreateShortcut",BindingFlags.InvokeMethod,null,shell,new object[]{link});var target=(string)shortcut.GetType().InvokeMember("TargetPath",BindingFlags.GetProperty,null,shortcut,null);add(System.IO.Path.GetFileNameWithoutExtension(link),target);}catch{}finally{if(shortcut!=null&&Marshal.IsComObject(shortcut))Marshal.ReleaseComObject(shortcut);}}
    }
   }catch{}finally{if(shell!=null&&Marshal.IsComObject(shell))Marshal.ReleaseComObject(shell);}
   foreach(var hive in new[]{Registry.CurrentUser,Registry.LocalMachine})foreach(var key in new[]{@"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths",@"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths"})try{using(var r=hive.OpenSubKey(key)){if(r==null)continue;foreach(var n in r.GetSubKeyNames())using(var k=r.OpenSubKey(n)){if(k!=null&&k.GetValue("") is string)add(System.IO.Path.GetFileNameWithoutExtension(n),(string)k.GetValue(""));}}}catch{}
   // Stremio's ordinary user install location, plus standard Start-menu/app-path discovery.
   foreach(string p in new[]{Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Programs","LNV","Stremio-4","stremio.exe"),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Programs","Stremio","stremio.exe"),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"Stremio","stremio.exe")})add("Stremio",p);
   return items.Values.OrderBy(x=>x.Name,StringComparer.OrdinalIgnoreCase).ToList();
  }
 }
}
