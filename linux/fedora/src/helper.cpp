// Root-only, one-shot helper. No shell, no user-controlled executable/path.
#include <algorithm>
#include <arpa/inet.h>
#include <cerrno>
#include <chrono>
#include <cstring>
#include <fcntl.h>
#include <filesystem>
#include <ifaddrs.h>
#include <iostream>
#include <map>
#include <net/if.h>
#include <regex>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>
#include "routing.h"
#include "appstate.h"
using namespace std;
namespace fs=std::filesystem;
constexpr size_t MaxConfig=256*1024;
constexpr const char *Dir="/etc/wireguard";
struct Fd {int n; explicit Fd(int x):n(x){} ~Fd(){if(n>=0)close(n);} Fd(const Fd&)=delete;};
[[noreturn]] void fail(const string& s){throw runtime_error(s);}
bool validName(const string& s){return regex_match(s,regex("[A-Za-z0-9_][A-Za-z0-9_.+=-]{0,14}"));}
string trim(string s){auto a=s.find_first_not_of(" \t\r\n"); if(a==string::npos)return {}; return s.substr(a,s.find_last_not_of(" \t\r\n")-a+1);}
string json(const string& s){string r="\""; const char *h="0123456789abcdef"; for(unsigned char c:s){if(c=='"'||c=='\\'){r+='\\';r+=c;}else if(c<32){r+="\\u00";r+=h[c>>4];r+=h[c&15];}else r+=c;}return r+'"';}
string base64(const string& s){static const char* t="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";string out;out.reserve((s.size()+2)/3*4);for(size_t i=0;i<s.size();i+=3){unsigned a=(unsigned char)s[i],b=i+1<s.size()?(unsigned char)s[i+1]:0,c=i+2<s.size()?(unsigned char)s[i+2]:0;unsigned v=(a<<16)|(b<<8)|c;out+=t[(v>>18)&63];out+=t[(v>>12)&63];out+=i+1<s.size()?t[(v>>6)&63]:'=';out+=i+2<s.size()?t[v&63]:'=';}return out;}
string readFd(int fd,size_t cap){string s; char b[8192]; for(;;){ssize_t n=read(fd,b,sizeof b);if(n<0&&errno==EINTR)continue;if(n<0)fail("Read failed");if(!n)return s;if(s.size()+size_t(n)>cap)fail("Input exceeds limit");s.append(b,n);}}
void writeFd(int fd,const string& s){size_t off=0;while(off<s.size()){ssize_t n=write(fd,s.data()+off,s.size()-off);if(n<0&&errno==EINTR)continue;if(n<=0)fail("Write failed");off+=n;}}
struct Result{int code;string out;};
Result run(const string& exe,const vector<string>& args){int p[2];if(pipe2(p,O_CLOEXEC))fail("Pipe failed");Fd in(p[0]),out(p[1]);pid_t pid=fork();if(pid<0)fail("Fork failed");if(pid==0){int null=open("/dev/null",O_RDWR);if(null<0)_exit(126);dup2(null,0);dup2(out.n,1);dup2(null,2);if(null>2)close(null);close(in.n);close(out.n);vector<char*> av{const_cast<char*>(exe.c_str())};for(const auto& a:args)av.push_back(const_cast<char*>(a.c_str()));av.push_back(nullptr);execv(exe.c_str(),av.data());_exit(127);}close(out.n);out.n=-1;string s;try{s=readFd(in.n,4*1024*1024);}catch(...){kill(pid,SIGKILL);int st;while(waitpid(pid,&st,0)<0&&errno==EINTR){}throw;}int st=0;pid_t w;do{w=waitpid(pid,&st,0);}while(w<0&&errno==EINTR);return {w<0?125:WIFEXITED(st)?WEXITSTATUS(st):125,s};}
const string WG="/usr/bin/wg", QUICK="/usr/bin/wg-quick", SYSTEM="/usr/bin/systemctl";
set<string> activeNames(){auto r=run(WG,{"show","interfaces"});if(r.code)fail("Cannot query WireGuard interfaces");istringstream ss(r.out);set<string> v;string n;while(ss>>n)v.insert(n);return v;}
string revision(const struct stat& st){return to_string(st.st_dev)+":"+to_string(st.st_ino)+":"+to_string(st.st_size)+":"+to_string(st.st_mtim.tv_sec)+":"+to_string(st.st_mtim.tv_nsec)+":"+to_string(st.st_ctim.tv_sec)+":"+to_string(st.st_ctim.tv_nsec);}
struct Config {string content,rev;};
Config load(int d,const string& name){if(!validName(name))fail("Invalid interface name");Fd f(openat(d,(name+".conf").c_str(),O_RDONLY|O_CLOEXEC|O_NOFOLLOW|O_NONBLOCK));if(f.n<0)fail("Profile missing or inaccessible");struct stat st{};if(fstat(f.n,&st)||!S_ISREG(st.st_mode)||st.st_uid!=0||(st.st_mode&0077)||st.st_nlink!=1)fail("Profile must be a root-owned regular file with no group/other access");if(st.st_size<0||size_t(st.st_size)>MaxConfig)fail("Configuration too large");return {readFd(f.n,MaxConfig),revision(st)};}
struct Meta {string addresses,routes,table;bool hooks=false;};
void append(string& s,const string& x){if(x.empty())return;if(!s.empty())s+=", ";s+=x;}
Meta metadata(const string& s){Meta m;istringstream ss(s);string l,section;while(getline(ss,l)){auto pos=l.find('#');if(pos!=string::npos)l.resize(pos);l=trim(l);if(l.empty())continue;if(l.front()=='['){section=l;transform(section.begin(),section.end(),section.begin(),[](unsigned char c){return tolower(c);});continue;}auto e=l.find('=');if(e==string::npos)continue;string k=trim(l.substr(0,e)),v=trim(l.substr(e+1));transform(k.begin(),k.end(),k.begin(),[](unsigned char c){return tolower(c);});if(section=="[interface]"){if(k=="address")append(m.addresses,v);if(k=="table")m.table=v;if(k=="preup"||k=="postup"||k=="predown"||k=="postdown")m.hooks=true;}if(section=="[peer]"&&k=="allowedips")append(m.routes,v);}return m;}
bool basicValid(const string& s){if(s.empty()||s.size()>MaxConfig||s.find('\0')!=string::npos)return false;istringstream ss(s);string l;int interfaces=0;bool seen=false;while(getline(ss,l)){l=trim(l.substr(0,l.find('#')));if(l.empty())continue;if(l[0]=='['){string low=l;transform(low.begin(),low.end(),low.begin(),[](unsigned char c){return tolower(c);});if(low=="[interface]"){if(seen||++interfaces!=1)return false;seen=true;}else if(low=="[peer]"){if(!seen)return false;}else return false;}else if(!seen||l.find('=')==string::npos||trim(l.substr(0,l.find('='))).empty())return false;}return interfaces==1;}
struct Cidr{int family=0,bits=0;unsigned char bytes[16]{};};
vector<Cidr> cidrs(string s){replace(s.begin(),s.end(),',',' ');istringstream ss(s);vector<Cidr> out;string t;while(ss>>t){auto p=t.find('/');if(p==string::npos)continue;Cidr c;c.family=t.find(':')==string::npos?AF_INET:AF_INET6;try{string bits=t.substr(p+1);size_t consumed=0;c.bits=stoi(bits,&consumed);if(consumed!=bits.size())continue;}catch(...){continue;}if(c.bits<0||c.bits>(c.family==AF_INET?32:128)||inet_pton(c.family,t.substr(0,p).c_str(),c.bytes)!=1)continue;out.push_back(c);}return out;}
bool overlaps(const Cidr& a,const Cidr& b){if(a.family!=b.family)return false;int n=min(a.bits,b.bits);for(int i=0;i<n;i++)if((a.bytes[i/8]&(128>>(i%8)))!=(b.bytes[i/8]&(128>>(i%8))))return false;return true;}
bool overlap(const string& a,const string& b){for(auto x:cidrs(a))for(auto y:cidrs(b))if(overlaps(x,y))return true;return false;}
// Upstream wg-quick@.service executes wg-quick using the literal %i instance.
string literalUnit(const string& n){return "wg-quick@"+n+".service";}
bool unitSafe(const string& n){return n.find_first_of("+=")==string::npos;}
// No command output is returned to the desktop. Match only fixed descriptions.
string activationReason(const string& log){
 const pair<const char*,const char*> reasons[]={
  {"Routing lock permission denied","Cannot open the routing lock. Check the runtime directory and SELinux."},
  {"Routing runtime missing","Routing directory missing. Reinstall the WG Tray package."},
  {"Unsafe routing runtime","Unsafe routing directory. Check root ownership and permissions."},
  {"Unsafe routing lock","Unsafe lock file. Check root ownership, type and permissions."},
  {"Routing lock busy","Another routing operation is running. Try again shortly."},
  {"Cannot acquire routing lock","Cannot acquire the routing lock. Check the runtime directory."},
  {"Cannot acquire network routing lock","Cannot acquire the network routing lock."},
  {"User routing slice is not active","Routing group is inactive. Reopen WG Tray in your desktop session."},
  {"WG Tray routing resources already in use","Routing priorities or nftables tables are in use."},
  {"Dedicated routing table already in use","The split tunnel routing table is in use."},
  {"nftables cgroup match","nftables could not verify the app routing rules."},
  {"Cannot install application classifier","nftables rejected app classification."},
  {"Cannot install application reject-fallback rule","Could not install the app fallback rule."},
  {"Cannot install application routing rule","Could not install the app routing rule."},
  {"RTNETLINK answers: File exists","A network address, interface or route already exists."},
  {"Temporary failure in name resolution","Could not resolve the VPN endpoint."},
  {"Key is not the correct length or format","Check the WireGuard key format locally."},
  {"Line unrecognized","WireGuard rejected a configuration line."},
  {"Permission denied","Permission denied during activation. Check system policy."}
 };
 for(const auto& item:reasons)if(log.find(item.first)!=string::npos)return item.second;
 return "Check the local wg-quick journal for this tunnel.";
}
string activationFailure(const string& unit,long long started){
 string reason=activationReason("");
 try{
  auto r=run("/usr/bin/journalctl",{"--quiet","--no-pager","-b","-u",unit,"--since=@"+to_string(started),"-n","40","-o","cat"});
  if(!r.code)reason=activationReason(r.out);
 }catch(const exception&){}
 return "Activation failed. "+reason;
}
[[maybe_unused]] void routingLock(Fd& fd){
 if(fd.n<0){
  if(errno==EACCES||errno==EPERM)fail("Routing lock permission denied");
  if(errno==ENOENT)fail("Routing runtime missing");
  if(errno==ELOOP)fail("Unsafe routing lock");
  fail("Cannot acquire routing lock (open errno "+to_string(errno)+")");
 }
 struct stat st{};
 if(fstat(fd.n,&st)||!S_ISREG(st.st_mode)||st.st_uid!=0||st.st_nlink!=1||(st.st_mode&0077))fail("Unsafe routing lock");
 while(flock(fd.n,LOCK_EX)){
  if(errno==EINTR)continue;
  if(errno==EACCES||errno==EPERM)fail("Routing lock permission denied");
  fail("Cannot acquire routing lock (flock errno "+to_string(errno)+")");
 }
}
bool enabled(const string& n){if(!unitSafe(n))return false;error_code ec;return fs::is_symlink(fs::path("/etc/systemd/system/multi-user.target.wants")/literalUnit(n),ec)||fs::is_symlink(fs::path("/etc/systemd/system/wg-quick.target.wants")/literalUnit(n),ec);}
struct Stat {unsigned long long rx=0,tx=0,handshake=0;string routes,endpoints;int peers=0,handshaken=0;};
map<string,Stat> stats(){map<string,Stat> st;for(auto mode:{"latest-handshakes","transfer","allowed-ips","endpoints"}){auto r=run(WG,{"show","all",mode});if(r.code)fail("WireGuard statistics unavailable");istringstream ls(r.out);string line;while(getline(ls,line)){istringstream ss(line);string n,key;if(!(ss>>n>>key))continue;auto& v=st[n];if(string(mode)=="latest-handshakes"){unsigned long long t=0;if(ss>>t){v.peers++;if(t)v.handshaken++;v.handshake=max(v.handshake,t);}}else if(string(mode)=="transfer"){unsigned long long a=0,b=0;if(ss>>a>>b){v.rx+=a;v.tx+=b;}}else{string x;getline(ss,x);if(string(mode)=="allowed-ips")append(v.routes,trim(x));else append(v.endpoints,trim(x));}}}return st;}
map<string,string> addresses(){map<string,string> result;struct ifaddrs *list=nullptr;if(getifaddrs(&list))return result;for(auto p=list;p;p=p->ifa_next){if(!p->ifa_addr||!p->ifa_netmask)continue;int f=p->ifa_addr->sa_family;if(f!=AF_INET&&f!=AF_INET6)continue;const void* ip=f==AF_INET?(const void*)&((sockaddr_in*)p->ifa_addr)->sin_addr:(const void*)&((sockaddr_in6*)p->ifa_addr)->sin6_addr;const unsigned char* mask=f==AF_INET?(const unsigned char*)&((sockaddr_in*)p->ifa_netmask)->sin_addr:(const unsigned char*)&((sockaddr_in6*)p->ifa_netmask)->sin6_addr;char b[INET6_ADDRSTRLEN];if(!inet_ntop(f,ip,b,sizeof b))continue;int bits=0;for(int i=0;i<(f==AF_INET?4:16);i++)bits+=__builtin_popcount(mask[i]);append(result[p->ifa_name],string(b)+"/"+to_string(bits));}freeifaddrs(list);return result;}
// Verify live classifier/rules, not just the ownership marker (firewall reloads can remove rules).
bool appRulesReady(const appstate::StateInfo&a){
 if(!appstate::ready(a))return false;
 for(const auto&f:vector<string>{"-4","-6"}){
  auto r=run("/usr/sbin/ip",{f,"rule","show"});if(r.code)return false;
  bool lookup=false,reject=false;istringstream ss(r.out);string l;
  while(getline(ss,l)){l=trim(l);if(l.find(appstate::Mark)==string::npos)continue;
   if(l.rfind(string(appstate::Priority)+":",0)==0&&l.find("lookup")!=string::npos)lookup=true;
   if(l.rfind(string(appstate::RejectPriority)+":",0)==0&&l.find("unreachable")!=string::npos)reject=true;
  }if(!lookup||!reject)return false;
 }
 for(const auto&f:vector<string>{"ip","ip6"}){
  auto r=run("/usr/sbin/nft",{"list","table",f,f=="ip"?"wgtrayapp4":"wgtrayapp6"});
  if(r.code||r.out.find("socket cgroupv2")==string::npos||r.out.find(appstate::path(a.uid))==string::npos||r.out.find(appstate::Mark)==string::npos||
     r.out.find("type filter hook postrouting")==string::npos||r.out.find("chain app_snat")==string::npos||
     r.out.find("masquerade")==string::npos)return false;
 }
 return true;
}
void snapshot(int d){auto active=activeNames();auto st=stats();auto ips=addresses();set<string> names=active;for(const auto& f:fs::directory_iterator(Dir)){auto p=f.path();if(p.extension()==".conf"&&validName(p.stem().string()))names.insert(p.stem().string());}map<string,Meta> meta;map<string,bool> managed,blocked,hasDns;map<string,int> routeSlots;map<string,string> rev,routeMode,routeRules,routeUid,routeLabel,routeError;auto app=appstate::read();const bool appReady=active.count(app.name)&&appRulesReady(app);for(auto& n:names){struct stat x{};managed[n]=fstatat(d,(n+".conf").c_str(),&x,AT_SYMLINK_NOFOLLOW)==0;if(managed[n])try{auto c=load(d,n);meta[n]=metadata(c.content);rev[n]=c.rev;try{auto info=routing::decode(c.content);routeSlots[n]=info.slot;routeMode[n]=info.mode;routeRules[n]=info.rules;routeUid[n]=info.uid;routeLabel[n]=routing::label(routing::decode(info.base));auto a=routing::analyze(info.base);hasDns[n]=a.hasDns;if(!info.managed&&(a.custom||a.save))routeError[n]="Custom routing, hooks or SaveConfig: use manual configuration";}catch(const exception&e){routeError[n]=e.what();}}catch(...){blocked[n]=true;}}cout<<"{\"profiles\":[";bool first=true;for(auto& n:names){if(!first)cout<<',';first=false;auto m=meta[n];auto s=st[n];bool a=active.count(n);string conflict,startupConflict;for(auto& other:names){if(other==n)continue;const auto otherRoutes=active.count(other)?st[other].routes:meta[other].routes;const bool legacy=routeMode[n]!="original"&&!routeMode[n].empty()&&routeSlots[n]<0;
 const bool otherLegacy=routeMode[other]!="original"&&!routeMode[other].empty()&&routeSlots[other]<0;
 const bool slotCollision=routeSlots.count(n)&&routeSlots.count(other)&&routeSlots[n]>=0&&routeSlots[n]==routeSlots[other];
 const bool clash=(m.table!="off"&&meta[other].table!="off"&&(overlap(a?s.routes:m.routes,otherRoutes)||overlap(a?ips[n]:m.addresses,active.count(other)?ips[other]:meta[other].addresses)))||(legacy&&otherLegacy)||slotCollision||((routing::appMode(routeMode[n])||routing::appMode(routeMode[other]))&&(routeMode[n]=="apps-bypass"||routeMode[other]=="apps-bypass"));
 if(clash&&active.count(other))append(conflict,other);
 if(clash&&enabled(other))append(startupConflict,other);
 }cout<<"{\"name\":"<<json(n)<<",\"active\":"<<(a?"true":"false")<<",\"managed\":"<<(managed[n]?"true":"false")<<",\"blocked\":"<<(blocked[n]?"true":"false")<<",\"autostart\":"<<(enabled(n)?"true":"false")<<",\"autostartSupported\":"<<(unitSafe(n)?"true":"false")<<",\"hooks\":"<<(m.hooks?"true":"false")<<",\"revision\":"<<json(rev[n])<<",\"hasProfileDns\":"<<(hasDns[n]?"true":"false")<<",\"routingMode\":"<<json(routeMode[n].empty()?"original":routeMode[n])<<",\"routingRules\":"<<json(routeRules[n])<<",\"routingLabel\":"<<json(routeLabel[n])<<",\"routingError\":"<<json(routeError[n])<<",\"routingUid\":"<<json(routeUid[n])<<",\"appScopeReady\":"<<((a&&app.name==n&&app.mode==routeMode[n]&&appReady)?"true":"false")<<",\"appScopeInode\":"<<json(app.name==n?to_string(app.cg):"")<<",\"addresses\":"<<json(a?ips[n]:m.addresses)<<",\"routes\":"<<json(a?s.routes:m.routes)<<",\"endpoints\":"<<json(s.endpoints)<<",\"conflicts\":"<<json(conflict)<<",\"startupConflicts\":"<<json(startupConflict)<<",\"legacyRouting\":"<<((routeSlots.count(n)&&routeSlots[n]<0&&!routeMode[n].empty()&&routeMode[n]!="original"&&!routing::appMode(routeMode[n]))?"true":"false")<<",\"rx\":"<<json(to_string(s.rx))<<",\"tx\":"<<json(to_string(s.tx))<<",\"handshake\":"<<s.handshake<<",\"peers\":"<<s.peers<<",\"handshaken\":"<<s.handshaken<<'}';}cout<<"]}\n";}
