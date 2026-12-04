#version 440
// Decorado (`qml/Decorado.qml`): pinta la ilustración del usuario y, en la mezcla «luz», vuelve
// transparente su fondo negro. La transparencia sale de la luminosidad del píxel (el canal más
// alto): por debajo de `umbral` no se ve y sube con suavidad hasta `umbral + suavidad`, así que
// el negro casi puro desaparece sin comerse los tonos oscuros (petróleo, morado) de la figura.
// `borde` funde los cuatro lados para que una figura cortada por el marco no deje un canto recto
// (`fundidoArriba`, solo el de arriba y más ancho: la figura que «asoma» desde abajo).
// `recorte` elige un trozo de la imagen (x, y, ancho, alto en fracciones de la textura; la
// imagen entera es 0, 0, 1, 1) y `saturacion` la apaga hacia el gris (1 = su color).
// Se compila con `scripts/shaders.sh` (qsb) y el .qsb va en el repositorio.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float luz;            // 1 = recortar el negro por luminosidad; 0 = usar el alfa de la imagen
    float umbral;         // luminosidad (0–1) por debajo de la cual el píxel es transparente
    float suavidad;       // ancho de la transición desde el umbral
    float borde;          // fracción de cada lado que se funde hacia el borde (0 = sin fundido)
    float fundidoArriba;  // fracción de arriba que se funde (0 = sin fundido extra)
    float saturacion;     // 1 = color de la imagen; 0 = gris
    vec4 recorte;         // trozo de la textura que se pinta (x, y, ancho, alto)
};
layout(binding = 1) uniform sampler2D source;

void main()
{
    vec2 uv = recorte.xy + qt_TexCoord0 * recorte.zw;
    vec4 c = texture(source, uv);
    // La textura llega premultiplicada: se recupera el color para medir su luz.
    vec3 rgb = c.a > 0.0 ? c.rgb / c.a : vec3(0.0);
    float luma = max(rgb.r, max(rgb.g, rgb.b));
    float a = mix(1.0, smoothstep(umbral, umbral + suavidad, luma), luz);
    if (borde > 0.0) {
        vec2 e = min(qt_TexCoord0, 1.0 - qt_TexCoord0);
        a *= smoothstep(0.0, borde, e.x) * smoothstep(0.0, borde, e.y);
    }
    if (fundidoArriba > 0.0)
        a *= smoothstep(0.0, fundidoArriba, qt_TexCoord0.y);
    float gris = dot(rgb, vec3(0.299, 0.587, 0.114));
    rgb = mix(vec3(gris), rgb, saturacion);
    fragColor = vec4(rgb * c.a, c.a) * a * qt_Opacity;
}
