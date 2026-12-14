xr_text(640, 120, "GMWebXR " + webxr_get_version() + " demo", c_white, fa_center);
xr_text(640, 170, "immersive-vr: " + status_vr + "     immersive-ar: " + status_ar, c_ltgray, fa_center);
if (!webxr_is_secure_context()) xr_text(640, 200, "This page is not secure (https): browsers hide WebXR.", c_orange, fa_center);
for (var _i = 0; _i < array_length(buttons); _i++) {
    var _b = buttons[_i];
    var _hover = point_in_rectangle(device_mouse_x_to_gui(0), device_mouse_y_to_gui(0), 440, _b.y, 840, _b.y + 56);
    draw_set_colour(_hover ? make_colour_rgb(70, 110, 200) : make_colour_rgb(45, 60, 100));
    draw_roundrect(440, _b.y, 840, _b.y + 56, false);
    xr_text(640, _b.y + 18, _b.label, c_white, fa_center);
}
xr_text(640, 470, "VR: a room with controller rays (trigger: paint a cube, thumbsticks: move and turn, B/Y: exit).", c_ltgray, fa_center);
xr_text(640, 495, "AR: point at the floor or a table and press select (trigger, pinch or tap) to place a cube.", c_ltgray, fa_center);
xr_text(640, 545, message, c_orange, fa_center);
xr_text(640, 680, "Keys: V = VR, A = AR, T = tests", c_gray, fa_center);
