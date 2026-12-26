#version 440
// Renglón de la letra que suena (`LyricsView.qml`). Recibe el texto ya dibujado, sin barrido, y lo
// ilumina hasta `frente` con un borde suave; las letras se elevan al pasar la voz y se posan algo
// más arriba. El brillo sale de la misma línea a baja resolución (`borrosa`), desenfocada aquí.
// Nada de esto toca las texturas: en cada paso del barrido solo cambian números.
// Se compila con `scripts/shaders.sh` (qsb) y el .qsb va en el repositorio.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float frente;   // hasta dónde llega la luz, en píxeles desde el comienzo del texto
    float suave;    // ancho del borde del barrido, en píxeles
    float viveza;   // 0 = línea apagada, 1 = la que suena
    float tenue;    // opacidad de lo que aún no se ha cantado
    float brillo;   // intensidad del halo (0 = sin halo)
    float pico;     // elevación al pasar la voz, en píxeles
    float poso;     // elevación que queda después, en píxeles
    float margen;   // hueco alrededor del texto dentro de la textura, en píxeles
    float calor;    // cuánto color lleva lo cantado (el verso que entra tras un silencio)
    float chispa;   // destello en la primera letra, al caer en ella la cuenta atrás
    float em;       // tamaño de la letra, en píxeles
    vec4 tinte;     // color de la carátula
    vec2 caja;      // tamaño de la textura, en píxeles lógicos
};
layout(binding = 1) uniform sampler2D nitida;
layout(binding = 2) uniform sampler2D borrosa;

float cantado(float x)
{
    return 1.0 - smoothstep(frente - suave, frente, x);
}

void main()
{
    float x = qt_TexCoord0.x * caja.x - margen;
    float luz = cantado(x);

    // Distancia a la voz, en anchos de borde: negativa por delante, positiva por detrás.
    float paso = (frente - 0.5 * suave - x) / suave;
    float sube = smoothstep(-0.7, 0.3, paso);
    float baja = smoothstep(0.3, 2.6, paso);
    float alza = mix(pico * sube, poso, baja) * viveza;

    vec4 texto = texture(nitida, qt_TexCoord0 + vec2(0.0, alza / caja.y));
    float alfa = mix(tenue, mix(tenue, 1.0, viveza), luz);
    vec4 color = texto * alfa;
    color.rgb = mix(color.rgb, tinte.rgb * color.a, calor * luz);

    float lejos = (x - 0.4 * em) / (1.3 * em);
    float destello = brillo + chispa * exp(-lejos * lejos);
    if (destello > 0.004) {
        // Muestras repartidas por igual en un disco (en espiral). En anillos, o con pocas, se
        // distinguen copias tenues de las letras.
        vec4 halo = vec4(0.0);
        float peso = 0.0;
        for (int i = 0; i < 24; ++i) {
            float r = sqrt((float(i) + 0.5) / 24.0);
            float a = 2.3999632 * float(i);
            float w = exp(-2.6 * r * r);
            halo += texture(borrosa, qt_TexCoord0 + vec2(cos(a), sin(a)) * r * 0.75 * margen / caja) * w;
            peso += w;
        }
        halo /= peso;
        halo.rgb = mix(halo.rgb, tinte.rgb * halo.a, calor);
        color += halo * destello * mix(tenue, 1.0, luz) * (1.0 - color.a);
    }
    fragColor = color * qt_Opacity;
}
