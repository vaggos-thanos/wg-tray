#include <QCoreApplication>
#include "backend.h"
#include "appstate.h"
#include "desktopapps.h"
#include <QSettings>
#include <QStandardPaths>
#include <QCryptographicHash>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QUrl>
#include <QDir>
#include <QFileDevice>
#include <QProcessEnvironment>
#include <QSet>
#include <QMetaObject>
#include <QQmlEngine>
#include <sys/socket.h>
#include <linux/rtnetlink.h>
#include <unistd.h>
#include <fcntl.h>
#include <cerrno>
#include <cstring>
#include <net/if.h>
namespace {constexpr int MaxConfig=256*1024; const QString Helper=QStringLiteral("/usr/libexec/wg-tray-helper"); bool valid(const QString& n){static const QRegularExpression re(QStringLiteral("\\A[A-Za-z0-9_][A-Za-z0-9_.+=-]{0,14}\\z"));return re.match(n).hasMatch();} QString local(const QString& p){QUrl u(p);return u.isLocalFile()?u.toLocalFile():p;} }
Backend::Backend(QObject* p):QObject(p){QQmlEngine::setObjectOwnership(&m_geo,QQmlEngine::CppOwnership);m_clock.start();connect(this,&Backend::changed,this,&Backend::logoChanged);connect(this,&Backend::errorChanged,this,&Backend::logoChanged);m_scope.setProgram("/usr/bin/systemctl");m_scope.setStandardOutputFile(QProcess::nullDevice());m_scope.setStandardErrorFile(QProcess::nullDevice());m_scopeTimer.setSingleShot(true);connect(&m_scopeTimer,&QTimer::timeout,this,[this]{m_scope.kill();});connect(&m_scope,&QProcess::finished,this,[this](int c,QProcess::ExitStatus x){scopeFinished(c==0&&x==QProcess::NormalExit);});connect(&m_scope,&QProcess::errorOccurred,this,[this](QProcess::ProcessError e){if(e==QProcess::FailedToStart)scopeFinished(false);});m_seconds=qBound(2,QSettings("WG Tray","WG Tray").value("ui/refreshSeconds",5).toInt(),30);m_timer.setInterval(m_seconds*1000);connect(&m_timer,&QTimer::timeout,this,&Backend::refresh);m_debounce.setSingleShot(true);m_debounce.setInterval(180);connect(&m_debounce,&QTimer::timeout,this,&Backend::refresh);connect(&m_proc,&QProcess::finished,this,&Backend::finish);connect(&m_proc,&QProcess::started,this,[this]{if(!m_input.isEmpty())m_proc.write(m_input);m_input.clear();m_proc.closeWriteChannel();});connect(&m_proc,&QProcess::errorOccurred,this,[this](QProcess::ProcessError e){if(e==QProcess::FailedToStart)finish(-1,QProcess::CrashExit);});m_proc.setProgram(QStringLiteral("/usr/bin/pkexec"));m_proc.setProcessChannelMode(QProcess::SeparateChannels);m_proc.setStandardErrorFile(QProcess::nullDevice());m_fd=socket(AF_NETLINK,SOCK_RAW|SOCK_NONBLOCK|SOCK_CLOEXEC,NETLINK_ROUTE);if(m_fd>=0){sockaddr_nl a{};a.nl_family=AF_NETLINK;a.nl_groups=RTMGRP_LINK|RTMGRP_IPV4_ROUTE|RTMGRP_IPV6_ROUTE|RTMGRP_IPV4_IFADDR|RTMGRP_IPV6_IFADDR;if(bind(m_fd,reinterpret_cast<sockaddr*>(&a),sizeof a)==0){m_notifier=new QSocketNotifier(m_fd,QSocketNotifier::Read,this);connect(m_notifier,&QSocketNotifier::activated,this,[this]{networkEvent();});}else{close(m_fd);m_fd=-1;}}if(QFileInfo(QStringLiteral("/etc/wireguard")).isReadable())m_files.addPath(QStringLiteral("/etc/wireguard"));connect(&m_files,&QFileSystemWatcher::directoryChanged,this,[this]{queueRefresh();});QTimer::singleShot(0,this,&Backend::refresh);
 m_desktopDebounce.setSingleShot(true);
 connect(&m_desktops,&QFileSystemWatcher::directoryChanged,this,[this]{m_desktopDebounce.start(500);});
 connect(&m_desktopDebounce,&QTimer::timeout,this,[this]{
  m_shortcuts.clear();
  if(m_ready)syncShortcuts();
 });
 m_updateTimer.setTimerType(Qt::VeryCoarseTimer);
 m_updateTimer.setInterval(15*60*1000);
 connect(&m_updateTimer,&QTimer::timeout,this,[this]{if(autoUpdates())checkUpdates(false);});
 QTimer::singleShot(0,this,[this]{if(autoUpdates()){m_updateTimer.start();checkUpdates(false);}});
}
Backend::~Backend(){m_scope.disconnect(this);if(m_scope.state()!=QProcess::NotRunning){m_scope.kill();m_scope.waitForFinished(100);}if(m_notifier)m_notifier->setEnabled(false);if(m_fd>=0)close(m_fd);if(m_proc.state()!=QProcess::NotRunning){m_proc.disconnect(this);m_proc.kill();m_proc.waitForFinished(100);}}
int Backend::activeCount()const{int n=0;for(const auto& v:m_profiles)if(v.toMap().value("active").toBool())++n;return n;}
void Backend::setOpened(bool b){if(b==m_opened)return;m_opened=b;m_geo.setOpened(b);emit openedChanged();if(b){m_iconsLoaded=false;m_icons.clear();refresh();m_timer.start();
 }else m_timer.stop();}
