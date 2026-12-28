// The astronomer's tower of the VR demo and what is in it: the room (one picture, one draw call, made by tools/make_tower.py), the night
// outside, the planets you can take in your hand, controllers and hands. Everything in WebXR's world: meters, +Y up, -Z ahead.

/// Loads the room once. The files come while the menu is open; xr_tower_is_ready() says when they are here
function xr_tower_load()
{
    if (variable_global_exists("xr_tower_files")) return;
    global.xr_tower_files = { picture: -1, seen: false, buffer: buffer_create(24, buffer_grow, 1), job: -1, mesh: -1 };
    var _t = global.xr_tower_files;
    _t.picture = sprite_add("xr/tower.jpg", 1, false, false, 0, 0);
    _t.job = buffer_load_async(_t.buffer, "xr/tower.bin", 0, -1);
    if (!instance_exists(obj_xr_loader)) instance_create_depth(0, 0, 0, obj_xr_loader);
}
function xr_tower_is_ready()
{
    var _t = global.xr_tower_files;
    return _t.mesh != -1 && _t.seen;
}
/// From obj_xr_loader's Async events
function xr_tower_loaded(_kind)
{
    var _t = global.xr_tower_files;
    if (_kind == "picture" && async_load[? "id"] == _t.picture) _t.seen = async_load[? "status"] >= 0;
    if (_kind == "file" && async_load[? "id"] == _t.job)
    {
        if (!async_load[? "status"]) { show_debug_message("GMXR-DEMO: the tower's file is missing"); return; }
        vertex_format_begin();
        vertex_format_add_position_3d();
        vertex_format_add_colour();
        vertex_format_add_texcoord();
        var _f = vertex_format_end(), _n = floor(buffer_get_size(_t.buffer) / 24);
        _t.mesh = vertex_create_buffer_from_buffer_ext(_t.buffer, _f, 0, _n);
        vertex_freeze(_t.mesh);
        buffer_delete(_t.buffer);
        show_debug_message("GMXR-DEMO: the tower is loaded, " + string(_n div 3) + " triangles");
    }
}

function xr_tower_draw(_time)
{
    static _u_time = shader_get_uniform(shd_xr_sky, "u_time");
    var _t = global.xr_tower_files, _eye = webxr_viewer_get_position();
    if (array_length(_eye) < 3) _eye = [0, 1.6, 0];
    // the sky is a ball around the head, behind everything
    gpu_set_zwriteenable(false);
    shader_set(shd_xr_sky);
    shader_set_uniform_f(_u_time, _time);
    matrix_set(matrix_world, matrix_build(_eye[0], _eye[1], _eye[2], 0, 0, 0, 50, 50, 50));
    vertex_submit(xr_shape("ball"), pr_trianglelist, -1);
    gpu_set_zwriteenable(true);
    shader_set(shd_xr_room);
    matrix_set(matrix_world, matrix_build_identity());
    gpu_set_tex_filter(true);
    vertex_submit(_t.mesh, pr_trianglelist, sprite_get_texture(_t.picture, 0));
    shader_reset();
}

// ---------------------------------------------------------------------------------------------------- shapes

/// "ball" (radius 1), "rod" (radius 1, along z from 0 to 1), "ring" (flat, radius 1.3 to 2.35), "hoop" (a torus, radius 1, 0.09 thick)
function xr_shape(_name)
{
    static _made = {};
    if (struct_exists(_made, _name)) return _made[$ _name];
    vertex_format_begin();
    vertex_format_add_position_3d();
    vertex_format_add_normal();
    var _f = vertex_format_end(), _vb = vertex_create_buffer();
    var _nu = 32, _nv = _name == "ball" ? 20 : (_name == "hoop" ? 10 : 1);
    var _at = method({ shape: _name }, function(_u, _v)
    {
        var _c = dcos(_u * 360), _s = dsin(_u * 360);
        switch (shape)
        {
            case "ball": var _q = dsin(_v * 180), _y = dcos(_v * 180); return [_c * _q, _y, _s * _q, _c * _q, _y, _s * _q];
            case "rod": return [_c, _s, _v, _c, _s, 0];
            case "ring": var _r = 1.3 + 1.05 * _v; return [_c * _r, 0, _s * _r, 0, 1, 0];
            default: var _k = dcos(_v * 360), _z = dsin(_v * 360); return [_c * (1 + 0.09 * _k), _z * 0.09, _s * (1 + 0.09 * _k), _c * _k, _z, _s * _k];
        }
    });
    vertex_begin(_vb, _f);
    for (var _i = 0; _i < _nu; _i++) for (var _j = 0; _j < _nv; _j++)
    {
        var _a = _at(_i / _nu, _j / _nv), _b = _at((_i + 1) / _nu, _j / _nv), _c = _at((_i + 1) / _nu, (_j + 1) / _nv), _d = _at(_i / _nu, (_j + 1) / _nv);
        var _p = [_a, _b, _c, _a, _c, _d];
        for (var _k = 0; _k < 6; _k++)
        {
            vertex_position_3d(_vb, _p[_k][0], _p[_k][1], _p[_k][2]);
            vertex_normal(_vb, _p[_k][3], _p[_k][4], _p[_k][5]);
        }
    }
    vertex_end(_vb);
    vertex_freeze(_vb);
    _made[$ _name] = _vb;
    return _vb;
}

