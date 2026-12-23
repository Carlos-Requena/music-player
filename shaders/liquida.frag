#version 440
// Relleno líquido de la cápsula (`Capsula.qml`, opción `reproductor` = «liquida»): llena la píldora
// hasta `avance` (0–1) con un frente ondulado, una segunda ola detrás y un filo de luz.
// Se compila con `scripts/shaders.sh` (qsb) y el .qsb va en el repositorio.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float ancho;
    float alto;
    float radio;
    float avance;
    float tiempo;
    float oleaje;     // 0 en pausa, 1 sonando
    vec4 color1;
    vec4 color2;
};

float frente(float y, float f, float k)
{
    return avance * ancho + (sin(y * 0.055 + tiempo * 2.1 + f) * 5.0 + sin(y * 0.12 - tiempo * 3.0 + f) * 2.4) * (0.3 + oleaje * k);
}

void main()
{
    vec2 p = qt_TexCoord0 * vec2(ancho, alto);
    vec2 q = abs(p - vec2(ancho, alto) * 0.5) - vec2(ancho, alto) * 0.5 + radio;
    float forma = 1.0 - smoothstep(-0.7, 0.7, length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radio);
    float v = qt_TexCoord0.y;
    float vacio = step(0.0005, avance);
    float a2 = (1.0 - smoothstep(-0.7, 0.7, p.x - frente(p.y, 2.2, 1.7) - 9.0)) * 0.5 * vacio;
    float x1 = frente(p.y, 0.0, 1.0);
    float a1 = (1.0 - smoothstep(-0.7, 0.7, p.x - x1)) * 0.88 * vacio;
    vec3 c1 = color1.rgb * mix(0.80, 0.48, v);
    vec3 c2 = color2.rgb * mix(0.80, 0.48, v);
    vec4 r = vec4(c2 * a2, a2);
    r = vec4(c1 * a1, a1) + r * (1.0 - a1);
    float filo = smoothstep(1.9, 0.5, abs(p.x - x1)) * 0.62 * vacio;
    r = vec4(vec3(filo), filo) + r * (1.0 - filo);
    fragColor = r * forma * qt_Opacity;
}
