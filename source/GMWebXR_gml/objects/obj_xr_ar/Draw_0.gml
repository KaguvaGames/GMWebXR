if (!webxr_session_is_active()) exit;
xr_draw_begin_3d();
if (reticle != undefined) {
    // a flat ring of four bars lying on the surface (the hit pose's +Y is the surface normal)
    xr_draw_box_at(reticle, 0, 0.002, -0.08, 0.18, 0.004, 0.02, c_white);
    xr_draw_box_at(reticle, 0, 0.002, 0.08, 0.18, 0.004, 0.02, c_white);
    xr_draw_box_at(reticle, -0.08, 0.002, 0, 0.02, 0.004, 0.14, c_white);
    xr_draw_box_at(reticle, 0.08, 0.002, 0, 0.02, 0.004, 0.14, c_white);
}
for (var _i = 0; _i < array_length(placed); _i++) {
    var _p = placed[_i];
    xr_draw_box_at(_p.matrix, 0, 0.05, 0, 0.1, 0.1, 0.1, _p.anchor >= 0 ? c_lime : c_orange);
}
for (var _i = 0; _i < webxr_input_get_count(); _i++) {
    if (webxr_input_has_grip(_i) && webxr_input_is_tracked(_i))
        xr_draw_box_at(webxr_input_get_grip_matrix(_i), 0, 0, 0.02, 0.045, 0.035, 0.12, make_colour_rgb(40, 40, 45));
}
xr_draw_end_3d();
