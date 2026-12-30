// Fixed root-only wg-quick hooks for explicit cgroup-scoped application launches.
#define WGTRAY_TEST
#include "helper.cpp"
#include "appstate.h"
#include <charconv>
namespace {
const string IP="/usr/sbin/ip", NFT="/usr/sbin/nft";
const vector<string> families={"-4","-6"};
const vector<string> nfFamilies={"ip","ip6"};
const vector<string> nfTables={"wgtrayapp4","wgtrayapp6"};
void must(const string&exe,const vector<string>&args,const string&err){if(run(exe,args).code)fail(err);}
bool existsTable(size_t i){return run(NFT,{"list","table",nfFamilies[i],nfTables[i]}).code==0;}
bool reservedRule(const string&family){
 auto q=run(IP,{family,"rule","show"});if(q.code)fail("Cannot inspect routing rules");
 istringstream ls(q.out);string l;while(getline(ls,l)){l=trim(l);if(l.rfind(string(appstate::Priority)+":",0)==0||l.rfind(string(appstate::RejectPriority)+":",0)==0)return true;}return false;
}
void preflight(bool checkRoutes,const string&mode,unsigned uid){
 if(routing::appMode(mode)&&(access("/sys/fs/cgroup/cgroup.controllers",F_OK)!=0||!appstate::inode(uid)))fail("User routing slice is not active (start wgtrayapps.slice in the local session)");
 if(access(IP.c_str(),X_OK)!=0||(routing::appMode(mode)&&access(NFT.c_str(),X_OK)!=0))fail("iproute2/nftables is missing");
 if(access(appstate::statePath(),F_OK)==0)fail("Another WG Tray split-routing session exists; disconnect it first");
 for(size_t i=0;i<2;++i){if((routing::appMode(mode)&&existsTable(i))||reservedRule(families[i]))fail("WG Tray routing resources already in use");
 if(checkRoutes&&mode!="apps-bypass"){auto q=run(IP,{families[i],"-N","route","show","table",routing::appMode(mode)?appstate::Table:appstate::NetTable});if(!trim(q.out).empty())fail("Dedicated routing table already in use");}}
}
vector<string> ruleArgs(const string&f,const string&verb,const string&mode,bool reject){
 if(!routing::appMode(mode))return {f,"rule",verb,"priority",appstate::Priority,"not","fwmark",appstate::OuterMark,"lookup",appstate::NetTable};
 vector<string> v{f,"rule",verb,"priority",reject?appstate::RejectPriority:appstate::Priority,"fwmark",appstate::Mark};
 if(reject)v.push_back("unreachable");else {v.push_back("lookup");v.push_back(mode=="apps-include"?appstate::Table:"main");}return v;
}
bool cleanup(const string&mode){
 bool ok=true;for(size_t i=0;routing::appMode(mode)&&i<2;++i)if(existsTable(i)&&run(NFT,{"delete","table",nfFamilies[i],nfTables[i]}).code)ok=false;
 for(const auto&f:families){run(IP,ruleArgs(f,"del",mode,false));if(routing::appMode(mode))run(IP,ruleArgs(f,"del",mode,true));if(reservedRule(f))ok=false;}
 if(ok&&unlink(appstate::statePath())!=0&&errno!=ENOENT)ok=false;
 return ok;
}
void installRules(const string&name,const string&mode,unsigned uid){
 const auto cg=routing::appMode(mode)?appstate::inode(uid):0;if(routing::appMode(mode)&&!cg)fail("Application scope is unavailable");
 Fd state(open(appstate::statePath(),O_CREAT|O_EXCL|O_WRONLY|O_NOFOLLOW|O_CLOEXEC,0600));
 if(state.n<0)fail("Routing state already exists");
 try{
  writeFd(state.n,name+" "+mode+" "+to_string(uid)+" "+to_string(cg)+"\n");if(fsync(state.n))fail("Cannot save routing state");
  for(const auto&f:families){if(routing::appMode(mode))must(IP,ruleArgs(f,"add",mode,true),"Cannot install application reject-fallback rule");must(IP,ruleArgs(f,"add",mode,false),"Cannot install application routing rule");}
  if(!routing::appMode(mode))return;
  string rules;
  for(size_t i=0;i<2;++i){
   const auto t=nfFamilies[i]+" "+nfTables[i];
   rules+="add table "+t+"\n";
   rules+="add chain "+t+" classify { type route hook output priority mangle; policy accept; }\n";
   rules+="add rule "+t+" classify socket cgroupv2 level 4 \""+appstate::path(uid)+"\" meta mark 0 meta mark set "+appstate::Mark+"\n";
   // OUTPUT still exposes the interface from the first route lookup.
   // Check the final egress after rerouting. Keep the reject policy rule.
   const string tunnel="\""+name+"\"";
   const string others="!= { "+tunnel+", \"lo\" }";
   const bool include=mode=="apps-include";
   const string marked=string(" meta mark ")+appstate::Mark+" oifname ";
   rules+="add chain "+t+" verify { type filter hook postrouting priority filter; policy accept; }\n";
   rules+="add rule "+t+" verify"+marked+(include?others:tunnel)+" counter drop\n";
   // A local TCP socket may already have the first route's source address.
   // Translate only WG Tray's marked traffic on the intended egress.
   rules+="add chain "+t+" app_snat { type nat hook postrouting priority srcnat - 1; policy accept; }\n";
   rules+="add rule "+t+" app_snat"+marked+(include?tunnel:others)+" counter masquerade\n";
  }
  char tmp[]="/run/wg-tray/nft-XXXXXX";Fd f(mkstemp(tmp));if(f.n<0)fail("Cannot create nft transaction");
  try{writeFd(f.n,rules);must(NFT,{"-c","-f",tmp},"nftables cgroup match is unsupported or conflicts with current rules");must(NFT,{"-f",tmp},"Cannot install application classifier");unlink(tmp);}catch(...){unlink(tmp);throw;}
  if(appstate::inode(uid)!=cg)fail("User scope changed during activation");
 }catch(...){if(!cleanup(mode))fail("Routing activation failed and cleanup incomplete; inspect reserved WG Tray resources");throw;}
}
}
int main(int argc,char**argv){
 try{
  if(geteuid()!=0||argc!=5)fail("Root-only hook; expected operation, profile, mode, UID");
  const string op=argv[1],name=argv[2],mode=argv[3],u=argv[4];unsigned uid=0;
  auto p=from_chars(u.data(),u.data()+u.size(),uid);
  if(!validName(name)||(!routing::modeValid(mode)||mode=="original")||p.ec!=errc{}||p.ptr!=u.data()+u.size()||(routing::appMode(mode)?uid==0:uid!=0))fail("Invalid hook parameters");
  umask(077);setenv("LC_ALL","C",1);setenv("PATH","/usr/sbin:/usr/bin",1);
  if(!appstate::runtimeSafe()){
   if(access("/run/wg-tray",F_OK)!=0&&errno==ENOENT)fail("Routing runtime missing");
   fail("Unsafe routing runtime");
  }
  Fd lock(open(appstate::Lock,O_CREAT|O_RDWR|O_CLOEXEC|O_NOFOLLOW,0600));routingLock(lock);
  if(op=="check"){preflight(true,mode,uid);}
  else if(op=="up"){if(!if_nametoindex(name.c_str()))fail("Tunnel interface missing");preflight(false,mode,uid);installRules(name,mode,uid);}
  else if(op=="down"){auto s=appstate::read();if(!s.valid){if(access(appstate::statePath(),F_OK)==0)fail("Invalid routing state; manual recovery required");return 0;}if(s.name!=name||s.mode!=mode||s.uid!=uid)fail("Routing state belongs to another profile");if(!cleanup(mode))fail("Application routing cleanup incomplete");}
  else fail("Unknown hook operation");
  return 0;
 }catch(const exception&e){cerr<<"WG Tray routing: "<<e.what()<<'\n';return 1;}
}
