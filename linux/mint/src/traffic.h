#pragma once
#include <QFile>
#include <QVariantMap>

// One small history per active interface. Never subtract a WireGuard peer
// total from a kernel interface counter: the two sources count differently.
class TrafficHistory {
    QVariantList points;
    double down=0, up=0;
    qint64 liveAt=-1, lastPoint=-1;
    quint64 liveRx=0, liveTx=0;

    void append(qint64 now, double rx, double tx) {
        if(lastPoint>=0 && now-lastPoint>60000)points.clear();
        // Debounced netlink and timer events can both report the same interval.
        if(lastPoint>=0 && now-lastPoint<500 && !points.isEmpty())points.removeLast();
        lastPoint=now;
        down=rx;
        up=tx;
        points.append(rx+tx);
        if(points.size()>40)points.removeFirst();
    }
    static bool counter(const QString& path, quint64& value) {
        QFile f(path);
        if(!f.open(QIODevice::ReadOnly))return false;
        bool ok=false;
        value=f.read(64).trimmed().toULongLong(&ok);
        return ok;
    }
public:
    void inspect(qint64 now, double rx, double tx) {
        // Use the ordinary WG poll outside the detail view and when sysfs
        // is not available. Avoid double counting during the live view.
        if(liveAt<0 || now-liveAt>1500)append(now,rx,tx);
    }
    void sample(qint64 now, const QString& dir) {
        quint64 rx,tx;
        if(!counter(dir+"rx_bytes",rx) || !counter(dir+"tx_bytes",tx)){
            liveAt=-1;
            return;
        }
        if(liveAt>=0 && (rx<liveRx || tx<liveTx))*this=TrafficHistory{};
        if(liveAt>=0 && now-liveAt<500)return;
        if(liveAt>=0 && now-liveAt<=2500){
            const auto dt=(now-liveAt)/1000.0;
            append(now,(rx-liveRx)/dt,(tx-liveTx)/dt);
        }
        liveAt=now;
        liveRx=rx;
        liveTx=tx;
    }
    QVariantMap frame(qint64 now) const {
        if(lastPoint<0 || now-lastPoint>60000)return {};
        return {{"points",points},{"rxRate",down},{"txRate",up}};
    }
};
