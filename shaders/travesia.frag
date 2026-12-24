#version 440
// El río de «Tu año» (`Travesia.qml`): los doce meses a lo largo de un cauce que la cámara recorre.
// Pinta la pantalla entera: el fondo con la luz del tramo en el que está la cámara, el río en cinco capas
// que se mecen cada una a su aire y las vetas de luz que corren por él. Lee una textura de 256×2 px:
//   - Fila 0: R = alto del río (0..1)
//   - Fila 1: RGB = su color
// Las cuentas del eje y del ancho son las mismas que `eje` y `ancho` de `Travesia.qml`, que coloca las
// carátulas y los meses. Se compila con `scripts/shaders.sh`.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float viewW;
    float viewH;
    float camX;        // punto del río en el centro de la pantalla
    float camY;
    float camZ;        // aumento
    float t;           // segundos
    float largo;       // de principio a fin del río
    float origen;      // dónde empieza
    float bajo;        // medio grueso donde no hubo música
    float alto;        // lo que crece en el mes más escuchado
    float horizonte;   // altura del río en la pantalla (0..1)
    float plano;       // 1: ambiente Plano, sin luces
    float sobrio;      // 1: skin Grafito
    vec4 fondo;
};
layout(binding = 1) uniform sampler2D datos;

vec3 color(float x)
{
    float u = clamp((x - origen) / largo, 0.0, 1.0);
    return texture(datos, vec2((u * 255.0 + 0.5) / 256.0, 0.75)).rgb;
}

float medida(float u)
{
    return texture(datos, vec2((clamp(u, 0.0, 1.0) * 255.0 + 0.5) / 256.0, 0.25)).r;
}

float ancho(float x)
{
    float u = (x - origen) / largo;
    // Media de cinco muestras: la textura es de 8 bits y, de cerca, el borde se vería a escalones.
    float d = 1.1 / 255.0;
    float m = (medida(u - 2.0 * d) + medida(u + 2.0 * d)) * 0.12 + (medida(u - d) + medida(u + d)) * 0.24 + medida(u) * 0.28;
    // Nace y se pierde en punta.
    return (bajo + alto * m) * smoothstep(origen - 260.0, origen + 120.0, x) * smoothstep(origen + largo + 260.0, origen + largo - 120.0, x);
}

float eje(float x)
{
    return sin(x / 390.0) * 62.0 + sin(x / 171.0) * 22.0;
}

void main()
{
    vec2 px = qt_TexCoord0 * vec2(viewW, viewH);
    float x = (px.x - viewW * 0.5) / camZ + camX;
    float y = (px.y - viewH * horizonte) / camZ + camY;

    vec3 luz = color(camX);
    vec3 c = fondo.rgb;
    if (plano < 0.5) {
        vec2 d = (px - vec2(viewW * 0.5, viewH * horizonte)) / vec2(viewW * 0.62, viewH * 0.85);
        c = mix(c, luz, 0.36 * exp(-dot(d, d) * 1.7) * mix(1.0, 0.5, sobrio));
    } else {
        c = mix(c, luz, 0.12);
    }

    float a0 = ancho(x);
    float desvio = y - eje(x);
    vec3 tono = color(x);
    // En las puntas todo se apaga, también la luz.
    float presente = smoothstep(0.0, 26.0, a0);
    if (plano < 0.5) {
        float fuera = max(0.0, abs(desvio) - a0) * camZ;
        c = mix(c, tono, 0.2 * exp(-fuera / 54.0) * presente);
    }

    // Capas: de la más ancha y tenue a la más estrecha y llena.
    for (int i = 0; i < 5; ++i) {
        float k = float(i);
        float grueso = a0 * (1.0 - k * 0.19);
        float signo = desvio < 0.0 ? 1.0 : -1.0;
        grueso *= 1.0 + 0.05 * sin(x / (signo > 0.0 ? 60.0 : 70.0) + signo * t * 1.05 + k);
        float borde = (abs(desvio) - grueso) * camZ;
        float dentro = smoothstep(0.9, -0.9, borde) * smoothstep(0.0, 8.0, a0);
        vec3 capa = mix(tono, vec3(1.0), k * 0.035);
        c = mix(c, capa, dentro * (plano > 0.5 ? 0.35 : 0.24 + k * 0.12));
    }

    // Vetas de luz, río abajo.
    if (plano < 0.5) {
        float yn = clamp(desvio / max(a0, 1.0), -1.0, 1.0);
        for (int z = 0; z < 6; ++z) {
            float f = (float(z) / 5.0 - 0.5) * 1.6;
            float azar = fract(sin(float(z) * 127.1 + 11.7) * 43758.5453);
            float hilo = smoothstep(1.5, 0.2, abs(yn - f - 0.05 * sin(x / 120.0 + azar * 6.0)) * a0 * camZ);
            float tramo = fract((x - t * (34.0 + 30.0 * azar)) / (420.0 + azar * 300.0) + azar);
            float brillo = smoothstep(0.0, 0.22, tramo) * smoothstep(0.55, 0.25, tramo);
            c = mix(c, vec3(1.0), hilo * step(abs(yn), 0.99) * brillo * 0.34 * mix(1.0, 0.4, sobrio) * smoothstep(8.0, 40.0, a0));
        }
    }

    // Grano mínimo: sin él, los degradados tan largos se ven a franjas.
    c += (fract(sin(dot(px, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 160.0;
    fragColor = vec4(c, 1.0) * qt_Opacity;
}
