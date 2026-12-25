---
adr: ADR-28
titulo: Las escuchas de varias fuentes se fusionan por reglas, y gana la mejor fuente de cada campo
estado: aceptada
fecha: 2026-12-04
areas: [historia]
---

# ADR-28 · Las escuchas de varias fuentes se fusionan por reglas, y gana la mejor fuente de cada campo

- **Estado:** Aceptada.
- **Registrada:** 2026-12-04
- **Ámbito:** [historia](../areas/historia.md)

## Decisión

Cada escucha cruda llega con **una fuente** (`L` esta app, `Y` historial de YouTube Music, `T`
Google Takeout, `F` Last.fm, `B` ListenBrainz), un `uid` estable y una **precisión** (`exacta`,
`intervalo`, `dia`, `semana`, `mes`, con su intervalo `inicio_min`–`inicio_max`). Al indexarla se
une a una escucha existente si es la misma, por estas reglas, de más a menos fuerte
(`fusion::empareja`):

1. **Identidad**: lo que esta app envió a ListenBrainz (`submission_client = "musicplayer"`, a
   ±10 s) o un scrobble de Last.fm a ±2 s del inicio de una escucha local.
2. **Mismo `videoId`** con los intervalos solapados a ±3 min.
3. **Misma obra** (título igual con `listenbrainz::same_name`, o mismo artista con títulos en
   alfabetos distintos —japonés y romaji— y duración parecida) a menos de
   `max(duración, 4 min)`.
4. **Nunca** se unen dos escuchas que compartan una fuente: dos escuchas reales seguidas son dos.
   Única excepción, `Y`: dos **consultas** distintas del historial (de dos equipos, o un segundo
   relleno) pueden traer la misma entrada. Se unen si coinciden el vídeo y la ventana y alguna
   consulta que ya la vio es posterior al inicio de la nueva; dos entradas de una misma consulta
   siguen siendo dos (`Almacen::buscar_y_duplicada`).

Al unir, cada campo lo da su mejor fuente (`fusion::fusionar`): la hora, la más precisa (esta app
> ListenBrainz ≈ Last.fm > Takeout > YouTube Music, y el intervalo más estrecho); el nombre, esta
app o YouTube Music; el `videoId`, esta app > YouTube Music > Takeout; segundos, salto, contexto y
dispositivo, solo esta app. La escucha guarda la máscara de todas sus fuentes.

## Alternativas descartadas

- **Una fuente maestra que descarta las demás**: perdería lo del móvil cuando falta el
  scrobbler, o los saltos y el contexto de la app.
- **Unir por artista solo** (como `listenbrainz::pick`, que vale para elegir entre resultados de
  búsqueda): dos canciones seguidas del mismo álbum se unían en una.
- **Una tabla de equivalencias editable** (I8): queda para más adelante; las reglas cubren los
  casos comunes.

## Motivo

El propietario escucha en esta app y en el móvil; el móvil solo llega por YouTube Music (sin hora
exacta), por Takeout o por un scrobbler, y esta app también registra en YouTube Music y en los
scrobblers. Sin fusión, cada escucha del ordenador aparecería dos o tres veces.

## Consecuencias

- La fusión es idempotente: el mismo `uid` nunca se indexa dos veces, lo borrado queda en
  `crudas` sin escucha y no vuelve, y reconstruir desde los diarios da lo mismo (prueba
  `reconstruye_igual_desde_los_diarios`).
- Las reescuchas que YouTube Music colapsa cuentan como una hasta que llegan Takeout o un
  scrobbler.
- Cualquier fuente nueva necesita su letra, su rango en cada campo y pruebas en `fusion.rs`.
