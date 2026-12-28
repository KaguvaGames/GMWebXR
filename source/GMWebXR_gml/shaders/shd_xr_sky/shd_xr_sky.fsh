// The night through the windows and the open dome: stars, the milky way, the moon, dark hills
precision highp float;
varying vec3 v_way;
uniform float u_time;
float hash(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float noise(vec3 x) {
    vec3 i = floor(x);
    vec3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
               mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
vec3 stars(vec3 d, float n, float many) {
    vec3 q = d * n;
    vec3 i = floor(q);
    float h = hash(i);
    if (h > many) return vec3(0.0);
    vec3 o = vec3(hash(i + 7.0), hash(i + 13.0), hash(i + 29.0)) * 0.6 + 0.2;
    float r = length(q - i - o);
    float big = 0.075 + 0.15 * pow(hash(i + 41.0), 4.0);
    float blink = 0.8 + 0.2 * sin(u_time * (1.0 + 3.0 * o.x) + 40.0 * o.y);
    return mix(vec3(1.0, 0.82, 0.62), vec3(0.65, 0.80, 1.0), o.z) * smoothstep(big, big * 0.2, r) * blink * (0.75 + 10.0 * big);
}
void main() {
    vec3 d = normalize(v_way);
    vec3 c = mix(vec3(0.045, 0.075, 0.19), vec3(0.010, 0.016, 0.055), smoothstep(0.0, 0.7, d.y));
    float way = exp(-pow(dot(d, normalize(vec3(0.86, 0.10, 0.50))) * 3.4, 2.0));
    float dust = noise(d * 7.0) * 0.6 + noise(d * 17.0) * 0.4;
    c += way * mix(vec3(0.10, 0.09, 0.22), vec3(0.34, 0.22, 0.30), dust) * smoothstep(0.25, 0.85, dust) * 1.3;
    c += stars(d, 26.0, 0.22) + stars(d, 55.0, 0.16 + 0.30 * way) * 0.8;
    vec3 m = normalize(vec3(0.10, 0.80, -0.50));
    float a = dot(d, m);
    c += vec3(0.30, 0.40, 0.70) * pow(max(a, 0.0), 90.0) * 0.8;
    float disc = smoothstep(0.99880, 0.99895, a);
    c = mix(c, vec3(1.0, 0.97, 0.86) * (0.62 + 0.55 * noise(d * 42.0)), disc);
    float hill = 0.035 * sin(atan(d.x, d.z) * 5.0) + 0.02 * sin(atan(d.x, d.z) * 13.0 + 1.0) - 0.02;
    c = mix(vec3(0.010, 0.014, 0.035), c, smoothstep(hill - 0.004, hill + 0.004, d.y));
    gl_FragColor = vec4(sqrt(c), 1.0);
}
