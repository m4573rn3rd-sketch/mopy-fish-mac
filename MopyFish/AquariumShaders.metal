#include <metal_stdlib>
using namespace metal;

struct WaterUniforms {
    float2 resolution;
    float time;
    float causticsEnabled;
    float2 rippleCenter;   // normalized 0..1 (top-left origin)
    float rippleAge;       // seconds since click; < 0 means inactive
    float temperatureNorm; // -1 cold .. 0 ideal .. +1 warm
    float nightAmount;     // 0 = daytime tank, 1 = moonlit sleep mode
    float cleanliness;     // 1 = crystal clear, 0 = murky algae tint
    float2 _pad;
};

struct SpriteUniforms {
    float2 center;         // normalized 0..1 (top-left origin)
    float2 size;           // normalized 0..1
    float flipX;           // 1.0 or -1.0
    float flipY;           // 1.0 or -1.0
    float keyLow;          // black chromakey lower threshold
    float keyHigh;         // black chromakey upper threshold
    float opacity;
    float causticsAmount;
    float time;
    float rippleAge;
    float2 rippleCenter;
    float frameBlend;      // 0..1 smooth temporal cross-fade between prevTex and currTex
    float waveAmount;      // subtle underwater breathing/fin undulation
    float4 tintColor;      // rgb tint + a mix strength
    float4 colorParams;    // x=hueShiftRad, y=satScale, z=rcasSharpness, w=rimShimmer
};

struct ParticleInstance {
    float2 center;         // normalized 0..1 (top-left origin)
    float2 size;           // normalized 0..1
    float4 color;
    float kind;            // 0 = micro-bubble, 1 = food flake, 2 = heart
    float phase;
    float2 _pad;
};

struct BackdropOut {
    float4 position [[position]];
    float2 uv;
};

struct SpriteOut {
    float4 position [[position]];
    float2 uv;
    float2 screenUV;
};

struct ParticleOut {
    float4 position [[position]];
    float2 localUV;        // -1..1
    float4 color;
    float kind;
    float phase;
};

// Procedural dual-layer underwater caustic pattern
static float causticPattern(float2 p, float t) {
    float2 uv = p * 5.2;
    float v = 0.0;
    float2 a = uv;
    for (int i = 0; i < 3; i++) {
        float fi = float(i + 1);
        a += float2(sin(a.y * 1.4 + t * (0.55 + 0.15 * fi)),
                    cos(a.x * 1.3 - t * (0.48 + 0.12 * fi))) * 0.55;
        v += abs(sin(a.x + a.y + t * 0.4));
    }
    float c = pow(clamp(1.0 - v / 3.0, 0.0, 1.0), 2.4);
    return c;
}

static float2 rippleDisplacement(float2 screenUV, float2 center, float age, float aspect) {
    if (age < 0.0 || age > 2.2) {
        return float2(0.0);
    }
    float2 delta = screenUV - center;
    float2 scaled = float2(delta.x * aspect, delta.y);
    float dist = length(scaled);
    float radius = age * 0.42;
    float band = exp(-pow((dist - radius) * 18.0, 2.0));
    float fade = exp(-age * 1.45);
    float wave = sin((dist - radius) * 46.0) * band * fade * 0.012;
    float2 dir = dist > 0.0001 ? normalize(delta) : float2(0.0);
    return dir * wave;
}

// MARK: - 1. Fullscreen Underwater Backdrop + God Rays + Caustics + Ripples

vertex BackdropOut backdropVertex(uint vid [[vertex_id]]) {
    constexpr float2 positions[4] = {
        float2(-1.0,  1.0),
        float2( 1.0,  1.0),
        float2(-1.0, -1.0),
        float2( 1.0, -1.0)
    };
    constexpr float2 uvs[4] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 1.0)
    };
    BackdropOut out;
    out.position = float4(positions[vid], 0.0, 1.0);
    out.uv = uvs[vid];
    return out;
}

