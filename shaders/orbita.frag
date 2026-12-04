#version 440
// Anillo polar interactivo de la página del artista «Órbita» (`ArtistHero.qml`).
// Sustituye a la `Shape` con `CurveRenderer` por un único quad GPU que dibuja las 168 rayas
// radiales con antialiasing analítico, halo cromático detrás de la foto, onda expansiva al
// «latir», abanico polar reactivo al puntero/canción satélite enfocada con mezcla de color dual
// y respiración suave únicamente mientras suena música.
// Se compila con `scripts/shaders.sh` (qsb) y el .qsb va en el repositorio.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float viewW;          // ancho del área en píxeles lógicos
    float viewH;          // alto del área en píxeles lógicos
    float cx;             // centro X del anillo en píxeles lógicos
    float cy;             // centro Y del anillo en píxeles lógicos
    float ringInner;      // radio interior en píxeles lógicos
    float ringOuter;      // radio exterior en píxeles lógicos
    float entryProgress;  // 0..1 coreografía de entrada
    float scrollProgress; // 0..1 paralaje ligado al scroll
    float focusAngle;     // ángulo en radianes hacia el puntero o satélite enfocado
    float focusStrength;  // 0..1 intensidad del abanico y resplandor sectorial
    float satMix;         // 0..1 proporción de mezcla hacia `satColor`
    float breathPhase;    // fase de respiración (avanza solo mientras suena)
    float breathAmount;   // 0..1 amplitud de la respiración
    float beatAge;        // 0..1 progreso del latido al pulsar la foto
    float beatActive;     // 1 durante el latido, 0 en reposo
    float desat;          // 1 en skin Grafito, 0 en el resto
    float flatMode;       // 1 en ambiente Plano, 0 en el resto
    float ambientGain;    // intensidad del halo según skin (0.3..1.3)
    float pad0;
    vec4 artistColor;     // tinte dominante de la foto del artista
    vec4 satColor;        // tinte de la canción satélite enfocada (o acento)
};

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float RAY_COUNT = 168.0;

float angleDiff(float a, float b)
{
    float d = mod(a - b + PI, TAU);
    if (d < 0.0)
        d += TAU;
    return d - PI;
}

vec3 rgb2hsl(vec3 c)
{
    float mx = max(c.r, max(c.g, c.b));
    float mn = min(c.r, min(c.g, c.b));
    float l = 0.5 * (mx + mn);
    float d = mx - mn;
    float s = 0.0;
    float h = 0.6;
    if (d > 0.0001) {
        s = d / (1.0 - abs(2.0 * l - 1.0));
        if (mx == c.r)
            h = mod((c.g - c.b) / d + (c.g < c.b ? 6.0 : 0.0), 6.0) / 6.0;
        else if (mx == c.g)
            h = ((c.b - c.r) / d + 2.0) / 6.0;
        else
            h = ((c.r - c.g) / d + 4.0) / 6.0;
    }
    return vec3(h, s, l);
}

