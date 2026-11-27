#version 440

// Glass of qs.glass/Surface (SMOOTHNESS §6.1) in a single quad: even tint,
// inner edge of light and shadow; and, on top, the liquid part
// (docs/vidrio-liquido.md):
//
// - Refraction: a layer-shell client does not see the pixels behind it, so
//   what gets refracted is the wallpaper (`wall`, the same image wallpaper/
//   draws, cropped the same way) at each fragment's screen position
//   (`screenOrigin` + `screenScale`). The shift follows the normal of the
//   rounded rectangle, strong at the edge and null past `bezel`. Over a
//   window it is useless (the wallpaper is not what is behind): Surface lowers
//   `lensMix` to 0 and the usual glass stays over Hyprland's blur.
// - Aberration: R and B shift differently from G, only where there is shift.
// - Specular highlight: a line hugging the edge (and a halo inward) where the
//   normal faces the light (`lightPos`, in quad px), plus a fainter reflection
//   on the opposite side. Works with or without refraction.
//
// Everything depends on uniforms: the quad redraws only when something changes
// (position, size, cursor over it), never in a loop. The shadow is clipped
// under the glass so it does not darken it: the inner alpha is exactly the
// material's.
//
// No grain: Ferox removed it (2026-10-06) because it dirtied the glass;
// Hyprland's blur does the frosting, and the tint stays smooth.
//
// The glass edge has one pixel of anti-aliasing (`cover`), an alpha ramp from
// 0 to the material's alpha. Careful: the `ignore_alpha` of Hyprland's
// layerrule cuts the blur by alpha, so ramp pixels below it are composited
// over the background without blur and the edge looks jagged. The lower that
// threshold relative to the thinnest material, the smoother the edge
// (CLAUDE.md §8).
//
// Recompile after touching it:
//     /usr/lib/qt6/bin/qsb --qt6 -o glass/glass.frag.qsb glass/glass.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // Quad size: the glass plus `margin` per side for the shadow.
    vec2 itemSize;
    float margin;
    float radius;
    float edgeWidth;
    float shadowBlur;
    float shadowOffset;
    // Colors arrive premultiplied.
    vec4 tint;
    vec4 edgeTop;
    vec4 edgeBottom;
    vec4 shadowColor;
    // Outline in the tone opposite to the tint, on the outer edge (width 0 =
    // no outline: the edge of light hugs the border).
    vec4 outline;
    float outlineWidth;
    // Top sheen fading downward (transparent = plain tint).
    vec4 sheen;
    // The liquid part. lensMix 0..1: how much of the refracted background (0 =
    // no texture, the usual glass).
    float lensMix;
    // 1 = the wallpaper moves (video): refract only the rim band.
    float rimOnly;
    float lensRefraction;
    float bezel;
    float aberration;
    float frost;
    // Center magnification (1 = none).
    float zoom;
    float specular;
    float shininess;
    float specularWidth;
    // Quad pixel (0,0) in monitor coordinates, and how many monitor px one
    // quad px measures (Surface inside something scaled).
    vec2 screenOrigin;
    float screenScale;
    vec2 screenSize;
    // Size of the wallpaper image (to crop it like PreserveAspectCrop).
    vec2 wallSize;
    // The light, in quad px.
    vec2 lightPos;
};

layout(binding = 1) uniform sampler2D wall;