fragment float4 waterBackdropFragment(BackdropOut in [[stage_in]],
                                      constant WaterUniforms &u [[buffer(0)]]) {
    float aspect = u.resolution.x / max(1.0, u.resolution.y);
    float2 disp = rippleDisplacement(in.uv, u.rippleCenter, u.rippleAge, aspect);
    float2 uv = in.uv + disp;

    // Deep abyssal ocean gradient (tinted slightly by tank temperature)
    float3 topColor = float3(0.015, 0.125, 0.215);
    float3 midColor = float3(0.006, 0.045, 0.095);
    float3 botColor = float3(0.002, 0.010, 0.025);

    if (u.temperatureNorm < 0.0) {
        topColor = mix(topColor, float3(0.02, 0.16, 0.26), -u.temperatureNorm * 0.45);
    } else {
        topColor = mix(topColor, float3(0.07, 0.13, 0.18), u.temperatureNorm * 0.35);
    }

    float3 col = mix(topColor, midColor, smoothstep(0.0, 0.55, uv.y));
    col = mix(col, botColor, smoothstep(0.45, 1.0, uv.y));

    // Subtle murky green tint if tank needs cleaning
    float murk = clamp(1.0 - u.cleanliness, 0.0, 1.0);
    if (murk > 0.05) {
        col = mix(col, col * float3(0.75, 1.12, 0.72) + float3(0.01, 0.045, 0.015), murk * 0.55);
    }

    // Peaceful moonlit night tank during Nap Time
    if (u.nightAmount > 0.01) {
        float3 nightCol = col * float3(0.32, 0.42, 0.68) + float3(0.004, 0.008, 0.025);
        col = mix(col, nightCol, u.nightAmount);
    }

    if (u.causticsEnabled > 0.5) {
        // Slanted underwater light shafts ("god rays" by day, soft moonlight shafts at night)
        float rayCoord = uv.x * 5.5 - uv.y * 1.4;
        float ray1 = pow(max(0.0, sin(rayCoord * 2.1 + u.time * 0.45)), 5.0);
        float ray2 = pow(max(0.0, sin(rayCoord * 3.7 - u.time * 0.32 + 1.3)), 6.0);
        float rays = (ray1 * 0.65 + ray2 * 0.45) * exp(-uv.y * 2.2);
        float3 rayTint = mix(float3(0.08, 0.26, 0.36), float3(0.08, 0.14, 0.28), u.nightAmount);
        col += rayTint * rays * mix(0.55, 0.30, u.nightAmount);

        // Animated caustic light web
        float c1 = causticPattern(uv + float2(u.time * 0.012, 0.0), u.time * 0.85);
        float c2 = causticPattern(uv * 1.35 - float2(0.0, u.time * 0.01), u.time * 0.62);
        float caust = (c1 * 0.65 + c2 * 0.45) * (1.0 - uv.y * 0.55);
        float3 caustTint = mix(float3(0.06, 0.24, 0.32), float3(0.05, 0.10, 0.22), u.nightAmount);
        col += caustTint * caust * mix(0.48, 0.22, u.nightAmount);
    }

    // Highlight ring on active click ripple
    if (u.rippleAge >= 0.0 && u.rippleAge <= 2.2) {
        float2 scaled = float2((in.uv.x - u.rippleCenter.x) * aspect, in.uv.y - u.rippleCenter.y);
        float dist = length(scaled);
        float radius = u.rippleAge * 0.42;
        float ring = exp(-pow((dist - radius) * 32.0, 2.0)) * exp(-u.rippleAge * 1.5);
        col += float3(0.20, 0.65, 0.85) * ring * 0.45;
    }

    // Subtle glass tank edge vignette
    float2 centered = in.uv - 0.5;
    float vig = 1.0 - dot(centered, centered) * 0.85;
    col *= clamp(vig, 0.42, 1.0);

    return float4(col, 1.0);
}

