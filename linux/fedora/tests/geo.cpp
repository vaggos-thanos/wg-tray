#include "../src/georate.h"
#include <cstdlib>
#include <iostream>
using namespace geo;
int count=0;
void check(bool b,const char* label){++count;if(!b){std::cerr<<"FAIL: "<<label<<'\n';std::exit(1);}}
int main(){
 check(number(" 45\r")==45,"remaining header");
 check(number("0")==0,"zero");check(number("")==-1,"empty");check(number("-1")==-1,"negative");check(number("45x")==-1,"bad trailing");check(number("99999999999999")==-1,"overflow");
 check(blockDuration(200,2,60)==0,"normal");check(blockDuration(200,0,45)==46000,"remaining zero");check(blockDuration(429,-1,22)==23000,"429");check(blockDuration(429,-1,-1)==61000,"missing TTL");check(blockDuration(200,0,0)==2000,"zero TTL");check(blockDuration(429,0,3600)==3601000,"long TTL honored");
 check(earliest(1000,0,0)==6000,"cooldown");check(earliest(1000,50000,7000)==50000,"server block wins");check(earliest(1000,0,8000)==8000,"routing debounce wins");
 const std::string_view normal="HTTP/1.1 200 OK\r\nX-Rl: 42\r\nx-TTL: 31\r\nContent-Type: application/json\r\n\r\n{}";
 auto h=parseHeaders(normal);check(h.http==200&&h.remaining==42&&h.ttl==31,"parse mixed case");check(normal.substr(h.bodyOffset)=="{}","body offset");
 const std::string_view inter="HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 429 Too Many Requests\r\nX-RL: 0\r\nX-TTL: 14\r\n\r\nerror";
 h=parseHeaders(inter);check(h.http==429&&h.remaining==0&&h.ttl==14,"interim response");check(inter.substr(h.bodyOffset)=="error","final body");
 h=parseHeaders("HTTP/1.1 200 OK\r\nX-Rl: oops\r\n\r\n{}" );check(h.remaining==-1&&h.ttl==-1,"malformed headers");
 h=parseHeaders("not http");check(h.http==-1&&h.bodyOffset==0,"invalid response");
 h=parseHeaders("HTTP/1.1 200 OK\r\nX-Rl: 0");check(h.http==-1,"truncated response");
 check(eligible(1100,1000,0,0,1100,true)==1100,"route action immediately eligible");
 check(eligible(1100,1000,0,0,1100,false)==6000,"manual cooldown retained");
 check(eligible(1100,1000,9000,0,1100,true)==9000,"network action honors API block");
 check(eligible(1100,1000,0,1280,1100,true)==1280,"external event coalescing");
 check(eligible(1100,1000,0,0,61000,true)==61000,"budget beats immediate trigger");
 Budget b;for(int i=0;i<40;++i){check(b.available(i*10)==i*10,"budget permits request");b.record(i*10);}
 check(b.available(401)==60000,"40/min cap");
 check(b.available(60000)==60000,"oldest expires");
 b.record(60000);check(b.available(60001)==60010,"rolling budget cap");
 std::cout<<count<<" geo checks PASS\n";
}
