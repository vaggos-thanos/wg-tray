#define WGTRAY_TEST
#include "../src/helper.cpp"
#include <cstdlib>
int checks=0;
void check(bool ok,const char* name){++checks;if(!ok){cerr<<"FAIL: "<<name<<'\n';exit(1);}}
int main(){
 check(validName("wg-sample-home"),"existing profile name");
 check(validName("123456789012345"),"15 character limit");
 check(!validName("1234567890123456"),"16 characters rejected");
 check(!validName("../home"),"traversal rejected");
 check(!validName("-x"),"option rejected");
 check(!validName("a;id"),"shell separator rejected");
 check(!validName("a\nb"),"newline rejected");
 check(!validName("."),"dot rejected");
 check(!validName(""),"empty rejected");
 check(json("a\n\"\\") == "\"a\\u000a\\\"\\\\\"","JSON escaping");
 string s="[Interface]\nPrivateKey = SECRET\nAddress = 10.1.0.2/24\nPostUp = echo SECRET\nTable = off\n[Peer]\nPublicKey = PUB\nAllowedIPs = 192.168.1.0/24, ::/0\n";
 check(basicValid(s),"valid configuration shape");
 check(!basicValid("[Peer]\nAllowedIPs=0.0.0.0/0"),"interface required");
 check(!basicValid("[Interface]\n[Interface]\n"),"duplicate interface rejected");
 check(!basicValid("[Interface]\nxyz"),"malformed line rejected");
 check(!basicValid(string("[Interface]\n\0",13)),"NUL rejected");
 check(!basicValid(string(MaxConfig+1,'a')),"size limit");
 auto m=metadata(s);check(m.addresses=="10.1.0.2/24","address parsing");check(m.routes=="192.168.1.0/24, ::/0","route parsing");check(m.hooks,"hook flag");check(m.table=="off","table flag");check(m.addresses.find("SECRET")==string::npos&&m.routes.find("SECRET")==string::npos,"secret not present in metadata");
 check(overlap("192.168.1.0/24","192.168.1.33/32"),"IPv4 nested route");
 check(!overlap("192.168.1.0/24","192.168.2.0/24"),"IPv4 disjoint");
 check(overlap("0.0.0.0/0","10.2.3.4/32"),"default route");
 check(overlap("2001:db8::/32","2001:db8:1::/48"),"IPv6 nested route");
 check(!overlap("2001:db8::/32","2001:db9::/32"),"IPv6 disjoint");
 check(!overlap("::/0","0.0.0.0/0"),"different families");
 check(!overlap("10.0.0.0/99","10.0.0.1/32"),"invalid prefix");
 check(literalUnit("wg-home")=="wg-quick@wg-home.service","literal systemd instance");
 check(!unitSafe("a+b"),"unsupported unit instance");
 check(!unitSafe("a=b"),"unsupported unit instance");
 check(base64("abc")=="YWJj","base64 complete group");
 check(base64("a")=="YQ==","base64 one-byte group");
 check(base64("ab")=="YWI=","base64 two-byte group");
 check(base64(string("\x00\xff",2))=="AP8=","base64 binary exactness");
 check(activationReason("WG Tray routing: Routing lock permission denied\nPrivateKey = SECRET").find("SELinux")!=string::npos,"specific lock failure");
 check(activationReason("WG Tray routing: Routing lock busy").find("running")!=string::npos,"busy lock");
 check(activationReason("Line unrecognized SECRET").find("SECRET")==string::npos,"no journal content");
 check(activationReason("unknown SECRET").find("SECRET")==string::npos,"safe fallback");
 cout<<checks<<" checks passed\n";
}
