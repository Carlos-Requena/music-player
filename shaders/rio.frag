#version 440
// Sombreador GPU del «Río Cromático» (`RioCromatico.qml`, Alternativa B «Orgánica y Fluida»).
// Lee una textura de datos diminuta de 128×3 px (~1,5 KB):
//   - Fila 0: R = intensidad actual, G = intensidad anterior, B = máscara móvil, A = 1
//   - Fila 1: RGB = color actual armonizado a la skin activa, A = 1
//   - Fila 2: RGB = color anterior armonizado (morfismo real de forma y color), A = 1
// Pinta antialiasing analítico con corrección de pendiente, halo atmosférico, profundidad vertical
// sedosa, núcleo luminoso, trama diagonal limpia para escuchas de móvil, crestas elásticas bajo el
// puntero, corriente opcional y destello expansivo al cruzar picos o hitos.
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
    float cy;             // centro vertical del río en píxeles lógicos
    float morph;          // 0..1 interpolación de forma y color entre periodos/escalas
    float hoverU;         // 0..1 posición del cursor (suavizada en hover, 1:1 en arrastre)
    float hoverStrength;  // 0..1 fuerza de la lente elástica bajo el puntero
    float dragging;       // 1 durante arrastre 1:1, 0 en hover/reposo
    float flowPhase;      // fase de corriente fluida
    float flowActive;     // 0..1 intensidad de ondulación de corriente
    float pulseU;         // 0..1 posición del destello al cruzar pico/hito
    float pulseAge;       // 0..1 progreso del destello
    float pulseActive;    // 1 mientras corre el destello, 0 en reposo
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

float evalAmp(float u, out float activeMask)
{
    float uClamped = clamp(u, 0.0, 1.0);
    float uTex = (uClamped * 127.0 + 0.5) / 128.0;
    vec4 meta = texture(dataTex, vec2(uTex, 1.0 / 6.0));
    float rawAmp = mix(meta.g, meta.r, morph);
    activeMask = smoothstep(0.005, 0.028, rawAmp);

    float maxAmp = plotH * 0.42;
    float baseH = mix(1.75, 6.0 + maxAmp * pow(max(rawAmp, 0.0001), 0.72), activeMask);

    // Elevación elástica bajo el puntero / arrastre 1:1.
    float distU = uClamped - hoverU;
    float bell = exp(-(distU * distU) / 0.0044) * hoverStrength;
    float dragRipple = dragging * sin(distU * 38.0 - flowPhase * 3.5) * 0.038 * hoverStrength;
    float lensBoost = 1.0 + activeMask * (bell * mix(0.24, 0.34, dragging) + dragRipple);

    // Onda sedosa cuando la corriente está activa o asentándose.
    float waveMod = 1.0 + activeMask * flowActive * (
        0.042 * sin(uClamped * 14.0 - flowPhase * 2.1) +
        0.022 * cos(uClamped * 23.0 + flowPhase * 1.4)
    );

    // Onda expansiva puntual al cruzar un pico o hito.
    float peakWave = 1.0;
    if (pulseActive > 0.5) {
        float pd = abs(uClamped - pulseU);
        float pRing = exp(-pow((pd - pulseAge * 0.16) / 0.032, 2.0)) * (1.0 - pulseAge);
        peakWave = 1.0 + activeMask * pRing * 0.18;
    }

    return min(plotH * 0.48, baseH * lensBoost * waveMod * peakWave);
}