void atomicSave(int d,const string& n,const string& s,bool create,const string& expected){if(!basicValid(s))fail("Invalid configuration structure (full WireGuard validation occurs on activation)");if(activeNames().count(n))fail("Disconnect the tunnel before editing");string name=n+".conf";if(!create&&load(d,n).rev!=expected)fail("Profile changed externally; reopen it before saving");string tmp=".wgtray-"+to_string(getpid())+"-"+to_string(chrono::steady_clock::now().time_since_epoch().count());Fd f(openat(d,tmp.c_str(),O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC,0600));if(f.n<0)fail("Cannot create temporary file");try{writeFd(f.n,s);if(fsync(f.n))fail("Cannot sync configuration");if(!create&&load(d,n).rev!=expected)fail("Profile changed externally; reopen it before saving");int rc=create?int(syscall(SYS_renameat2,d,tmp.c_str(),d,name.c_str(),1 /* RENAME_NOREPLACE */)):renameat(d,tmp.c_str(),d,name.c_str());if(rc)fail(create?"Profile already exists or could not be created":"Cannot replace configuration");if(fsync(d))fail("Configuration renamed but directory sync failed; refresh before retrying");}catch(...){unlinkat(d,tmp.c_str(),0);throw;}}
void manage(int d,const vector<string>& v){if(v.size()<2||!validName(v[1]))fail("Invalid command or interface name");const auto& op=v[0];const auto& n=v[1];if((op=="read"||op=="edit")&&v.size()==2){auto c=load(d,n);if(op=="edit")c.content=routing::decode(c.content).base;cout<<"{\"content\":"<<json(base64(c.content))<<",\"revision\":"<<json(c.rev)<<"}\n";return;}if(op=="save-edit"&&(v.size()==3||(v.size()==4&&v[3]=="--store-dns"))){
 auto c=load(d,n);
 if(c.rev!=v[2])fail("Profile changed externally. Reopen Edit config before saving.");
 if(activeNames().count(n))fail("Disconnect the tunnel before saving.");
 auto draft=readFd(0,MaxConfig);
 if(!basicValid(draft))fail("Invalid WireGuard configuration structure.");
 auto content=routing::applyEdit(c.content,draft,n,v.size()==4);
 atomicSave(d,n,content,false,c.rev);
 }else if(op=="routing"&&(v.size()==4||(v.size()==5&&v[4]=="--store-dns"))){
 auto c=load(d,n);if(c.rev!=v[3])fail("Profile changed externally; refresh before saving");
 if(activeNames().count(n))fail("Disconnect the tunnel before changing routing");
 unsigned uid=0;const char* u=getenv("PKEXEC_UID");if(u){string x=u;auto p=from_chars(x.data(),x.data()+x.size(),uid);if(p.ec!=errc{}||p.ptr!=x.data()+x.size())uid=0;}
 if(routing::appMode(v[2])&&enabled(n))fail("Disable tunnel autostart before application routing");
 auto content=routing::transform(c.content,v[2],readFd(0,32768),uid,n,v.size()==5);
 atomicSave(d,n,content,false,c.rev);
 }else if(op=="create"&&v.size()==2){atomicSave(d,n,readFd(0,MaxConfig),true,{});}else if(op=="save"&&v.size()==3){if(routing::decode(load(d,n).content).managed)fail("Reopen WG Tray to edit a split profile");atomicSave(d,n,readFd(0,MaxConfig),false,v[2]);}else if(v.size()==2&&(op=="up"||op=="down"||op=="enable"||op=="disable"||op=="delete")){load(d,n);bool a=activeNames().count(n);bool safe=unitSafe(n);string u=literalUnit(n);if(op=="up"&&!a){auto route=routing::decode(load(d,n).content);if(route.slot>=0&&unsigned(route.slot)!=routing::networkSlot(n))fail("Network routing slot does not match profile; resave routing");if(route.managed&&route.slot<0){auto state=appstate::read();if(state.valid||access(appstate::statePath(),F_OK)==0)fail("Another split-routing session is active or needs cleanup; disconnect it first");if(routing::appMode(route.mode)){unsigned uid=0;auto v=route.uid;auto p=from_chars(v.data(),v.data()+v.size(),uid);if(p.ec!=errc{}||!appstate::inode(uid))fail("Application routing group is missing; start from the local desktop");}}if(if_nametoindex(n.c_str()))fail("A non-WireGuard interface already has this name");if(safe&&run(SYSTEM,{"is-active","--quiet",u}).code==0)fail("systemd unit is active but interface is missing; stop/reset it in terminal first");auto started=chrono::system_clock::to_time_t(chrono::system_clock::now());auto r=safe?run(SYSTEM,{"start",u}):run(QUICK,{"up",n});if(r.code||!activeNames().count(n))fail(safe?activationFailure(u,started):"Activation failed. Inspect wg-quick locally.");}else if(op=="down"&&a){auto r=safe&&run(SYSTEM,{"is-active","--quiet",u}).code==0?run(SYSTEM,{"stop",u}):run(QUICK,{"down",n});if(r.code||activeNames().count(n))fail("Deactivation failed. Inspect wg-quick/systemd locally");}else if(op=="enable"||op=="disable"){if(op=="enable"&&routing::appMode(routing::decode(load(d,n).content).mode))fail("Application routing requires a user session; boot autostart is disabled");if(!safe)fail("Autostart unsupported for this interface name");if(run(SYSTEM,{op,u}).code)fail("Unable to change autostart");}else if(op=="delete"){if(a)fail("Disconnect before deleting");if(safe&&(enabled(n)||run(SYSTEM,{"is-active","--quiet",u}).code==0))fail("Disable autostart and stop the unit before deleting");if(unlinkat(d,(n+".conf").c_str(),0))fail("Delete failed");if(fsync(d))fail("Deleted but directory sync failed; refresh");}}else fail("Unsupported operation");cout<<"{\"ok\":true}\n";}
