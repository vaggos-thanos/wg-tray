#include "../src/routing.h"
#include "../src/appstate.h"
#include <iostream>
#include <cstdlib>
using namespace routing;
unsigned checks=0;
void check(bool yes,const char*what){++checks;if(!yes){std::cerr<<"FAIL "<<what<<"\n";std::exit(1);}}
template<typename F> void rejects(F f,const char*what){try{f();check(false,what);}catch(const std::runtime_error&){check(true,what);}}
int main(){
 check(parse("192.168.123.4/24").str()=="192.168.123.0/24","canonical IPv4");
 check(parse("2001:db8::4/64").str()=="2001:db8::/64","canonical IPv6");
 check(parse("1.2.3.4").str()=="1.2.3.4/32","host IPv4");
 check(parse("::1").str()=="::1/128","host IPv6");
 rejects([]{parse("x;id");},"reject injection");
 rejects([]{parse("1.2.3.4/33");},"reject bad IPv4");
 rejects([]{parse("::1/129");},"reject bad IPv6");
 rejects([]{parse("1.2.3.4/24junk");},"reject bad suffix");
 rejects([]{parse("1.2.3.4/-1");},"reject negative");
 check(contains(parse("0.0.0.0/0"),parse("10.0.0.0/8")),"default contains");
 check(!contains(parse("0.0.0.0/0"),parse("::/0")),"family isolation");
 check(joined(intersection(list("10.0.0.0/8"),list("10.2.3.4/24")))=="10.2.3.0/24","intersection");
 check(joined(subtractAll(list("10.0.0.0/24"),list("10.0.0.0/25")))=="10.0.0.128/25","subtract subnet");
 check(joined(subtractAll(list("2001:db8::/64"),list("2001:db8::/65")))=="2001:db8:0:0:8000::/65","IPv6 subtract");
 check(subtractAll(list("::/0"),list("::/0")).empty(),"subtract all");
 check(covered(list("10.0.0.0/24"),list("10.0.0.0/25,10.0.0.128/25")),"union coverage");
 check(!covered(list("0.0.0.0/0"),list("10.0.0.0/8")),"coverage reject");
 auto excluded=subtractAll(list("0.0.0.0/0,::/0"),list("192.168.123.0/24,2001:db8::/32"));
 check(!intersects(excluded.front(),parse("192.168.123.0/24")),"sample exclusion");
 check(intersection(excluded,list("192.168.123.0/24,2001:db8::/32")).empty(),"all exclusions absent");
 check(covered(list("8.8.8.8,2606:4700::1111"),excluded),"remaining destinations covered");
 const std::string base="[Interface]\nPrivateKey = FAKE_TEST_KEY\nAddress = 10.1.0.2/24\nTable = auto\n\n[Peer]\nPublicKey = FAKE_TEST_PEER\nAllowedIPs = 0.0.0.0/0, ::/0 # original\nEndpoint = example.invalid:51820\n";
 auto config=transform(base,"networks-include","192.168.123.0/24\n2001:db8::/32",1000);
 auto info=decode(config);check(info.mode=="networks-include","network metadata");check(info.rules=="192.168.123.0/24, 2001:db8::/32","saved rules");check(info.base==base,"exact original restoration");
 check(config.find("AllowedIPs = 192.168.123.0/24, 2001:db8::/32")!=std::string::npos,"net include config");
 check(config.find("Table = 51887")!=std::string::npos&&config.find("FwMark = 0x5747a002")!=std::string::npos,"endpoint-safe table/outer mark");
 check(config.find("PreUp = /usr/libexec/wg-tray-route-hook check %i networks-include 0")!=std::string::npos,"managed preflight");
 check(config.find("FAKE_TEST_KEY")==config.rfind("FAKE_TEST_KEY"),"private key not duplicated");
 check(transform(config,"original","",0)==base,"restore via original");
 auto bypass=transform(config,"networks-bypass","192.168.123.0/24",1000);
 check(decode(bypass).base==base,"switch modes without stacking changes");
 check(decode(bypass).mode=="networks-bypass","bypass metadata");
 check(analyze(bypass).custom,"generated policy hooks");
 check(intersection(analyze(bypass).allowed,list("192.168.123.0/24")).empty(),"bypass actual AllowedIPs");
 rejects([&]{transform(base,"networks-include","",1000);},"empty include");
 rejects([&]{transform(base,"networks-bypass","0.0.0.0/0 ::/0",1000);},"deny removing every route");
 rejects([&]{transform(base+"#x\n","bad","",1000);},"invalid mode");
 std::string limited="[Interface]\nPrivateKey = X\n[Peer]\nAllowedIPs = 10.0.0.0/8\n";
 rejects([&]{transform(limited,"networks-include","192.168.0.0/16",1000);},"never broaden original peer");
 check(transform(limited,"networks-include","10.3.0.0/16",1000).find("AllowedIPs = 10.3.0.0/16")!=std::string::npos,"restricted peer functional");
 rejects([&]{transform("[Interface]\nSaveConfig = true\n[Peer]\nAllowedIPs = ::/0\n","networks-include","::1",1000);},"SaveConfig blocked");
 rejects([&]{transform("[Interface]\nPostUp = arbitrary\n[Peer]\nAllowedIPs = ::/0\n","networks-include","::1",1000);},"custom hooks blocked");
 rejects([&]{transform("[Interface]\nTable = off\n[Peer]\nAllowedIPs = ::/0\n","networks-include","::1",1000);},"custom table blocked");
 auto multi="[Interface]\nPrivateKey = X\n[Peer]\nAllowedIPs = 10.0.0.0/8\n[Peer]\nAllowedIPs = 192.168.0.0/16\n";
 auto mul=transform(multi,"networks-include","10.1.0.0/16,192.168.1.0/24",1000);
 check(mul.find("AllowedIPs = 10.1.0.0/16")!=std::string::npos&&mul.find("AllowedIPs = 192.168.1.0/24")!=std::string::npos,"per-peer include");
 check(decode(mul).base==multi,"multi-peer restore");
 rejects([&]{transform(multi,"apps-include","",1000);},"app multi-peer restrictions");
 auto app=transform(base,"apps-include","",1000);
 check(decode(app).base==base&&decode(app).uid=="1000","app restore and uid");
 check(app.find("Table = 51888")!=std::string::npos&&app.find("FwMark = 0x5747a002")!=std::string::npos,"app table and endpoint mark");
 check(app.find("PostUp = /usr/libexec/wg-tray-route-hook up %i apps-include 1000")!=std::string::npos,"app hook activation");
 check(app.find("PreDown = /usr/libexec/wg-tray-route-hook down %i apps-include 1000")!=std::string::npos,"app hook teardown");
 auto appBypass=transform(app,"apps-bypass","",1000);
 check(appBypass.find("Table = 51888")==std::string::npos&&decode(appBypass).base==base,"bypass restores default routing");
 rejects([&]{transform(base,"apps-include","",0);},"root UID rejected");
 rejects([&]{transform(limited,"apps-bypass","",1000);},"bypass requires original full route");
 rejects([&]{transform("[Interface]\nDNS = 8.8.8.8\n[Peer]\nAllowedIPs = 0.0.0.0/0\n","apps-include","",1000);},"unscoped DNS blocked");
 const std::string dnsBase="[Interface]\nDNS = 192.0.2.1, example.org\n  Dns=2001:db8::1\n"+base.substr(base.find('\n')+1);
 for(const auto &mode:{"apps-include","apps-bypass"}){
  auto stored=transform(dnsBase,mode,"",1000,"wgOffice",true);
  check(decode(stored).base==dnsBase,"profile DNS roundtrip");
  check(!analyze(stored).hasDns,"no active wg-quick DNS in app mode");
  check(transform(stored,"original","",0)==dnsBase,"original restores DNS");
  check(analyze(transform(stored,"networks-include","10.1.0.0/16",0,"wgOffice")).hasDns,"network routing retains DNS");
  rejects([&]{applyEdit(stored,dnsBase,"wgOffice");},"no silent DNS suppression");
  check(applyEdit(stored,dnsBase,"wgOffice",true)==stored,"explicit DNS storage survives edit");
 }
 rejects([]{decode("# WGTRAY-ROUTING networks-include\n");},"partial metadata invalid");
 rejects([]{decode("# WGTRAY-BEGIN\n");},"orphan marker invalid");
 check(label(decode(base))=="original-full","full label");
 check(label(decode(limited))=="original","split original label");
 check(appstate::path(1000)=="user.slice/user-1000.slice/user@1000.service/wgtrayapps.slice","scope path");
 auto v2=transform(base,"networks-include","10.1.0.0/16",1000,"wgOffice");
 auto v2b=transform(base,"networks-bypass","10.2.0.0/16",1000,"wgHome");
 auto n1=networkSlot("wgOffice"),n2=networkSlot("wgHome");
 check(n1!=n2&&networkTable(n1)!=networkTable(n2)&&networkPriority(n1)!=networkPriority(n2),"distinct per-network resources");
 check(decode(v2).slot==int(n1)&&decode(v2b).slot==int(n2),"v2 profile metadata");
 check(v2.find("Table = "+networkTable(n1))!=std::string::npos,"v2 dedicated table");
 check(v2.find("/usr/libexec/wg-tray-network-hook")!=std::string::npos,"v2 network hook");
 check(transform(v2,"original","",0)==base&&transform(v2b,"original","",0)==base,"v2 exact restoration");
 check(decode(config).slot==-1&&decode(app).slot==-1,"legacy configuration still decodes");
 rejects([]{decode("# WGTRAY-ROUTING networks-include\n# WGTRAY-NET-SLOT 9999\n");},"reject invalid slot");
 const auto draft=base+"Endpoint = vpn.example.org:51820\n";
 check(applyEdit(base,draft,"demo")==draft,"plain edit");
 for(const auto &profile:{app,appBypass,config,bypass,v2,v2b}){
  const auto before=decode(profile);
  const auto name=profile==v2?"wgOffice":profile==v2b?"wgHome":"demo";
  const auto edited=applyEdit(profile,draft,name);
  const auto after=decode(edited);
  check(after.base==draft&&after.uid==before.uid&&after.rules==before.rules&&after.mode==before.mode&&after.slot==before.slot,"edit keeps routing and original source");
  check(applyEdit(edited,draft,name)==edited,"no duplicate generated hooks");
 }
 rejects([&]{applyEdit(app,app,"demo");},"no injected managed markers");
 rejects([&]{applyEdit(app,draft+"[Peer]\nAllowedIPs = 192.0.2.0/24\n","demo");},"incompatible app config");
 rejects([&]{applyEdit(config,limited,"demo");},"no incompatible include range");
 rejects([&]{applyEdit(v2,draft,"wrong");},"wrong slot rejected");
 // Exhaustive for a /24 with all 256 individual addresses.
 auto out=subtractAll(list("10.0.0.0/24"),list("10.0.0.16/28,10.0.0.128/26,10.0.0.250"));
 for(int k=0;k<256;++k){auto host=parse("10.0.0."+std::to_string(k));bool in=covered({host},out);bool expected=!(k>=16&&k<32)&&!(k>=128&&k<192)&&k!=250;check(in==expected,"exhaustive exclusion");}
 std::cout<<checks<<" routing checks PASS\n";
}
