#pragma once
#include <sys/stat.h>
#include <unistd.h>
#include <fstream>
#include <sstream>
#include <string>
namespace appstate {
constexpr const char* State="/run/wgtray-routing.state";
constexpr const char* Lock="/run/wgtray-routing.lock";
constexpr const char* Slice="wgtrayapps.slice";
constexpr const char* Mark="0x5747a001";
constexpr const char* Table="51888";
constexpr const char* NetTable="51887";
constexpr const char* OuterMark="0x5747a002";
constexpr const char* Priority="10530";
constexpr const char* RejectPriority="10531";
inline std::string path(unsigned uid){auto n=std::to_string(uid);return "user.slice/user-"+n+".slice/user@"+n+".service/"+Slice;}
inline unsigned long long inode(unsigned uid){struct stat s{};auto p="/sys/fs/cgroup/"+path(uid);return stat(p.c_str(),&s)==0&&S_ISDIR(s.st_mode)?s.st_ino:0;}
struct StateInfo {std::string name,mode;unsigned uid=0;unsigned long long cg=0;bool valid=false;};
inline StateInfo read(){
 struct stat s{};if(lstat(State,&s)!=0||!S_ISREG(s.st_mode)||s.st_uid!=0||(s.st_mode&0077)||s.st_size>512)return {};
 std::ifstream f(State);StateInfo v;std::string extra;v.valid=bool(f>>v.name>>v.mode>>v.uid>>v.cg)&&!(f>>extra)&&((v.mode=="apps-include"||v.mode=="apps-bypass")?(v.uid>0&&v.cg>0):(v.mode=="networks-include"||v.mode=="networks-bypass")&&v.uid==0&&v.cg==0);return v;
}
inline bool ready(const StateInfo& s){return s.valid&&s.uid>0&&s.cg>0&&inode(s.uid)==s.cg;}
}
