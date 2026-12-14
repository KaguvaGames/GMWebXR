draws++;
if (webxr_session_is_active()) {
    xr_draw_begin_3d();
    xr_draw_cube(matrix_build(0, 1.2, -1.5, 0, 0, 0, 0.3, 0.3, 0.3), c_red);
    xr_draw_cube(matrix_build(0, 0, -1.5, 0, 0, 0, 2, 0.02, 2), c_gray);
    xr_draw_end_3d();
}
