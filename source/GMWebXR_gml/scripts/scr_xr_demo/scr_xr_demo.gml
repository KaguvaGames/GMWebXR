// Shared helpers of the GMWebXR demo: flat-shaded meshes in WebXR's world (meters, +Y up, -Z forward).

#macro XR_AUTOTEST false
#macro Autotest:XR_AUTOTEST true

function xr_demo_format() {
    static _f = undefined;
    if (_f == undefined) {
        vertex_format_begin();
        vertex_format_add_position_3d();
        vertex_format_add_colour();
        _f = vertex_format_end();
    }
    return _f;
}

function __xr_cross(_a, _b) {
    return [_a[1] * _b[2] - _a[2] * _b[1], _a[2] * _b[0] - _a[0] * _b[2], _a[0] * _b[1] - _a[1] * _b[0]];
}

// One quad, counterclockwise seen from the side the normal points to (right-handed), lit by a fixed light.
function xr_mesh_quad(_vb, _c, _n, _u, _hu, _hv, _col) {
    var _v = __xr_cross(_n, _u);
    var _light = 0.55 + 0.45 * clamp(_n[0] * 0.3 + _n[1] * 0.8 + _n[2] * 0.5, 0, 1);
    var _cc = make_colour_rgb(colour_get_red(_col) * _light, colour_get_green(_col) * _light, colour_get_blue(_col) * _light);
    var _p = function(_c, _u, _v, _a, _b) { return [_c[0] + _u[0] * _a + _v[0] * _b, _c[1] + _u[1] * _a + _v[1] * _b, _c[2] + _u[2] * _a + _v[2] * _b]; };
    var _q = [_p(_c, _u, _v, -_hu, -_hv), _p(_c, _u, _v, _hu, -_hv), _p(_c, _u, _v, _hu, _hv), _p(_c, _u, _v, -_hu, _hv)];
    var _idx = [0, 1, 2, 0, 2, 3];
    for (var _k = 0; _k < 6; _k++) {
        var _pt = _q[_idx[_k]];
        vertex_position_3d(_vb, _pt[0], _pt[1], _pt[2]);
        vertex_colour(_vb, _cc, 1);
    }
}

// An axis-aligned box with its centre at (x, y, z) and half sizes (hx, hy, hz).
function xr_mesh_box(_vb, _x, _y, _z, _hx, _hy, _hz, _col) {
    xr_mesh_quad(_vb, [_x + _hx, _y, _z], [1, 0, 0], [0, 1, 0], _hy, _hz, _col);
    xr_mesh_quad(_vb, [_x - _hx, _y, _z], [-1, 0, 0], [0, 1, 0], _hy, _hz, _col);
    xr_mesh_quad(_vb, [_x, _y + _hy, _z], [0, 1, 0], [0, 0, 1], _hz, _hx, _col);
    xr_mesh_quad(_vb, [_x, _y - _hy, _z], [0, -1, 0], [0, 0, 1], _hz, _hx, _col);
    xr_mesh_quad(_vb, [_x, _y, _z + _hz], [0, 0, 1], [1, 0, 0], _hx, _hy, _col);
    xr_mesh_quad(_vb, [_x, _y, _z - _hz], [0, 0, -1], [1, 0, 0], _hx, _hy, _col);
}

// A cached unit cube (-0.5..0.5) of one colour.
function xr_demo_cube(_col) {
    static _cache = {};
    var _key = string(_col);
    if (!struct_exists(_cache, _key)) {
        var _vb = vertex_create_buffer();
        vertex_begin(_vb, xr_demo_format());
        xr_mesh_box(_vb, 0, 0, 0, 0.5, 0.5, 0.5, _col);
        vertex_end(_vb);
        vertex_freeze(_vb);
        _cache[$ _key] = _vb;
    }
    return _cache[$ _key];
}

// Draws a unit cube with a world matrix.
function xr_draw_cube(_matrix, _col) {
    matrix_set(matrix_world, _matrix);
    vertex_submit(xr_demo_cube(_col), pr_trianglelist, -1);
    matrix_set(matrix_world, matrix_build_identity());
}

// Draws a box scaled (sx, sy, sz) at a pose matrix, offset along the pose's own axes by (ox, oy, oz).
function xr_draw_box_at(_pose, _ox, _oy, _oz, _sx, _sy, _sz, _col) {
    var _local = matrix_build(_ox, _oy, _oz, 0, 0, 0, _sx, _sy, _sz);
    xr_draw_cube(matrix_multiply(_local, _pose), _col);
}

function xr_draw_begin_3d() {
    gpu_set_ztestenable(true);
    gpu_set_zwriteenable(true);
    gpu_set_cullmode(cull_noculling);
}

function xr_draw_end_3d() {
    gpu_set_ztestenable(false);
    gpu_set_zwriteenable(false);
}

// A desktop camera for the 2D preview of a 3D room (outside a session), looking from (x, y, z) at (tx, ty, tz).
function xr_desktop_camera(_cam, _x, _y, _z, _tx, _ty, _tz) {
    var _w = window_get_width(), _h = window_get_height();
    // right-handed look-at (GameMaker's matrix_build_lookat is left-handed)
    var _zx = _x - _tx, _zy = _y - _ty, _zz = _z - _tz, _l = point_distance_3d(0, 0, 0, _zx, _zy, _zz);
    _zx /= _l; _zy /= _l; _zz /= _l;
    var _xx = _zz, _xy = 0, _xz = -_zx;   // up (0, 1, 0) x z
    _l = point_distance_3d(0, 0, 0, _xx, _xy, _xz); _xx /= _l; _xz /= _l;
    var _yx = _zy * _xz - _zz * _xy, _yy = _zz * _xx - _zx * _xz, _yz = _zx * _xy - _zy * _xx;
    camera_set_view_mat(_cam, [_xx, _yx, _zx, 0,  _xy, _yy, _zy, 0,  _xz, _yz, _zz, 0,
        -(_xx * _x + _xy * _y + _xz * _z), -(_yx * _x + _yy * _y + _yz * _z), -(_zx * _x + _zy * _y + _zz * _z), 1]);
    // the same convention as webxr_view_get_projection_matrix: right-handed world, Y flipped for GameMaker
    var _f = 1 / dtan(35), _a = _w / _h, _n = 0.05, _fa = 100;
    camera_set_proj_mat(_cam, [_f / _a, 0, 0, 0,  0, -_f, 0, 0,  0, 0, (_fa + _n) / (_n - _fa), -1,  0, 0, 2 * _fa * _n / (_n - _fa), 0]);
}

function xr_text(_x, _y, _s, _col = c_white, _halign = fa_left) {
    draw_set_halign(_halign);
    draw_set_colour(c_black);
    draw_text(_x + 1, _y + 1, _s);
    draw_set_colour(_col);
    draw_text(_x, _y, _s);
    draw_set_halign(fa_left);
}
