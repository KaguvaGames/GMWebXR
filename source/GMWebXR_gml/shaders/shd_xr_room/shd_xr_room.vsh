// The tower: its light is already in its picture (tools/make_tower.py)
attribute vec3 in_Position;
attribute vec4 in_Colour;           // the normal, and how glossy
attribute vec2 in_TextureCoord;
varying vec2 v_uv;
varying vec4 v_normal;
varying vec3 v_look;                // from the eye to here
varying vec3 v_place;
void main() {
    vec4 p = gm_Matrices[MATRIX_WORLD] * vec4(in_Position, 1.0);
    mat4 v = gm_Matrices[MATRIX_VIEW];
    vec3 eye = -vec3(dot(v[0].xyz, v[3].xyz), dot(v[1].xyz, v[3].xyz), dot(v[2].xyz, v[3].xyz));
    gl_Position = gm_Matrices[MATRIX_WORLD_VIEW_PROJECTION] * vec4(in_Position, 1.0);
    v_uv = in_TextureCoord;
    v_normal = in_Colour;
    v_place = p.xyz;
    v_look = p.xyz - eye;
}
