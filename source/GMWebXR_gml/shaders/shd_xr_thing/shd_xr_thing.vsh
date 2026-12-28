// Everything that moves: planets, controllers, hands, rays
attribute vec3 in_Position;
attribute vec3 in_Normal;
varying vec3 v_local;
varying vec3 v_normal;
varying vec3 v_look;
varying vec3 v_place;
void main() {
    vec4 p = gm_Matrices[MATRIX_WORLD] * vec4(in_Position, 1.0);
    mat4 v = gm_Matrices[MATRIX_VIEW];
    vec3 eye = -vec3(dot(v[0].xyz, v[3].xyz), dot(v[1].xyz, v[3].xyz), dot(v[2].xyz, v[3].xyz));
    gl_Position = gm_Matrices[MATRIX_WORLD_VIEW_PROJECTION] * vec4(in_Position, 1.0);
    v_normal = (gm_Matrices[MATRIX_WORLD] * vec4(in_Normal, 0.0)).xyz;
    v_local = in_Position;
    v_place = p.xyz;
    v_look = p.xyz - eye;
}
