// Ajustes de las ventanas de Qt Quick que QML no expone.
//
// Al minimizar u ocultar una ventana se liberan su grafo de escena y sus recursos gráficos:
// el controlador de macOS reserva ~100 MB para una ventana que se redibuja y, sin esto, los
// mantiene aunque nadie la vea. Al volver a mostrarse, Qt los recrea (unos milisegundos).

#include <QtCore/QElapsedTimer>
#include <QtCore/QObject>
#include <QtCore/QTimer>
#include <QtCore/QUrl>
#include <QtGui/QMouseEvent>
#include <QtNetwork/QNetworkProxy>
#include <QtNetwork/QNetworkProxyFactory>
#include <QtGui/QGuiApplication>
#include <QtGui/QWindow>
#include <QtQuick/QQuickWindow>

namespace {

void tune(QQuickWindow *window)
{
    if (window->property("musicplayerTuned").toBool())
        return;
    window->setProperty("musicplayerTuned", true);
    window->setPersistentGraphics(false);
    window->setPersistentSceneGraph(false);
    QObject::connect(window, &QWindow::visibilityChanged, window, [window](QWindow::Visibility visibility) {
        if (visibility == QWindow::Minimized || visibility == QWindow::Hidden)
            window->releaseResources();
    });
}

} // namespace

// Red de Qt (carátulas y demás imágenes). Por defecto Qt consulta el proxy del sistema; si
// éste usa detección automática (WPAD) con un servidor que no existe, macOS falla en cada
// descarga («NSURLErrorDomain error -1003») y la retrasa. Se ignora el del sistema y solo se
// usa un proxy si se indica con HTTPS_PROXY o HTTP_PROXY, como hace el núcleo en Rust.
extern "C" void musicplayer_configure_network()
{
    QNetworkProxyFactory::setUseSystemConfiguration(false);
    for (const char *name : {"HTTPS_PROXY", "https_proxy", "HTTP_PROXY", "http_proxy"}) {
        const QByteArray value = qgetenv(name);
        if (value.isEmpty())
            continue;
        const QUrl url(QString::fromUtf8(value));
        if (url.isValid() && !url.host().isEmpty()) {
            QNetworkProxy::setApplicationProxy(QNetworkProxy(QNetworkProxy::HttpProxy, url.host(), url.port(8080),
                                                             url.userName(), url.password()));
            return;
        }
    }
    QNetworkProxy::setApplicationProxy(QNetworkProxy::NoProxy);
}

// La función de Qt que usa QTest: el evento entra por donde los de verdad y lleva bien el punto de
// pulsación. Con `sendEvent` este quedaba en (0, 0) y un `DragHandler` se quedaba el clic.
Q_GUI_EXPORT void qt_handleMouseEvent(QWindow *window, const QPointF &local, const QPointF &global,
                                      Qt::MouseButtons state, Qt::MouseButton button, QEvent::Type type,
                                      Qt::KeyboardModifiers mods, int timestamp);

static void sendMouse(QQuickWindow *window, QEvent::Type type, QPointF at, Qt::MouseButton button,
                      Qt::MouseButtons buttons)
{
    static QElapsedTimer reloj;
    if (!reloj.isValid())
        reloj.start();
    qt_handleMouseEvent(window, at, window->mapToGlobal(at), buttons, button, type, Qt::NoModifier,
                        int(reloj.elapsed()) + 1);
}

// Arrastre con el botón izquierdo de `from` a `to` en ~400 ms; con `hold` no suelta (para
// capturar a mitad del gesto).
static void scheduleDebugDrag(QQuickWindow *window, QPointF from, QPointF to, int at, bool hold)
{
    QTimer::singleShot(at, window, [window, from]() {
        sendMouse(window, QEvent::MouseMove, from, Qt::NoButton, Qt::NoButton);
        sendMouse(window, QEvent::MouseButtonPress, from, Qt::LeftButton, Qt::LeftButton);
    });
    const int steps = 20;
    for (int i = 1; i <= steps; ++i) {
        const QPointF point = from + (to - from) * (double(i) / steps);
        QTimer::singleShot(at + 20 * i, window, [window, point]() {
            sendMouse(window, QEvent::MouseMove, point, Qt::NoButton, Qt::LeftButton);
        });
    }
    if (!hold)
        QTimer::singleShot(at + 20 * steps + 60, window, [window, to]() {
            sendMouse(window, QEvent::MouseButtonRelease, to, Qt::LeftButton, Qt::NoButton);
        });
}

