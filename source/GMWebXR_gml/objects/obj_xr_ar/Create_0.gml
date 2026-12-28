// GMWebXR demo: AR hit test. A ring follows the real-world surface the head (or a controller) points at; select
// (trigger, pinch, or a tap on a phone) places a small solar system there, anchored when the browser supports anchors.
// The extension clears the XR framebuffer to alpha 0 in AR, so the real world shows wherever nothing is drawn.
hit_viewer = -1;       // ray from the head
hit_inputs = {};       // input id -> hit test along that controller's ray
hit_screen = -1;       // taps on a phone screen
clock = 0;
placed = [];           // { anchor, matrix, planets }
use_anchors = webxr_session_has_feature("anchors");
reticle = undefined;   // pose matrix of the surface aimed at, or undefined

webxr_hit_test_create_viewer(method(self, function(_e) {
    show_debug_message("GMXR-DEMO: viewer hit test " + (_e.success ? "ready" : "failed: " + _e.error));
    if (_e.success) hit_viewer = _e.hit_test;
}));
if (webxr_session_get_interaction_mode() == "screen-space") {
    webxr_hit_test_create_transient("generic-touchscreen", method(self, function(_e) { if (_e.success) hit_screen = _e.hit_test; }));
}
// one hit test per tracked controller (created again when controllers come and go)
make_input_hit_tests = function() {
    for (var _i = 0; _i < webxr_input_get_count(); _i++) {
        var _key = string(webxr_input_get_id(_i));
        if (webxr_input_get_target_ray_mode(_i) != "tracked-pointer" || struct_exists(hit_inputs, _key)) continue;
        hit_inputs[$ _key] = -1;
        webxr_hit_test_create_input(_i, method({ owner: id, key: _key }, function(_e) {
            if (_e.success && instance_exists(owner)) owner.hit_inputs[$ key] = _e.hit_test;
        }));
    }
};
make_input_hit_tests();

// The hit test that belongs to an input source: its own ray for controllers, the screen for taps, else the head.
hit_test_for = function(_input) {
    if (_input >= 0) {
        var _mode = webxr_input_get_target_ray_mode(_input);
        if (_mode == "screen" || _mode == "transient-pointer") return hit_screen;
        var _key = string(webxr_input_get_id(_input));
        if (_mode == "tracked-pointer" && struct_exists(hit_inputs, _key) && hit_inputs[$ _key] >= 0) return hit_inputs[$ _key];
    }
    return hit_viewer;
};

place = function(_h) {
    if (_h < 0 || webxr_hit_test_get_result_count(_h) == 0) return;
    var _entry = { anchor: -1, matrix: webxr_hit_test_get_result_matrix(_h, 0), planets: undefined };
    _entry.planets = new XrPlanets([_entry.matrix[12], _entry.matrix[13] + 0.14, _entry.matrix[14]], 0.22);
    array_push(placed, _entry);
    if (use_anchors) {
        // anchor it so it stays put on the real surface as tracking improves
        _entry.anchor = webxr_anchor_create_from_hit_test(_h, 0, method({ entry: _entry }, function(_e) {
            if (!_e.success) { show_debug_message("GMXR-DEMO: anchor failed: " + _e.error); entry.anchor = -1; }
        }));
    }
    show_debug_message("GMXR-DEMO: placed planets " + string(array_length(placed)) + " at " + string(webxr_hit_test_get_result_position(_h, 0)));
};

webxr_set_event_callback(method(self, function(_e) {
    switch (_e.type) {
        case "select": place(hit_test_for(_e.input)); break;
        case "inputsourceschange": make_input_hit_tests(); break;
        case "end": room_goto(rm_xr_menu); break;
    }
}));
show_debug_message("GMXR-DEMO: AR room, blend " + webxr_session_get_blend_mode() + ", anchors " + string(use_anchors));
