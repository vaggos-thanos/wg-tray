#include "../src/backend.h"
#include <QApplication>
#include <QSystemTrayIcon>
#include <QMenu>
#include <QAction>
#include <QQuickWidget>
#include <QQuickItem>
#include <QQuickWindow>
#include <QQmlContext>
#include <QQmlError>
#include <QScreen>
#include <QCursor>
#include <QPainter>
#include <QPalette>
#include <QCloseEvent>
#include <QHideEvent>
#include <QEvent>
#include <QTimer>
#include <QMessageBox>
#include <QStandardPaths>
#include <QLockFile>
#include <QLocalServer>
#include <QLocalSocket>
#include <QDir>
#include <QFileInfo>
#include <memory>

class Panel final : public QQuickWidget {
public:
    explicit Panel(Backend &b, bool trayAvailable): backend(b) {
        setWindowTitle("WG Tray");
        setWindowIcon(QIcon(b.logoUrl().toLocalFile()));
        // Wayland compositor owns positioning; use a normal window there.
        if (QGuiApplication::platformName() == "xcb" && trayAvailable)
            setWindowFlags(Qt::Tool | Qt::FramelessWindowHint);
        setResizeMode(QQuickWidget::SizeRootObjectToView);
        setClearColor(QColor("#141820"));
        rootContext()->setContextProperty("backend", &backend);
        quickWindow()->setPersistentSceneGraph(false);
        quickWindow()->setPersistentGraphics(false);
        setSource(QUrl::fromLocalFile("/usr/share/wg-tray/Panel.qml"));
        if(rootObject()) connect(rootObject(), &QQuickItem::implicitHeightChanged, this, [this]{ if(isVisible()) adjustPanel(); });
    }
    void openAt(const QRect &trayRect) {
        anchor = trayRect;
        adjustPanel(); show(); raise(); activateWindow(); backend.setOpened(true);
    }
    void invoke(const char *method) { if(rootObject()) QMetaObject::invokeMethod(rootObject(), method); }
protected:
    void hideEvent(QHideEvent *e) override {
        backend.setOpened(false); invoke("resetPanel"); QQuickWidget::hideEvent(e);
    }
    void closeEvent(QCloseEvent *e) override { if(backend.busy()){e->ignore();return;} if(!QSystemTrayIcon::isSystemTrayAvailable()){e->accept(); QApplication::quit();return;} e->ignore(); hide(); }
    bool event(QEvent *e) override {
        if(e->type()==QEvent::WindowDeactivate && (windowFlags() & Qt::FramelessWindowHint)) {
            // Authentication and configuration editor must survive focus changes.
            if(rootObject() && !rootObject()->property("keepOpen").toBool()) hide();
        }
        return QQuickWidget::event(e);
    }
private:
    Backend &backend; QRect anchor;
    void adjustPanel() {
        QPoint point = anchor.isValid() ? anchor.center() : QCursor::pos();
        QScreen *screen = QGuiApplication::screenAt(point);
        if(!screen) screen = QGuiApplication::primaryScreen();
        if(!screen) return;
        QRect area = screen->availableGeometry();
        int w = qMin(380, area.width());
        int h = qBound(1, rootObject()?qRound(rootObject()->implicitHeight()):400, qMax(1,area.height()-12));
        resize(w,h);
        if(QGuiApplication::platformName() != "xcb") return;
        int x = anchor.isValid() ? anchor.right()-w+1 : point.x()-w/2;
        // If the tray is on the bottom panel, the popup opens immediately above it.
        int y = anchor.isValid() ? anchor.top()-h-6 : point.y()-h-8;
        if(y<area.top() && anchor.isValid()) y=anchor.bottom()+7;
        move(qBound(area.left(),x,area.right()-w+1),qBound(area.top(),y,area.bottom()-h+1));
    }
};