/// Between begin and end, xr_thing draws a shape with a matrix, a colour (0 to 1 each) and a look (see shd_xr_thing)
function xr_things_begin(_time, _sun = [0, 1.3, -0.35])
{
    shader_set(shd_xr_thing);
    shader_set_uniform_f(shader_get_uniform(shd_xr_thing, "u_sun"), _sun[0], _sun[1], _sun[2]);
    global.xr_time = _time;
}
function xr_thing(_shape, _matrix, _r, _g, _b, _glow = 0, _look = 0, _pointed = 0, _held = 0)
{
    static _u_colour = shader_get_uniform(shd_xr_thing, "u_colour"), _u_what = shader_get_uniform(shd_xr_thing, "u_what");
    shader_set_uniform_f(_u_colour, _r, _g, _b, _glow);
    shader_set_uniform_f(_u_what, _look, global.xr_time, _pointed, _held);
    matrix_set(matrix_world, _matrix);
    vertex_submit(xr_shape(_shape), pr_trianglelist, -1);
}
function xr_things_end()
{
    matrix_set(matrix_world, matrix_build_identity());
    shader_reset();
}
/// The matrix of a rod from one point to another
function xr_between(_a, _b, _r)
{
    var _x = _b[0] - _a[0], _y = _b[1] - _a[1], _z = _b[2] - _a[2], _l = max(0.00001, sqrt(_x * _x + _y * _y + _z * _z));
    var _u = abs(_y) < 0.9 * _l ? __xr_cross([0, 1, 0], [_x / _l, _y / _l, _z / _l]) : __xr_cross([1, 0, 0], [_x / _l, _y / _l, _z / _l]);
    var _k = max(0.00001, sqrt(_u[0] * _u[0] + _u[1] * _u[1] + _u[2] * _u[2]));
    _u = [_u[0] / _k, _u[1] / _k, _u[2] / _k];
    var _v = __xr_cross([_x / _l, _y / _l, _z / _l], _u);
    return [_u[0] * _r, _u[1] * _r, _u[2] * _r, 0, _v[0] * _r, _v[1] * _r, _v[2] * _r, 0, _x, _y, _z, 0, _a[0], _a[1], _a[2], 1];
}

// ---------------------------------------------------------------------------------------------------- the planets

