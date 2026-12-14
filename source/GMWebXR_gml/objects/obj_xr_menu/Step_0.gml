if (mouse_check_button_released(mb_left)) {
    var _mx = device_mouse_x_to_gui(0), _my = device_mouse_y_to_gui(0);
    for (var _i = 0; _i < array_length(buttons); _i++) {
        var _b = buttons[_i];
        if (point_in_rectangle(_mx, _my, 440, _b.y, 840, _b.y + 56)) start(_b);
    }
}
if (keyboard_check_pressed(ord("V"))) start(buttons[0]);
if (keyboard_check_pressed(ord("A"))) start(buttons[1]);
if (keyboard_check_pressed(ord("T"))) room_goto(rm_xr_tests);
