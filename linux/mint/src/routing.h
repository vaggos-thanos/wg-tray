#pragma once
// Reversible config-only routing transformations, no secret duplication.
#include <arpa/inet.h>
#include <algorithm>
#include <array>
#include <charconv>
#include <cstdint>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>
namespace routing {
using std::string; using std::vector;
constexpr size_t MaxPrefixes=2048, MaxRules=128, MaxConfig=256*1024;
inline string trim(string s){auto a=s.find_first_not_of(" \t\r\n");if(a==string::npos)return {};return s.substr(a,s.find_last_not_of(" \t\r\n")-a+1);}
inline string lower(string s){for(auto&c:s)if(c>='A'&&c<='Z')c=char(c+32);return s;}
inline bool starts(const string&s,const string&p){return s.compare(0,p.size(),p)==0;}
struct Prefix {
 int family=AF_INET,bits=0;
 std::array<unsigned char,16> address{};
 int width()const{return family==AF_INET?32:128;}
 string str()const{char b[INET6_ADDRSTRLEN]{};if(!inet_ntop(family,address.data(),b,sizeof b))throw std::runtime_error("Invalid address");return string(b)+"/"+std::to_string(bits);}
};
inline Prefix parse(string s){
 s=trim(s); if(s.empty()||s.find('\0')!=string::npos)throw std::runtime_error("Invalid IP/CIDR");
 const auto slash=s.find('/');const auto addr=s.substr(0,slash);Prefix p;p.family=addr.find(':')==string::npos?AF_INET:AF_INET6;p.bits=p.width();
 if(inet_pton(p.family,addr.c_str(),p.address.data())!=1)throw std::runtime_error("Invalid IP/CIDR");
 if(slash!=string::npos){const auto b=s.substr(slash+1);auto r=std::from_chars(b.data(),b.data()+b.size(),p.bits);if(b.empty()||r.ec!=std::errc{}||r.ptr!=b.data()+b.size()||p.bits<0||p.bits>p.width())throw std::runtime_error("Invalid prefix length");}
 for(int i=p.bits;i<p.width();++i)p.address[i/8]&=static_cast<unsigned char>(~(128>>(i%8)));
 return p;
}
inline bool contains(const Prefix &a,const Prefix &b){if(a.family!=b.family||a.bits>b.bits)return false;for(int i=0;i<a.bits;++i)if((a.address[i/8]&(128>>(i%8)))!=(b.address[i/8]&(128>>(i%8))))return false;return true;}
inline bool intersects(const Prefix&a,const Prefix&b){return contains(a,b)||contains(b,a);}
inline void push(vector<Prefix>&o,const Prefix&p){if(o.size()>=MaxPrefixes)throw std::runtime_error("Too many generated routes");o.push_back(p);}
inline void subtract(const Prefix&a,const Prefix&b,vector<Prefix>&out){
 if(!intersects(a,b)){push(out,a);return;}if(contains(b,a))return;
 Prefix l=a,r=a;int bit=a.bits;l.bits=r.bits=bit+1;r.address[bit/8]|=128>>(bit%8);
 subtract(l,b,out);subtract(r,b,out);
}
inline vector<Prefix> subtractAll(vector<Prefix> base,const vector<Prefix>&ex){for(const auto &b:ex){vector<Prefix> next;for(const auto&a:base)subtract(a,b,next);base.swap(next);}return base;}
inline vector<Prefix> normal(vector<Prefix> a){vector<Prefix> o;for(const auto&p:a){bool covered=false;for(const auto&q:o)if(contains(q,p)){covered=true;break;}if(!covered){o.erase(std::remove_if(o.begin(),o.end(),[&](const Prefix&q){return contains(p,q);}),o.end());push(o,p);}}return o;}
inline vector<Prefix> list(string s,size_t limit=MaxRules){
 for(auto&c:s)if(c==','||c=='\n'||c=='\r'||c=='\t')c=' ';
 std::istringstream ss(s);vector<Prefix> o;string w;while(ss>>w){if(o.size()>=limit)throw std::runtime_error("Too many IP rules");o.push_back(parse(w));}return normal(o);
}
inline string joined(const vector<Prefix>&p){string s;for(const auto&a:p){if(!s.empty())s+=", ";s+=a.str();}return s;}
inline vector<Prefix> intersection(const vector<Prefix>&a,const vector<Prefix>&b){vector<Prefix> o;for(const auto&p:a)for(const auto&q:b)if(intersects(p,q))push(o,contains(p,q)?q:p);return normal(o);}
inline bool covered(const vector<Prefix>&a,const vector<Prefix>&b){return subtractAll(a,b).empty();}
inline bool modeValid(const string&m){return m=="original"||m=="networks-include"||m=="networks-bypass"||m=="apps-include"||m=="apps-bypass";}
inline bool appMode(const string&m){return m=="apps-include"||m=="apps-bypass";}
// Deterministic disjoint policy resources. Collision is detected before use.
inline unsigned networkSlot(const string&name){uint32_t h=2166136261u;for(unsigned char c:name){h^=c;h*=16777619u;}return h%4096u;}
inline string networkTable(unsigned slot){return std::to_string(60000u+slot);}
inline string networkPriority(unsigned slot){return std::to_string(16000u+slot);}
constexpr const char* Slot="# WGTRAY-NET-SLOT ";
constexpr const char* Header="# WGTRAY-ROUTING ";
constexpr const char* Rules="# WGTRAY-RULES ";
constexpr const char* Uid="# WGTRAY-UID ";
constexpr const char* Begin="# WGTRAY-BEGIN";
constexpr const char* End="# WGTRAY-END";
constexpr const char* Original="# WGTRAY-ORIGINAL ";
struct Info{string mode="original",rules,uid,base;bool managed=false;int slot=-1;};
inline vector<string> lines(const string&s){vector<string> o;size_t pos=0;while(pos<s.size()){auto e=s.find('\n',pos);if(e==string::npos){o.push_back(s.substr(pos));break;}o.push_back(s.substr(pos,e-pos+1));pos=e+1;}return o;}
inline Info decode(const string&s){
 Info i;bool block=false,header=false,rule=false,uid=false;for(const auto&raw:lines(s)){const string l=trim(raw);
  if(starts(l,Header)){if(header||block)throw std::runtime_error("Invalid WG Tray routing metadata");i.mode=l.substr(string(Header).size());if(!modeValid(i.mode)||i.mode=="original")throw std::runtime_error("Invalid WG Tray routing mode");header=true;i.managed=true;}
  else if(starts(raw,Rules)){if(!header||rule||block)throw std::runtime_error("Invalid WG Tray rules metadata");i.rules=trim(raw.substr(string(Rules).size()));rule=true;}
  else if(starts(raw,Slot)){if(!header||block||i.slot>=0||appMode(i.mode))throw std::runtime_error("Invalid network slot");auto v=trim(raw.substr(string(Slot).size()));auto p=std::from_chars(v.data(),v.data()+v.size(),i.slot);if(p.ec!=std::errc{}||p.ptr!=v.data()+v.size()||i.slot<0||i.slot>=4096)throw std::runtime_error("Invalid network slot");}
  else if(starts(raw,Uid)){if(!header||uid||block)throw std::runtime_error("Invalid WG Tray UID metadata");i.uid=trim(raw.substr(string(Uid).size()));uid=true;}
  else if(l==Begin){if(!header||block)throw std::runtime_error("Invalid WG Tray generated block");block=true;}
  else if(l==End){if(!block)throw std::runtime_error("Invalid WG Tray generated block");block=false;}
  else if(starts(raw,Original)){if(!block)throw std::runtime_error("Invalid WG Tray original line");i.base+=raw.substr(string(Original).size());}
  else if(!block)i.base+=raw;
 }if(block||(header&&(!rule||!uid)))throw std::runtime_error("Incomplete WG Tray routing metadata");
 if(!header){i.base=s;return i;}if(appMode(i.mode)){if(i.uid.empty()||i.uid.find_first_not_of("0123456789")!=string::npos)throw std::runtime_error("Invalid routing UID");}else if(!i.uid.empty())throw std::runtime_error("Unexpected routing UID");return i;
}
inline string bare(const string&s){return trim(s.substr(0,s.find('#')));}
inline string keyOf(const string&s){auto pos=s.find('=');return pos==string::npos?"":lower(trim(s.substr(0,pos)));}
inline string valueOf(const string&s){auto pos=s.find('=');return pos==string::npos?"":trim(s.substr(pos+1));}
struct Analysis{vector<Prefix> allowed;bool custom=false,hasDns=false,save=false;int peers=0;};
inline Analysis analyze(const string&s){
 Analysis a;string section;int allowedLines=0;for(auto&raw:lines(s)){auto l=bare(raw);if(l.empty())continue;if(l.front()=='['){section=lower(l);if(section=="[peer]"){++a.peers;allowedLines=0;}continue;}auto k=keyOf(l),v=valueOf(l);
  if(section=="[interface]"){if((k=="table"&&lower(v)!="auto")||k=="preup"||k=="postup"||k=="predown"||k=="postdown"||k=="fwmark")a.custom=true;if(k=="saveconfig"&&lower(v)=="true")a.save=true;if(k=="dns")a.hasDns=true;}
  if(section=="[peer]"&&k=="allowedips"){if(++allowedLines>1)throw std::runtime_error("Multiple AllowedIPs lines in one peer are not supported");for(auto&x:list(v,MaxPrefixes))push(a.allowed,x);}
 }a.allowed=normal(a.allowed);return a;
}
inline string label(const Info&i){if(i.managed)return i.mode;auto a=analyze(i.base);return covered({parse("0.0.0.0/0")},a.allowed)||covered({parse("::/0")},a.allowed)?"original-full":"original";}
inline string transform(const string&source,const string&mode,const string&rules,unsigned uid,const string&profile={},bool storeDns=false){
 if(!modeValid(mode))throw std::runtime_error("Unknown routing mode");
 const auto old=decode(source);const auto&base=old.base;if(mode=="original")return base;
 const auto a=analyze(base);
 if(a.custom||a.save)throw std::runtime_error("Custom hooks, FwMark, routing tables or SaveConfig=true: edit manually");
 if(a.peers<1||a.allowed.empty())throw std::runtime_error("No peer AllowedIPs found");
 vector<Prefix> selected;
 if(!appMode(mode)){selected=list(rules);if(selected.empty())throw std::runtime_error("Add at least one IP or network");if(mode=="networks-include"&&!covered(selected,a.allowed))throw std::runtime_error("Included networks must already be covered by original peer AllowedIPs");}
 else {
  if(uid==0)throw std::runtime_error("Application routing requires a normal local user");
  if(a.peers!=1)throw std::runtime_error("Application routing requires one peer");
  if(a.hasDns&&!storeDns)throw std::runtime_error("Confirm that profile DNS stays inactive while using app routing.");
  if(mode=="apps-bypass"&&!covered({parse("0.0.0.0/0")},a.allowed)&&!covered({parse("::/0")},a.allowed))throw std::runtime_error("Bypass applications requires an original default route");
 }
 string result=string(Header)+mode+"\n"+Rules+joined(selected)+"\n"+Uid+(appMode(mode)?std::to_string(uid):"")+"\n";
 const bool v2=!appMode(mode)&&!profile.empty();const auto slot=networkSlot(profile);if(v2)result+=string(Slot)+std::to_string(slot)+"\n";
 string section;size_t count=0;bool inserted=false;
 for(const auto&raw:lines(base)){
  const auto l=bare(raw);if(!l.empty()&&l.front()=='[')section=lower(l);
  if(section=="[interface]"&&!inserted&&!l.empty()&&l.front()=='['){
   result+=raw; if(raw.back()!='\n')result+='\n';result+=string(Begin)+"\n";
   if(mode=="apps-include")result+="Table = 51888\nFwMark = 0x5747a002\n";
   else if(!appMode(mode))result+="Table = "+(v2?networkTable(slot):"51887")+"\nFwMark = 0x5747a002\n";
   const string args=" %i "+mode+" "+std::to_string(appMode(mode)?uid:0);
   const string hook=v2?"/usr/libexec/wg-tray-network-hook":"/usr/libexec/wg-tray-route-hook";
   result+="PreUp = "+hook+" check"+args+"\nPostUp = "+hook+" up"+args+"\nPreDown = "+hook+" down"+args+"\n"+End+"\n";inserted=true;continue;
  }
  if(section=="[peer]"&&keyOf(l)=="allowedips"&&!appMode(mode)){
   auto original=list(valueOf(l),MaxPrefixes);auto next=mode=="networks-include"?intersection(original,selected):subtractAll(original,selected);
   count+=next.size();if(count>MaxPrefixes)throw std::runtime_error("Too many generated routes");
   result+=string(Begin)+"\n"+Original+raw;if(raw.back()!='\n')result+='\n';if(!next.empty())result+="AllowedIPs = "+joined(next)+"\n";result+=string(End)+"\n";
  }else if(section=="[interface]"&&((keyOf(l)=="table"&&mode!="apps-bypass")||
            (appMode(mode)&&keyOf(l)=="dns"))){
   // Store DNS reversibly. wg-quick must never apply it to the whole desktop in app mode.
   result+=string(Begin)+"\n"+Original+raw;if(raw.back()!='\n')result+='\n';result+=string(End)+"\n";
  }else result+=raw;
 }
 if(!appMode(mode)&&count==0)throw std::runtime_error("Rules remove every route; use disconnect instead");
 if(!inserted)throw std::runtime_error("Interface section missing");
 if(result.size()>MaxConfig)throw std::runtime_error("Generated configuration too large");
 return result;
}
// The editor only sees the source profile. Routing metadata always comes from
// the revision on disk, never from text supplied by the desktop.
inline string applyEdit(const string& stored,const string& draft,const string& name,bool storeDns=false){
 const auto info=decode(stored);
 for(const auto& line:lines(draft))
  if(starts(trim(line),"# WGTRAY-"))throw std::runtime_error("Reserved WG Tray metadata. Paste only the original WireGuard configuration.");
 if(!info.managed)return draft;
 unsigned uid=0;
 if(appMode(info.mode)){
  const auto end=info.uid.data()+info.uid.size();
  auto read=std::from_chars(info.uid.data(),end,uid);
  if(read.ec!=std::errc{}||read.ptr!=end||!uid)throw std::runtime_error("Invalid application routing owner");
 }
 if(info.slot>=0&&unsigned(info.slot)!=networkSlot(name))
  throw std::runtime_error("Routing slot mismatch. Re-save routing before editing.");
 // Leave legacy network slots unchanged until explicitly migrated in Routing.
 auto result=transform(draft,info.mode,info.rules,uid,info.slot<0?string{}:name,storeDns);
 auto saved=decode(result);
 if(saved.mode!=info.mode||saved.slot!=info.slot||saved.uid!=info.uid||saved.rules!=info.rules)
  throw std::runtime_error("Routing changed unexpectedly. Configuration not saved.");
 return result;
}
}
