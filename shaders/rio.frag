#version 440
// Sombreador GPU del «Río Cromático» (`RioCromatico.qml`, Alternativa B «Orgánica y Fluida»).
// Lee una textura de datos diminuta de 256×3 px (~3 KB):
//   - Fila 0: R = alto actual (0..1), G = alto anterior, A = 1
//   - Fila 1: RGB = color actual armonizado a la skin activa, A = 1
//   - Fila 2: RGB = color anterior armonizado (morfismo real de forma y color), A = 1
// Pinta antialiasing analítico con corrección de pendiente, halo atmosférico, profundidad vertical
// sedosa y núcleo luminoso. Un día sin música deja un hilo (`hilo`): el río no se corta. En reposo solo corren unas
// vetas de luz muy despacio; bajo el puntero el río se abomba y se acerca a él, y al moverlo deja una
// estela suave que se apaga sola (ADR-33).
// Se compila con `scripts/shaders.sh` (qsb) y el .qsb va en el repositorio.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float viewW;          // ancho del lienzo en píxeles lógicos
    float viewH;          // alto del lienzo en píxeles lógicos
    float padX;           // margen lateral del río en píxeles lógicos
    float plotH;          // alto útil del río (sin eje inferior)
    float hilo;           // medio grueso del río en un día sin música, en píxeles lógicos
    float cy;             // centro vertical del río en píxeles lógicos
    float morph;          // 0..1 interpolación de forma y color entre periodos/escalas
    float hoverU;         // 0..1 posición del cursor (suavizada en hover, 1:1 en arrastre)
    float hoverStrength;  // 0..1 fuerza de la lente elástica bajo el puntero
    float dragging;       // 1 durante arrastre 1:1, 0 en hover/reposo
    float flowPhase;      // fase de corriente fluida
    float flowActive;     // 0..1 intensidad de ondulación de corriente
    float hoverY;         // altura del puntero en píxeles lógicos (suavizada)
    vec4 estelaU;         // 0..1 dónde nació cada una de las cuatro ondas de la estela
    vec4 estelaT;         // segundos desde que nació cada una (2 o más: apagada)
    float flatMode;       // 1 en ambiente Plano (sin halos ni degradados complejos)
    float isGrafito;      // 1 en skin Grafito (editorial sobrio)
    float isNeon;         // 1 en skin Neón (espectro eléctrico)
    float isMedianoche;   // 1 en skin Medianoche (aurora abisal fría)
    float glowGain;       // intensidad del halo según skin
    float rimAlpha;       // opacidad base del contorno
    float hasData;        // 1 si hay serie válida, 0 si está vacío
    float singlePoint;    // 1 si la serie tiene un único punto
    vec4 accentColor;     // Theme.accent
    vec4 dayTint;         // tinte real del día enfocado (TintProbe o color armonizado)
    vec4 textColor;       // Theme.text
    vec4 faintColor;      // Theme.textFaint
};
layout(binding = 1) uniform sampler2D dataTex;

vec4 blendOver(vec4 dst, vec3 srcRgb, float srcA)
{
    float a = clamp(srcA, 0.0, 1.0);
    vec4 src = vec4(srcRgb * a, a);
    return src + dst * (1.0 - a);
}

float evalAmp(float u)
{
    float uClamped = clamp(u, 0.0, 1.0);
    float uTex = (uClamped * 255.0 + 0.5) / 256.0;
    vec4 meta = texture(dataTex, vec2(uTex, 1.0 / 6.0));
    float baseH = hilo + plotH * 0.42 * mix(meta.g, meta.r, morph);

    // Elevación elástica bajo el puntero / arrastre 1:1.
    float distU = uClamped - hoverU;
    float bell = exp(-(distU * distU) / 0.0044) * hoverStrength;
    float dragRipple = dragging * sin(distU * 38.0 - flowPhase * 3.5) * 0.038 * hoverStrength;
    float lensBoost = 1.0 + bell * mix(0.30, 0.36, dragging) + dragRipple;

    return min(plotH * 0.56, baseH * lensBoost + 5.0 * bell);
}