// MARK: - 2. Chromakey & Caustics-Lit Aquarium Sprite Pass

vertex SpriteOut spriteVertex(uint vid [[vertex_id]],
                              constant SpriteUniforms &s [[buffer(0)]]) {
    constexpr float2 quad[4] = {
        float2(-0.5, -0.5),
        float2( 0.5, -0.5),
        float2(-0.5,  0.5),
        float2( 0.5,  0.5)
    };
    constexpr float2 uvs[4] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 1.0)
    };

    float2 screenPos = s.center + quad[vid] * s.size; // top-left 0..1
    float2 ndc = float2(screenPos.x * 2.0 - 1.0, 1.0 - screenPos.y * 2.0);

    float2 texUV = uvs[vid];
    if (s.flipX < 0.0) { texUV.x = 1.0 - texUV.x; }
    if (s.flipY < 0.0) { texUV.y = 1.0 - texUV.y; }

    SpriteOut out;
    out.position = float4(ndc, 0.0, 1.0);
    out.uv = texUV;
    out.screenUV = screenPos;
    return out;
}

fragment float4 aquariumSpriteFragment(SpriteOut in [[stage_in]],
                                       constant SpriteUniforms &s [[buffer(0)]],
                                       texture2d<float> tex [[texture(0)]],
                                       sampler samp [[sampler(0)]]) {
    // Subtle underwater ripple refraction over sprites
    float2 disp = rippleDisplacement(in.screenUV, s.rippleCenter, s.rippleAge, 1.25);
    float2 sampleUV = clamp(in.uv + disp * 1.4, float2(0.001), float2(0.999));

    float4 color = tex.sample(samp, sampleUV);

    // Smooth black-background luminance chromakey (or native RGBA alpha when keyHigh <= 0)
    float maxCh = max(color.r, max(color.g, color.b));
    float keyAlpha = (s.keyHigh > 0.0001) ? smoothstep(s.keyLow, s.keyHigh, maxCh) : 1.0;
    float alpha = color.a * keyAlpha * s.opacity;

    if (alpha < 0.004) {
        discard_fragment();
    }

    // Un-premultiply RGB so alpha-cutout sprites (plant, thermometer) have zero dark edge fringe
    float3 rgb = color.rgb / max(color.a, 0.004);

    // Slight vibrance lift so photographed 1997 fish pops on modern Retina displays
    float luma = dot(rgb, float3(0.299, 0.587, 0.114));
    rgb = mix(float3(luma), rgb, 1.12);

    // Live underwater caustic shimmer across fish scales / plant leaves
    if (s.causticsAmount > 0.001) {
        float c = causticPattern(in.screenUV * 1.25 + float2(s.time * 0.018, 0.0), s.time * 0.9);
        rgb += float3(0.18, 0.55, 0.68) * c * s.causticsAmount * smoothstep(0.15, 0.75, maxCh);
    }

    // Optional mood / temperature tinting
    if (s.tintColor.a > 0.001) {
        rgb = mix(rgb, rgb * s.tintColor.rgb, s.tintColor.a);
    }

    return float4(rgb, alpha);
}