static QIcon trayIcon(Backend &backend) {
    QIcon source(backend.logoUrl().toLocalFile()), result;
    if(!backend.updateAvailable())return source;
    for(int n:{16,22,24,32,48,64}){
        QPixmap pix(n,n);pix.fill(Qt::transparent);
        QPainter paint(&pix);paint.setRenderHint(QPainter::Antialiasing);
        source.paint(&paint,0,0,n,n);
        paint.scale(n/40.0,n/40.0);
        paint.setPen(QPen(QColor("#191b22"),1.5));paint.setBrush(QColor("#ffce48"));
        paint.drawEllipse(QPointF(28,28),11,11);
        paint.setPen(Qt::NoPen);paint.setBrush(QColor("#201702"));
        paint.drawRoundedRect(QRectF(26,20,4,10),1,1);paint.drawEllipse(QPointF(28,33.5),2,2);
        paint.end();result.addPixmap(pix);
    }
    return result;
}
int main(int argc,char **argv) {
    // Basic Fusion controls, dark palette, software scene graph (no idle GPU loop).
    qputenv("QT_QUICK_CONTROLS_STYLE", "Fusion");
    if(!qEnvironmentVariableIsSet("QT_QUICK_BACKEND")) qputenv("QT_QUICK_BACKEND","software");
    QApplication app(argc,argv); app.setApplicationName("WG Tray"); app.setQuitOnLastWindowClosed(false);
    QPalette palette;
    palette.setColor(QPalette::Window,QColor("#141820")); palette.setColor(QPalette::WindowText,QColor("#e4e9ef"));
    palette.setColor(QPalette::Base,QColor("#222934")); palette.setColor(QPalette::AlternateBase,QColor("#303640"));
    palette.setColor(QPalette::Text,QColor("#e4e9ef")); palette.setColor(QPalette::Button,QColor("#303640"));
    palette.setColor(QPalette::ButtonText,QColor("#e4e9ef")); palette.setColor(QPalette::Highlight,QColor("#65ebae"));
    palette.setColor(QPalette::HighlightedText,QColor("#101914"));
    palette.setColor(QPalette::Disabled,QPalette::Text,QColor("#89929e"));
    palette.setColor(QPalette::Disabled,QPalette::ButtonText,QColor("#89929e")); app.setPalette(palette); QIcon::setFallbackThemeName("Adwaita");
    QString runtime=QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if(runtime.isEmpty()) return 1;
    const QString endpoint=runtime+"/wg-tray-mint.socket";
    QLockFile lock(runtime+"/wg-tray-mint.lock"); lock.setStaleLockTime(0);
    if(!lock.tryLock(app.arguments().contains("--after-update")?5000:0)) {
        QLocalSocket client; client.connectToServer(endpoint); if(client.waitForConnected(500)){client.write("open");client.waitForBytesWritten(500);} return 0;
    }
    QLocalServer server; server.setSocketOptions(QLocalServer::UserAccessOption); QLocalServer::removeServer(endpoint); server.listen(endpoint);
    Backend backend;
    QSystemTrayIcon tray; QMenu menu; std::unique_ptr<Panel> panel;
    auto open=[&](const char *method=nullptr){
        if(!panel){panel=std::make_unique<Panel>(backend,QSystemTrayIcon::isSystemTrayAvailable()); if(panel->status()==QQuickWidget::Error){for(const auto &err:panel->errors()) qWarning("%s",qPrintable(err.toString())); panel.reset(); QMessageBox::critical(nullptr,"WG Tray","Cannot load the interface. Check Qt QML modules and terminal output."); return;}}
        panel->openAt(tray.geometry()); if(method) panel->invoke(method);
    };
    auto *show=menu.addAction("Open WG Tray"); QObject::connect(show,&QAction::triggered,&app,[&]{open();});
    auto *refresh=menu.addAction("Refresh"); QObject::connect(refresh,&QAction::triggered,&backend,&Backend::refresh);
    auto *settings=menu.addAction("Settings"); QObject::connect(settings,&QAction::triggered,&app,[&]{open("openSettings");});
    auto *disconnect=menu.addAction("Disconnect managed tunnels…"); QObject::connect(disconnect,&QAction::triggered,&app,[&]{open("disconnectPrompt");});
    menu.addSeparator(); auto *quit=menu.addAction("Quit WG Tray"); QObject::connect(quit,&QAction::triggered,&app,&QApplication::quit);
    QObject::connect(&backend,&Backend::busyChanged,&app,[&]{quit->setEnabled(!backend.busy());});
    auto updateTray=[&]{tray.setIcon(trayIcon(backend));tray.setToolTip(backend.updateAvailable()?QString("WG Tray · Update available · %1").arg(backend.nextVersion()):backend.ready()?QString("WG Tray · %1 active tunnel(s)").arg(backend.activeCount()):"WG Tray · status unavailable");};
    QObject::connect(&backend,&Backend::updateChanged,&app,updateTray);
    QObject::connect(&backend,&Backend::changed,&app,updateTray); QObject::connect(&backend,&Backend::errorChanged,&app,updateTray); updateTray();
    tray.setContextMenu(&menu); tray.show();
    QObject::connect(&tray,&QSystemTrayIcon::activated,&app,[&](QSystemTrayIcon::ActivationReason reason){if(reason==QSystemTrayIcon::Trigger){if(panel && panel->isVisible() && !backend.busy())panel->hide();else open();}});
    QObject::connect(&server,&QLocalServer::newConnection,&app,[&]{while(auto *s=server.nextPendingConnection()){s->deleteLater();open();}});
    if(!QSystemTrayIcon::isSystemTrayAvailable() || app.arguments().contains("--show") || app.arguments().contains("--after-update")) QTimer::singleShot(0,&app,[&]{open();});
    return app.exec();
}
