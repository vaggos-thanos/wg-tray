using System;
using System.Diagnostics;
using System.IO;
using System.IO.MemoryMappedFiles;
using System.Security.Principal;
using System.Text;
using System.Linq;
using Microsoft.Win32;

namespace WGTray {
 public sealed partial class Backend {
  public const string PendingKey=@"Software\WGTray";
  public static string PendingScan(){
   using(var k=Registry.CurrentUser.OpenSubKey(PendingKey))return k==null?null:k.GetValue("PendingNames") as string;
  }
  public static void ClearPending(){
   using(var k=Registry.CurrentUser.CreateSubKey(PendingKey))k.DeleteValue("PendingNames",false);
  }
  public static string Discover(){
   string token=Guid.NewGuid().ToString("N");
   using(var map=MemoryMappedFile.CreateNew(@"Local\WGTray.Scan."+token,65536)){
    string script=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"Manage.ps1");
    var args=new[]{"-NoProfile","-NonInteractive","-ExecutionPolicy","RemoteSigned","-File",script,"-Action","Discover","-Name","scan","-UserSid",WindowsIdentity.GetCurrent().User.Value,"-ScanToken",token};
    var si=new ProcessStartInfo(PowerShell,String.Join(" ",args.Select(Quote))){UseShellExecute=true,Verb="runas",WindowStyle=ProcessWindowStyle.Hidden};
    using(var child=Process.Start(si)){
     if(child==null||!child.WaitForExit(60000)||child.ExitCode!=0)throw new Exception("WireGuard discovery failed. Retry with the same Windows administrator account or select your exported ZIP.");
    }
    using(var v=map.CreateViewAccessor(0,65536,MemoryMappedFileAccess.Read)){
     int len=v.ReadInt32(0);
     if(len<4||len>65531)throw new InvalidDataException("Invalid discovery response.");
     var bytes=new byte[len];v.ReadArray(4,bytes,0,len);return Encoding.ASCII.GetString(bytes);
    }
   }
  }
  public ImportResult Commit(ImportResult result){
   if(result.Added+result.Converted>0){
    SaveList(result.Profiles);
    Profiles=result.Profiles;
   }
   return result;
  }
  public ImportResult ImportFile(string path){
   Refresh();
   return Commit(ProfileImport.Load(Profiles,NativeExisting,path,Core.Protect));
  }
  public ImportResult Sync(string scan){
   return Commit(ProfileImport.Link(Profiles,scan??Discover()));
  }
 }
}
