#version 440

// Liquid glass magnifier for the photo viewer (viewer/Magnifier.qml).
//
// Round glass sphere that samples the photo scene below (`photoTex`) with
// `mag` magnification at the center (1.3 to 4, default 1.8) and a convex lens
// that gets stronger toward the rim: straight lines bend along the meniscus.
// The rim has radial chromatic aberration (thin red/blue fringes), a specular
// highlight on top (with a soft counter reflection below), Fresnel, an inner
// ring of light and a soft shadow cast outwards (without darkening the glass).
//
// Rebuild after touching it:
//     /usr/lib/qt6/bin/qsb --qt6 -o viewer/shaders/magnifier.frag.qsb viewer/shaders/magnifier.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // Quad size in px: sphere diameter + 2 * margin for the shadow.
    vec2 itemSize;
    float margin;
    // Size of the captured scene (`photoTex`) in px.
    vec2 stageSize;
    // Magnifier center in scene coordinates (px).
    vec2 center;
    // Magnification at the center (1.3 to 4.0).
    float mag;
    // Strength of the chromatic aberration at the rim.
    float aberration;
    // Strength of the specular highlight (0 to 1).
    float specular;
    // Background behind the photo (`Theme.surface`, premultiplied).
    vec4 bgColor;
    // Inner light edge (`Theme.edgeTop` and `Theme.edgeBottom`, premultiplied).
    vec4 edgeTop;
    vec4 edgeBottom;
    float edgeWidth;
    // Soft shadow (`Theme.shadow*`, premultiplied color).
    vec4 shadowColor;
    float shadowBlur;
    float shadowOffset;
};

layout(binding = 1) uniform sampler2D photoTex;

vec3 sampleStage(vec2 sp) {
    vec2 uv = sp/max(stageSize, vec2(1.0));
    vec2 clamped = clamp(uv, vec2(0.0), vec2(1.0));
    vec3 col = texture(photoTex, clamped).rgb;
    float inX = smoothstep(-0.5, 0.5, sp.x) * (1.0 - smoothstep(stageSize.x - 0.5, stageSize.x + 0.5, sp.x));
    float inY = smoothstep(-0.5, 0.5, sp.y) * (1.0 - smoothstep(stageSize.y - 0.5, stageSize.y + 0.5, sp.y));
    return mix(bgColor.rgb, col, inX * inY);
}

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 c = p - itemSize * 0.5;
    float radius = min(itemSize.x, itemSize.y) * 0.5 - margin;
    float dist = length(c);
    float d = dist - radius;
    float cover = clamp(0.5 - d, 0.0, 1.0);

    vec4 glass = vec4(0.0);
    if (cover > 0.0) {
        float invR = 1.0/max(radius, 1.0);
        float r = clamp(dist * invR, 0.0, 1.0);
        vec2 u = c * invR;
        vec2 n2 = dist > 1e-4 ? c/dist : vec2(0.0, -1.0);

        // Optical profile of the sphere: sharp center with `mag` magnification and a
        // soft curvature that grows toward the rim meniscus. By sampling further out
        // near the edge (`s` grows with `r`), the rim compresses and bends the content
        // inwards without stretching or smearing.
        float r2 = r * r;
        float r4 = r2 * r2;
        float curve = 0.12 * r2 + 0.88 * r4 * sqrt(r);
        float baseScale = 1.0/max(mag, 1.0);
        float zoomT = clamp((mag - 1.3)/2.7, 0.0, 1.0);
        float delta = mix(0.52, 0.72, zoomT);
        float bend = delta * curve;

        // Radial chromatic aberration: none at the center, thin red/blue fringes
        // where the lens bends the ray the most near the rim.
        float disp = bend * smoothstep(0.28, 1.0, r) * aberration;
        float sR = baseScale + bend - disp;
        float sG = baseScale + bend;
        float sB = baseScale + bend + disp;

        // Four samples in a cross rotated by half a pixel: avoids jaggies and moire
        // in the compressed band of the rim.
        vec3 refr = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            vec2 j = vec2(i < 2 ? 0.5 : -0.5, (i == 0 || i == 2) ? 0.25 : -0.25);
            j = vec2(j.x + j.y, j.y - j.x) * 0.5;
            vec2 cj = c + j;
            refr.r += sampleStage(center + cj * sR).r;
            refr.g += sampleStage(center + cj * sG).g;
            refr.b += sampleStage(center + cj * sB).b;
        }
        refr *= 0.25;

        // 3D dome normal for the specular reflection and Fresnel.
        float z = sqrt(max(0.001, 1.0 - r2));
        vec3 N = normalize(vec3(u, z * 1.15));
        vec3 V = vec3(0.0, 0.0, 1.0);
        vec3 L = normalize(vec3(-0.18, -0.78, 0.60));
        vec3 H = normalize(L + V);

        // Specular highlight on top: soft reflection on the dome + a sharp arc right
        // at the top edge, plus a faint caustic counter reflection below.
        float domeSpec = pow(max(dot(N, H), 0.0), 26.0) * 0.24;
        vec2 L2 = normalize(vec2(-0.18, -0.98));
        float topArc = pow(max(dot(n2, L2), 0.0), 4.0);
        float botArc = pow(max(dot(n2, -L2), 0.0), 5.0);
        float rimLine = 1.0 - smoothstep(1.2, 3.4, -d);
        float rimHalo = r4 * r2 * 0.48;
        float primarySpec = topArc * (rimLine * 0.78 + rimHalo * 0.52) + domeSpec;
        float secondarySpec = botArc * (rimLine * 0.28 + r4 * r4 * 0.16);
        float fresnel = pow(1.0 - max(dot(N, V), 0.0), 3.2);

        // Subtle thick glass volume at the rim (without dimming the photo).
        vec3 col = refr * (1.0 - 0.04 * r4);
        float specA = clamp(specular * (primarySpec + secondarySpec + fresnel * 0.12), 0.0, 0.90);
        col = col * (1.0 - specA) + vec3(specA);

        // Inner ring of light (edgeTop -> edgeBottom) and a very thin outer stroke
        // so the edge also reads over white photos.
        float ring = cover - clamp(0.5 - d - edgeWidth, 0.0, 1.0);
        float down = clamp(0.5 + u.y * 0.5, 0.0, 1.0);
        vec4 edge = mix(edgeTop, edgeBottom, down) * ring;
        col = edge.rgb + col * (1.0 - edge.a);

        float outerLine = cover - clamp(0.5 - d - 1.0, 0.0, 1.0);
        col = mix(col, col * 0.70, outerLine * 0.35);

        glass = vec4(col * cover, cover);
    }

    // Soft shadow under the sphere, clipped outside the glass.
    vec2 sc = c - vec2(0.0, shadowOffset * 1.25);
    float ds = length(sc) - max(radius - shadowOffset * 0.25, 0.0);
    float soft = 1.0 - smoothstep(-shadowBlur * 0.45, shadowBlur * 0.70, ds);
    soft = soft * soft;
    // Short contact shadow near the bottom edge to lift the sphere off.
    float contact = 1.0 - smoothstep(-shadowBlur * 0.12, shadowBlur * 0.28, ds);
    float shadowMask = clamp(soft * 0.82 + contact * 0.28, 0.0, 1.0);
    vec4 shadow = shadowColor * shadowMask * (1.0 - cover);

    fragColor = (glass + shadow) * qt_Opacity;
}