// 5-tap Contrast-Adaptive Sharpening (RCAS) for crisp 4K/Retina edges without haloing
static float4 sampleRCAS(texture2d<float> tex, sampler samp, float2 uv, float sharpness) {
    float4 c = tex.sample(samp, uv);
    if (sharpness <= 0.001) { return c; }
    float2 texel = float2(1.0 / max(1.0, float(tex.get_width())),
                          1.0 / max(1.0, float(tex.get_height())));
    float3 n = tex.sample(samp, uv + float2(0.0, -texel.y)).rgb;
    float3 s = tex.sample(samp, uv + float2(0.0,  texel.y)).rgb;
    float3 w = tex.sample(samp, uv + float2(-texel.x, 0.0)).rgb;
    float3 e = tex.sample(samp, uv + float2( texel.x, 0.0)).rgb;

    float3 minRGB = min(c.rgb, min(min(n, s), min(w, e)));
    float3 maxRGB = max(c.rgb, max(max(n, s), max(w, e)));
    // Adaptive weight prevents over-sharpening high-contrast boundaries or dark background noise
    float3 amp = clamp(min(minRGB, 1.0 - maxRGB) / max(maxRGB, float3(0.001)), 0.0, 1.0);
    float3 wgt = -sharpness * sqrt(amp) * 0.22;
    float3 sharp = (c.rgb + (n + s + w + e) * wgt) / max(float3(0.001), 1.0 + 4.0 * wgt);
    return float4(clamp(sharp, 0.0, 1.0), c.a);
}

// Photorealistic Rodrigues hue rotation + saturation boost (preserves highlights, pupils & 3D shading!)
static float3 applyHueSat(float3 rgb, float hueRad, float satScale) {
    float luma = dot(rgb, float3(0.299, 0.587, 0.114));
    float3 col = mix(float3(luma), rgb, satScale);
    if (abs(hueRad) > 0.001) {
        constexpr float3 k = float3(0.57735027, 0.57735027, 0.57735027);
        float cosA = cos(hueRad);
        float sinA = sin(hueRad);
        col = col * cosA + cross(k, col) * sinA + k * dot(k, col) * (1.0 - cosA);
    }
    return clamp(col, 0.0, 1.0);
}

// Dual-frame 60 FPS GPU temporal cross-fade + 4K RCAS super-resolution + live color morph shader
fragment float4 fishBlendFragment(SpriteOut in [[stage_in]],
                                  constant SpriteUniforms &s [[buffer(0)]],
                                  texture2d<float> prevTex [[texture(0)]],
                                  texture2d<float> currTex [[texture(1)]],
                                  sampler samp [[sampler(0)]]) {
    float2 disp = rippleDisplacement(in.screenUV, s.rippleCenter, s.rippleAge, 1.25);

    // Subtle organic underwater fin/water shimmer (stronger near outer edges of fish, calm at core)
    float2 fromCenter = in.uv - 0.5;
    float edgeWeight = smoothstep(0.12, 0.48, length(fromCenter));
    float2 sway = float2(
        sin(in.uv.y * 9.0 + s.time * 2.8) * 0.0022,
        cos(in.uv.x * 8.0 + s.time * 2.3) * 0.0018
    ) * edgeWeight * s.waveAmount;

    float2 sampleUV = clamp(in.uv + disp * 1.4 + sway, float2(0.001), float2(0.999));

    float sharpness = s.colorParams.z;
    float4 c0 = sampleRCAS(prevTex, samp, sampleUV, sharpness);
    float4 c1 = sampleRCAS(currTex, samp, sampleUV, sharpness);

    float max0 = max(c0.r, max(c0.g, c0.b));
    float max1 = max(c1.r, max(c1.g, c1.b));
    float a0 = c0.a * smoothstep(s.keyLow, s.keyHigh, max0);
    float a1 = c1.a * smoothstep(s.keyLow, s.keyHigh, max1);

    float t = smoothstep(0.0, 1.0, clamp(s.frameBlend, 0.0, 1.0));
    float alpha = mix(a0, a1, t) * s.opacity;
    if (alpha < 0.004) {
        discard_fragment();
    }

    // Premultiplied blend avoids dark halos on moving fins during cross-fade
    float3 premul = mix(c0.rgb * a0, c1.rgb * a1, t);
    float3 rgb = premul / max(0.004, mix(a0, a1, t));

    // Apply live Fish Color Morph (hue rotation + saturation) & Retina vibrance
    float hueRad = s.colorParams.x;
    float satScale = max(0.05, s.colorParams.y) * 1.14;
    rgb = applyHueSat(rgb, hueRad, satScale);

    // Subtle underwater wet-scale caustic shimmer + Fresnel rim sheen for 4K depth
    if (s.causticsAmount > 0.001) {
        float maxCh = max(rgb.r, max(rgb.g, rgb.b));
        float caust = causticPattern(in.screenUV * 1.25 + float2(s.time * 0.018, 0.0), s.time * 0.9);
        rgb += float3(0.18, 0.55, 0.68) * caust * s.causticsAmount * smoothstep(0.15, 0.75, maxCh);
        // Gentle aqua rim sheen near outer silhouette
        float rim = smoothstep(0.25, 0.92, alpha) * (1.0 - smoothstep(0.90, 1.0, alpha));
        rgb += float3(0.16, 0.52, 0.66) * rim * s.colorParams.w;
    }

    if (s.tintColor.a > 0.001) {
        rgb = mix(rgb, rgb * s.tintColor.rgb, s.tintColor.a);
    }

    return float4(rgb, alpha);
}

