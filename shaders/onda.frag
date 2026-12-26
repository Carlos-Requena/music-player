#version 440
// Final sin letra (`LyricsView.qml`): el punto de la cuenta atrás se abre en una onda del color de la
// carátula que se mueve con la música, y al acabar la canción vuelve a ser un punto. Cuatro hilos
// calculados por píxel (sin geometría que rehacer): el de delante, fino y claro; los demás, más
// anchos y tenues. Se compila con `scripts/shaders.sh` (qsb) y el .qsb va en el repositorio.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float fase;     // segundos de la canción: lo que la hace andar
    float largo;    // largo de la onda, en píxeles (casi 0 = un punto)
    float alto;     // altura de las crestas, en píxeles
    float grueso;   // grosor del hilo de delante, en píxeles
    vec2 caja;      // tamaño del elemento, en píxeles
    vec4 tinte;     // color de la carátula
    vec4 nucleo;    // color del hilo de delante
};

float cresta(float u, float k)
{
    // Quieta en las puntas.
    float punta = pow(max(sin(3.14159265 * u), 0.0), 1.6);
    return punta * (1.0 - 0.2 * k)
        * (0.6 * sin(9.0 * u + 2.1 * fase + 0.7 * k) + 0.4 * sin(17.0 * u - 3.2 * fase + 1.3 * k));
}

void main()
{
    vec2 p = (qt_TexCoord0 - 0.5) * caja;
    float u = clamp(p.x / largo + 0.5, 0.0, 1.0);
    float fuera = p.x - (u - 0.5) * largo;
    vec4 color = vec4(0.0);
    for (int i = 3; i >= 0; --i) {
        float k = float(i);
        float paso = 0.004;
        float cuesta = alto * (cresta(u + paso, k) - cresta(u - paso, k)) / (2.0 * paso * largo);
        // Distancia al hilo, corregida con su pendiente: el grosor no cambia en las cuestas.
        float d = length(vec2(fuera, (p.y - alto * cresta(u, k)) / sqrt(1.0 + cuesta * cuesta)));
        float ancho = 0.5 * (i == 0 ? grueso : grueso + 1.0 + 1.8 * k);
        float hilo = 1.0 - smoothstep(ancho - 0.7, ancho + 0.7, d);
        float fuerza = i == 0 ? 0.95 : 0.36 - 0.07 * k;
        vec4 capa = (i == 0 ? nucleo : tinte) * hilo * fuerza;
        if (i == 0) {
            vec4 halo = tinte * 0.4 * exp(-max(d - ancho, 0.0) / 9.0);
            capa += halo * (1.0 - capa.a);
        }
        color = capa + color * (1.0 - capa.a);
    }
    fragColor = color * qt_Opacity;
}