float hue2rgb(float p, float q, float t)
{
    if (t < 0.0) t += 1.0;
    if (t > 1.0) t -= 1.0;
    if (t < 1.0 / 6.0) return p + (q - p) * 6.0 * t;
    if (t < 0.5) return q;
    if (t < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
    return p;
}

vec3 hsl2rgb(vec3 hsl)
{
    float h = hsl.x;
    float s = clamp(hsl.y, 0.0, 1.0);
    float l = clamp(hsl.z, 0.0, 1.0);
    if (s < 0.0001)
        return vec3(l);
    float q = l < 0.5 ? l * (1.0 + s) : l + s - l * s;
    float p = 2.0 * l - q;
    return vec3(
        hue2rgb(p, q, h + 1.0 / 3.0),
        hue2rgb(p, q, h),
        hue2rgb(p, q, h - 1.0 / 3.0)
    );
}

vec3 shadeTone(vec3 baseRgb, float lightness)
{
    vec3 hsl = rgb2hsl(baseRgb);
    float sat = mix(max(0.48, hsl.y), min(0.18, hsl.y), desat);
    return hsl2rgb(vec3(hsl.x, sat, clamp(lightness, 0.22, 0.90)));
}

// Composición premultiplicada (src sobre dst).
vec4 blendOver(vec4 dst, vec3 srcRgb, float srcA)
{
    float a = clamp(srcA, 0.0, 1.0);
    vec4 src = vec4(srcRgb * a, a);
    return src + dst * (1.0 - a);
}

void main()
{
    vec2 pos = qt_TexCoord0 * vec2(viewW, viewH) - vec2(cx, cy);
    float band = max(12.0, ringOuter - ringInner);
    float r = length(pos);
    float ang = atan(pos.y, pos.x);
    float beatPulse = beatActive * sin(clamp(beatAge, 0.0, 1.0) * PI);

    vec4 outColor = vec4(0.0);

    // 1. Halo radial detrás de la foto (omitido en ambiente Plano).
    if (flatMode < 0.5) {
        float haloR = ringInner + band * (0.64 + beatPulse * 0.34);
        float tHalo = clamp((r - ringInner * 0.32) / max(1.0, haloR - ringInner * 0.32), 0.0, 1.0);
        float haloFall = pow(1.0 - tHalo, 1.85);
        float haloInt = mix(0.28 * ambientGain, 0.14, desat)
                        * (1.0 + beatPulse * 0.75 + focusStrength * 0.25);
        vec3 haloRgb = shadeTone(artistColor.rgb, 0.58);
        outColor = blendOver(outColor, haloRgb, clamp(haloInt, 0.0, 0.72) * haloFall);
    }

    // 2. Resplandor sectorial orientado hacia la canción satélite o el puntero.
    if (flatMode < 0.5 && desat < 0.5 && focusStrength > 0.005) {
        float da = abs(angleDiff(ang, focusAngle));
        float cone = exp(-(da * da) / 0.34);
        float radIn = smoothstep(ringInner * 0.72, ringInner * 1.02, r);
        float radOut = 1.0 - smoothstep(ringInner, ringOuter * 1.16, r);
        vec3 secBase = mix(artistColor.rgb, satColor.rgb, satMix * 0.68);
        vec3 secRgb = shadeTone(secBase, 0.66);
        float secA = 0.26 * focusStrength * cone * radIn * radOut;
        outColor = blendOver(outColor, secRgb, secA);
    }

    // 3. Onda expansiva del latido al pulsar la foto circular.
    if (beatActive > 0.5 && flatMode < 0.5) {
        float waveR = ringInner + band * beatAge * 1.15;
        float halfThick = max(0.55, 1.15 * (1.0 - 0.5 * beatAge));
        float waveMask = smoothstep(halfThick + 0.9, halfThick - 0.35, abs(r - waveR));
        vec3 waveRgb = shadeTone(artistColor.rgb, 0.76);
        outColor = blendOver(outColor, waveRgb, waveMask * (1.0 - beatAge) * 0.65);
    }

    // 4. Las 168 rayas nítidas en coordenadas polares con extremos redondeados.
    float entryScale = (0.88 + 0.12 * entryProgress)
                     * (1.0 + focusStrength * 0.025 + beatPulse * 0.03)
                     * (1.0 - scrollProgress * 0.06);
    float entryRot = (1.0 - entryProgress) * (-0.16) + scrollProgress * 0.14;

    vec2 pr = pos / max(0.001, entryScale);
    float rr = length(pr);

    // Recorte rápido fuera de la banda posible de las rayas.
    if (rr >= ringInner - 6.0 && rr <= ringInner + band * 1.32 + 6.0) {
        float aLocal = atan(pr.y, pr.x) - entryRot;
        float aNorm = mod(aLocal, TAU);
        if (aNorm < 0.0)
            aNorm += TAU;

        float stepA = TAU / RAY_COUNT;
        float idxF = mod(floor(aNorm / stepA + 0.5), RAY_COUNT);
        float rayLocalA = idxF * stepA;
        float rayWorldA = rayLocalA + entryRot;

        float g = mod(idxF, 3.0);
        // Tres tonos fieles a la cabecera «Órbita».
        float baseL = g < 0.5 ? 0.62 : (g < 1.5 ? 0.48 : 0.78);
        float baseA = g < 0.5 ? 0.78 : (g < 1.5 ? 0.56 : 0.44);

        float wave = 0.5 + 0.3 * sin(rayWorldA * 3.0 + 0.7) + 0.2 * sin(rayWorldA * 7.0);

        // Respiración orgánica suave únicamente cuando suena música.
        if (breathAmount > 0.001) {
            wave += breathAmount * (
                0.09 * sin(rayWorldA * 4.0 - breathPhase * 2.2) +
                0.05 * cos(rayWorldA * 9.0 + breathPhase * 1.5)
            );
        }

        // Abanico polar hacia la tarjeta satélite o el puntero.
        float dFocus = abs(angleDiff(rayWorldA, focusAngle));
        float fan = exp(-(dFocus * dFocus) / 0.24) * focusStrength;
        wave += fan * 0.42 + beatPulse * 0.22;

        float rayLen = band * clamp(wave, 0.18, 1.24);
        float rEnd = ringInner + rayLen;

        // Distancia exacta a la cápsula del segmento [ringInner, rEnd] en dirección rayLocalA.
        vec2 dir = vec2(cos(rayLocalA), sin(rayLocalA));
        float proj = dot(pr, dir);
        float clampedProj = clamp(proj, ringInner, rEnd);
        float distSeg = length(pr - dir * clampedProj);

        float halfW = (0.80 + fan * 0.42) / max(0.001, entryScale);
        float rayMask = smoothstep(halfW + 0.75, halfW - 0.35, distSeg);

        if (rayMask > 0.001) {
            float mixT = clamp(fan * satMix, 0.0, 1.0);
            vec3 rayBase = mix(artistColor.rgb, satColor.rgb, mixT);
            float rayL = clamp(baseL + fan * 0.16 + beatPulse * 0.12, 0.25, 0.88);
            vec3 rayRgb = shadeTone(rayBase, rayL);
            float rayA = clamp(baseA + fan * 0.24, 0.0, 1.0) * rayMask;
            outColor = blendOver(outColor, rayRgb, rayA);
        }
    }

    fragColor = outColor * qt_Opacity;
}
