// Runs once per eye: GMWebXR set view_current's camera to that eye.
if (!webxr_session_is_active() || !xr_tower_is_ready()) exit;
xr_draw_begin_3d();
xr_tower_draw(clock);
xr_things_begin(clock);
for (var _i = 0; _i < webxr_input_get_count(); _i++) if (_i < array_length(rays)) xr_draw_input(_i, rays[_i][0], rays[_i][1]);
planets.draw();
xr_things_end();
xr_draw_end_3d();
