#version 440
// Efecto de una canción que se descarga (`Descarga.qml`): su carátula, apagada, vuelve a la vida según
// llega. Tres estilos (opción `descargaEfecto`): 0 «Tinta» (el color sube como un líquido),
// 1 «Surco» (una aguja la graba en espiral, de fuera adentro) y 2 «Revelado» (aparece por cuadros,
// de borroso a nítido). Al acabar (`fin`), un destello la cruza. Recorta las esquinas como
// `caratula.frag`. Se compila con `scripts/shaders.sh` (qsb) y el .qsb va en el repositorio.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;     // tamaño del elemento en píxeles lógicos
    float radius;  // radio de las esquinas, en píxeles lógicos
    vec2 crop;     // parte de la textura que se ve en cada eje, centrada
    float nivel;   // 0..1, lo descargado (suavizado)
    float tiempo;  // segundos, para el oleaje y la aguja
    float fin;     // 0..1, destello final (0 o 1: nada)
    float modo;    // 0 tinta, 1 surco, 2 revelado
    vec4 tinte;    // color de la carátula, aclarado
};
layout(binding = 1) uniform sampler2D source;

vec3 imagen(vec2 uv) { return texture(source, 0.5 + (uv - 0.5) * crop).rgb; }

vec3 apagada(vec3 c) { return vec3(dot(c, vec3(0.30, 0.59, 0.11))) * 0.42 + 0.03; }

float azar(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void main()
{
    vec2 uv = qt_TexCoord0;
    vec2 p = (uv - 0.5) * size;
    vec2 q = abs(p) - (0.5 * size - radius);
    float borde = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float alpha = clamp(0.5 - borde, 0.0, 1.0);
    float px = 1.0 / max(size.y, 1.0);
    float vivo = step(0.002, nivel) * step(nivel, 0.998);
    vec3 c = imagen(uv), a = apagada(c), col;

    if (modo < 0.5) {
        // Tinta: la superficie ondea y deja una línea de luz; debajo, el color; encima, el gris.
        float ola = (sin(uv.x * 9.0 + tiempo * 3.1) * 0.6 + sin(uv.x * 17.0 - tiempo * 4.3) * 0.4) * 0.022 * vivo;
        float h = (1.0 - uv.y) - (nivel * 1.05 - 0.025 + ola);
        float dentro = smoothstep(px, -px, h);
        // Refracción leve bajo la superficie.
        vec3 mojada = imagen(uv + vec2(sin(uv.y * 30.0 + tiempo * 4.0) * 0.006 * exp(h * 9.0) * vivo, 0.0));
        col = mix(a, mojada, dentro);
        col = mix(col, tinte.rgb, dentro * exp(h * 16.0) * 0.45 * vivo);
        col += tinte.rgb * smoothstep(3.2 * px, 0.0, abs(h)) * vivo;
        col += tinte.rgb * exp(-abs(h) * 22.0) * 0.22 * vivo;
    } else if (modo < 1.5) {
        // Surco: vuelta a vuelta, de fuera adentro. `s` crece a lo largo de la espiral.
        const float vueltas = 11.0;
        vec2 d = p / min(size.x, size.y);
        float r = length(d) / 0.7072, ang = atan(d.y, d.x) / 6.2831853 + 0.5;
        float s = (floor((1.0 - r) * vueltas - ang) + ang + 1.0) / vueltas;
        float grabada = smoothstep(0.004, -0.004, s - nivel * 1.09);
        float surco = 0.5 + 0.5 * cos(((1.0 - r) * vueltas - ang) * 6.2831853);
        col = mix(a, c, grabada);
        // El surco recién hecho brilla y se enfría.
        float cerca = exp(-max(0.0, nivel * 1.09 - s) * 26.0) * grabada * vivo;
        col += tinte.rgb * cerca * (0.25 + 0.75 * pow(surco, 6.0));
        col *= 1.0 - 0.28 * pow(surco, 10.0) * vivo * (1.0 - 0.4 * grabada);
        // La aguja: un punto de luz en la punta de la espiral.
        float sa = fract(nivel * 1.09 * vueltas), rr = 1.0 - (floor(nivel * 1.09 * vueltas) + sa) / vueltas;
        vec2 aguja = vec2(cos((sa - 0.5) * 6.2831853), sin((sa - 0.5) * 6.2831853)) * max(rr, 0.0) * 0.7072;
        col += (tinte.rgb * 0.8 + 0.2) * exp(-length(d - aguja) * 30.0) * vivo;
    } else {
        // Revelado: cada cuadro llega en su momento, primero como un color y luego nítido.
        float n = clamp(floor(size.x / 26.0), 4.0, 14.0);
        vec2 celda = floor(uv * n), centro = (celda + 0.5) / n, f = fract(uv * n) - 0.5;
        // De abajo arriba, con desorden.
        float turno = 0.62 * (1.0 - centro.y) + 0.38 * azar(celda);
        float t = clamp((nivel * 1.25 - turno) / 0.22, 0.0, 1.0);
        float lado = smoothstep(0.0, 0.55, t);
        float cuadro = step(max(abs(f.x), abs(f.y)), 0.5 * lado);
        vec3 plano = imagen(centro);
        vec3 nitida = mix(plano, c, smoothstep(0.45, 1.0, t));
        col = mix(a * 0.75, nitida, cuadro);
        col += tinte.rgb * cuadro * (1.0 - smoothstep(0.1, 0.9, t)) * 0.6;
    }

    // Destello final: una banda de luz en diagonal y el canto encendido.
    if (fin > 0.0 && fin < 1.0) {
        float banda = (uv.x + (1.0 - uv.y)) * 0.5 - (fin * 1.5 - 0.25);
        col += (tinte.rgb * 0.5 + 0.5) * exp(-banda * banda * 90.0) * 0.6 * (1.0 - fin * 0.5);
        col += tinte.rgb * smoothstep(5.0, 0.0, -borde) * (1.0 - fin);
    }
    fragColor = vec4(col, 1.0) * alpha * qt_Opacity;
}
