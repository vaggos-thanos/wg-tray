#include "geolookup.h"
#include "georate.h"
#include <QDateTime>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QGuiApplication>
#include <QClipboard>
#include <QSettings>
#include <arpa/inet.h>
#include <limits>
namespace {constexpr int MaxResponse=32768; const QString Url=QStringLiteral("http://ip-api.com/json/?fields=status,message,query,country,countryCode,city");}
GeoLookup::GeoLookup(QObject* p):QObject(p){
 m_clock.start();
 QSettings settings("WG Tray","WG Tray"); m_enabled=settings.value("publicIpEnabled",true).toBool();
 m_tick.setInterval(1000); connect(&m_tick,&QTimer::timeout,this,[this]{if(m_clock.elapsed()-m_lastGood>=geo::freshness){if(!m_stale){m_stale=true;emit changed();}schedule();}emit changed();});
 m_due.setSingleShot(true); connect(&m_due,&QTimer::timeout,this,[this]{schedule();});
 m_curl.setProgram("/usr/bin/curl");m_curl.setStandardErrorFile(QProcess::nullDevice());
 connect(&m_curl,&QProcess::readyReadStandardOutput,this,&GeoLookup::collect);
 connect(&m_curl,&QProcess::finished,this,&GeoLookup::finish);
 connect(&m_curl,&QProcess::errorOccurred,this,[this](QProcess::ProcessError e){if(e==QProcess::FailedToStart)finish(-1,QProcess::CrashExit);});
}
GeoLookup::~GeoLookup(){m_curl.disconnect(this);if(m_curl.state()!=QProcess::NotRunning){m_curl.kill();m_curl.waitForFinished(100);}}
QString GeoLookup::flag()const{if(m_code.size()!=2)return QStringLiteral("🌐");char32_t u[]={char32_t(0x1f1e6+m_code.at(0).unicode()-'A'),char32_t(0x1f1e6+m_code.at(1).unicode()-'A')};return QString::fromUcs4(u,2);}
QString GeoLookup::status()const{const auto now=m_clock.elapsed();if(!m_enabled)return tr("IP lookup disabled");if(m_suspended)return tr("Waiting for routing…");if(m_running)return tr("Checking public IP…");if(now<m_blockUntil)return tr("Rate limited · retry in %1 s").arg((m_blockUntil-now+999)/1000);if(!m_error.isEmpty())return m_error;if(m_stale)return m_ip.isEmpty()?tr("Waiting for lookup…"):tr("Last known result · stale");return tr("Updated %1").arg(m_updated);}
bool GeoLookup::canRefresh()const{return m_enabled&&!m_running&&!m_suspended&&m_clock.elapsed()>=geo::eligible(m_clock.elapsed(),m_lastStart,m_blockUntil,m_settleUntil,m_budget.available(m_clock.elapsed()),false);}
void GeoLookup::setEnabled(bool b){if(b==m_enabled)return;m_enabled=b;QSettings("WG Tray","WG Tray").setValue("publicIpEnabled",b);invalidate();m_due.stop();m_pending=false;m_transition=false;m_error.clear();if(!b){m_tick.stop();m_ip.clear();m_country.clear();m_code.clear();m_updated.clear();if(m_running)m_curl.kill();}else if(m_opened){m_tick.start();schedule(true);}emit changed();}
void GeoLookup::setOpened(bool b){if(b==m_opened)return;m_opened=b;if(b&&m_enabled){m_tick.start();schedule();}else{m_tick.stop();if(!m_transition){m_due.stop();m_pending=false;}}emit changed();}
void GeoLookup::invalidate(){++m_generation;m_stale=true;emit changed();}
void GeoLookup::suspend(){m_suspended=true;m_due.stop();invalidate();if(m_running)m_curl.kill();}
void GeoLookup::resume(bool changedRoute){
 m_suspended=false;
 if(changedRoute){invalidate();m_transition=m_enabled;m_eventRetryAvailable=true;m_settleUntil=0;m_pending=true;if(m_running)m_curl.kill();schedule(true);}
 else if(m_opened||m_transition)schedule();
 emit changed();
}
void GeoLookup::routeChanged(){
 if(!m_enabled)return;
 invalidate();
 if(m_suspended)return;
 m_transition=true;m_eventRetryAvailable=true;m_pending=true;m_settleUntil=m_clock.elapsed()+geo::settle;
 if(m_running)m_curl.kill();
 schedule(true);
}
void GeoLookup::refresh(){if(canRefresh())schedule(true);}
void GeoLookup::copyIp(){if(!m_ip.isEmpty())if(auto* c=QGuiApplication::clipboard())c->setText(m_ip);}
void GeoLookup::schedule(bool force){
 if(!m_enabled)return;
 if(force)m_pending=true;
 if(m_suspended||m_running)return;
 if(!m_opened&&!m_transition){m_pending=false;m_due.stop();return;}
 const auto now=m_clock.elapsed();
 if(!m_pending&&!m_stale&&now-m_lastGood<geo::freshness)return;
 // Failed or blocked requests retry at most once per minute unless manually requested or a tunnel changes.
 const auto earliest=std::max<qint64>(geo::eligible(now,m_lastStart,m_blockUntil,m_settleUntil,m_budget.available(now),m_transition),(!m_pending&&!m_error.isEmpty())?m_lastStart+geo::freshness:qint64(0));
 if(now<earliest){if(m_opened||m_transition)m_due.start(int(std::min<qint64>(earliest-now,std::numeric_limits<int>::max())));else{m_pending=false;m_transition=false;}return;}
 start();
}
void GeoLookup::start(){
 m_due.stop();m_pending=false;m_requestTransition=m_transition;m_transition=false;m_running=true;m_overflow=false;m_output.clear();m_error.clear();m_lastStart=m_clock.elapsed();m_budget.record(m_lastStart);m_requestGeneration=m_generation;
 // No .curlrc, proxies, redirects, explicit interface binding, or privileged execution.
 m_curl.setArguments({"--disable","--silent","--show-error","--include","--http1.1","--noproxy","*","--proto","=http","--connect-timeout","3","--max-time","5","--max-filesize","16384",Url});m_curl.start();emit changed();
}
void GeoLookup::collect(){auto b=m_curl.readAllStandardOutput();if(m_overflow)return;if(m_output.size()+b.size()>MaxResponse){m_overflow=true;m_curl.kill();return;}m_output+=b;}
void GeoLookup::finish(int code,QProcess::ExitStatus exit){
 if(!m_running)return;
 collect();m_running=false;const auto now=m_clock.elapsed();
 // Inspect the final response headers even if the body is invalid or the route has changed.
 const auto headers=geo::parseHeaders(std::string_view(m_output.constData(),m_output.size()));
 const int http=headers.http,remaining=headers.remaining,ttl=headers.ttl;
 const auto body=m_output.mid(qsizetype(headers.bodyOffset));
 m_blockUntil=std::max<qint64>(m_blockUntil,now+geo::blockDuration(http,remaining,ttl));
 if(!m_enabled){emit changed();return;}
 if(m_requestGeneration!=m_generation){if(m_opened||m_transition)schedule();emit changed();return;}
 const auto obj=QJsonDocument::fromJson(body).object();const auto ip=obj.value("query").toString();const auto country=obj.value("country").toString().trimmed();const auto cc=obj.value("countryCode").toString();unsigned char addr[16];const auto ipBytes=ip.toLatin1();
 static const QRegularExpression ccPattern(QStringLiteral("\\A[A-Z]{2}\\z"));
 const bool validIp=!ipBytes.contains('\0')&&(inet_pton(AF_INET,ipBytes.constData(),addr)==1||inet_pton(AF_INET6,ipBytes.constData(),addr)==1);
 bool good=code==0&&exit==QProcess::NormalExit&&!m_overflow&&http==200&&obj.value("status").toString()=="success"&&validIp&&!country.isEmpty()&&country.size()<=100&&!country.contains(QRegularExpression(QStringLiteral("[\\x00-\\x1f\\x7f]")))&&ccPattern.match(cc).hasMatch();
 if(good){m_ip=ip;
 const auto city=obj.value("city").toString().simplified();
 m_country=!city.isEmpty()&&city.size()<=80&&!city.contains(QRegularExpression(QStringLiteral("[\\p{Cc}\\p{Cf}]")))?city+", "+cc:country;
 m_code=cc;m_updated=QDateTime::currentDateTime().toString("HH:mm:ss");m_lastGood=now;m_stale=false;m_error.clear();}else{m_stale=true;m_error=http==429?tr("IP lookup rate limited"):tr("Public IP unavailable · retry later");}
 // First probe is immediate; one bounded retry if tunnel handshaking/DNS is not ready.
 if(!good&&m_requestTransition&&m_eventRetryAvailable&&http!=429){
  m_eventRetryAvailable=false;m_transition=true;m_pending=true;m_settleUntil=now+2000;
 }
 if(m_pending)schedule();
 emit changed();
}