void Backend::setRefreshSeconds(int n){n=qBound(2,n,30);if(n==m_seconds)return;m_seconds=n;QSettings("WG Tray","WG Tray").setValue("ui/refreshSeconds",n);m_timer.setInterval(n*1000);emit refreshSecondsChanged();}
void Backend::setError(const QString& x){if(x==m_error)return;m_error=x;emit errorChanged();}void Backend::setNotice(const QString& x){if(x==m_notice)return;m_notice=x;emit noticeChanged();}void Backend::clearMessage(){setError({});setNotice({});}
void Backend::queueRefresh(){if(m_busy){m_pending=true;return;}m_debounce.start();}
void Backend::networkEvent(){bool relevant=false,route=false;alignas(nlmsghdr) char buf[32768];for(;;){ssize_t n=recv(m_fd,buf,sizeof buf,MSG_DONTWAIT);if(n<=0){if(n<0&&errno==ENOBUFS)relevant=true;break;}int len=int(n);for(nlmsghdr* h=reinterpret_cast<nlmsghdr*>(buf);NLMSG_OK(h,len);h=NLMSG_NEXT(h,len)){if(h->nlmsg_type==RTM_NEWROUTE||h->nlmsg_type==RTM_DELROUTE||h->nlmsg_type==RTM_NEWADDR||h->nlmsg_type==RTM_DELADDR){route=true;continue;}if(h->nlmsg_type!=RTM_NEWLINK&&h->nlmsg_type!=RTM_DELLINK)continue;if(h->nlmsg_len<NLMSG_LENGTH(sizeof(ifinfomsg)))continue;auto* info=reinterpret_cast<ifinfomsg*>(NLMSG_DATA(h));int alen=IFLA_PAYLOAD(h);QString name;bool wireguard=false;for(rtattr* a=IFLA_RTA(info);RTA_OK(a,alen);a=RTA_NEXT(a,alen)){if(a->rta_type==IFLA_IFNAME&&RTA_PAYLOAD(a)>0)name=QString::fromUtf8(static_cast<const char*>(RTA_DATA(a)),int(strnlen(static_cast<const char*>(RTA_DATA(a)),RTA_PAYLOAD(a))));if(a->rta_type==IFLA_LINKINFO){int ilen=RTA_PAYLOAD(a);for(rtattr* ia=static_cast<rtattr*>(RTA_DATA(a));RTA_OK(ia,ilen);ia=RTA_NEXT(ia,ilen))if(ia->rta_type==IFLA_INFO_KIND&&RTA_PAYLOAD(ia)>=9&&memcmp(RTA_DATA(ia),"wireguard",9)==0)wireguard=true;}}if(wireguard)relevant=true;for(const auto& v:m_profiles)if(v.toMap().value("name").toString()==name){relevant=true;break;}}}if(route&&m_clock.elapsed()>=m_ignoreRouteUntil)m_geo.routeChanged();if(relevant)queueRefresh();}
void Backend::refresh(){if(busy())return;launch({"inspect"},{},"inspect");}
void Backend::launch(const QStringList& a,const QByteArray& data,const QString& op,const QString& name,const QString& path){if(m_busy)return;if(op=="up"||op=="down"){m_geoAwaitInspect=true;m_geo.suspend();}m_op=op;m_name=name;m_path=path;m_input=data;m_busy=true;emit busyChanged();QStringList args{"--disable-internal-agent",Helper};args+=a;m_proc.setArguments(args);m_proc.start();}
void Backend::manage(const QString& op,const QString& n,const QStringList& extra,const QByteArray& data,const QString& path){if(busy())return;if(!valid(n)){setError(tr("Interface name must be 1–15 supported characters."));return;}clearMessage();QStringList a{(op=="up"||op=="down")?QStringLiteral("toggle"):QStringLiteral("manage"),op=="export"?QStringLiteral("read"):op,n};a+=extra;launch(a,data,op,n,path);}
QString Backend::appearance()const{
 return QSettings("WG Tray","WG Tray").value("ui/theme","Dark").toString();
}
void Backend::setAppearance(const QString& mode){
 if(mode!="Dark" && mode!="Light" && mode!="System")return;
 QSettings("WG Tray","WG Tray").setValue("ui/theme",mode);
 emit prefsChanged();
}
bool Backend::maskIp()const{return QSettings("WG Tray","WG Tray").value("ui/mask",false).toBool();}
void Backend::setMaskIp(bool on){
 QSettings("WG Tray","WG Tray").setValue("ui/mask",on);
 emit prefsChanged();
}
QStringList Backend::appIcons(const QString& name){
 const auto ids=selectedApps(name);
 if(ids.isEmpty())return {};
 if(!m_iconsLoaded){
  for(const auto &a:desktopapps::scan())if(a.reason.isEmpty())m_icons.insert(a.id,a.icon);
  m_iconsLoaded=true;
 }
 QStringList urls;
 for(const auto &id:ids){
  const auto key="url:"+id;
  if(!m_icons.contains(key))m_icons.insert(key,desktopapps::iconUrl(m_icons.value(id)));
  auto u=m_icons.value(key);
  if(!u.isEmpty())urls<<u;
  if(urls.size()==3)break;
 }
 return urls;
}
void Backend::reconnect(const QString& name){
 auto p=findProfile(name);
 if(!m_ready||m_busy||!m_reconnect.isEmpty()||!p.value("active").toBool()||
    !p.value("managed").toBool()||p.value("blocked").toBool())return;
 if(!p.value("conflicts").toString().isEmpty()){
  setError(tr("Resolve conflicts before reconnecting: %1").arg(p.value("conflicts").toString()));return;
 }
 m_reconnect=name;m_reconnectRev=p.value("revision").toString();
 toggle(name,false);
 if(!m_busy)m_reconnect.clear();
}
void Backend::toggle(const QString& n,bool on){
 if(busy())return;
 auto p=findProfile(n);const auto mode=p.value("routingMode").toString();
 if(on&&(mode=="apps-include"||mode=="apps-bypass")){if(p.value("routingUid").toString()!=QString::number(getuid())){setError(tr("Application-routing profile belongs to another user. Restore and save routing again."));return;}if(!m_ready||!p.value("managed").toBool()||p.value("blocked").toBool())return;prepareScope(n);return;}
 manage(on?"up":"down",n);
}void Backend::autostart(const QString& n,bool on){
 if(m_busy||!m_ready)return;
 auto p=findProfile(n);if(p.isEmpty()||p.value("blocked").toBool()||!p.value("managed").toBool())return;
 if(p.value("routingMode").toString().startsWith("apps-")){
  if(p.value("routingUid").toString()!=QString::number(getuid())){setError(tr("This routing profile belongs to another user."));return;}
  QSettings settings("WG Tray","WG Tray");
  if(on){for(const auto&v:m_profiles){auto other=v.toMap();if(other.value("name").toString()!=n&&other.value("routingMode").toString().startsWith("apps-")&&other.value("autostart").toBool()){setError(tr("Only one application-routing profile can start at login. Disable the other first."));return;}}}
  settings.setValue("routing/login/"+n,on);settings.sync();if(settings.status()!=QSettings::NoError){setError(tr("Could not save login startup."));return;}refresh();return;
 }manage(on?"enable":"disable",n);
}void Backend::remove(const QString& n){manage("delete",n);}void Backend::edit(const QString& n){manage("edit",n);}void Backend::create(const QString& n,const QString& text){auto b=text.toUtf8();if(b.size()>MaxConfig){setError(tr("Configuration too large."));return;}manage("create",n,{},b);}void Backend::save(const QString& n,const QString& text,const QString& rev,bool storeDns){auto b=text.toUtf8();if(b.size()>MaxConfig){setError(tr("Configuration too large."));return;}QStringList args{rev};if(storeDns)args<<"--store-dns";manage("save-edit",n,args,b);}
void Backend::importFile(const QString& n,const QString& path){QFile f(local(path));if(!f.open(QIODevice::ReadOnly)){setError(tr("Cannot open import file."));return;}auto b=f.read(MaxConfig+1);if(b.size()>MaxConfig){setError(tr("Configuration too large."));return;}manage("create",n,{},b);}
void Backend::exportFile(const QString& n,const QString& path){if(!QDir::isAbsolutePath(local(path))){setError(tr("Enter an absolute export path."));return;}manage("export",n,{}, {},local(path));}
void Backend::disconnectAll(){if(m_busy)return;m_disconnect.clear();for(const auto& v:m_profiles){auto p=v.toMap();if(p.value("active").toBool()&&p.value("managed").toBool()&&!p.value("blocked").toBool())m_disconnect<<p.value("name").toString();}nextDisconnect();}
void Backend::nextDisconnect(){if(m_disconnect.isEmpty()){refresh();return;}QString n=m_disconnect.takeFirst();manage("down",n);}
void Backend::finish(int code,QProcess::ExitStatus status){if(!m_busy)return;auto doc=QJsonDocument::fromJson(m_proc.readAllStandardOutput());auto o=doc.object();const QString op=m_op,name=m_name,path=m_path; m_input.clear();m_busy=false;emit busyChanged();bool good=code==0&&status==QProcess::NormalExit&&doc.isObject()&&!o.contains("error");if(!good){m_reconnect.clear();if(op=="inspect") {m_launchProfile.clear();m_launchId.clear();m_ready=false;emit changed();if(m_geoAwaitInspect){m_geoAwaitInspect=false;m_geo.resume(m_geoActionSucceeded);m_geoActionSucceeded=false;}}setError(o.value("error").toString(code==126?tr("Authorization cancelled."):tr("Helper failed or authorization was denied (%1).").arg(code)));m_disconnect.clear();if(op=="up"||op=="down"){m_geoAwaitInspect=false;m_geoActionSucceeded=true;m_ignoreRouteUntil=m_clock.elapsed()+180;m_geo.resume(true);}if(op!="inspect")QTimer::singleShot(0,this,&Backend::refresh);return;}if(op=="inspect"){QSet<QString> before,after;for(const auto& v:m_profiles)if(v.toMap().value("active").toBool())before.insert(v.toMap().value("name").toString());apply(o);for(const auto& v:m_profiles)if(v.toMap().value("active").toBool())after.insert(v.toMap().value("name").toString());const bool transition=!m_geoActionSucceeded&&m_geoHaveBaseline&&before!=after;m_geoHaveBaseline=true;m_geoAwaitInspect=false;m_geoActionSucceeded=false;if(transition)m_geo.routeChanged();else m_geo.resume(false);if(m_pending){m_pending=false;queueRefresh();}if(!m_launchProfile.isEmpty()){auto n=m_launchProfile,id=m_launchId;m_launchProfile.clear();m_launchId.clear();doLaunchRoutedApp(n,id);}if(!m_reconnect.isEmpty()){
  const QString n=m_reconnect;m_reconnect.clear();
  auto p=findProfile(n);
  if(!m_ready||p.isEmpty()||p.value("active").toBool()||!p.value("managed").toBool()||
     p.value("blocked").toBool()||p.value("revision").toString()!=m_reconnectRev||
     !p.value("conflicts").toString().isEmpty()){
   setError(tr("Reconnect stopped. Check current tunnel state, routes and configuration."));return;
  }
  toggle(n,true);return;
 }if(!m_loginChecked)QTimer::singleShot(0,this,&Backend::loginStartup);return;}if(op=="up"||op=="down")m_geoActionSucceeded=true;if(op=="down" && name==m_reconnect){m_geoActionSucceeded=true;m_ignoreRouteUntil=m_clock.elapsed()+180;refresh();return;}if(op=="edit"){QByteArray bytes=QByteArray::fromBase64(o.value("content").toString().toLatin1());QString text=QString::fromUtf8(bytes);if(text.toUtf8()!=bytes || bytes.contains('\0'))setError(tr("This configuration is not UTF-8 text. Export or edit it in the terminal instead."));else emit editorLoaded(name,text,o.value("revision").toString());bytes.fill('\0');}else if(op=="export"){QByteArray data=QByteArray::fromBase64(o.value("content").toString().toLatin1());QByteArray p=QFile::encodeName(path);int fd=::open(p.constData(),O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC,0600);if(fd<0)setError(tr("Cannot create export file (existing files are never overwritten)."));else{qint64 offset=0;bool ok=true;while(offset<data.size()){ssize_t n=::write(fd,data.constData()+offset,size_t(data.size()-offset));if(n<0&&errno==EINTR)continue;if(n<=0){ok=false;break;}offset+=n;}if(::fsync(fd))ok=false;::close(fd);if(ok)setNotice(tr("Exported with private permissions."));else setError(tr("Export incomplete; remove the partial file manually."));}data.fill('\0');}else {setNotice(tr("Operation completed: %1").arg(name));if(op=="routing"){QSettings settings("WG Tray","WG Tray");settings.setValue("routing/apps/"+name,m_routeApps);if(!m_routeMode.startsWith("apps-"))settings.remove("routing/login/"+name);m_routeApps.clear();emit editorSaved();}else if(op=="save-edit"||op=="create")emit editorSaved();else if(op=="delete"){QSettings settings("WG Tray","WG Tray");settings.remove("routing/login/"+name);settings.remove("routing/apps/"+name);}}if(!m_disconnect.isEmpty()){QTimer::singleShot(0,this,&Backend::nextDisconnect);return;}if(op=="up"||op=="down"){m_geoAwaitInspect=false;m_ignoreRouteUntil=m_clock.elapsed()+180;m_geo.resume(true);}m_pending=false;QTimer::singleShot(0,this,&Backend::refresh);}