/// A small solar system. _middle: where its sun is; _scale: 1 is the one in the tower, two meters wide
function XrPlanets(_middle, _scale = 1) constructor
{
    middle = _middle;
    scale = _scale;
    clock = 0;
    planets = [
        { label: "Mercury", away: 0.30, turn: 58, size: 0.026, look: 2 },
        { label: "Earth", away: 0.44, turn: 34, size: 0.046, look: 3 },
        { label: "Mars", away: 0.60, turn: 25, size: 0.036, look: 4 },
        { label: "Jupiter", away: 0.80, turn: 14, size: 0.088, look: 5 },
        { label: "Saturn", away: 1.02, turn: 9, size: 0.066, look: 6 }
    ];
    var _start = [200, 330, 95, 120, 328];
    for (var _i = 0; _i < array_length(planets); _i++)
    {
        var _p = planets[_i];
        _p.angle = _start[_i]; _p.held = -1; _p.free = 0; _p.grow = 1; _p.pointed = 0; _p.spin = 0; _p.near = 0;
        _p.at = [0, 0, 0]; _p.go = [0, 0, 0]; _p.pull = 1;      // pull: how strongly its orbit holds it
    }

    static home = function(_p) { return [middle[0] + dcos(_p.angle) * _p.away * scale, middle[1], middle[2] + dsin(_p.angle) * _p.away * scale]; };

    static update = function(_dt)
    {
        clock += _dt;
        for (var _i = 0; _i < array_length(planets); _i++)
        {
            var _p = planets[_i], _h, _k, _to;
            _p.spin += _dt * 30;
            _p.pointed *= exp(-_dt * 10);
            var _input = -1;
            if (_p.held >= 0) for (var _j = 0; _j < webxr_input_get_count(); _j++) if (webxr_input_get_id(_j) == _p.held) _input = _j;
            if (_input >= 0 && webxr_input_is_tracked(_input))
            {
                // in the hand: just ahead of it, and large enough to look at
                var _o = webxr_input_get_ray_position(_input), _d = webxr_input_get_ray_direction(_input), _off = 0.12 + _p.size * 2.2;
                _to = [_o[0] + _d[0] * _off, _o[1] + _d[1] * _off + 0.02, _o[2] + _d[2] * _off];
                _k = 1 - exp(-_dt * 11);
                for (var _a = 0; _a < 3; _a++)
                {
                    var _step = (_to[_a] - _p.at[_a]) * _k;
                    _p.at[_a] += _step;
                    _p.go[_a] = lerp(_p.go[_a], _step / max(_dt, 0.001), 0.35);
                }
                _p.near = min(1, _p.near + _dt * 2);
                _p.grow += (clamp(0.1 / _p.size, 1.2, 2.4) - _p.grow) * (1 - exp(-_dt * 6));
                _p.pull = 0;
                continue;
            }
            if (_p.held >= 0) let_go(_p.held);
            _p.angle += _p.turn * _dt * _p.pull;
            _p.near = max(0, _p.near - _dt * 1.5);
            _p.grow += (1 - _p.grow) * (1 - exp(-_dt * 2.5));
            _h = home(_p);
            if (_p.free > 0)
            {
                // thrown: it flies, slows down, and its orbit takes it back
                _p.free -= _dt;
                for (var _a = 0; _a < 3; _a++) { _p.at[_a] += _p.go[_a] * _dt; _p.go[_a] *= exp(-_dt * 1.6); }
                continue;
            }
            _p.pull = min(1, _p.pull + _dt * 0.5);
            _k = _p.pull >= 1 ? 1 : 1 - exp(-_dt * 9 * _p.pull * _p.pull);
            for (var _a = 0; _a < 3; _a++) _p.at[_a] += (_h[_a] - _p.at[_a]) * _k;
        }
    };

    /// The planet a ray points at: [index, distance], or [-1, -1]
    static pick = function(_from, _way)
    {
        var _best = [-1, -1];
        if (array_length(_from) < 3) return _best;
        for (var _i = 0; _i < array_length(planets); _i++)
        {
            var _p = planets[_i], _x = _p.at[0] - _from[0], _y = _p.at[1] - _from[1], _z = _p.at[2] - _from[2];
            var _along = _x * _way[0] + _y * _way[1] + _z * _way[2], _r = max(_p.size * _p.grow * 1.35, 0.055);
            if (_along < 0 || _x * _x + _y * _y + _z * _z - _along * _along > _r * _r) continue;
            if (_best[0] < 0 || _along < _best[1]) _best = [_i, _along];
        }
        return _best;
    };
    static take = function(_i, _input_id) { planets[_i].held = _input_id; };
    /// Lets go of what this input holds. Returns its name, or ""
    static let_go = function(_input_id)
    {
        for (var _i = 0; _i < array_length(planets); _i++)
        {
            var _p = planets[_i];
            if (_p.held != _input_id) continue;
            _p.held = -1;
            _p.free = 0.9;
            return _p.label;
        }
        return "";
    };

    /// Call between xr_things_begin and xr_things_end
    static draw = function()
    {
        var _s = scale;
        xr_thing("ball", matrix_build(middle[0], middle[1], middle[2], 0, clock * 6, 0, 0.115 * _s, 0.115 * _s, 0.115 * _s), 0, 0, 0, 0, 1);
        for (var _i = 0; _i < array_length(planets); _i++)
        {
            var _p = planets[_i], _r = _p.size * _p.grow * _s;
            xr_thing("ball", matrix_build(_p.at[0], _p.at[1], _p.at[2], 12, _p.spin, 0, _r, _r, _r), 0, 0, 0, 0, _p.look, _p.pointed, _p.near);
            if (_p.look == 3)
            {
                var _m = clock * 80;
                xr_thing("ball", matrix_build(_p.at[0] + dcos(_m) * _r * 1.75, _p.at[1] + dsin(_m) * _r * 0.3, _p.at[2] + dsin(_m) * _r * 1.75, 0, 0, 0, _r * 0.25, _r * 0.25, _r * 0.25), 0, 0, 0, 0, 2);
            }
        }
        // what one sees through comes last: Saturn's ring, then the sun's halo
        gpu_set_zwriteenable(false);
        gpu_set_blendenable(true);
        for (var _i = 0; _i < array_length(planets); _i++)
        {
            var _p = planets[_i], _r = _p.size * _p.grow * _s;
            if (_p.look == 6) xr_thing("ring", matrix_build(_p.at[0], _p.at[1], _p.at[2], 22, 0, 12, _r, _r, _r), 0, 0, 0, 0, 7, 0, _p.near);
        }
        gpu_set_blendmode_ext(bm_one, bm_one);
        xr_thing("ball", matrix_build(middle[0], middle[1], middle[2], 0, 0, 0, 0.34 * _s, 0.34 * _s, 0.34 * _s), 1, 0.50, 0.16, 0.42, 8);
        gpu_set_blendmode(bm_normal);
        gpu_set_zwriteenable(true);
    };

    for (var _i = 0; _i < array_length(planets); _i++) planets[_i].at = home(planets[_i]);
}

