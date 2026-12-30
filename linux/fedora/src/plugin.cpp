#include <QQmlExtensionPlugin>
#include <qqml.h>
#include "backend.h"
class WgTrayPlugin : public QQmlExtensionPlugin {
 Q_OBJECT
 Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public: void registerTypes(const char* uri) override {qmlRegisterType<Backend>(uri,1,0,"Backend");}
};
#include "plugin.moc"
