precision highp float;
varying vec2 v_uv;
varying vec4 v_normal;
varying vec3 v_look;
varying vec3 v_place;
void main() {
    vec3 c = texture2D(gm_BaseTexture, v_uv).rgb;
    c *= c;
    if (v_normal.a > 0.05) {
        // metal and polished wood mirror the lamps, the night above and the floor below
        vec3 r = reflect(normalize(v_look), normalize(v_normal.xyz * 2.0 - 1.0));
        float sun = pow(max(dot(r, normalize(vec3(0.0, 1.3, -0.35) - v_place)), 0.0), 20.0) * 2.0;
        float lamp = pow(max(dot(r, normalize(vec3(1.6, 1.95, 1.9) - v_place)), 0.0), 40.0) + pow(max(dot(r, normalize(vec3(-2.05, 1.86, -1.05) - v_place)), 0.0), 40.0);
        vec3 g = vec3(1.0, 0.70, 0.38) * (sun + lamp * 1.6) + mix(vec3(0.12, 0.06, 0.03), vec3(0.06, 0.08, 0.19), smoothstep(-0.2, 0.6, r.y)) + vec3(0.25, 0.35, 0.63) * smoothstep(0.75, 0.95, dot(r, vec3(0.0, 0.78, -0.62)));
        c += g * v_normal.a * mix(vec3(0.35), c / max(max(c.r, c.g), max(c.b, 0.02)), smoothstep(0.3, 0.8, v_normal.a));
    }
    gl_FragColor = vec4(sqrt(c), 1.0);
}
