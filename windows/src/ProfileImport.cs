using System;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using System.Collections.Generic;

namespace WGTray {
 public sealed class ImportResult {
  public List<Profile> Profiles;
  public int Added,Existing,Invalid,InUse,Converted;
  public string Summary(){
   return Added+" added · "+Converted+" made editable · "+Existing+" already present"+
    (InUse>0?"\n"+InUse+" in use or enrolled. Disconnect and unlink before importing an editable copy.":"")+
    (Invalid>0?"\n"+Invalid+" unsupported or invalid files skipped.":"");
  }
 }
 // The scanner supplies names only. A complete copy is only made from a
 // .conf or exported .zip explicitly selected by the user.
 public static class ProfileImport {
  public const int Limit=1024,FileLimit=262144,ArchiveLimit=16777216;
  public static bool OpaqueConflict(Profile a,Profile b){return a.Linked||b.Linked||Core.IsApps(a.Mode)||Core.IsApps(b.Mode);}
  public static ImportResult Link(IEnumerable<Profile> old,string inventory){
   if(inventory==null||inventory.Length>65531||!inventory.StartsWith("WG1\n",StringComparison.Ordinal))throw new InvalidDataException("Profile name scan did not finish. Retry in Settings.");
   var result=new ImportResult{Profiles=old.ToList()};
   var names=new HashSet<string>(result.Profiles.Select(x=>x.Name),StringComparer.OrdinalIgnoreCase);
   var discovered=inventory.Substring(4).Split(new[]{'\n'},StringSplitOptions.RemoveEmptyEntries);
   if(discovered.Length>Limit)throw new InvalidDataException("Too many profiles");
   foreach(string name in discovered){
    if(!Core.ValidName(name)){result.Invalid++;continue;}
    if(!names.Add(name)){result.Existing++;continue;}
    result.Profiles.Add(new Profile{Name=name,Linked=true});result.Added++;
   }
   return result;
  }
  static byte[] ReadBounded(Stream input,long size){
   if(size<1||size>FileLimit)throw new InvalidDataException("Unsupported configuration size");
   byte[] bytes=new byte[(int)size];int offset=0;
   while(offset<bytes.Length){
    int n=input.Read(bytes,offset,bytes.Length-offset);
    if(n==0)throw new InvalidDataException("Incomplete profile");
    offset+=n;
   }
   if(input.ReadByte()!=-1)throw new InvalidDataException("Unexpected file size");
   return bytes;
  }
  static string ReadConfig(Stream input,long size){
   var bytes=ReadBounded(input,size);
   try{return new UTF8Encoding(false,true).GetString(bytes).TrimStart('\uFEFF');}
   finally{Array.Clear(bytes,0,bytes.Length);}
  }
  public static ImportResult Load(IEnumerable<Profile> old,IEnumerable<string> services,string path,Func<string,string> protect){
   var result=new ImportResult{Profiles=old.ToList()};
   var busy=new HashSet<string>(services,StringComparer.OrdinalIgnoreCase);
   Action<string,Stream,long> add=(filename,stream,length)=>{
    if(filename.IndexOfAny(new[]{'/','\\',':'})>=0||!filename.EndsWith(".conf",StringComparison.OrdinalIgnoreCase)){result.Invalid++;return;}
    string name=filename.Substring(0,filename.Length-5);
    if(!Core.ValidName(name)){result.Invalid++;return;}
    var match=result.Profiles.FirstOrDefault(x=>x.Name.Equals(name,StringComparison.OrdinalIgnoreCase));
    if(match!=null&&!match.Linked){result.Existing++;return;}
    if(busy.Contains(name)||(match!=null&&(match.Boot||match.Login||!String.IsNullOrEmpty(match.InstalledHash)))){result.InUse++;return;}
    string text;
    try{ text=ReadConfig(stream,length);Core.Validate(text); }
    catch(Exception){result.Invalid++;return;}
    var copy=new Profile{Name=name,Original=protect(text)};
    if(match!=null){result.Profiles[result.Profiles.IndexOf(match)]=copy;result.Converted++;}
    else{result.Profiles.Add(copy);result.Added++;}
   };
   using(var file=File.OpenRead(path)){
    if(path.EndsWith(".zip",StringComparison.OrdinalIgnoreCase)){
     if(file.Length>ArchiveLimit)throw new InvalidDataException("Export ZIP exceeds 16 MiB.");
     using(var zip=new ZipArchive(file,ZipArchiveMode.Read)){
      if(zip.Entries.Count>Limit)throw new InvalidDataException("Too many ZIP entries.");
      long total=0;
      foreach(var entry in zip.Entries){
       if(!entry.FullName.EndsWith(".conf",StringComparison.OrdinalIgnoreCase))continue;
       if(entry.Length<1||entry.Length>FileLimit||entry.FullName!=entry.Name){result.Invalid++;continue;}
       total+=entry.Length;
       if(total>ArchiveLimit)throw new InvalidDataException("Export exceeds 16 MiB expanded.");
       using(var content=entry.Open())add(entry.FullName,content,entry.Length);
      }
     }
    }else add(Path.GetFileName(path),file,file.Length);
   }
   if(result.Added+result.Existing+result.InUse+result.Invalid+result.Converted==0)throw new InvalidDataException("No .conf entries found in this ZIP.");
   return result;
  }
 }
}
