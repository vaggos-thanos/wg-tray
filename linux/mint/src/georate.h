#pragma once
#include <algorithm>
#include <charconv>
#include <cstdint>
#include <string_view>
#include <cstddef>
#include <deque>
namespace geo {
constexpr std::int64_t cooldown=5000, freshness=60000, settle=180;
inline int number(std::string_view s) {
 while(!s.empty() && (s.front()==' ' || s.front()=='\t')) s.remove_prefix(1);
 while(!s.empty() && (s.back()==' ' || s.back()=='\t' || s.back()=='\r')) s.remove_suffix(1);
 if(s.empty())return -1;
 int n=-1; auto r=std::from_chars(s.data(),s.data()+s.size(),n);
 return r.ec==std::errc{} && r.ptr==s.data()+s.size() && n>=0?n:-1;
}
inline std::int64_t blockDuration(int http,int remaining,int ttl) {
 if(http!=429 && remaining!=0) return 0;
 // Missing/invalid TTL: conservative one-minute pause. Never shorten a valid TTL.
 return (ttl>=0?std::max(1,ttl):60)*std::int64_t(1000)+1000;
}
inline std::int64_t earliest(std::int64_t last,std::int64_t blocked,std::int64_t settled) {
 return std::max({last+cooldown,blocked,settled});
}
// A routing event is not throttled by manual refresh cooldown.
// Local rolling budget is conservative relative to the 45/min server limit.
struct Budget {
 std::deque<std::int64_t> attempts;
 std::int64_t available(std::int64_t now){
  while(!attempts.empty()&&now-attempts.front()>=60000)attempts.pop_front();
  return attempts.size()>=40?attempts.front()+60000:now;
 }
 void record(std::int64_t now){available(now);attempts.push_back(now);}
};
inline std::int64_t eligible(std::int64_t now,std::int64_t last,std::int64_t blocked,std::int64_t settled,std::int64_t budget,bool event){
 return std::max({now,event?now:last+cooldown,blocked,settled,budget});
}
struct Headers {int http=-1,remaining=-1,ttl=-1;std::size_t bodyOffset=0;};
inline bool iequal(std::string_view a,std::string_view b){
 if(a.size()!=b.size())return false;
 for(std::size_t i=0;i<a.size();++i){char c=a[i];if(c>='A'&&c<='Z')c=char(c+('a'-'A'));if(c!=b[i])return false;}return true;
}
inline Headers parseHeaders(std::string_view input){
 Headers h;std::size_t offset=0;
 while(input.substr(offset,5)=="HTTP/"){
  const auto end=input.find("\r\n\r\n",offset);if(end==std::string_view::npos)break;
  const auto first=input.find("\r\n",offset);if(first==std::string_view::npos||first>end)break;
  const auto status=input.substr(offset,first-offset);const auto space=status.find(' ');if(space==std::string_view::npos)break;
  const auto begin=status.find_first_not_of(' ',space);if(begin==std::string_view::npos)break;
  const auto stop=status.find(' ',begin);h.http=number(status.substr(begin,stop==std::string_view::npos?stop:stop-begin));h.remaining=h.ttl=-1;
  std::size_t pos=first+2;while(pos<end){const auto next=input.find("\r\n",pos);if(next==std::string_view::npos||next>end)break;const auto line=input.substr(pos,next-pos);const auto colon=line.find(':');if(colon!=std::string_view::npos){const auto key=line.substr(0,colon);const auto val=number(line.substr(colon+1));if(iequal(key,"x-rl"))h.remaining=val;if(iequal(key,"x-ttl"))h.ttl=val;}pos=next+2;}
  offset=end+4;h.bodyOffset=offset;if(h.http>=200)break;
 }
 return h;
}

}