// Signed distance to a rounded rectangle centered at the origin.
float roundRect(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// Outward normal of the rounded rectangle (gradient of roundRect).
vec2 roundRectNormal(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    vec2 s = vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
    if (q.x > 0.0 && q.y > 0.0)
        return s * normalize(q);
    return q.x > q.y ? vec2(s.x, 0.0) : vec2(0.0, s.y);
}

// The wallpaper at a monitor point (px), cropped like PreserveAspectCrop.
vec3 wallAt(vec2 sp, float bias) {
    float k = max(screenSize.x / wallSize.x, screenSize.y / wallSize.y);
    vec2 uv = ((sp - screenSize * 0.5) / k + wallSize * 0.5) / wallSize;
    // Outside the monitor (the lens of glass against the edge looks beyond),
    // mirrored: clamping repeated the last row into smears.
    uv = 1.0 - abs(1.0 - abs(uv));
    return texture(wall, uv, bias).rgb;
}

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 c = p - itemSize * 0.5;
    vec2 halfGlass = itemSize * 0.5 - margin;

    float d = roundRect(c, halfGlass, radius);
    float cover = clamp(0.5 - d, 0.0, 1.0);

    // Outline of outlineWidth px against the edge and, inside it, the ring of
    // light of edgeWidth px.
    float inside = clamp(0.5 - d - outlineWidth, 0.0, 1.0);
    float outer = cover - inside;
    float ring = inside - clamp(0.5 - d - outlineWidth - edgeWidth, 0.0, 1.0);
    float down = clamp((p.y - margin) / (halfGlass.y * 2.0), 0.0, 1.0);
    vec4 edge = mix(edgeTop, edgeBottom, down) * ring + outline * outer;
    // The sheen fades on a curve: visible at the top, nearly gone halfway.
    vec4 lit = sheen * (1.0 - down) * (1.0 - down);

    // Lens: 0 at the edge, 1 past `bezel` inward.
    float depth = clamp(-d / max(bezel, 1.0), 0.0, 1.0);
    float rim = 1.0 - depth;
    // The normal comes from a rectangle whose radius is raised to the lens
    // width: that way it is continuous even where the real radius is smaller
    // than `bezel` (no creases along the corner diagonals, which looked like
    // streaks).
    float rn = min(max(radius, bezel), min(halfGlass.x, halfGlass.y));
    vec2 n = roundRectNormal(c, halfGlass, rn);

    vec4 base = tint;
    if (lensMix > 0.0) {
        // Lens profile: maximum shift at the edge, falling off smoothly
        // (derivative 0 where the curve ends). Sampling goes OUTWARD: the
        // edge gathers the background around the glass and bends it inward
        // (compresses, never stretches: no smears), and the center magnifies
        // a little like a magnifying glass (`zoom`).
        float prof = rim * rim * (3.0 - 2.0 * rim);
        prof = prof * prof;
        float mag = lensRefraction * prof;
        vec2 sp = screenOrigin + (itemSize * 0.5 + c / zoom) * screenScale;
        vec2 off = n * mag * screenScale;
        // The same frosting across the glass: the curve reads through shape,
        // not noise. Where the lens compresses, texture() already drops a
        // mipmap level from the derivatives (no aliasing).
        float bias = frost;
        vec3 bg = vec3(0.0);
        // Four taps in a rotated cross at half a pixel: no jaggies where the
        // lens compresses.
        for (int i = 0; i < 4; i++) {
            vec2 j = vec2(i < 2 ? 0.5 : -0.5, (i == 0 || i == 2) ? 0.25 : -0.25) * screenScale;
            j = vec2(j.x + j.y, j.y - j.x) * 0.5;
            bg.r += wallAt(sp + j + off * (1.0 + aberration), bias).r;
            bg.g += wallAt(sp + j + off, bias).g;
            bg.b += wallAt(sp + j + off * (1.0 - aberration), bias).b;
        }
        bg *= 0.25;
        // The background goes opaque under the tint: it covers Hyprland's blur.
        vec4 clear = vec4(tint.rgb + bg * (1.0 - tint.a), 1.0);
        float w = lensMix * mix(1.0, smoothstep(0.0, 0.6, rim), rimOnly);
        base = mix(tint, clear, w);
    }
    vec4 body = (lit + base * (1.0 - lit.a)) * cover;
    vec4 glass = edge + body * (1.0 - edge.a);

    // Highlight: the light seen from this edge point and from the center.
    if (specular > 0.0) {
        vec2 toLight = lightPos - p;
        vec2 L = normalize(mix(toLight, lightPos - itemSize * 0.5, 0.5) + vec2(0.0, -1e-3));
        float facing = max(dot(n, L), 0.0);
        float back = max(dot(n, -L), 0.0);
        float lobe = pow(facing, shininess) + 0.4 * pow(back, shininess);
        // Line hugging the edge (full up to specularWidth, then falls off)
        // and a halo that goes in with the lens curve.
        float line = 1.0 - smoothstep(specularWidth * 0.5, specularWidth * 1.5, -d);
        // Halo and Fresnel (even glow on the curve) only with the lens:
        // without a refracted background, over a window, they showed as blotches
        // in the inner corners. There only the edge line remains.
        float halo = rim * rim * rim * 0.6 * lensMix;
        float fresnel = rim * rim * rim * rim * 0.18 * lensMix;
        float a = clamp(specular * (lobe * (line + halo) + fresnel), 0.0, 0.95) * cover;
        glass = vec4(a) + glass * (1.0 - a);
    }

    // Shadow: the glass rectangle shrunk and shifted down by shadowOffset, so
    // the bottom edge matches and it barely peeks out at the top.
    vec2 halfShadow = max(halfGlass - shadowOffset, 0.0);
    float ds = roundRect(c - vec2(0.0, shadowOffset), halfShadow, max(radius - shadowOffset, 0.0));
    float soft = 1.0 - smoothstep(-0.5 * shadowBlur, 0.5 * shadowBlur, ds);
    vec4 shadow = shadowColor * soft * (1.0 - cover);

    fragColor = (glass + shadow) * qt_Opacity;
}
