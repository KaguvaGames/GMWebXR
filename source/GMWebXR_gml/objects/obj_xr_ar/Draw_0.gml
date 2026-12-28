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
    // each has its own light: its sun
    xr_things_begin(clock, placed[_i].planets.middle);
    placed[_i].planets.draw();
    xr_things_end();
}
xr_things_begin(clock, [0, 3, 0]);
for (var _i = 0; _i < webxr_input_get_count(); _i++) xr_draw_input(_i, -1, false);
xr_things_end();
xr_draw_end_3d();