QVariantMap Backend::graphFrame(const QString& name,bool sampleNow){
 if(!m_opened || !m_ready || !valid(name))return {};
 auto it=m_samples.find(name);
 if(it==m_samples.end())return {};
 const auto now=m_clock.elapsed();
 if(sampleNow)it->traffic.sample(now,"/sys/class/net/"+name+"/statistics/");
 return it->traffic.frame(now);
}
void Backend::apply(const QJsonObject& o){if(!o.value("profiles").isArray()){m_ready=false;setError(tr("Invalid helper response."));emit changed();return;}QVariantList next;QSet<QString> present;const qint64 now=m_clock.elapsed();for(auto v:o.value("profiles").toArray()){QVariantMap p=v.toObject().toVariantMap();const QString n=p.value("name").toString();bool a=p.value("active").toBool();if(a){present.insert(n);auto rx=p.value("rx").toString().toULongLong(),tx=p.value("tx").toString().toULongLong();
 const bool known=m_samples.contains(n);
 auto& prev=m_samples[n];
 const bool reset=!known || rx<prev.rx || tx<prev.tx;
 if(reset){prev=Sample{};prev.since=now;}
 const double dt=(now-prev.at)/1000.0;
 const bool measured=!reset && dt>0;
 const double down=measured?(rx-prev.rx)/dt:0;
 const double up=measured?(tx-prev.tx)/dt:0;
 if(measured && m_opened)prev.traffic.inspect(now,down,up);
 p["rxRate"]=down;
 p["txRate"]=up;
 prev.rx=rx;prev.tx=tx;prev.at=now;
 p["uptime"]=(now-prev.since)/1000;
 }else{p["rxRate"]=0;p["txRate"]=0;p["uptime"]=0;}if(p.value("routingMode").toString().startsWith("apps-")){
 QSettings settings("WG Tray","WG Tray");bool own=p.value("routingUid").toString()==QString::number(getuid());p["autostart"]=own&&settings.value("routing/login/"+n,false).toBool();p["autostartSupported"]=own;p["ownsApps"]=own;p["appCount"]=own?settings.value("routing/apps/"+n).toStringList().size():0;
 }p["handshakeAge"]=p.value("handshake").toLongLong()>0?qMax(qint64(0),QDateTime::currentSecsSinceEpoch()-p.value("handshake").toLongLong()):qint64(-1);next<<p;}for(auto it=m_samples.begin();it!=m_samples.end();){if(!present.contains(it.key()))it=m_samples.erase(it);else++it;}m_profiles=next;m_ready=true;syncShortcuts();emit changed();}
