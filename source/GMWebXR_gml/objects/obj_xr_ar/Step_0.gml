if (!webxr_session_is_active()) exit;
// the reticle follows the right controller when there is one, else the head
var _right = webxr_input_find("right");
var _h = hit_test_for(_right >= 0 ? _right : -1);
reticle = (_h >= 0 && webxr_hit_test_get_result_count(_h) > 0) ? webxr_hit_test_get_result_matrix(_h, 0) : undefined;
clock += delta_time / 1000000;
// what is anchored follows its anchor
for (var _i = 0; _i < array_length(placed); _i++) {
    var _p = placed[_i];
    if (_p.anchor >= 0 && webxr_anchor_is_tracked(_p.anchor)) _p.matrix = webxr_anchor_get_matrix(_p.anchor);
    _p.planets.middle = [_p.matrix[12], _p.matrix[13] + 0.14, _p.matrix[14]];
    _p.planets.update(min(delta_time / 1000000, 0.1));
}
var _left = webxr_input_find("left");
if (_left >= 0 && webxr_input_button_check_pressed(_left, WEBXR_BUTTON_Y)) webxr_session_end();
if (_right >= 0 && webxr_input_button_check_pressed(_right, WEBXR_BUTTON_B)) webxr_session_end();
