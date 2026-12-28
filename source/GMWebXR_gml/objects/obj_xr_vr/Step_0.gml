if (!webxr_session_is_active()) exit;
var _dt = delta_time / 1000000;

clock += _dt;
planets.update(min(_dt, 0.1));

// where the rays end
rays = [];
for (var _i = 0; _i < webxr_input_get_count(); _i++) {
    var _hit = planets.pick(webxr_input_get_ray_position(_i), webxr_input_get_ray_direction(_i)), _busy = false;
    for (var _k = 0; _k < array_length(planets.planets); _k++) if (planets.planets[_k].held == webxr_input_get_id(_i)) _busy = true;
    if (_hit[0] >= 0 && !_busy) planets.planets[_hit[0]].pointed = 1;
    array_push(rays, _busy ? [-1, false] : [_hit[0] >= 0 ? _hit[1] : 0.7, _hit[0] >= 0]);
}

// locomotion: left stick walks where the head looks, right stick turns 30 degrees per flick
var _left = webxr_input_find("left"), _right = webxr_input_find("right");
var _moved = moved;
moved = false;
if (_left >= 0) {
    var _sx = webxr_input_get_axis(_left, WEBXR_AXIS_THUMBSTICK_X), _sy = webxr_input_get_axis(_left, WEBXR_AXIS_THUMBSTICK_Y);
    if (point_distance(0, 0, _sx, _sy) > 0.2) {
        var _f = webxr_viewer_get_forward();
        if (array_length(_f) == 3) {
            var _fl = max(point_distance(0, 0, _f[0], _f[2]), 0.0001);
            var _fx = _f[0] / _fl, _fz = _f[2] / _fl;          // forward on the floor
            var _rx = -_fz, _rz = _fx;                          // right
            origin[0] += (_rx * _sx - _fx * _sy) * 1.5 * _dt;
            origin[2] += (_rz * _sx - _fz * _sy) * 1.5 * _dt;
            _moved = true;
        }
    }
    if (webxr_input_button_check_pressed(_left, WEBXR_BUTTON_Y)) webxr_session_end();
}
if (_right >= 0) {
    var _tx = webxr_input_get_axis(_right, WEBXR_AXIS_THUMBSTICK_X);
    if (turn_ready && abs(_tx) > 0.7) { origin[3] -= 30 * sign(_tx); turn_ready = false; _moved = true; }
    if (abs(_tx) < 0.3) turn_ready = true;
    if (webxr_input_button_check_pressed(_right, WEBXR_BUTTON_B)) webxr_session_end();
}
if (_moved) webxr_reference_space_set_origin(origin[0], origin[1], origin[2], origin[3]);