// Centro del río en `u`: sube o baja hacia el puntero y se riza con la estela.
float evalEje(float u, float plotW)
{
    float x = u * plotW;
    float d = x - hoverU * plotW;
    float y = cy + clamp(hoverY - cy, -60.0, 60.0) * 0.26 * hoverStrength * exp(-(d * d) / 11025.0);
    for (int i = 0; i < 4; ++i) {
        float t = estelaT[i];
        if (t < 2.0) {
            float w = abs(x - estelaU[i] * plotW) - t * 230.0;
            y += 9.0 * exp(-t * 2.2) * exp(-(w * w) / 2116.0) * cos(w * 0.05);
        }
    }
    return y;
}

void main()
{
    vec2 px = qt_TexCoord0 * vec2(viewW, viewH);
    float plotW = max(10.0, viewW - 2.0 * padX);
    vec4 outColor = vec4(0.0);

    if (hasData < 0.5) {
        fragColor = outColor * qt_Opacity;
        return;
    }

    float u = (px.x - padX) / plotW;
    float uClamped = clamp(u, 0.0, 1.0);
    float uTex = (uClamped * 255.0 + 0.5) / 256.0;

    // Máscara de extremos horizontales (o cápsula elíptica si hay un solo punto).
    // Las puntas se desvanecen en el margen, sin un corte recto en el primer y el último día.
    float xMask = smoothstep(0.0, padX + 6.0, px.x) * smoothstep(viewW, viewW - padX - 6.0, px.x);
    float singleCap = 1.0;
    if (singlePoint > 0.5) {
        float dx = (px.x - viewW * 0.5) / 52.0;
        if (abs(dx) >= 1.02) {
            fragColor = outColor * qt_Opacity;
            return;
        }
        singleCap = sqrt(max(0.0, 1.0 - clamp(dx * dx, 0.0, 1.0)));
        xMask = smoothstep(1.02, 0.96, abs(dx));
    }

    float amp = evalAmp(uClamped) * singleCap;
    // 0 en el hilo, 1 donde hay cuerpo para vetas y núcleo.
    float cuerpo = smoothstep(hilo + 1.0, hilo + 18.0, amp);

    // Pendiente local para antialiasing y grosor de contorno uniformes.
    float du = 1.0 / 255.0;
    float ampL = evalAmp(max(0.0, uClamped - du)) * singleCap;
    float ampR = evalAmp(min(1.0, uClamped + du)) * singleCap;
    float eje = evalEje(uClamped, plotW);
    float ejeD = evalEje(min(1.0, uClamped + du), plotW) - evalEje(max(0.0, uClamped - du), plotW);
    float slope = (abs(ampR - ampL) + abs(ejeD)) / max(1.0, plotW * 2.0 * du);
    float invSlope = inversesqrt(1.0 + slope * slope);

    float dy = px.y - eje;
    float edgeDist = (abs(dy) - amp) * invSlope;

    vec3 colCur = texture(dataTex, vec2(uTex, 3.0 / 6.0)).rgb;
    vec3 colPrev = texture(dataTex, vec2(uTex, 5.0 / 6.0)).rgb;
    vec3 baseCol = mix(colPrev, colCur, morph);

    float distU = uClamped - hoverU;
    float bright = exp(-(distU * distU) / 0.0055) * hoverStrength;

    // 1. Halo atmosférico suave detrás del río (omitido en Plano y Grafito).
    if (flatMode < 0.5 && isGrafito < 0.5 && glowGain > 0.02) {
        float spread = mix(11.0, 18.0, isNeon);
        float haloFall = exp(-max(0.0, edgeDist) / spread) * smoothstep(spread * 2.2, 0.0, edgeDist);
        vec3 haloRgb = mix(baseCol, dayTint.rgb, bright * 0.35);
        float haloA = clamp(0.28 * glowGain * (0.4 + 0.6 * cuerpo), 0.0, 0.46) * haloFall * xMask;
        outColor = blendOver(outColor, haloRgb, haloA);
    }

    // 2. Cuerpo sedoso del río.
    float bodyMask = smoothstep(0.85, -0.65, edgeDist) * xMask;
    if (bodyMask > 0.001) {
        // Bajo el puntero, más luz y un poco del color de su día.
        vec3 bodyCol = mix(baseCol, mix(vec3(1.0), dayTint.rgb, 0.7), bright * mix(0.3, 0.14, isGrafito));
        float yn = clamp(dy / max(amp, 1.0), -1.0, 1.0);

        // Profundidad vertical sedosa y núcleo luminoso (omitidos en ambiente Plano).
        if (flatMode < 0.5) {
            bodyCol = mix(bodyCol, vec3(1.0), smoothstep(-0.22, -1.0, yn) * mix(0.22, 0.10, isGrafito));
            bodyCol = mix(bodyCol, vec3(0.0), smoothstep(0.18, 1.0, yn) * mix(0.32, 0.20, isGrafito));

            float causticW = 0.36;
            float coreMask = smoothstep(causticW, 0.0, abs(yn)) * cuerpo;
            float coreStr = mix(0.20, 0.07, isGrafito) + isNeon * 0.10;
            bodyCol = mix(bodyCol, mix(vec3(1.0), dayTint.rgb, 0.22), coreMask * coreStr);
        }

        // Vetas: hilos de luz que recorren el río muy despacio, más vivos en el centro.
        if (flatMode < 0.5) {
            for (int z = 0; z < 7; ++z) {
                float f = (float(z) / 6.0 - 0.5) * 1.7;
                float vivo = 1.0 - f * f * 0.9;
                float hilo = smoothstep(1.25, 0.2, abs(yn - f) * amp);
                float azar = fract(sin(float(z) * 127.1 + 11.7) * 43758.5453);
                float tramo = fract((px.x - flowPhase * 15.0 * vivo) / (330.0 + azar * 260.0) + azar);
                float luz = smoothstep(0.0, 0.16, tramo) * smoothstep(0.46, 0.2, tramo);
                bodyCol = mix(bodyCol, vec3(1.0), hilo * cuerpo * (0.07 + luz * (0.1 + 0.3 * vivo) * mix(1.0, 0.4, isGrafito)));
            }
        }

        float baseAlpha = flatMode > 0.5
            ? 0.94
            : mix(0.78, mix(0.92, 0.75, isGrafito), cuerpo);
        outColor = blendOver(outColor, bodyCol, baseAlpha * bodyMask);
    }

    // 3. Contorno perfilado superior e inferior adaptado a cada skin.
    float rimW = mix(1.15, 1.55, isGrafito) + isNeon * 0.25;
    float rimMask = smoothstep(rimW + 0.4, 0.0, abs(edgeDist)) * xMask * (0.4 + 0.6 * cuerpo);
    if (rimMask > 0.001) {
        vec3 rimRgb = textColor.rgb;
        float rA = flatMode > 0.5 ? 0.45 : rimAlpha;
        if (isGrafito > 0.5) {
            rimRgb = accentColor.rgb;
            rA = 0.78;
        } else if (isNeon > 0.5 && flatMode < 0.5) {
            rimRgb = mix(textColor.rgb, accentColor.rgb, 0.24);
            rA = 0.74;
        } else if (isMedianoche > 0.5 && flatMode < 0.5) {
            rimRgb = mix(textColor.rgb, accentColor.rgb, 0.50);
            rA = 0.62;
        }
        outColor = blendOver(outColor, rimRgb, rimMask * clamp(rA + bright * 0.18, 0.0, 0.95));
    }

    fragColor = outColor * qt_Opacity;
}
