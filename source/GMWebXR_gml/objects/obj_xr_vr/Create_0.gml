// GMWebXR demo: a small room in VR. Controllers point with rays; the trigger paints the cube a ray touches (with a
// haptic pulse); the left thumbstick walks, the right one snap-turns; B or Y ends the session. Hands show joints.
webxr_set_clear(true, make_colour_rgb(120, 170, 225), 1);   // the sky

// the static room: floor, walls, a table
room_vb = vertex_create_buffer();
vertex_begin(room_vb, xr_demo_format());
for (var _x = -3; _x < 3; _x++) for (var _z = -3; _z < 3; _z++) {
    var _c = ((_x + _z) & 1) ? make_colour_rgb(95, 90, 85) : make_colour_rgb(185, 180, 170);
    xr_mesh_quad(room_vb, [_x + 0.5, 0, _z + 0.5], [0, 1, 0], [0, 0, 1], 0.5, 0.5, _c);
}
var _wall = make_colour_rgb(210, 200, 185);
xr_mesh_box(room_vb, 0, 1.25, -3.05, 3, 1.25, 0.05, _wall);
xr_mesh_box(room_vb, -3.05, 1.25, 0, 0.05, 1.25, 3, _wall);
xr_mesh_box(room_vb, 3.05, 1.25, 0, 0.05, 1.25, 3, _wall);
xr_mesh_box(room_vb, 0, 0.72, -1.6, 0.6, 0.02, 0.35, make_colour_rgb(140, 95, 60));     // table top
xr_mesh_box(room_vb, -0.55, 0.35, -1.3, 0.03, 0.35, 0.03, make_colour_rgb(110, 75, 50));
xr_mesh_box(room_vb, 0.55, 0.35, -1.3, 0.03, 0.35, 0.03, make_colour_rgb(110, 75, 50));
xr_mesh_box(room_vb, -0.55, 0.35, -1.9, 0.03, 0.35, 0.03, make_colour_rgb(110, 75, 50));
xr_mesh_box(room_vb, 0.55, 0.35, -1.9, 0.03, 0.35, 0.03, make_colour_rgb(110, 75, 50));
vertex_end(room_vb);
vertex_freeze(room_vb);

// cubes the rays can paint
palette = [c_red, c_orange, c_yellow, c_lime, c_aqua, c_blue, c_fuchsia];
cubes = [
    { x: -0.3, y: 0.84, z: -1.6, s: 0.2, c: 0 },
    { x: 0.25, y: 0.82, z: -1.5, s: 0.16, c: 3 },
    { x: 1.6, y: 0.4, z: -2.2, s: 0.8, c: 5 },
    { x: -1.8, y: 1.6, z: -2.0, s: 0.5, c: 1 },
    { x: 0.0, y: 2.1, z: -2.8, s: 0.4, c: 6 },
];
ray_hits = [];       // per input: distance along the ray, or -1
turn_ready = true;   // snap turn re-arms when the stick comes back
origin = [0, 0, 0, 0];

// Ray against a cube (slab test). Returns the distance or -1.
ray_cube = function(_p, _d, _cube) {
    var _h = _cube.s / 2, _tmin = -1000000, _tmax = 1000000;
    var _mins = [_cube.x - _h, _cube.y - _h, _cube.z - _h], _maxs = [_cube.x + _h, _cube.y + _h, _cube.z + _h];
    for (var _a = 0; _a < 3; _a++) {
        if (abs(_d[_a]) < 0.000001) { if (_p[_a] < _mins[_a] || _p[_a] > _maxs[_a]) return -1; continue; }
        var _t1 = (_mins[_a] - _p[_a]) / _d[_a], _t2 = (_maxs[_a] - _p[_a]) / _d[_a];
        _tmin = max(_tmin, min(_t1, _t2)); _tmax = min(_tmax, max(_t1, _t2));
    }
    return (_tmax >= max(_tmin, 0)) ? max(_tmin, 0) : -1;
};
// The nearest cube along an input's ray: [index, distance] or [-1, -1].
pick = function(_input) {
    var _p = webxr_input_get_ray_position(_input), _d = webxr_input_get_ray_direction(_input);
    if (array_length(_p) < 3) return [-1, -1];
    var _best = -1, _bd = 1000000;
    for (var _i = 0; _i < array_length(cubes); _i++) {
        var _t = ray_cube(_p, _d, cubes[_i]);
        if (_t >= 0 && _t < _bd) { _bd = _t; _best = _i; }
    }
    return [_best, _best >= 0 ? _bd : -1];
};

webxr_set_event_callback(method(self, function(_e) {
    switch (_e.type) {
        case "select":
            var _hit = pick(_e.input);
            if (_hit[0] >= 0) {
                var _cube = cubes[_hit[0]];
                _cube.c = (_cube.c + 1) mod array_length(palette);
                webxr_input_haptic_pulse(_e.input, 0.6, 60);
                show_debug_message("GMXR-DEMO: painted cube " + string(_hit[0]));
            }
            break;
        case "end":
            room_goto(rm_xr_menu);
            break;
    }
}));
show_debug_message("GMXR-DEMO: VR room, " + string(webxr_view_get_count()) + " views, space " + webxr_reference_space_get_type());