QString Backend::formatBytes(double n)const{const QStringList units{"B","KiB","MiB","GiB","TiB"};int i=0;while(n>=1024&&i<units.size()-1){n/=1024;++i;}return QString::number(n,'f',i?1:0)+" "+units[i];}QString Backend::formatDuration(double v)const{qint64 n=qMax(qint64(0),qint64(v));return QString("%1:%2:%3").arg(n/3600,2,10,QChar('0')).arg(n/60%60,2,10,QChar('0')).arg(n%60,2,10,QChar('0'));}

QUrl Backend::logoUrl()const{QString base=QStringLiteral("/usr/share/plasma/plasmoids/dev.vaggos.wgtray/contents/images/");return QUrl::fromLocalFile(base+(!m_error.isEmpty()?"error.svg":!m_ready?"wait.svg":activeCount()?"online.svg":"fallback.svg"));}

QVariantMap Backend::findProfile(const QString&name)const{for(const auto&v:m_profiles){auto p=v.toMap();if(p.value("name").toString()==name)return p;}return {};}
void Backend::prepareScope(const QString&name){
 if(m_busy)return;
 clearMessage();m_scopeName=name;m_busy=true;emit busyChanged();m_scope.setArguments({"--user","start","wgtrayapps.slice"});m_scopeTimer.start(6000);m_scope.start();
}
void Backend::scopeFinished(bool ok){
 if(m_scopeName.isEmpty())return;
 m_scopeTimer.stop();auto name=m_scopeName;m_scopeName.clear();m_busy=false;emit busyChanged();
 if(!ok||!appstate::inode(getuid())){setError(tr("Could not start the user routing slice. Check systemd user session."));return;}manage("up",name);
}
QVariantList Backend::installedApps()const{
 QVariantList list;for(const auto&a:desktopapps::scan()){QVariantMap row;row["id"]=a.id;row["name"]=a.name;row["icon"]=desktopapps::iconUrl(a.icon);row["source"]=a.source;row["eligible"]=a.reason.isEmpty();row["reason"]=a.reason;list<<row;}return list;
}
bool Backend::addManualApp(const QString&value){
 auto path=local(value.trimmed());QFileInfo f(path);if(!f.isAbsolute()||!f.isFile()||!f.isExecutable()){setError(tr("Enter the absolute path of an executable or executable AppImage."));return false;}
 QSettings settings("WG Tray","WG Tray");auto paths=settings.value("routing/manualApps").toStringList();if(paths.size()>=128&&!paths.contains(path)){setError(tr("Too many manual applications."));return false;}if(!paths.contains(path))paths<<path;settings.setValue("routing/manualApps",paths);settings.sync();return settings.status()==QSettings::NoError;
}
void Backend::loginStartup(){
 if(m_loginChecked||m_busy||!m_ready)return;
 m_loginChecked=true;
 auto dir=QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);if(dir.isEmpty())return;
 auto key=QCryptographicHash::hash(qgetenv("XDG_SESSION_ID"),QCryptographicHash::Sha256).toHex().left(16);
 QFile marker(dir+"/wgtray-login-"+QString::fromLatin1(key));
 if(!marker.open(QIODevice::WriteOnly|QIODevice::NewOnly))return;
 for(const auto&v:m_profiles){auto p=v.toMap();if(!p.value("routingMode").toString().startsWith("apps-")||!p.value("autostart").toBool()||p.value("active").toBool()||p.value("blocked").toBool())continue;
  if(!p.value("conflicts").toString().isEmpty()){setError(tr("Login startup skipped for %1: routing conflict with %2").arg(p.value("name").toString(),p.value("conflicts").toString()));return;}
  toggle(p.value("name").toString(),true);return;
 }
}
QStringList Backend::selectedApps(const QString&name)const{QSettings settings("WG Tray","WG Tray");return settings.value("routing/apps/"+name).toStringList();}
// Synchronize per-user shortcuts only on selection or desktop entry changes.
// Keep ordinary status polls independent of the installed app inventory.
void Backend::syncShortcuts(){
 QJsonObject choices;
 for(const auto& item:m_profiles){
  const auto p=item.toMap();
  if(!p.value("ownsApps").toBool())continue;
  const auto name=p.value("name").toString();
  for(const auto& id:selectedApps(name)){
   if(id.startsWith("manual:"))continue;
   auto list=choices.value(id).toArray();list.append(name);choices[id]=list;
  }
 }
 if(m_syncing){m_syncPending=true;return;}
 const auto fingerprint=QJsonDocument(choices).toJson(QJsonDocument::Compact);
 if(fingerprint==m_shortcuts)return;
 const auto base=QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
 if(choices.isEmpty()&&!QFileInfo::exists(base+"/wg-tray/launchers.json")){
  m_shortcuts=fingerprint;return;
 }
 QJsonObject wanted;
 QStringList unavailable;
 if(!choices.isEmpty()){
  for(const auto& dir:desktopapps::applications()){
   if(QDir(dir).exists()&&!m_desktops.directories().contains(dir))m_desktops.addPath(dir);
  }
  for(const auto& a:desktopapps::scan()){
   if(!choices.contains(a.id)||!a.reason.isEmpty()||a.desktop.isEmpty())continue;
   wanted[a.id]=QJsonObject{{"profiles",choices.value(a.id)},{"source",a.desktop},
                            {"flatpak",a.source=="Flatpak"?a.args.value(0):QString()}};
  }
  for(const auto& id:choices.keys())if(!wanted.contains(id))unavailable<<id;
 }
 auto job=new QProcess(this);
 m_syncing=true;
 const auto payload=QJsonDocument(wanted).toJson(QJsonDocument::Compact);
 connect(job,&QProcess::started,this,[job,payload]{job->write(payload);job->closeWriteChannel();});
 auto finishSync=[this,job,fingerprint,unavailable](bool ok){
  m_syncing=false;
  auto result=QJsonDocument::fromJson(job->readAllStandardOutput());
  job->deleteLater();
  auto skipped=unavailable;
  if(ok&&result.isArray()){
   m_shortcuts=fingerprint;
   for(const auto& id:result.array())skipped<<id.toString();
  }else{
   m_shortcuts.clear();
   setError(tr("Menu routing failed. Use Run until shortcuts are refreshed."));
  }
  if(!skipped.isEmpty())
   setError(tr("Use Run for unavailable or custom menu entries: %1").arg(skipped.join(", ")));
  if(m_syncPending){m_syncPending=false;syncShortcuts();}
 };
 connect(job,&QProcess::finished,this,[finishSync](int code,QProcess::ExitStatus status){
  finishSync(code==0&&status==QProcess::NormalExit);
 });
 connect(job,&QProcess::errorOccurred,this,[finishSync](QProcess::ProcessError e){
  if(e==QProcess::FailedToStart)finishSync(false);
 });
 job->start("/usr/libexec/wg-tray-flatpak",{"--sync"});
}

