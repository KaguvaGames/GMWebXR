// Runs once per eye: GMWebXR set view_current's camera to that eye.
if (!webxr_session_is_active()) exit;
xr_draw_begin_3d();
vertex_submit(room_vb, pr_trianglelist, -1);
for (var _i = 0; _i < array_length(cubes); _i++) {
    var _c = cubes[_i];
    xr_draw_cube(matrix_build(_c.x, _c.y, _c.z, 0, 0, 0, _c.s, _c.s, _c.s), palette[_c.c]);
}
for (var _i = 0; _i < webxr_input_get_count(); _i++) {
    if (webxr_input_is_hand(_i) && webxr_hand_get_joint_count(_i) > 0) {
        var _j = webxr_hand_get_joints(_i);
        for (var _k = 0; _k < array_length(_j); _k += 4) {
            var _r = max(_j[_k + 3], 0.004) * 2;
            xr_draw_cube(matrix_build(_j[_k], _j[_k + 1], _j[_k + 2], 0, 0, 0, _r, _r, _r), c_white);
        }
    } else if (webxr_input_has_grip(_i) && webxr_input_is_tracked(_i)) {
        // a controller body: a small box at the grip, slightly forward
        xr_draw_box_at(webxr_input_get_grip_matrix(_i), 0, 0, 0.02, 0.045, 0.035, 0.12, make_colour_rgb(40, 40, 45));
    }
    if (webxr_input_is_tracked(_i) && webxr_input_get_target_ray_mode(_i) == "tracked-pointer") {
        var _len = (_i < array_length(ray_hits) && ray_hits[_i] >= 0) ? ray_hits[_i] : 4;
        var _ray = webxr_input_get_ray_matrix(_i);
        var _held = webxr_input_button_check(_i, WEBXR_BUTTON_TRIGGER);
        xr_draw_box_at(_ray, 0, 0, -_len / 2, 0.004, 0.004, _len, _held ? c_yellow : c_white);
        if (_i < array_length(ray_hits) && ray_hits[_i] >= 0) xr_draw_box_at(_ray, 0, 0, -_len, 0.025, 0.025, 0.025, c_yellow);
    }
}
xr_draw_end_3d();
