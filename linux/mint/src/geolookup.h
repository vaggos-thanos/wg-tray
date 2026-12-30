#pragma once
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QElapsedTimer>
#include <QString>
#include <QByteArray>
#include "georate.h"
class GeoLookup final : public QObject {
 Q_OBJECT
 Q_PROPERTY(QString ip READ ip NOTIFY changed)
 Q_PROPERTY(QString country READ country NOTIFY changed)
 Q_PROPERTY(QString countryCode READ countryCode NOTIFY changed)
 Q_PROPERTY(QString flag READ flag NOTIFY changed)
 Q_PROPERTY(QString status READ status NOTIFY changed)
 Q_PROPERTY(QString updated READ updated NOTIFY changed)
 Q_PROPERTY(bool stale READ stale NOTIFY changed)
 Q_PROPERTY(bool loading READ loading NOTIFY changed)
 Q_PROPERTY(bool canRefresh READ canRefresh NOTIFY changed)
 Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY changed)
public:
 explicit GeoLookup(QObject* parent=nullptr);
 ~GeoLookup() override;
 QString ip()const{return m_ip;} QString country()const{return m_country;} QString countryCode()const{return m_code;}
 QString flag()const; QString status()const; QString updated()const{return m_updated;}
 bool stale()const{return m_stale;} bool loading()const{return m_running;}
 bool canRefresh()const; bool enabled()const{return m_enabled;} void setEnabled(bool);
 void setOpened(bool); void suspend(); void resume(bool tunnelChanged); void routeChanged();
 Q_INVOKABLE void refresh(); Q_INVOKABLE void copyIp();
signals: void changed();
private:
 void schedule(bool force=false); void start(); void finish(int,QProcess::ExitStatus); void invalidate(); void collect();
 mutable geo::Budget m_budget; QProcess m_curl; QTimer m_tick,m_due; QElapsedTimer m_clock; QByteArray m_output;
 QString m_ip,m_country,m_code,m_updated,m_error;
 qint64 m_lastStart=-60000,m_lastGood=-60000,m_blockUntil=0,m_settleUntil=0;
 quint64 m_generation=0,m_requestGeneration=0;
 bool m_opened=false,m_running=false,m_stale=true,m_enabled=true,m_suspended=false,m_pending=false,m_transition=false,m_requestTransition=false,m_eventRetryAvailable=false,m_overflow=false;
};