// A list edit changes only which launches use the existing slice.
bool Backend::saveApps(const QString &name,const QString &mode,const QString &revision,
                       const QStringList &previous,const QStringList &apps){
 if(m_busy)return false;
 clearMessage();
 const auto p=findProfile(name);
 if(!m_ready || !valid(name) || !p.value("managed").toBool() || p.value("blocked").toBool()
    || !p.value("routingError").toString().isEmpty() || revision.isEmpty()
    || p.value("revision").toString()!=revision || p.value("routingMode").toString()!=mode
    || (mode!="apps-include" && mode!="apps-bypass")
    || p.value("routingUid").toString()!=QString::number(getuid())){
  setError(tr("Profile changed or belongs to another user. Reopen Routing."));return false;
 }
 if(p.value("active").toBool()){
  auto inode=appstate::inode(getuid());
  if(!inode||!p.value("appScopeReady").toBool()||p.value("appScopeInode").toString()!=QString::number(inode)){
   setError(tr("The routing group changed. Reconnect in this session."));return false;
  }
 }
 if(apps.size()>128||QSet<QString>(apps.begin(),apps.end()).size()!=apps.size()){
  setError(tr("Select up to 128 distinct apps."));return false;
 }
 QSettings settings("WG Tray","WG Tray");
 const auto key="routing/apps/"+name;
 settings.sync();
 if(settings.status()!=QSettings::NoError||settings.value(key).toStringList()!=previous){
  setError(tr("Saved apps changed. Reopen Routing."));return false;
 }
 if(previous==apps)return true;
 m_iconsLoaded=false;m_icons.clear();
 QSet<QString> eligible;
 for(const auto &a:desktopapps::scan())if(a.reason.isEmpty())eligible.insert(a.id);
 for(const auto &id:apps)if(!eligible.contains(id)){
  setError(tr("An app is no longer available. Review the selection."));return false;
 }
 settings.setAtomicSyncRequired(true);
 settings.setValue(key,apps);settings.sync();
 if(settings.status()!=QSettings::NoError){
  settings.setValue(key,previous);settings.sync();
  setError(tr("Could not save your app list. Check user settings."));return false;
 }
 for(auto &item:m_profiles){
  auto row=item.toMap();
  if(row.value("name").toString()==name){row["appCount"]=apps.size();item=row;break;}
 }
 emit changed();
 syncShortcuts();
 setNotice(tr("Saved. Quit changed apps fully and reopen from the menu."));
 return true;
}
void Backend::saveRouting(const QString&name,const QString&mode,const QString&rules,const QString&rev,const QStringList&apps,bool storeDns){
 if(m_busy)return;
 m_iconsLoaded=false;m_icons.clear();
 auto p=findProfile(name);if(!m_ready||p.isEmpty()||p.value("active").toBool()||p.value("blocked").toBool()){setError(tr("Disconnect the tunnel before saving routing."));return;}
 if(apps.size()>128||rules.toUtf8().size()>32768){setError(tr("Too many routing rules."));return;}
 if(mode.startsWith("apps-")){QSet<QString> eligible;for(const auto&a:desktopapps::scan())if(a.reason.isEmpty())eligible.insert(a.id);for(const auto&id:apps)if(!eligible.contains(id)){setError(tr("A selected app cannot be routed. Deselect it or add its actual executable."));return;}}
 m_routeApps=apps;m_routeMode=mode;QStringList args{mode,rev};if(storeDns)args<<"--store-dns";manage("routing",name,args,rules.toUtf8());
}
void Backend::launchRoutedApp(const QString&name,const QString&id){
 if(m_busy)return;
 if(!selectedApps(name).contains(id)){setError(tr("Select and save this application first."));return;}
 m_launchProfile=name;m_launchId=id;refresh();
}
void Backend::doLaunchRoutedApp(const QString&name,const QString&id){
 auto p=findProfile(name);auto mode=p.value("routingMode").toString();
 if(m_busy||!m_ready||!p.value("active").toBool()||!p.value("appScopeReady").toBool()||p.value("routingUid").toString()!=QString::number(getuid())||!appstate::inode(getuid())||p.value("appScopeInode").toString()!=QString::number(appstate::inode(getuid()))||(mode!="apps-include"&&mode!="apps-bypass")){setError(tr("Application routing is not ready. Reconnect this profile in the current session."));return;}
 if(!selectedApps(name).contains(id)){setError(tr("Select and save this application first."));return;}
 for(const auto&a:desktopapps::scan())if(a.id==id&&a.reason.isEmpty()){
  if(a.source=="Flatpak"){
   auto *proc=new QProcess(this);
   auto *timer=new QTimer(proc);
   timer->setSingleShot(true);
   connect(timer,&QTimer::timeout,proc,&QProcess::kill);
   auto finishLaunch=[this,proc,timer](bool ok){
    timer->stop();m_flatLaunching=false;emit busyChanged();
    auto reason=QString::fromUtf8(proc->readAllStandardOutput()).trimmed().left(220);
    proc->deleteLater();
    if(ok)setNotice(tr("Flatpak launched in the verified routing group."));
    else setError(reason.isEmpty()?tr("Could not verify the Flatpak launch. Check the user session."):reason);
    queueRefresh();
   };
   connect(proc,&QProcess::errorOccurred,this,[finishLaunch](QProcess::ProcessError e){
    if(e==QProcess::FailedToStart)finishLaunch(false);
   });
   connect(proc,&QProcess::finished,this,[finishLaunch](int code,QProcess::ExitStatus status){
    finishLaunch(code==0&&status==QProcess::NormalExit);
   });
   clearMessage();m_flatLaunching=true;emit busyChanged();
   auto args=a.args;args<<name<<mode<<p.value("revision").toString()<<p.value("appScopeInode").toString();
   timer->start(55000);
   proc->start(a.exe,args);
   return;
  }
  QStringList args{"--user","--scope","--quiet","--slice=wgtrayapps.slice","--",a.exe};args+=a.args;
  if(QProcess::startDetached("/usr/bin/systemd-run",args))setNotice(tr("Launch requested for %1. Close any existing instance first.").arg(a.name));else setError(tr("Could not launch the application routing scope."));return;
 }
 setError(tr("Application no longer available or uses unsupported activation."));
}