void main()
{
    vec2 px = qt_TexCoord0 * vec2(viewW, viewH);
    float plotW = max(10.0, viewW - 2.0 * padX);
    vec4 outColor = vec4(0.0);

    // 0. Línea guía central punteada.
    float inPlotX = step(padX, px.x) * step(px.x, viewW - padX);
    float dash = step(mod(px.x - padX, 8.0), 3.0);
    float guideLine = smoothstep(0.9, 0.15, abs(px.y - cy)) * inPlotX * dash;
    if (guideLine > 0.001)
        outColor = blendOver(outColor, faintColor.rgb, guideLine * 0.20);

    if (hasData < 0.5) {
        fragColor = outColor * qt_Opacity;
        return;
    }

    float u = (px.x - padX) / plotW;
    float uClamped = clamp(u, 0.0, 1.0);
    float uTex = (uClamped * 127.0 + 0.5) / 128.0;

    // Máscara de extremos horizontales (o cápsula elíptica si hay un solo punto).
    float xMask = smoothstep(padX - 1.0, padX + 0.8, px.x)
                * smoothstep(viewW - padX + 1.0, viewW - padX - 0.8, px.x);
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

    float activeMask = 0.0;
    float amp = evalAmp(uClamped, activeMask) * singleCap;

    // Pendiente local para antialiasing y grosor de contorno uniformes.
    float du = 1.0 / 127.0;
    float dummyL = 0.0;
    float dummyR = 0.0;
    float ampL = evalAmp(max(0.0, uClamped - du), dummyL) * singleCap;
    float ampR = evalAmp(min(1.0, uClamped + du), dummyR) * singleCap;
    float slope = (ampR - ampL) / max(1.0, plotW * 2.0 * du);
    float invSlope = inversesqrt(1.0 + slope * slope);

    float dy = px.y - cy;
    float edgeDist = (abs(dy) - amp) * invSlope;

    vec4 meta = texture(dataTex, vec2(uTex, 1.0 / 6.0));
    vec3 colCur = texture(dataTex, vec2(uTex, 3.0 / 6.0)).rgb;
    vec3 colPrev = texture(dataTex, vec2(uTex, 5.0 / 6.0)).rgb;
    vec3 baseCol = mix(colPrev, colCur, morph);
    float movilMask = meta.b;

    float distU = uClamped - hoverU;
    float bright = exp(-(distU * distU) / 0.0055) * hoverStrength;

    // 1. Halo atmosférico suave detrás del río (omitido en Plano y Grafito).
    if (flatMode < 0.5 && isGrafito < 0.5 && glowGain > 0.02) {
        float spread = mix(11.0, 18.0, isNeon);
        float haloFall = exp(-max(0.0, edgeDist) / spread) * smoothstep(spread * 2.2, 0.0, edgeDist);
        vec3 haloRgb = mix(baseCol, dayTint.rgb, bright * 0.35);
        float haloA = clamp(0.28 * glowGain * (0.28 + 0.72 * activeMask), 0.0, 0.46) * haloFall * xMask;
        outColor = blendOver(outColor, haloRgb, haloA);
    }

    // 2. Cuerpo sedoso del río.
    float bodyMask = smoothstep(0.85, -0.65, edgeDist) * xMask;
    if (bodyMask > 0.001) {
        vec3 bodyCol = mix(baseCol, mix(vec3(1.0), dayTint.rgb, 0.32), bright * mix(0.26, 0.14, isGrafito));
        float yn = clamp(dy / max(amp, 1.0), -1.0, 1.0);

        // Profundidad vertical sedosa y núcleo luminoso (omitidos en ambiente Plano).
        if (flatMode < 0.5) {
            bodyCol = mix(bodyCol, vec3(1.0), smoothstep(-0.22, -1.0, yn) * mix(0.22, 0.10, isGrafito));
            bodyCol = mix(bodyCol, vec3(0.0), smoothstep(0.18, 1.0, yn) * mix(0.32, 0.20, isGrafito));

            float causticW = 0.34 + 0.08 * sin(uClamped * 18.0 - flowPhase * 2.6);
            float coreMask = smoothstep(causticW, 0.0, abs(yn)) * activeMask;
            float sheen = 0.5 + 0.5 * sin(uClamped * 22.0 - flowPhase * 3.1 + yn * 2.2);
            float coreStr = mix(0.20, 0.07, isGrafito) + isNeon * 0.10 + flowActive * sheen * 0.06;
            bodyCol = mix(bodyCol, mix(vec3(1.0), dayTint.rgb, 0.22), coreMask * coreStr);
        }

        // Trama diagonal limpia en días con escuchas de móvil (precisión estimada).
        if (movilMask > 0.04 && activeMask > 0.08) {
            float diag = abs(fract((px.x - px.y) / 7.0) - 0.5);
            float stripe = smoothstep(0.15, 0.06, diag) * movilMask * activeMask;
            bodyCol = mix(bodyCol, textColor.rgb, stripe * mix(0.26, 0.30, isGrafito));
        }

        float baseAlpha = flatMode > 0.5
            ? mix(0.18, 0.94, activeMask)
            : mix(0.16, mix(0.90, 0.75, isGrafito), activeMask);
        outColor = blendOver(outColor, bodyCol, baseAlpha * bodyMask);
    }

    // 3. Contorno perfilado superior e inferior adaptado a cada skin.
    float rimW = mix(1.15, 1.55, isGrafito) + isNeon * 0.25;
    float rimMask = smoothstep(rimW + 0.4, 0.0, abs(edgeDist)) * xMask * (0.28 + 0.72 * activeMask);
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

    // 4. Anillo expansivo puntual al cruzar un pico o hito.
    if (pulseActive > 0.5 && flatMode < 0.5) {
        vec2 pulseCenter = vec2(padX + pulseU * plotW, cy);
        float pr = length(px - pulseCenter);
        float ringR = 8.0 + pulseAge * 36.0;
        float halfT = max(0.55, 1.15 * (1.0 - 0.55 * pulseAge));
        float ringMask = smoothstep(halfT + 0.9, halfT - 0.35, abs(pr - ringR));
        vec3 pulseRgb = mix(accentColor.rgb, dayTint.rgb, 0.45);
        outColor = blendOver(outColor, pulseRgb, ringMask * (1.0 - pulseAge) * 0.76);
    }

    fragColor = outColor * qt_Opacity;
}
