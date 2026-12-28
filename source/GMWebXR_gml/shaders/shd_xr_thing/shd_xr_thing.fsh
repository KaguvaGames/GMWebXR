precision highp float;
varying vec3 v_local;
varying vec3 v_normal;
varying vec3 v_look;
varying vec3 v_place;
uniform vec4 u_colour;      // its colour; a: how much it glows by itself
uniform vec4 u_what;        // 0 plain, 1 sun, 2 rock, 3 earth, 4 mars, 5 jupiter, 6 saturn, 7 ring, 8 halo; seconds; pointed at (0..1); held (0..1)
uniform vec3 u_sun;         // where the light is
float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
    vec3 i = floor(x);
    vec3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
               mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
float cloudy(vec3 p) { return noise(p) * 0.55 + noise(p * 2.1 + 3.0) * 0.30 + noise(p * 4.3 + 7.0) * 0.15; }
void main() {
    vec3 n = normalize(v_normal);
    vec3 e = -normalize(v_look);
    vec3 p = v_local;
    vec3 c = u_colour.rgb;
    float shine = 0.15;
    float alpha = 1.0;
    vec3 glow = vec3(0.0);
    float k = u_what.x;
    if (k < 0.5) { shine = 0.35; }
    else if (k < 1.5) { float f = cloudy(p * 3.2 + vec3(0.0, u_what.y * 0.35, u_what.y * 0.2)); c = vec3(0.0); glow = mix(vec3(1.0, 0.30, 0.03), vec3(1.7, 1.15, 0.42), smoothstep(0.25, 0.70, f)) * (0.75 + 0.55 * max(dot(n, e), 0.0)); }
    else if (k < 2.5) { float f = cloudy(p * 5.0); c = mix(vec3(0.17, 0.15, 0.14), vec3(0.52, 0.46, 0.41), f) * (0.55 + 0.45 * smoothstep(0.30, 0.42, noise(p * 7.0))); }
    else if (k < 3.5) {
        float f = cloudy(p * 2.3 + 1.7);
        c = mix(vec3(0.015, 0.09, 0.32), vec3(0.03, 0.20, 0.45), smoothstep(0.35, 0.50, f));
        c = mix(c, mix(vec3(0.10, 0.28, 0.07), vec3(0.42, 0.33, 0.15), smoothstep(0.55, 0.70, f)), smoothstep(0.51, 0.53, f));
        shine = f < 0.51 ? 0.9 : 0.05;
        c = mix(c, vec3(0.85, 0.90, 0.95), smoothstep(0.80, 0.90, abs(p.y) + 0.1 * noise(p * 6.0)));
        c = mix(c, vec3(0.90), smoothstep(0.52, 0.68, cloudy(p * vec3(2.6, 4.2, 2.6) + vec3(u_what.y * 0.05, 5.0, 2.0))) * 0.85);
        glow = vec3(0.10, 0.30, 0.75) * pow(1.0 - max(dot(n, e), 0.0), 3.0) * 0.9;
    }
    else if (k < 4.5) { float f = cloudy(p * 3.4 + 4.0); c = mix(vec3(0.30, 0.085, 0.035), vec3(0.72, 0.30, 0.13), f); c = mix(c, vec3(0.9), smoothstep(0.90, 0.95, abs(p.y) + 0.04 * f)); }
    else if (k < 5.5) {
        float w = p.y * 7.0 + 0.55 * cloudy(p * vec3(3.0, 9.0, 3.0) + u_what.y * 0.04);
        c = mix(vec3(0.62, 0.42, 0.26), vec3(0.88, 0.78, 0.62), smoothstep(-0.5, 0.6, sin(w * 2.3)));
        c = mix(c, vec3(0.55, 0.26, 0.13), smoothstep(0.55, 1.0, sin(w * 1.15 + 1.0)) * 0.7);
        c = mix(c, vec3(0.72, 0.20, 0.09), smoothstep(0.24, 0.17, length((p - vec3(0.30, -0.33, 0.89)) * vec3(0.8, 1.5, 0.8))));
    }
    else if (k < 6.5) { c = mix(vec3(0.66, 0.50, 0.29), vec3(0.90, 0.78, 0.53), 0.5 + 0.5 * sin(p.y * 15.0 + 0.6 * noise(p * vec3(3.0, 8.0, 3.0)))); }
    else if (k < 7.5) {
        float r = length(p.xz);
        float b = noise(vec3(r * 34.0, 0.0, 0.0)) * 0.6 + noise(vec3(r * 90.0, 3.0, 0.0)) * 0.4;
        c = mix(vec3(0.42, 0.32, 0.20), vec3(0.92, 0.80, 0.58), b);
        alpha = smoothstep(1.30, 1.36, r) * smoothstep(2.32, 2.24, r) * (0.35 + 0.65 * b) * (1.0 - 0.9 * smoothstep(0.05, 0.02, abs(r - 1.93)));
        n = n.y > 0.0 ? n : -n;
    }
    else { float f = max(dot(n, e), 0.0); gl_FragColor = vec4(u_colour.rgb * pow(f, 3.5) * u_colour.a, 0.0); return;     // only adds light: with alpha 0 the real world stays visible in AR
    }
    vec3 v = u_sun - v_place;
    float d = length(v);
    v /= d;
    float lit = max(dot(n, v), 0.0);
    if (k > 6.5) lit = 0.75;
    vec3 light = vec3(0.075, 0.085, 0.15) * (0.7 + 0.3 * n.y) + vec3(1.0, 0.72, 0.44) * lit * 1.5 / (0.75 + 0.45 * d * d) + vec3(0.20, 0.28, 0.50) * max(dot(n, vec3(0.1, 0.84, -0.53)), 0.0) * 0.6;
    light += vec3(1.0, 0.86, 0.70) * u_what.w * (0.12 + 0.80 * max(dot(n, normalize(e + vec3(-0.5, 0.7, 0.0))), 0.0));     // in the hand: the lamps behind the player
    if (k < 0.5) light += vec3(0.16, 0.14, 0.13) * (0.5 + 0.5 * dot(n, e));
    c = c * light + vec3(1.0, 0.8, 0.55) * pow(max(dot(n, normalize(v + e)), 0.0), 40.0) * shine / (0.75 + 0.45 * d * d) + glow + u_colour.rgb * u_colour.a;
    c += mix(vec3(1.0, 0.75, 0.3), vec3(0.4, 0.75, 1.0), 0.6) * pow(1.0 - max(dot(n, e), 0.0), 2.0) * u_what.z * 0.9;
    c = c / (1.0 + 0.30 * max(max(c.r, c.g), c.b));
    gl_FragColor = vec4(sqrt(c), alpha);
}
