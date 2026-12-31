#pragma once
#include <QObject>
#include <QVariantList>
#include <QProcess>
#include <QTimer>
#include <QElapsedTimer>
#include <QHash>
#include <QSocketNotifier>
#include <QFileSystemWatcher>
#include <QJsonObject>
#include <QUrl>
#include "geolookup.h"
#include "traffic.h"
class Backend : public QObject {
 Q_OBJECT
 Q_PROPERTY(QString appearance READ appearance WRITE setAppearance NOTIFY prefsChanged)
 Q_PROPERTY(bool maskIp READ maskIp WRITE setMaskIp NOTIFY prefsChanged)
 Q_PROPERTY(bool autoUpdates READ autoUpdates WRITE setAutoUpdates NOTIFY updateChanged)
 Q_PROPERTY(QString updateMessage READ updateMessage NOTIFY updateChanged)
 Q_PROPERTY(bool checkingUpdates READ checkingUpdates NOTIFY updateChanged)
 Q_PROPERTY(QString updateStage READ updateStage NOTIFY updateChanged)
 Q_PROPERTY(QString nextVersion READ nextVersion NOTIFY updateChanged)
 Q_PROPERTY(bool customChannel READ customChannel NOTIFY updateChanged)
 Q_PROPERTY(bool installing READ installing NOTIFY updateChanged)
 Q_PROPERTY(bool updateAvailable READ updateAvailable NOTIFY updateChanged)
 Q_PROPERTY(QObject* location READ location CONSTANT)
 Q_PROPERTY(QUrl logoUrl READ logoUrl NOTIFY logoChanged)
 Q_PROPERTY(QVariantList profiles READ profiles NOTIFY changed)
 Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
 Q_PROPERTY(bool ready READ ready NOTIFY changed)
 Q_PROPERTY(QString error READ error NOTIFY errorChanged)
 Q_PROPERTY(QString notice READ notice NOTIFY noticeChanged)
 Q_PROPERTY(int activeCount READ activeCount NOTIFY changed)
 Q_PROPERTY(bool opened READ opened WRITE setOpened NOTIFY openedChanged)
 Q_PROPERTY(int refreshSeconds READ refreshSeconds WRITE setRefreshSeconds NOTIFY refreshSecondsChanged)
public:
 explicit Backend(QObject* parent=nullptr); ~Backend() override;
 QObject* location(){return &m_geo;}
 QUrl logoUrl() const;
 QString appearance()const;
 void setAppearance(const QString&);
 bool maskIp()const;
 void setMaskIp(bool);
 Q_INVOKABLE QVariantMap graphFrame(const QString& name, bool sampleNow);
 Q_INVOKABLE void reconnect(const QString&);
 Q_INVOKABLE QStringList appIcons(const QString&);
 bool autoUpdates()const;
 void setAutoUpdates(bool enabled);
 QString updateMessage()const{return m_updateMessage;}
 bool checkingUpdates()const{return m_checkingUpdates;}
 bool updateAvailable()const{return (m_updateStage=="available"||m_updateStage=="checking") && !m_nextVersion.isEmpty();}
 QString updateStage()const{return m_updateStage;}
 QString nextVersion()const{return m_nextVersion;}
 bool customChannel()const{return m_customChannel;}
 bool installing()const{return m_installing;}
 Q_INVOKABLE void restartUpdated();
 Q_INVOKABLE void checkUpdates(bool download);
 QVariantList profiles() const{return m_profiles;} bool busy()const{return m_busy||m_installing||m_flatLaunching;} bool ready()const{return m_ready;} QString error()const{return m_error;} QString notice()const{return m_notice;} int activeCount()const;
 bool opened()const{return m_opened;} void setOpened(bool); int refreshSeconds()const{return m_seconds;} void setRefreshSeconds(int);
 Q_INVOKABLE bool saveApps(const QString &name,const QString &mode,const QString &revision,const QStringList &previous,const QStringList &apps);
 Q_INVOKABLE QVariantList installedApps() const; Q_INVOKABLE bool addManualApp(const QString&); Q_INVOKABLE QStringList selectedApps(const QString&) const; Q_INVOKABLE void saveRouting(const QString&,const QString&,const QString&,const QString&,const QStringList&,bool storeDns=false); Q_INVOKABLE void launchRoutedApp(const QString&,const QString&);
 Q_INVOKABLE void refresh(); Q_INVOKABLE void toggle(const QString&,bool); Q_INVOKABLE void autostart(const QString&,bool); Q_INVOKABLE void remove(const QString&); Q_INVOKABLE void edit(const QString&); Q_INVOKABLE void create(const QString&,const QString&); Q_INVOKABLE void save(const QString&,const QString&,const QString&,bool storeDns=false); Q_INVOKABLE void importFile(const QString&,const QString&); Q_INVOKABLE void exportFile(const QString&,const QString&); Q_INVOKABLE void disconnectAll(); Q_INVOKABLE void clearMessage(); Q_INVOKABLE QString formatBytes(double) const; Q_INVOKABLE QString formatDuration(double) const;
signals: void prefsChanged(); void updateChanged(); void logoChanged(); void changed(); void busyChanged(); void errorChanged(); void noticeChanged(); void openedChanged(); void refreshSecondsChanged(); void editorLoaded(QString name,QString content,QString revision); void editorSaved();
private:
 void launch(const QStringList&,const QByteArray& data={},const QString& op={},const QString& name={},const QString& path={}); void finish(int,QProcess::ExitStatus); void setError(const QString&); void setNotice(const QString&); void apply(const QJsonObject&); void networkEvent(); void queueRefresh(); void manage(const QString&,const QString&,const QStringList& extra={},const QByteArray& data={},const QString& path={}); void nextDisconnect(); void doLaunchRoutedApp(const QString&,const QString&); void prepareScope(const QString&); void scopeFinished(bool); void loginStartup(); QVariantMap findProfile(const QString&) const;
 QString m_updateMessage,m_nextVersion;
 QString m_reconnect,m_reconnectRev;
 QHash<QString,QString> m_icons;
 void syncShortcuts();
 QByteArray m_shortcuts;
 bool m_syncing=false,m_syncPending=false;
 QFileSystemWatcher m_desktops;
 QTimer m_desktopDebounce;
 bool m_iconsLoaded=false;
 bool m_flatLaunching=false;
 QTimer m_updateTimer;
 bool m_checkingUpdates=false,m_installing=false,m_customChannel=false;
 QString m_updateStage="idle";
 QProcess m_scope; QTimer m_scopeTimer; QString m_scopeName,m_launchProfile,m_launchId; QStringList m_routeApps; QString m_routeMode; bool m_loginChecked=false; qint64 m_ignoreRouteUntil=0;
 GeoLookup m_geo; bool m_geoAwaitInspect=false,m_geoActionSucceeded=false,m_geoHaveBaseline=false;
 QVariantList m_profiles; bool m_busy=false,m_ready=false,m_opened=false,m_pending=false; int m_seconds=5,m_fd=-1; QString m_error,m_notice,m_op,m_name,m_path; QStringList m_disconnect; QProcess m_proc; QTimer m_timer,m_debounce; QSocketNotifier* m_notifier=nullptr; QFileSystemWatcher m_files; QElapsedTimer m_clock; struct Sample{qulonglong rx=0,tx=0; qint64 at=0,since=0; TrafficHistory traffic;}; QHash<QString,Sample> m_samples; QByteArray m_input;
};
