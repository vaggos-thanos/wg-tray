// Root-only, per-profile network routing resources; legacy hook remains installed.
#define WGTRAY_TEST
#include "helper.cpp"
namespace {
const string IP="/usr/sbin/ip";
const vector<string> families={"-4","-6"};
string statePath(unsigned slot){auto suffix=to_string(slot)+".state";
 struct stat st{};
 auto old="/run/wgtray-network-"+suffix;
 return lstat(old.c_str(),&st)==0?old:"/run/wg-tray/network-"+suffix;}
string owner(unsigned slot){
 auto path=statePath(slot);Fd fd(open(path.c_str(),O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK));
 if(fd.n<0){if(errno==ENOENT)return {};fail("Cannot read network state");}
 struct stat st{};if(fstat(fd.n,&st)||!S_ISREG(st.st_mode)||st.st_uid!=0||(st.st_mode&0077)||st.st_size>32)fail("Unsafe network state");
 auto v=trim(readFd(fd.n,32));if(!validName(v))fail("Invalid network state");return v;
}
bool rulePresent(const string&f,unsigned slot){
 auto q=run(IP,{f,"rule","show"});if(q.code)fail("Cannot inspect policy rules");
 istringstream ls(q.out);string l;while(getline(ls,l))if(trim(l).rfind(routing::networkPriority(slot)+":",0)==0)return true;return false;
}
vector<string> args(const string&f,const string&op,unsigned slot){return {f,"rule",op,"priority",routing::networkPriority(slot),"not","fwmark",appstate::OuterMark,"lookup",routing::networkTable(slot)};}
void check(unsigned slot,const string&name,bool routes){
 if(!owner(slot).empty())fail("Network routing slot already occupied; disconnect its owner");
 for(const auto&f:families){
  if(rulePresent(f,slot))fail("Network rule priority already occupied");
  auto q=run(IP,{f,"-N","route","show","table",routing::networkTable(slot)});
  if(q.code&&q.code!=2)fail("Cannot inspect network table");
  if(routes&&!trim(q.out).empty())fail("Network routing table already occupied");
  if(!routes){istringstream ss(q.out);string l;while(getline(ss,l)){istringstream words(l);string token,dev;while(words>>token)if(token=="dev"){words>>dev;break;}if(dev!=name)fail("A different interface occupies the network table");}}
 }
}
}
int main(int argc,char**argv){
 try{
  if(geteuid()!=0||argc!=5)fail("Root-only network hook");
  const string op=argv[1],name=argv[2],mode=argv[3];if(!validName(name)||(mode!="networks-include"&&mode!="networks-bypass")||string(argv[4])!="0")fail("Invalid hook parameters");
  umask(077);setenv("LC_ALL","C",1);setenv("PATH","/usr/sbin:/usr/bin",1);
  if(!appstate::runtimeSafe()){
   if(access("/run/wg-tray",F_OK)!=0&&errno==ENOENT)fail("Routing runtime missing");
   fail("Unsafe routing runtime");
  }
  Fd lock(open("/run/wg-tray/network.lock",O_CREAT|O_RDWR|O_CLOEXEC|O_NOFOLLOW,0600));routingLock(lock);
  const auto slot=routing::networkSlot(name);const auto path=statePath(slot);
  if(op=="check")check(slot,name,true);
  else if(op=="up"){
   check(slot,name,false);if(!if_nametoindex(name.c_str()))fail("Tunnel interface missing");
   Fd fd(open(path.c_str(),O_CREAT|O_EXCL|O_WRONLY|O_NOFOLLOW|O_CLOEXEC,0600));if(fd.n<0)fail("Cannot reserve network resources");
   vector<string> installed;try{writeFd(fd.n,name+"\n");if(fsync(fd.n))fail("Cannot persist network state");for(const auto&f:families){if(run(IP,args(f,"add",slot)).code)fail("Cannot install network rule");installed.push_back(f);}}catch(...){bool clean=true;for(const auto&f:installed)if(run(IP,args(f,"del",slot)).code)clean=false;if(clean)unlink(path.c_str());throw;}
  }else if(op=="down"){
   auto n=owner(slot);if(n.empty())return 0;if(n!=name)fail("Network resources belong to another profile");
   for(const auto&f:families){if(rulePresent(f,slot)){if(run(IP,args(f,"del",slot)).code||rulePresent(f,slot))fail("Cannot clean up network rule; manual recovery required");}}
   if(unlink(path.c_str())!=0)fail("Cannot remove network state");
  }else fail("Unknown network hook operation");return 0;
 }catch(const exception&e){cerr<<"WG Tray network routing: "<<e.what()<<'\n';return 1;}
}