// Depuración: MUSICPLAYER_DEBUG_CLICK="x,y,boton,ms[;x,y,boton,ms…]" envía clics de ratón de
// verdad a la ventana principal (boton: left o right; ms desde el arranque). Sirve para
// probar menús y gestos en capturas automáticas sin tocar el ratón. «x,y,drag,ms,x2,y2»
// arrastra hasta (x2, y2) y «x,y,draghold,ms,x2,y2» lo mismo sin soltar. «x,y,wheel,ms,pasos»
// gira la rueda `pasos` muescas (positivo, hacia abajo).
static void scheduleDebugClicks(QQuickWindow *window)
{
    const QByteArray spec = qgetenv("MUSICPLAYER_DEBUG_CLICK");
    if (spec.isEmpty())
        return;
    for (const QByteArray &click : spec.split(';')) {
        const QList<QByteArray> parts = click.split(',');
        if (parts.size() == 5 && parts[2] == "wheel") {
            const QPointF at(parts[0].toDouble(), parts[1].toDouble());
            const int steps = parts[4].toInt();
            QTimer::singleShot(parts[3].toInt(), window, [window, at, steps]() {
                const QPointF global = window->mapToGlobal(at);
                sendMouse(window, QEvent::MouseMove, at, Qt::NoButton, Qt::NoButton);
                for (int i = 0; i < std::abs(steps); ++i) {
                    QWheelEvent wheel(at, global, QPoint(), QPoint(0, steps > 0 ? -120 : 120), Qt::NoButton,
                                      Qt::NoModifier, Qt::NoScrollPhase, false);
                    QGuiApplication::sendEvent(window, &wheel);
                }
            });
            continue;
        }
        if (parts.size() == 6 && (parts[2] == "drag" || parts[2] == "draghold")) {
            scheduleDebugDrag(window, QPointF(parts[0].toDouble(), parts[1].toDouble()),
                              QPointF(parts[4].toDouble(), parts[5].toDouble()), parts[3].toInt(),
                              parts[2] == "draghold");
            continue;
        }
        if (parts.size() != 4)
            continue;
        const QPointF at(parts[0].toDouble(), parts[1].toDouble());
        const Qt::MouseButton button = parts[2] == "right" ? Qt::RightButton : Qt::LeftButton;
        QTimer::singleShot(parts[3].toInt(), window, [window, at, button]() {
            sendMouse(window, QEvent::MouseMove, at, Qt::NoButton, Qt::NoButton);
            sendMouse(window, QEvent::MouseButtonPress, at, button, button);
            sendMouse(window, QEvent::MouseButtonRelease, at, button, Qt::NoButton);
        });
    }
}

// Manejador nativo de la ventana principal (el HWND en Windows), que piden los controles
// multimedia del sistema. `winId()` crea la ventana nativa si aún no existe. Nulo si no hay.
extern "C" void *musicplayer_main_window()
{
    for (QWindow *window : QGuiApplication::topLevelWindows()) {
        if (qobject_cast<QQuickWindow *>(window) && window->title() != QString())
            return reinterpret_cast<void *>(window->winId());
    }
    return nullptr;
}

// Se llama desde Rust tras cargar la interfaz (y cada vez que se crea una ventana nueva).
extern "C" void musicplayer_tune_windows()
{
    const auto windows = QGuiApplication::topLevelWindows();
    for (QWindow *window : windows) {
        if (auto *quick = qobject_cast<QQuickWindow *>(window)) {
            if (!quick->property("musicplayerTuned").toBool() && quick->isVisible())
                scheduleDebugClicks(quick);
            tune(quick);
        }
    }
}
