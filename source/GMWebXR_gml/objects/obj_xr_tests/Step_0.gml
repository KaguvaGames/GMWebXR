frames++;
timer++;
var _clicked = mouse_check_button_released(mb_left);

switch (stage) {

case "sync":
    // ---- off-session: results, defaults, and callbacks that must still come once ----
    check("version", webxr_get_version() == "1.0.0", webxr_get_version());
    check("available", webxr_is_available());
    check("secure context", webxr_is_secure_context());
    check("no session yet", !webxr_session_is_active() && webxr_session_get_mode() == "");
    check("not in an XR frame", !webxr_frame_is_active());
    check("no views", webxr_view_get_count() == 0);
    check("no inputs", webxr_input_get_count() == 0 && webxr_input_find("right") == -1);
    check("viewer untracked", !webxr_viewer_is_tracked() && array_length(webxr_viewer_get_position()) == 0);
    check("end without session", webxr_session_end() == WEBXR_ERROR_NO_SESSION);
    check("origin without session", webxr_reference_space_set_origin(1, 0, 0, 0) == WEBXR_ERROR_NO_SESSION);
    check("foveation without session", webxr_set_foveation(0.5) == WEBXR_ERROR_NO_SESSION);
    check("haptics on no input", webxr_input_haptic_pulse(3, 1, 10) == WEBXR_ERROR_INVALID_HANDLE);
    check("destroy unknown hit test", webxr_hit_test_destroy(12345) == WEBXR_ERROR_INVALID_HANDLE);
    check("destroy unknown anchor", webxr_anchor_destroy(12345) == WEBXR_ERROR_INVALID_HANDLE);
    check("framebuffer 0 without session", webxr_framebuffer_get_width() == 0);
    check("input getters default", webxr_input_get_handedness(0) == "" && webxr_input_get_id(0) == -1 && !webxr_input_button_check(0, 0) && webxr_input_get_axis(0, 0) == 0);
    check("matrix getter default", array_equals(webxr_viewer_get_matrix(), matrix_build_identity()));
    check("hit test without session", webxr_hit_test_create_viewer(counted("hit_nosession")) == WEBXR_ERROR_NO_SESSION);
    check("anchor without session", webxr_anchor_create([0, 0, 0], [0, 0, 0, 1], counted("anchor_nosession")) == WEBXR_ERROR_NO_SESSION);
    check("frame rate without session", webxr_session_set_frame_rate(90, counted("fr_nosession")) == WEBXR_ERROR_NO_SESSION);
    check("supported: bad mode", webxr_is_session_supported("immersive-foo", counted("sup_bad")) == WEBXR_ERROR_INVALID_ARGUMENT);
    check("request: bad mode", webxr_session_request("immersive-foo", {}, counted("req_bad")) == WEBXR_ERROR_INVALID_ARGUMENT);
    check("supported vr call", webxr_is_session_supported(WEBXR_MODE_VR, counted("sup_vr")) == WEBXR_OK);
    check("supported ar call", webxr_is_session_supported(WEBXR_MODE_AR, counted("sup_ar")) == WEBXR_OK);
    check("supported inline call", webxr_is_session_supported(WEBXR_MODE_INLINE, counted("sup_inline")) == WEBXR_OK);
    // helpers
    var _m = webxr_matrix_from_pose([1, 2, 3], [0, 0, 0, 1]);
    check("matrix_from_pose translation", array_equals(_m, [1,0,0,0, 0,1,0,0, 0,0,1,0, 1,2,3,1]), _m);
    var _yaw = webxr_matrix_from_pose([0, 0, 0], [0, dsin(45), 0, dcos(45)]);   // 90 degrees around +Y
    var _v = matrix_transform_vertex(_yaw, 1, 0, 0);
    check("matrix_from_pose rotation (+X turns to -Z)", near3(_v, [0, 0, -1], 0.0001), _v);
    goto_stage("sync_wait");
    break;

case "sync_wait":
    if (timer < 20) break;
    var _names = ["hit_nosession", "anchor_nosession", "fr_nosession", "sup_bad", "req_bad", "sup_vr", "sup_ar", "sup_inline"];
    for (var _i = 0; _i < array_length(_names); _i++) check("callback once: " + _names[_i], called(_names[_i]) == 1, called(_names[_i]));
    check("hit test without session: failure payload", data("hit_nosession").success == 0 && data("hit_nosession").hit_test == -1);
    check("bad mode payload", data("sup_bad").success == 0 && data("req_bad").success == 0);
    check("vr supported", data("sup_vr").success == 1 && data("sup_vr").supported == 1);
    check("ar supported", data("sup_ar").success == 1 && data("sup_ar").supported == 1);
    check("inline supported", data("sup_inline").supported == 1);
    t.win_w = window_get_width(); t.win_h = window_get_height();
    t.speed = game_get_speed(gamespeed_fps);
    t.appsurf = application_surface_is_enabled();
    show_debug_message("GMXR: READY_VR");
    goto_stage("click_vr");
    break;

case "click_vr":
    if (!_clicked) break;
    check("vr request", webxr_session_request(WEBXR_MODE_VR, { optional_features: ["hand-tracking", "bounded-floor"] }, counted("vr_start")) == WEBXR_OK);
    check("requesting", webxr_session_is_requesting());
    check("second request is busy", webxr_session_request(WEBXR_MODE_VR, {}, counted("vr_busy")) == WEBXR_ERROR_BUSY);
    goto_stage("vr_starting");
    break;

case "vr_starting":
    if (called("vr_start") == 0) { if (timer > 1200) { check("vr started in time", false); goto_stage("done"); } break; }
    var _d = data("vr_start");
    check("vr start success", _d.success == 1, _d.error);
    check("busy callback once, failed", called("vr_busy") == 1 && data("vr_busy").success == 0);
    check("vr mode", _d.mode == WEBXR_MODE_VR && webxr_session_get_mode() == WEBXR_MODE_VR);
    check("vr active", webxr_session_is_active() && !webxr_session_is_requesting());
    check("vr reference space", _d.reference_space == WEBXR_SPACE_LOCAL_FLOOR && webxr_reference_space_get_type() == WEBXR_SPACE_LOCAL_FLOOR, _d.reference_space);
    check("vr framebuffer size", _d.framebuffer_width > 0 && _d.framebuffer_height > 0 && webxr_framebuffer_get_width() == _d.framebuffer_width);
    check("vr features", array_contains(webxr_session_get_features(), "local-floor") && webxr_session_has_feature("local-floor"), webxr_session_get_features());
    check("vr blend opaque", webxr_session_get_blend_mode() == "opaque", webxr_session_get_blend_mode());
    check("managed: window = framebuffer", window_get_width() == _d.framebuffer_width && window_get_height() == _d.framebuffer_height, [window_get_width(), window_get_height()]);
    check("managed: no application surface", !application_surface_is_enabled());
    check("managed: game speed uncapped", game_get_speed(gamespeed_fps) == 1000);
    check("vr visible", webxr_session_get_visibility() == "visible", webxr_session_get_visibility());
    t.fb = [_d.framebuffer_width, _d.framebuffer_height];
    goto_stage("vr_pose");
    break;

case "vr_pose":
    if (timer < 30) break;
    check("in an XR frame", webxr_frame_is_active());
    check("frame time", webxr_frame_get_time() > 0);
    var _n = webxr_view_get_count();
    check("two views", _n == 2, _n);
    check("eyes", webxr_view_get_eye(0) == "left" && webxr_view_get_eye(1) == "right");
    var _w = t.fb[0], _h = t.fb[1];
    check("viewports side by side", array_equals(webxr_view_get_viewport(0), [0, 0, _w / 2, _h]) && array_equals(webxr_view_get_viewport(1), [_w / 2, 0, _w / 2, _h]),
        [webxr_view_get_viewport(0), webxr_view_get_viewport(1)]);
    check("views applied", view_enabled && view_get_visible(0) && view_get_visible(1) && view_get_wport(1) == _w / 2);
    check("cameras", view_get_camera(0) == webxr_view_get_camera(0) && view_get_camera(1) == webxr_view_get_camera(1));
    check("one draw per eye", draws_last == 2, draws_last);
    var _p = webxr_view_get_projection_matrix(0);
    check("projection flipped for GameMaker", array_length(_p) == 16 && _p[5] < 0 && _p[11] == -1, _p);
    // the view matrix is the inverse of the eye's pose
    var _id = matrix_multiply(webxr_view_get_matrix(0), webxr_view_get_view_matrix(0));
    var _ok = true;
    for (var _k = 0; _k < 16; _k++) if (!near(_id[_k], (_k mod 5 == 0) ? 1 : 0, 0.0001)) _ok = false;
    check("view matrix = inverse pose", _ok, _id);
    var _l = webxr_view_get_position(0), _r = webxr_view_get_position(1);
    check("eye separation", array_length(_l) == 3 && point_distance_3d(_l[0], _l[1], _l[2], _r[0], _r[1], _r[2]) > 0.04 && point_distance_3d(_l[0], _l[1], _l[2], _r[0], _r[1], _r[2]) < 0.08, [_l, _r]);
    var _vp = webxr_viewer_get_position();
    check("viewer tracked", webxr_viewer_is_tracked() && array_length(_vp) == 3);
    check("viewer height (local-floor)", array_length(_vp) == 3 && _vp[1] > 1.2 && _vp[1] < 2.0, _vp);
    check("viewer orientation unit", array_length(webxr_viewer_get_orientation()) == 4);
    show_debug_message("GMXR: INFO viewer " + string(_vp) + " forward " + string(webxr_viewer_get_forward()));
    // input sources: two controllers
    check("two inputs", webxr_input_get_count() == 2, webxr_input_get_count());
    var _li = webxr_input_find("left"), _ri = webxr_input_find("right");
    check("left and right", _li >= 0 && _ri >= 0 && _li != _ri);
    if (_ri >= 0) {
        t.right = _ri;
        check("right: tracked-pointer", webxr_input_get_target_ray_mode(_ri) == "tracked-pointer");
        check("right: grip, gamepad, tracked", webxr_input_has_grip(_ri) && webxr_input_has_gamepad(_ri) && webxr_input_is_tracked(_ri) && !webxr_input_is_hand(_ri));
        check("right: profiles", array_length(webxr_input_get_profiles(_ri)) > 0, webxr_input_get_profiles(_ri));
        check("right: buttons and axes", webxr_input_get_button_count(_ri) >= 2 && webxr_input_get_axis_count(_ri) >= 4, [webxr_input_get_button_count(_ri), webxr_input_get_axis_count(_ri)]);
        check("right: ray direction is unit", array_length(webxr_input_get_ray_direction(_ri)) == 3);
        check("right: grip pose", array_length(webxr_input_get_grip_position(_ri)) == 3 && array_length(webxr_input_get_grip_orientation(_ri)) == 4);
        check("right: id", webxr_input_get_id(_ri) > 0);
        show_debug_message("GMXR: INFO right profiles " + string(webxr_input_get_profiles(_ri)) + " ray " + string(webxr_input_get_ray_position(_ri)) + " dir " + string(webxr_input_get_ray_direction(_ri)));
    }
    check("frame rate", webxr_session_get_frame_rate() > 0, webxr_session_get_frame_rate());
    t.rates = webxr_session_get_supported_frame_rates();
    show_debug_message("GMXR: INFO frame rate " + string(webxr_session_get_frame_rate()) + " supported " + string(t.rates));
    show_debug_message("GMXR: PRESS_TRIGGER");
    t.saw_pressed = false; t.saw_held = false; t.saw_released = false;
    goto_stage("vr_trigger");
    break;

case "vr_trigger":
    var _ri = webxr_input_find("right");
    if (_ri >= 0) {
        if (webxr_input_button_check_pressed(_ri, WEBXR_BUTTON_TRIGGER)) t.saw_pressed = true;
        if (webxr_input_button_check(_ri, WEBXR_BUTTON_TRIGGER) && webxr_input_button_get_value(_ri, WEBXR_BUTTON_TRIGGER) > 0.9) t.saw_held = true;
        if (webxr_input_button_check_released(_ri, WEBXR_BUTTON_TRIGGER)) t.saw_released = true;
    }
    if (!(t.saw_released && events("selectend") > 0) && timer < 900) break;
    check("trigger pressed edge", t.saw_pressed);
    check("trigger held, value 1", t.saw_held);
    check("trigger released edge", t.saw_released);
    check("selectstart / select / selectend once", events("selectstart") == 1 && events("select") == 1 && events("selectend") == 1,
        [events("selectstart"), events("select"), events("selectend")]);
    if (events("select") > 0) check("select from the right hand", ev_last[$ "select"].handedness == "right" && ev_last[$ "select"].input == _ri, ev_last[$ "select"]);
    var _hp = webxr_input_haptic_pulse(_ri, 0.5, 50);
    check("haptic pulse result", _hp == WEBXR_OK || _hp == WEBXR_ERROR_NOT_SUPPORTED, _hp);
    show_debug_message("GMXR: INFO haptics " + (_hp == WEBXR_OK ? "ok" : webxr_last_error()));
    show_debug_message("GMXR: SET_AXES");
    goto_stage("vr_axes");
    break;

case "vr_axes":
    var _ri = webxr_input_find("right");
    var _ax = webxr_input_get_axis(_ri, WEBXR_AXIS_THUMBSTICK_X), _ay = webxr_input_get_axis(_ri, WEBXR_AXIS_THUMBSTICK_Y);
    if (!near(_ax, 0.5, 0.01) && timer < 600) break;
    check("thumbstick x", near(_ax, 0.5, 0.01), _ax);
    check("thumbstick y", near(_ay, -0.75, 0.01), _ay);
    show_debug_message("GMXR: AXES_DONE");
    // reference space origin: the same head, seen from a moved and turned origin
    t.p0 = webxr_viewer_get_position();
    check("set origin", webxr_reference_space_set_origin(2, 0, 1, 90) == WEBXR_OK);
    check("get origin", array_equals(webxr_reference_space_get_origin(), [2, 0, 1, 90]));
    goto_stage("vr_origin");
    break;

case "vr_origin":
    if (timer < 3) break;
    var _p0 = t.p0, _p1 = webxr_viewer_get_position();
    // turned 90 degrees counterclockwise (seen from above): (x, z) -> (z, -x), then moved by (2, 0, 1)
    check("origin moves the world", near3(_p1, [_p0[2] + 2, _p0[1], -_p0[0] + 1], 0.01), [_p0, _p1]);
    webxr_reference_space_set_origin(0, 0, 0, 0);
    check("frame rate call", webxr_session_set_frame_rate(array_length(t.rates) > 0 ? t.rates[array_length(t.rates) - 1] : 90, counted("vr_rate")) == WEBXR_OK);
    var _fv = webxr_set_foveation(0.5);
    check("foveation result", _fv == WEBXR_OK || _fv == WEBXR_ERROR_NOT_SUPPORTED, _fv);
    goto_stage("vr_rate");
    break;

case "vr_rate":
    if (called("vr_rate") == 0 && timer < 300) break;
    check("frame rate callback once", called("vr_rate") == 1);
    show_debug_message("GMXR: INFO frame rate after change " + string(webxr_session_get_frame_rate()) + " " + json_stringify(data("vr_rate")));
    if (called("vr_rate") == 1 && data("vr_rate").success) check("frame rate changed", webxr_session_get_frame_rate() == data("vr_rate").frame_rate);
    t.isc = events("inputsourceschange");
    show_debug_message("GMXR: HANDS");
    goto_stage("vr_hands");
    break;

case "vr_hands":
    var _hand = -1;
    for (var _i = 0; _i < webxr_input_get_count(); _i++) if (webxr_input_is_hand(_i) && webxr_hand_get_joint_count(_i) > 0) _hand = _i;
    if (_hand < 0 && timer < 600) break;
    check("inputsourceschange for hands", events("inputsourceschange") > t.isc, events("inputsourceschange"));
    check("hand joints", _hand >= 0 && webxr_hand_get_joint_count(_hand) == 25);
    if (_hand >= 0) {
        var _j = webxr_hand_get_joints(_hand);
        check("hand joint array", array_length(_j) == 100, array_length(_j));
        var _wp = webxr_hand_get_joint_position(_hand, WEBXR_JOINT_WRIST), _tip = webxr_hand_get_joint_position(_hand, WEBXR_JOINT_INDEX_TIP);
        check("wrist and index tip apart", array_length(_wp) == 3 && array_length(_tip) == 3 && point_distance_3d(_wp[0], _wp[1], _wp[2], _tip[0], _tip[1], _tip[2]) > 0.05, [_wp, _tip]);
        check("joint radius", webxr_hand_get_joint_radius(_hand, WEBXR_JOINT_INDEX_TIP) > 0);
        check("joint matrix", array_length(webxr_hand_get_joint_matrix(_hand, WEBXR_JOINT_WRIST)) == 16);
        check("hand has no grip gamepad buttons pressed", !webxr_input_button_check(_hand, WEBXR_BUTTON_TRIGGER));
    }
    show_debug_message("GMXR: CONTROLLERS");
    goto_stage("vr_end");
    break;

case "vr_end":
    if (timer < 60) break;   // controllers come back
    check("end", webxr_session_end() == WEBXR_OK);
    goto_stage("vr_ending");
    break;

case "vr_ending":
    if (events("end") == 0 && timer < 300) break;
    check("end event once, by the app", events("end") == 1 && ev_last[$ "end"].by_app == 1);
    check("inactive after end", !webxr_session_is_active() && webxr_view_get_count() == 0 && webxr_input_get_count() == 0);
    check("not in an XR frame after end", !webxr_frame_is_active());
    check("restored: window", window_get_width() == t.win_w && window_get_height() == t.win_h, [window_get_width(), window_get_height(), t.win_w, t.win_h]);
    check("restored: application surface", application_surface_is_enabled() == t.appsurf);
    check("restored: game speed", game_get_speed(gamespeed_fps) == t.speed, game_get_speed(gamespeed_fps));
    check("restored: views off", !view_enabled && !view_get_visible(0));
    check("vr start callback still once", called("vr_start") == 1);
    t.frames_at_end = frames;
    goto_stage("vr_after");
    break;

case "vr_after":
    if (timer < 30) break;
    check("game keeps running after the session", frames - t.frames_at_end >= 30);
    show_debug_message("GMXR: READY_AR");
    goto_stage("click_ar");
    break;

case "click_ar":
    if (!_clicked) break;
    check("ar request", webxr_session_request(WEBXR_MODE_AR, { required_features: ["hit-test"], optional_features: ["anchors"] }, counted("ar_start")) == WEBXR_OK);
    goto_stage("ar_starting");
    break;

case "ar_starting":
    if (called("ar_start") == 0) { if (timer > 1200) { check("ar started in time", false); goto_stage("done"); } break; }
    var _d = data("ar_start");
    check("ar start success", _d.success == 1, _d.error);
    check("ar mode", webxr_session_get_mode() == WEBXR_MODE_AR);
    check("ar blend mode", _d.blend_mode == "alpha-blend" || _d.blend_mode == "additive", _d.blend_mode);
    check("ar hit-test feature", webxr_session_has_feature("hit-test"), webxr_session_get_features());
    t.anchors = webxr_session_has_feature("anchors");
    show_debug_message("GMXR: INFO ar features " + string(webxr_session_get_features()) + " interaction " + webxr_session_get_interaction_mode());
    t.hv = webxr_hit_test_create_viewer(counted("hit_viewer"));
    check("viewer hit test handle", t.hv > 0, t.hv);
    var _ri = webxr_input_find("right");
    t.hi = webxr_hit_test_create_input(_ri, counted("hit_input"));
    check("input hit test handle", t.hi > 0, t.hi);
    check("input hit test on a bad input", webxr_hit_test_create_input(99, counted("hit_bad")) == WEBXR_ERROR_INVALID_HANDLE);
    t.ht = webxr_hit_test_create_transient("generic-touchscreen", counted("hit_transient"));
    check("hit tests exist", webxr_hit_test_exists(t.hv) && webxr_hit_test_exists(t.hi));
    goto_stage("ar_hits");
    break;

case "ar_hits":
    var _n = webxr_hit_test_get_result_count(t.hv);
    if (_n == 0 && timer < 600) break;
    check("viewer hit test ready, callback once", called("hit_viewer") == 1 && data("hit_viewer").success == 1 && data("hit_viewer").hit_test == t.hv && webxr_hit_test_is_ready(t.hv));
    check("input hit test callback once", called("hit_input") == 1 && data("hit_input").success == 1);
    check("bad input hit test callback once, failed", called("hit_bad") == 1 && data("hit_bad").success == 0);
    check("transient hit test callback once", called("hit_transient") == 1);
    check("viewer hit results", _n > 0, _n);
    if (_n > 0) {
        var _hp = webxr_hit_test_get_result_position(t.hv, 0), _vp = webxr_viewer_get_position();
        t.hit = _hp;
        // the plan pitches the head 45 degrees down: the floor is hit as far ahead as the head is high
        check("hit on the floor", near(_hp[1], 0, 0.02), _hp);
        check("hit 45 degrees ahead", near(point_distance(_vp[0], _vp[2], _hp[0], _hp[2]), _vp[1], 0.05), [_vp, _hp]);
        check("hit orientation", array_length(webxr_hit_test_get_result_orientation(t.hv, 0)) == 4);
        check("hit matrix", array_length(webxr_hit_test_get_result_matrix(t.hv, 0)) == 16);
        show_debug_message("GMXR: INFO hit " + string(_hp) + " viewer " + string(_vp));
        if (t.anchors) {
            t.a1 = webxr_anchor_create_from_hit_test(t.hv, 0, counted("anchor_hit"));
            t.a2 = webxr_anchor_create([0.5, 0, -1], [0, 0, 0, 1], counted("anchor_pose"));
            check("anchor handles", t.a1 > 0 && t.a2 > 0 && t.a1 != t.a2, [t.a1, t.a2]);
            check("anchor from a missing result", webxr_anchor_create_from_hit_test(t.hv, 50, counted("anchor_bad")) == WEBXR_ERROR_INVALID_HANDLE);
        } else { skip++; show_debug_message("GMXR: SKIP anchors (not granted)"); }
    }
    show_debug_message("GMXR: AR_PIXELS");
    goto_stage("ar_anchors");
    break;

case "ar_anchors":
    if (t.anchors && (called("anchor_hit") == 0 || called("anchor_pose") == 0 || !webxr_anchor_is_tracked(t.a1)) && timer < 600) break;
    if (timer < 30) break;
    if (t.anchors) {
        check("anchor callbacks once", called("anchor_hit") == 1 && called("anchor_pose") == 1 && called("anchor_bad") == 1);
        check("anchors created", data("anchor_hit").success == 1 && data("anchor_pose").success == 1, [data("anchor_hit"), data("anchor_pose")]);
        check("anchors tracked", webxr_anchor_is_tracked(t.a1) && webxr_anchor_is_tracked(t.a2));
        check("anchor at the hit", near3(webxr_anchor_get_position(t.a1), t.hit, 0.01), [webxr_anchor_get_position(t.a1), t.hit]);
        check("anchor at the pose", near3(webxr_anchor_get_position(t.a2), [0.5, 0, -1], 0.01), webxr_anchor_get_position(t.a2));
        check("anchor matrix", array_length(webxr_anchor_get_matrix(t.a1)) == 16 && array_length(webxr_anchor_get_orientation(t.a1)) == 4);
        check("anchor destroy", webxr_anchor_destroy(t.a2) == WEBXR_OK && !webxr_anchor_exists(t.a2) && webxr_anchor_destroy(t.a2) == WEBXR_ERROR_INVALID_HANDLE);
    }
    check("ar drops the runner colour clears", __webxr_frame_get_stats()[6] > 0, __webxr_frame_get_stats());
    check("hit test destroy", webxr_hit_test_destroy(t.hi) == WEBXR_OK && !webxr_hit_test_exists(t.hi) && webxr_hit_test_get_result_count(t.hi) == 0);
    goto_stage("ar_end");
    break;

case "ar_end":
    if (!keyboard_check_pressed(vk_space) && timer < 3000) break;   // the plan checks pixels, then presses space
    check("ar end", webxr_session_end() == WEBXR_OK);
    goto_stage("ar_ending");
    break;

case "ar_ending":
    if (events("end") < 2 && timer < 300) break;
    check("ar end event", events("end") == 2);
    check("hit tests end with the session", !webxr_hit_test_exists(t.hv));
    if (t.anchors) check("anchors end with the session", !webxr_anchor_exists(t.a1));
    check("ar start callback once", called("ar_start") == 1);
    check("no callback errors", __webxr_frame_get_stats()[5] == 0, __webxr_frame_get_stats());
    goto_stage("done");
    break;

case "done":
    if (timer != 1) break;
    show_debug_message("GMXR: RESULT pass=" + string(pass) + " fail=" + string(fail) + " skip=" + string(skip));
    break;
}