// MARK: - 3. GPU Instanced Particle Pass (Micro-Bubbles, Food Flakes, SDF Hearts)

vertex ParticleOut particleVertex(uint vid [[vertex_id]],
                                  uint iid [[instance_id]],
                                  constant ParticleInstance *instances [[buffer(0)]]) {
    constexpr float2 quad[4] = {
        float2(-0.5, -0.5),
        float2( 0.5, -0.5),
        float2(-0.5,  0.5),
        float2( 0.5,  0.5)
    };
    ParticleInstance inst = instances[iid];
    float2 screenPos = inst.center + quad[vid] * inst.size;
    float2 ndc = float2(screenPos.x * 2.0 - 1.0, 1.0 - screenPos.y * 2.0);

    ParticleOut out;
    out.position = float4(ndc, 0.0, 1.0);
    out.localUV = quad[vid] * 2.0; // -1..1
    out.color = inst.color;
    out.kind = inst.kind;
    out.phase = inst.phase;
    return out;
}

fragment float4 particleFragment(ParticleOut in [[stage_in]]) {
    float2 p = in.localUV;

    if (in.kind < 0.5) {
        // Translucent glassy micro-bubble with specular highlight
        float r = length(p);
        if (r > 1.0) { discard_fragment(); }
        float rim = smoothstep(0.45, 0.96, r) * (1.0 - smoothstep(0.92, 1.0, r));
        float spec = exp(-pow(length(p - float2(-0.32, -0.32)) * 4.5, 2.0));
        float fill = (1.0 - r * r) * 0.14;
        float alpha = clamp((rim * 0.65 + spec * 0.95 + fill) * in.color.a, 0.0, 1.0);
        float3 col = mix(in.color.rgb, float3(1.0), spec * 0.85);
        return float4(col, alpha);
    } else if (in.kind < 1.5) {
        // Warm fluttering fish food flake
        float2 q = float2(p.x * 0.85, p.y * 1.45);
        float r = length(q);
        if (r > 1.0) { discard_fragment(); }
        float edge = 1.0 - smoothstep(0.68, 1.0, r);
        float shade = 0.85 + 0.25 * (1.0 - p.y);
        return float4(in.color.rgb * shade, edge * in.color.a);
    } else {
        // Smooth parametric heart SDF
        float2 q = float2(p.x * 1.15, -p.y * 1.15 - 0.15);
        float x2 = q.x * q.x;
        float y = q.y - sqrt(abs(q.x)) * 0.65;
        float d = x2 + y * y - 0.45;
        if (d > 0.06) { discard_fragment(); }
        float edge = 1.0 - smoothstep(-0.08, 0.06, d);
        float glow = exp(-max(0.0, d + 0.1) * 5.0);
        float3 col = mix(in.color.rgb, float3(1.0, 0.85, 0.92), glow * 0.45);
        return float4(col, edge * in.color.a);
    }
}