bool Backend::autoUpdates()const{
 return QSettings("WG Tray","WG Tray").value("updates/automatic",true).toBool();
}
void Backend::setAutoUpdates(bool enabled){
 QSettings("WG Tray","WG Tray").setValue("updates/automatic",enabled);
 if(enabled){m_updateTimer.start();checkUpdates(false);}else m_updateTimer.stop();
 emit updateChanged();
}
void Backend::checkUpdates(bool download){
 if(m_checkingUpdates||m_updateStage=="installed"||(download&&(m_nextVersion.isEmpty()||busy())))return;
 if(autoUpdates())m_updateTimer.start();
 auto *job=new QProcess(this);
 auto *timeout=new QTimer(job);
 QStringList args;
 if(download){
  if(m_customChannel)args<<QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)<<m_nextVersion;
  else args<<"--install"<<m_nextVersion;
 }
 m_checkingUpdates=true;
 m_installing=download;
 m_updateStage=download?"download":"checking";
 m_updateMessage=download?tr("Fetching the signed release…"):tr("Checking release signature…");
 emit updateChanged();
 if(download)emit busyChanged();
 auto consume=[this,job,timeout](){
  while(job->canReadLine()){
   const auto result=QJsonDocument::fromJson(job->readLine()).object();
   const auto stage=result.value("stage").toString();
   if(stage=="approval"||stage=="installing"){
    // Never kill a package transaction while waiting for approval or installation.
    timeout->stop();
    m_updateStage=stage;
    m_updateMessage=stage=="approval"?tr("Approve the system prompt."):tr("Installing package…");
   }else if(stage=="download"||stage=="verify"){
    m_updateStage=stage;
    m_updateMessage=stage=="download"?tr("Downloading package…"):tr("Checking SHA-256…");
   }else if(result.contains("message"))job->setProperty("result",result);
   emit updateChanged();
  }
 };
 auto finishJob=[this,job,timeout,consume,download](bool ok){
  timeout->stop();consume();
  auto result=ok?job->property("result").toJsonObject():QJsonObject();
  m_updateMessage=result["message"].toString(tr("Update could not complete. Check the installed version."));
  m_updateStage=result["stage"].toString(result.isEmpty()?"error":"saved");
  m_nextVersion=result["version"].toString();
  m_customChannel=result["custom"].toBool();
  m_checkingUpdates=false;m_installing=false;
  job->deleteLater();emit updateChanged();
  if(download){emit busyChanged();queueRefresh();}
 };
 connect(job,&QProcess::readyReadStandardOutput,this,consume);
 connect(job,&QProcess::finished,this,[finishJob](int code,QProcess::ExitStatus status){
   finishJob(code==0&&status==QProcess::NormalExit);
 });
 connect(job,&QProcess::errorOccurred,this,[finishJob](QProcess::ProcessError e){
   if(e==QProcess::FailedToStart)finishJob(false);
 });
 timeout->setSingleShot(true);
 connect(timeout,&QTimer::timeout,job,&QProcess::kill);
 timeout->start(60000);
 job->start("/usr/libexec/wg-tray-update-check",args);
}
void Backend::restartUpdated(){
 if(m_updateStage!="installed"||busy())return;
 auto *restart=new QProcess(this);
 auto failed=[this,restart](){
  restart->deleteLater();
  m_updateMessage=tr("Could not reload Plasma. Sign out and back in to finish.");emit updateChanged();
 };
 connect(restart,&QProcess::errorOccurred,this,[failed](QProcess::ProcessError e){
  if(e==QProcess::FailedToStart)failed();
 });
 connect(restart,&QProcess::finished,this,[restart,failed](int code,QProcess::ExitStatus status){
  if(code!=0||status!=QProcess::NormalExit)failed();else restart->deleteLater();
 });
 restart->start("/usr/bin/systemctl",{"--user","--no-block","restart","plasma-plasmashell.service"});
}
