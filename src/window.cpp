// Ajustes de las ventanas de Qt Quick que QML no expone.
//
// Al minimizar u ocultar una ventana se liberan su grafo de escena y sus recursos gráficos:
// el controlador de macOS reserva ~100 MB para una ventana que se redibuja y, sin esto, los
// mantiene aunque nadie la vea. Al volver a mostrarse, Qt los recrea (unos milisegundos).

#include <QtCore/QCryptographicHash>
#include <QtCore/QDir>
#include <QtCore/QElapsedTimer>
#include <QtCore/QObject>
#include <QtCore/QTimer>
#include <QtCore/QUrl>
#include <QtGui/QKeySequence>
#include <QtGui/QMouseEvent>
#include <QtNetwork/QLocalServer>
#include <QtNetwork/QLocalSocket>
#include <QtNetwork/QNetworkProxy>
#include <QtNetwork/QNetworkProxyFactory>
#include <QtGui/QGuiApplication>
#include <QtGui/QStyleHints>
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
                      Qt::MouseButtons buttons, Qt::KeyboardModifiers mods = Qt::NoModifier)
{
    static QElapsedTimer reloj;
    if (!reloj.isValid())
        reloj.start();
    qt_handleMouseEvent(window, at, window->mapToGlobal(at), buttons, button, type, mods,
                        int(reloj.elapsed()) + 1);
}

// El atajo pasa antes que la tecla, como con el teclado de verdad (también es la que usa QTest).
Q_GUI_EXPORT bool qt_sendShortcutOverrideEvent(QObject *o, ulong timestamp, int k, Qt::KeyboardModifiers mods,
                                               const QString &text = QString(), bool autorep = false,
                                               ushort count = 1);

// Escribe `text` donde esté el foco; con «=» delante es una combinación («=Ctrl+V», «=Return»).
static void sendKeys(QQuickWindow *window, const QString &text)
{
    const auto press = [window](int key, Qt::KeyboardModifiers mods, const QString &typed) {
        if (qt_sendShortcutOverrideEvent(window, 0, key, mods, typed))
            return;
        QKeyEvent down(QEvent::KeyPress, key, mods, typed);
        QGuiApplication::sendEvent(window, &down);
        QKeyEvent up(QEvent::KeyRelease, key, mods, typed);
        QGuiApplication::sendEvent(window, &up);
    };
    if (text.startsWith(u'=')) {
        const QKeySequence keys = QKeySequence::fromString(text.mid(1));
        if (!keys.isEmpty())
            press(keys[0].key(), keys[0].keyboardModifiers(), QString());
        return;
    }
    for (const QChar character : text)
        press(0, Qt::NoModifier, QString(character));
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
// verdad a la ventana principal (boton: left, right, ctrl o shift —clic izquierdo con esa tecla—; ms desde el arranque). Sirve para
// probar menús y gestos en capturas automáticas sin tocar el ratón. «x,y,drag,ms,x2,y2»
// arrastra hasta (x2, y2) y «x,y,draghold,ms,x2,y2» lo mismo sin soltar. «x,y,wheel,ms,pasos»
// gira la rueda `pasos` muescas (positivo, hacia abajo). «0,0,teclas,ms,texto» escribe (`sendKeys`).
static void scheduleDebugClicks(QQuickWindow *window)
{
    const QByteArray spec = qgetenv("MUSICPLAYER_DEBUG_CLICK");
    if (spec.isEmpty())
        return;
    for (const QByteArray &click : spec.split(';')) {
        const QList<QByteArray> parts = click.split(',');
        if (parts.size() == 5 && parts[2] == "teclas") {
            const QString text = QString::fromUtf8(parts[4]);
            QTimer::singleShot(parts[3].toInt(), window, [window, text]() { sendKeys(window, text); });
            continue;
        }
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
        const Qt::KeyboardModifiers mods = parts[2] == "ctrl" ? Qt::ControlModifier : parts[2] == "shift" ? Qt::ShiftModifier : Qt::NoModifier;
        QTimer::singleShot(parts[3].toInt(), window, [window, at, button, mods]() {
            sendMouse(window, QEvent::MouseMove, at, Qt::NoButton, Qt::NoButton);
            sendMouse(window, QEvent::MouseButtonPress, at, button, button, mods);
            sendMouse(window, QEvent::MouseButtonRelease, at, button, Qt::NoButton, mods);
        });
    }
}

// Cerrar la ventana con música la oculta (la app sigue en la bandeja), pero salir de verdad (⌘Q, el
// menú «Salir», SIGTERM, apagar el equipo) también pasa por cerrar las ventanas: Qt las cierra antes
// de salir y, si una se niega, no sale. Aquí se avisa a cada ventana antes de que la cierre.
namespace {

class QuitWatcher : public QObject
{
public:
    using QObject::QObject;

    bool eventFilter(QObject *target, QEvent *event) override
    {
        if (event->type() == QEvent::Quit && target == qApp) {
            for (QWindow *window : QGuiApplication::topLevelWindows())
                window->setProperty("saliendo", true);
        }
        return false;
    }
};

} // namespace

// Una sola app abierta: si ya hay otra con esta clave, se le pide que enseñe su ventana y devuelve
// `false`. La clave lleva el programa y la carpeta de usuario: la app instalada y la compilada a mano, o
// una prueba con otro HOME, no se estorban.
extern "C" bool musicplayer_single_instance()
{
    const QByteArray key = QCoreApplication::applicationFilePath().toUtf8() + '\n' + QDir::homePath().toUtf8();
    const QString name = QStringLiteral("musicplayer-")
        + QString::fromLatin1(QCryptographicHash::hash(key, QCryptographicHash::Sha256).toHex().left(16));

    QLocalSocket other;
    other.connectToServer(name);
    if (other.waitForConnected(300)) {
        other.write("abre\n");
        other.waitForBytesWritten(300);
        other.disconnectFromServer();
        return false;
    }

    // Un cierre a la fuerza deja el socket en disco.
    QLocalServer::removeServer(name);
    auto *server = new QLocalServer(qApp);
    server->setSocketOptions(QLocalServer::UserAccessOption);
    QObject::connect(server, &QLocalServer::newConnection, server, [server]() {
        while (QLocalSocket *socket = server->nextPendingConnection())
            socket->deleteLater();
        for (QWindow *window : QGuiApplication::topLevelWindows()) {
            // `despierta` es de la ventana principal (`Main.qml`).
            if (window->metaObject()->indexOfMethod("despierta()") >= 0)
                QMetaObject::invokeMethod(window, "despierta");
        }
    });
    if (!server->listen(name))
        qWarning("instancia única: %s", qPrintable(server->errorString()));
    return true;
}

extern "C" void musicplayer_watch_quit()
{
    qApp->installEventFilter(new QuitWatcher(qApp));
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
    // En macOS, el tabulador solo pasa por los campos de texto si el sistema no dice otra cosa: aquí llega
    // a todo (botones, filas, fichas), como en Windows y Linux.
    QGuiApplication::styleHints()->setTabFocusBehavior(Qt::TabFocusAllControls);
    const auto windows = QGuiApplication::topLevelWindows();
    for (QWindow *window : windows) {
        if (auto *quick = qobject_cast<QQuickWindow *>(window)) {
            if (!quick->property("musicplayerTuned").toBool() && quick->isVisible())
                scheduleDebugClicks(quick);
            tune(quick);
        }
    }
}