// ---------------------------------------------------------------------------------------------------- controllers and hands

/// Draws what the player holds: a controller, or the hand itself, and the ray it points with. _length: how far the ray goes, -1 for no ray
function xr_draw_input(_i, _length, _hot)
{
    if (webxr_input_is_hand(_i) && webxr_hand_get_joint_count(_i) >= 25)
    {
        var _j = webxr_hand_get_joints(_i), _r = 0.82, _g = 0.86, _b = 0.95;
        var _bone = method({ j: _j }, function(_a, _c, _wide) { return xr_between([j[_a * 4], j[_a * 4 + 1], j[_a * 4 + 2]], [j[_c * 4], j[_c * 4 + 1], j[_c * 4 + 2]], _wide); });
        for (var _k = 0; _k < 25; _k++)
        {
            var _w = max(_j[_k * 4 + 3], 0.006) * (_k == 0 ? 1.25 : 1.05);
            xr_thing("ball", matrix_build(_j[_k * 4], _j[_k * 4 + 1], _j[_k * 4 + 2], 0, 0, 0, _w, _w, _w), _r, _g, _b);
        }
        // each finger from the wrist to its tip: the joints are numbered 1-4 for the thumb, then five for every finger
        for (var _f = 0; _f < 5; _f++)
        {
            var _first = _f == 0 ? 1 : _f * 5, _last = _f == 0 ? 4 : _f * 5 + 4;
            xr_thing("rod", _bone(0, _first, 0.013), _r, _g, _b);
            for (var _k = _first; _k < _last; _k++) xr_thing("rod", _bone(_k, _k + 1, max(_j[(_k + 1) * 4 + 3], 0.006)), _r, _g, _b);
        }
        for (var _f = 1; _f < 4; _f++) xr_thing("rod", _bone(_f * 5 + 1, _f * 5 + 6, 0.012), _r, _g, _b);
    }
    else if (webxr_input_has_grip(_i) && webxr_input_is_tracked(_i))
    {
        // a white wand with a dark handle and a hoop around the fingers
        var _m = webxr_input_get_grip_matrix(_i), _part = function(_m, _x, _y, _z, _rx, _a, _b, _c) { return matrix_multiply(matrix_build(_x, _y, _z, _rx, 0, 0, _a, _b, _c), _m); };
        xr_thing("ball", _part(_m, 0, -0.004, 0.035, 0, 0.0175, 0.0195, 0.066), 0.13, 0.14, 0.17);
        xr_thing("ball", _part(_m, 0, 0.010, -0.038, 0, 0.025, 0.016, 0.032), 0.86, 0.88, 0.93);
        xr_thing("hoop", _part(_m, 0, -0.012, -0.045, 62, 0.041, 0.030, 0.041), 0.86, 0.88, 0.93);
        xr_thing("ball", _part(_m, 0.008, 0.0255, -0.036, 0, 0.006, 0.004, 0.006), 0.15, 0.55, 1.0, 0.8);
        xr_thing("ball", _part(_m, -0.009, 0.0245, -0.048, 0, 0.0075, 0.007, 0.0075), 0.10, 0.10, 0.12);
    }
    if (_length < 0 || webxr_input_get_target_ray_mode(_i) != "tracked-pointer" || !webxr_input_is_tracked(_i)) return;
    var _o = webxr_input_get_ray_position(_i), _d = webxr_input_get_ray_direction(_i);
    if (array_length(_o) < 3) return;
    var _end = [_o[0] + _d[0] * _length, _o[1] + _d[1] * _length, _o[2] + _d[2] * _length], _from = [_o[0] + _d[0] * 0.05, _o[1] + _d[1] * 0.05, _o[2] + _d[2] * 0.05];
    xr_thing("rod", xr_between(_from, _end, _hot ? 0.0022 : 0.0013), 0.35, 0.70, 1.0, _hot ? 1.2 : 0.45);
    if (_hot) xr_thing("ball", matrix_build(_end[0], _end[1], _end[2], 0, 0, 0, 0.007, 0.007, 0.007), 0.6, 0.85, 1.0, 1.5);
}