#ifndef WGTRAY_TEST
int main(int argc,char**argv){try{if(geteuid()!=0)fail("Must run through Polkit");umask(077);setenv("PATH","/usr/sbin:/usr/bin",1);setenv("LC_ALL","C",1);if(chdir("/"))fail("Cannot set working directory");if(argc<2)fail("Missing operation");string category=argv[1];if(category!="inspect"&&category!="manage"&&category!="toggle")fail("Unknown operation");if(category=="inspect"&&argc!=2)fail("Inspect accepts no arguments");if(category=="toggle"&&(argc!=4||(string(argv[2])!="up"&&string(argv[2])!="down")))fail("Toggle accepts only up/down and an interface name");Fd d(open(Dir,O_RDONLY|O_DIRECTORY|O_CLOEXEC|O_NOFOLLOW));if(d.n<0)fail("Cannot open /etc/wireguard");struct stat st{};if(fstat(d.n,&st)||st.st_uid!=0||(st.st_mode&0022))fail("Unsafe WireGuard directory ownership or permissions");if(flock(d.n,(category=="inspect"?LOCK_SH:LOCK_EX)|LOCK_NB))fail("Another operation is in progress");if(category=="inspect")snapshot(d.n);else{vector<string> v;for(int i=2;i<argc;i++)v.push_back(argv[i]);manage(d.n,v);}return 0;}catch(const exception& e){cout<<"{\"error\":"<<json(e.what())<<"}\n";return 1;}}
#endif
