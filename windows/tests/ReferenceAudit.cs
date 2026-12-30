using System;
using System.IO;
using System.Collections.Generic;
using Mono.Cecil;

// Never allow the build machine's GAC to stand in for the Windows target.
sealed class OnlyNet48:IAssemblyResolver {
 readonly string root;
 readonly Dictionary<string,AssemblyDefinition> assemblies=new Dictionary<string,AssemblyDefinition>();
 public OnlyNet48(string root){this.root=root;}
 public AssemblyDefinition Resolve(AssemblyNameReference name){return Resolve(name,null);}
 public AssemblyDefinition Resolve(AssemblyNameReference name,ReaderParameters ignored){
  AssemblyDefinition a;
  if(!assemblies.TryGetValue(name.Name,out a)){
   string file=Path.Combine(root,name.Name+".dll");
   a=AssemblyDefinition.ReadAssembly(file,new ReaderParameters{AssemblyResolver=this});

   assemblies.Add(name.Name,a);
  }
  return a;
 }
 public void Dispose(){foreach(var a in assemblies.Values)a.Dispose();}
}
class Audit {
 static int Main(string[] args){
  int bad=0,types=0,members=0;
  using(var resolver=new OnlyNet48(args[0]))
  using(var exe=ModuleDefinition.ReadModule(args[1],new ReaderParameters{AssemblyResolver=resolver})){
   foreach(var asm in exe.AssemblyReferences)if(resolver.Resolve(asm).Name.FullName!=asm.FullName){bad++;Console.WriteLine("Assembly version mismatch: "+asm.FullName);}
   foreach(var t in exe.GetTypeReferences()){
    types++;
    if(t.FullName.Contains("Collections.Generic.Queue"))Console.WriteLine("Queue scope: "+t.Scope.Name);
    if(t.Resolve()==null){Console.WriteLine("Unresolved type: "+t.FullName+" in "+t.Scope.Name);bad++;}
   }
   foreach(var m in exe.GetMemberReferences()){
    if(m.DeclaringType.IsArray)continue;
    members++;
    if(m.Resolve()==null){Console.WriteLine("Unresolved member: "+m.FullName);bad++;}
   }
  }
  Console.WriteLine("{0}: {1} types, {2} members, {3} failures",args[1],types,members,bad);return bad==0?0:1;
 }
}
