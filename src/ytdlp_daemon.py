# Servidor residente de yt-dlp para el reproductor (lo lanza src/resolver.rs).
#
# Lee peticiones JSON por stdin, una por línea: {"id": "<videoId>"}
# Responde por stdout, una por línea: {"id": ..., "url": ...} o {"id": ..., "error": ...}
#
# Mantener yt-dlp cargado ahorra el arranque de Python (~0,7 s) y reutiliza el código del
# reproductor de YouTube ya descargado entre peticiones. Atiende tres a la vez (dos precargas y lo que se
# acaba de pulsar, que así no hace cola) y se cierra
# solo tras IDLE_SECONDS sin peticiones para no ocupar memoria.

import json
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor

# El yt-dlp que actualiza la app (src/ytdlp.rs), si lo hay, por delante del instalado.
if len(sys.argv) > 2:
    sys.path.insert(0, sys.argv[2])

import yt_dlp

IDLE_SECONDS = 60
OPTIONS = json.loads(sys.argv[1])

# Con sesión, yt-dlp baja por cada canción dos cosas que no cambian de una a otra: la página de la que
# saca si la cuenta es Premium (~0,9 s) y la configuración del cliente (~0,7 s). Aquí se guardan un rato:
# cada canción pasa de ~2,2 s a ~0,6 s. La app guarda una copia en su memoria ({"recuerda": …}) y se la
# devuelve al siguiente residente, que así tampoco las baja. Son métodos internos: si una versión de yt-dlp los cambia, no se
# toca nada y todo va como siempre.
REMEMBER_SECONDS = 2 * 60 * 60
remembered = {}


def slim(name, value):
    # De la página inicial solo se mira el logotipo («Premium»); lo demás es del vídeo con el que se bajó.
    if name == "_download_initial_data" and isinstance(value, dict) and value.get("topbar"):
        return {"topbar": value["topbar"]}
    return value


def remember(name, key_index):
    from yt_dlp.extractor.youtube import YoutubeIE

    original = getattr(YoutubeIE, name, None)
    if original is None:
        return

    def wrapper(self, *args, **kwargs):
        key = (name, args[key_index] if key_index is not None and len(args) > key_index else None)
        value, when = remembered.get(key, (None, 0))
        if value and time.time() - when < REMEMBER_SECONDS:
            return value
        value = original(self, *args, **kwargs)
        if value:
            value = slim(name, value)
            when = time.time()
            remembered[key] = (value, when)
            reply({"recuerda": [name, key[1], value, when]})
        return value

    setattr(YoutubeIE, name, wrapper)


def remember_all():
    if not OPTIONS.get("cookiefile"):
        return
    try:
        remember("_download_initial_data", None)
        remember("_download_ytcfg", 0)
    except Exception:  # noqa: BLE001 — sin esto solo es más lento
        pass


local = threading.local()
write_lock = threading.Lock()
last_request = time.monotonic()


def downloader():
    # Una instancia por hilo: YoutubeDL no está pensado para usarse a la vez desde varios.
    if not hasattr(local, "ydl"):
        local.ydl = yt_dlp.YoutubeDL(OPTIONS)
    return local.ydl


def reply(message):
    with write_lock:
        sys.stdout.write(json.dumps(message) + "\n")
        sys.stdout.flush()


def extract(video_id):
    info = downloader().extract_info("https://www.youtube.com/watch?v=" + video_id, download=False)
    url = info.get("url") or ""
    if not url:
        raise ValueError("yt-dlp no devolvió ninguna URL")
    return url


def resolve(video_id):
    try:
        try:
            url = extract(video_id)
        except Exception:
            # Lo recordado pudo quedarse viejo: otra vez, sin ello.
            if not remembered:
                raise
            remembered.clear()
            url = extract(video_id)
        reply({"id": video_id, "url": url})
    except Exception as error:  # noqa: BLE001 — cualquier fallo se devuelve como texto
        reply({"id": video_id, "error": str(error).splitlines()[0][:300]})


def watchdog():
    while True:
        time.sleep(5)
        if time.monotonic() - last_request > IDLE_SECONDS:
            sys.stdout.flush()
            # os._exit: no esperar a los hilos de trabajo ni guardar cookies.
            import os
            os._exit(0)


def main():
    global last_request
    remember_all()
    threading.Thread(target=watchdog, daemon=True).start()
    reply({"ready": True})
    with ThreadPoolExecutor(max_workers=3) as pool:
        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            last_request = time.monotonic()
            try:
                message = json.loads(line)
                for name, key, value, when in message.get("recuerda", []):
                    remembered[(name, key)] = (value, when)
                video_id = message["id"]
            except (ValueError, KeyError):
                continue
            pool.submit(resolve, video_id)


main()
