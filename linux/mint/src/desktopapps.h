#pragma once
#include <algorithm>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QIcon>
#include <QPixmap>
#include <QMap>
#include <QProcess>
#include <QSet>
#include <QSettings>
#include <QStandardPaths>
#include <QStringList>
#include <QVariantMap>
#include <QVariantList>
#include <QCryptographicHash>
#include <QUrl>
#include <QSaveFile>
#include <QRegularExpression>
namespace desktopapps {
struct App {QString id,name,icon,exe;QStringList args;QString source,reason,desktop;};
inline QStringList flatpakRoots(){return {QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)+"/flatpak/exports/share",QDir::homePath()+"/.local/share/flatpak/exports/share","/var/lib/flatpak/exports/share"};}
inline QStringList applications(){
 auto dirs=QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation);
 for(const auto&root:flatpakRoots())dirs<<root+"/applications";
 dirs.removeDuplicates();return dirs;
}
inline QString iconUrl(const QString&name){
 if(QFileInfo(name).isFile()&&QFileInfo(name).isAbsolute())return QUrl::fromLocalFile(name).toString();
 if(name.isEmpty()||name.contains('/')||name.contains('\\'))return {};
 auto icon=QIcon::fromTheme(name);
 if(icon.isNull()){
  QStringList roots=flatpakRoots();roots<<"/usr/share"<<QDir::homePath()+"/.local/share";
  for(const auto&root:roots){
   for(const auto&size:QStringList{"64x64","48x48","128x128","scalable","32x32","256x256"}){
    for(const auto&ext:QStringList{".png",".svg",".xpm"}){
     auto path=root+"/icons/hicolor/"+size+"/apps/"+name+ext;
     if(QFileInfo(path).isFile())return QUrl::fromLocalFile(path).toString();
    }
   }
   for(const auto&ext:QStringList{".png",".svg",".xpm"}){auto path=root+"/pixmaps/"+name+ext;if(QFileInfo(path).isFile())return QUrl::fromLocalFile(path).toString();}
  }
  return {};
 }
 // QML can load a local PNG without access to the desktop's icon theme.
 auto dir=QStandardPaths::writableLocation(QStandardPaths::CacheLocation)+"/wgtray-app-icons";
 if(!QDir().mkpath(dir))return {};
 auto key=QCryptographicHash::hash((QIcon::themeName()+":"+name).toUtf8(),QCryptographicHash::Sha256).toHex();
 auto path=dir+"/"+QString::fromLatin1(key)+".png";
 if(!QFileInfo(path).isFile()){QSaveFile f(path);if(!f.open(QIODevice::WriteOnly)||!icon.pixmap(48,48).save(&f,"PNG")||!f.commit())return {};}
 return QUrl::fromLocalFile(path).toString();
}
inline QList<App> scan(){
 QList<App> result;QSet<QString> seen;
 for(const auto&dir:applications()){
  QDirIterator it(dir,{"*.desktop"},QDir::Files,QDirIterator::Subdirectories);
  while(it.hasNext()&&result.size()<1500){
   const QString file=it.next();QString id=QDir(dir).relativeFilePath(file);id.replace('/','-');
   if(seen.contains(id))continue;
   QFile f(file);if(!f.open(QIODevice::ReadOnly)||f.size()>65536)continue;
   // Our user override keeps the same ID. Discover the original below it.
   if(f.peek(21).startsWith("# WG Tray desktop v1\n"))continue;
   seen.insert(id);
   QString section;QMap<QString,QString> entries;while(!f.atEnd()){auto l=QString::fromUtf8(f.readLine()).trimmed();if(l.startsWith('[')){section=l;continue;}if(section!="[Desktop Entry]"||l.startsWith('#'))continue;auto n=l.indexOf('=');if(n>0)entries.insert(l.left(n),l.mid(n+1));}
   if(entries.value("Type")!="Application"||entries.value("Hidden")=="true"||entries.value("NoDisplay")=="true"||entries.value("Terminal")=="true")continue;
   auto args=QProcess::splitCommand(entries.value("Exec"));
   if(args.isEmpty()||entries.value("Name").isEmpty())continue;
   auto exe=args.takeFirst();auto path=QStandardPaths::findExecutable(exe);
   App a{id,entries.value("Name").left(120),entries.value("Icon"),path,{},"Native",{},file};
   const bool flatpak=!entries.value("X-Flatpak").isEmpty()||path.endsWith("/flatpak")||dir.contains("/flatpak/exports/");
   if(flatpak){
    a.source="Flatpak";
    QString app=entries.value("X-Flatpak");
    if(app.isEmpty())app=id.chopped(8);
    static const QRegularExpression validId(QStringLiteral(R"(\A[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)+\.[A-Za-z_][A-Za-z0-9_-]*\z)"));
    if(app.size()>255||!validId.match(app).hasMatch())a.reason="Invalid Flatpak application ID.";
    else if(!QFileInfo("/usr/bin/flatpak").isExecutable()||!QFileInfo("/usr/bin/busctl").isExecutable())
     a.reason="Flatpak and systemd busctl are required.";
    // Reconstruct from the installed app ID. Never execute exported wrapper flags.
    a.exe="/usr/libexec/wg-tray-flatpak";a.args=QStringList{app};
    if(a.icon.isEmpty())a.icon=app;
    result<<a;continue;
   }
   if(entries.value("X-SnapInstanceName").size()>0||path.startsWith("/snap/")||path.endsWith("/snap")){a.source="Snap";a.reason="Snap launch may leave the routing scope.";result<<a;continue;}
   if(entries.value("DBusActivatable")=="true"){a.reason="D-Bus activation may launch outside the routing scope.";result<<a;continue;}
   if(path.isEmpty()||exe.contains('%')||path.endsWith("/gio")||path.endsWith("/gtk-launch")||path.endsWith("/env")||path.endsWith("/sh")||path.endsWith("/bash")||path.endsWith("/xdg-open")){a.reason="Launcher cannot be routed reliably. Add its actual executable instead.";result<<a;continue;}
   bool good=true;QStringList cleaned;
   for(auto arg:args){if(arg=="%f"||arg=="%F"||arg=="%u"||arg=="%U")continue;if(arg=="%c"){cleaned<<a.name;continue;}if(arg=="%k"){cleaned<<file;continue;}if(arg=="%i"){if(!a.icon.isEmpty())cleaned<<"--icon"<<a.icon;continue;}arg.replace("%%",QString(QChar(0x1f)));if(arg.contains('%')){good=false;break;}arg.replace(QChar(0x1f),'%');cleaned<<arg;}
   if(!good)a.reason="Unsupported desktop launch arguments.";else a.args=cleaned;
   result<<a;
  }
 }
 QSettings settings("WG Tray","WG Tray");
 for(const auto&path:settings.value("routing/manualApps").toStringList()){
  QFileInfo f(path);if(!f.isAbsolute()||!f.isFile()||!f.isExecutable())continue;
  auto id="manual:"+QString::fromLatin1(QCryptographicHash::hash(path.toUtf8(),QCryptographicHash::Sha256).toHex());
  const bool image=path.endsWith(".AppImage",Qt::CaseInsensitive);
  const auto base=f.completeBaseName();
  QString icon="application-x-executable";
  for(const auto& item:result){
   if(item.name.compare(base,Qt::CaseInsensitive)==0||item.exe==path||
      (image && base.startsWith(item.name+"-",Qt::CaseInsensitive))){
    if(!item.icon.isEmpty()){icon=item.icon;break;}
   }
  }
  result<<App{id,base,icon,path,{},image?"AppImage":"Manual",{},{}};
 }
 std::sort(result.begin(),result.end(),[](const App&a,const App&b){return a.name.compare(b.name,Qt::CaseInsensitive)<0;});return result;
}
}
