// GMWebXR 1.0.0 - WebXR (immersive VR and AR) for GameMaker HTML5 games. Public API: webxr_*.
// HTML5 only: on every other target the functions return WEBXR_ERROR_NOT_SUPPORTED / empty values, and callbacks are
// still called once (next frame) with success 0. Docs: docs/GMWebXR.md.
//
// World space is WebXR's: meters, +X right, +Y up, -Z forward (right-handed). Matrices are GameMaker arrays of 16
// (use them with matrix_set, camera_set_view_mat, matrix_multiply...). Positions are [x, y, z], orientations are
// quaternions [x, y, z, w].
//
// Callbacks are delivered at the start of the next frame, before Begin Step, with one struct argument.

#macro WEBXR_VERSION "1.0.0"

// result codes
#macro WEBXR_OK 0
#macro WEBXR_ERROR_NOT_SUPPORTED -1
#macro WEBXR_ERROR_NO_SESSION -2
#macro WEBXR_ERROR_BUSY -3
#macro WEBXR_ERROR_INVALID_ARGUMENT -4
#macro WEBXR_ERROR_INVALID_HANDLE -5
#macro WEBXR_ERROR_NOT_IN_FRAME -6
#macro WEBXR_ERROR_FAILED -7

// session modes
#macro WEBXR_MODE_VR "immersive-vr"
#macro WEBXR_MODE_AR "immersive-ar"
#macro WEBXR_MODE_INLINE "inline"

// reference spaces
#macro WEBXR_SPACE_VIEWER "viewer"
#macro WEBXR_SPACE_LOCAL "local"
#macro WEBXR_SPACE_LOCAL_FLOOR "local-floor"
#macro WEBXR_SPACE_BOUNDED_FLOOR "bounded-floor"
#macro WEBXR_SPACE_UNBOUNDED "unbounded"

// buttons and axes of the "xr-standard" gamepad mapping (Quest Touch, Index, Vive, WMR...)
#macro WEBXR_BUTTON_TRIGGER 0
#macro WEBXR_BUTTON_SQUEEZE 1
#macro WEBXR_BUTTON_TOUCHPAD 2
#macro WEBXR_BUTTON_THUMBSTICK 3
#macro WEBXR_BUTTON_A 4
#macro WEBXR_BUTTON_B 5
#macro WEBXR_BUTTON_X 4
#macro WEBXR_BUTTON_Y 5
#macro WEBXR_AXIS_TOUCHPAD_X 0
#macro WEBXR_AXIS_TOUCHPAD_Y 1
#macro WEBXR_AXIS_THUMBSTICK_X 2
#macro WEBXR_AXIS_THUMBSTICK_Y 3

// hand joints (WebXR Hand Input order, 25 per hand)
#macro WEBXR_JOINT_WRIST 0
#macro WEBXR_JOINT_THUMB_METACARPAL 1
#macro WEBXR_JOINT_THUMB_PHALANX_PROXIMAL 2
#macro WEBXR_JOINT_THUMB_PHALANX_DISTAL 3
#macro WEBXR_JOINT_THUMB_TIP 4
#macro WEBXR_JOINT_INDEX_METACARPAL 5
#macro WEBXR_JOINT_INDEX_PHALANX_PROXIMAL 6
#macro WEBXR_JOINT_INDEX_PHALANX_INTERMEDIATE 7
#macro WEBXR_JOINT_INDEX_PHALANX_DISTAL 8
#macro WEBXR_JOINT_INDEX_TIP 9
#macro WEBXR_JOINT_MIDDLE_METACARPAL 10
#macro WEBXR_JOINT_MIDDLE_PHALANX_PROXIMAL 11
#macro WEBXR_JOINT_MIDDLE_PHALANX_INTERMEDIATE 12
#macro WEBXR_JOINT_MIDDLE_PHALANX_DISTAL 13
#macro WEBXR_JOINT_MIDDLE_TIP 14
#macro WEBXR_JOINT_RING_METACARPAL 15
#macro WEBXR_JOINT_RING_PHALANX_PROXIMAL 16
#macro WEBXR_JOINT_RING_PHALANX_INTERMEDIATE 17
#macro WEBXR_JOINT_RING_PHALANX_DISTAL 18
#macro WEBXR_JOINT_RING_TIP 19
#macro WEBXR_JOINT_PINKY_METACARPAL 20
#macro WEBXR_JOINT_PINKY_PHALANX_PROXIMAL 21
#macro WEBXR_JOINT_PINKY_PHALANX_INTERMEDIATE 22
#macro WEBXR_JOINT_PINKY_PHALANX_DISTAL 23
#macro WEBXR_JOINT_PINKY_TIP 24

// ---------------------------------------------------------------------------------------------------------------------
// internal
// ---------------------------------------------------------------------------------------------------------------------

function __webxr_on_web() {
    return os_browser != browser_not_a_browser;
}

function __webxr_state() {
    static _s = {
        user_event_cb: undefined,
        hooked: false,
        managed: false,          // rendering is managed for the running session
        saved: undefined,        // what managed rendering changed, to restore at the end
        cameras: [],
        view_count: 0,
        fb_w: 0, fb_h: 0,
        last_error: "",
    };
    return _s;
}

// A GML method the JS side calls with one JSON string; it calls the user's callback with the parsed struct.
function __webxr_wrap(_cb) {
    if (_cb == undefined) return undefined;
    return method({ user_cb: _cb }, function(_json) {
        var _data = json_parse(_json);
        user_cb(_data);
    });
}

// Off the web (or before anything can run), callbacks still run once, next frame.
function __webxr_call_later(_cb, _data) {
    if (_cb == undefined) return;
    call_later(1, time_source_units_frames, method({ user_cb: _cb, data: _data }, function() { user_cb(data); }));
}

function __webxr_unsupported(_cb, _data) {
    var _s = __webxr_state();
    _s.last_error = "WebXR needs the HTML5 target";
    if (_data == undefined) _data = {};
    _data.success = 0;
    _data.error = _s.last_error;
    __webxr_call_later(_cb, _data);
    return WEBXR_ERROR_NOT_SUPPORTED;
}

// Hooks the JS side once: internal event handler (session end restores rendering) and the per-frame hook.
function __webxr_hook() {
    var _s = __webxr_state();
    if (_s.hooked) return;
    _s.hooked = true;
    __webxr_set_event_callback(method(_s, function(_json) {
        var _e = json_parse(_json);
        if (_e.type == "end") __webxr_rendering_end();
        if (user_event_cb != undefined) user_event_cb(_e);
    }));
    __webxr_set_frame_hook(method(_s, function() {
        if (managed) webxr_views_apply();
    }));
}

function __webxr_rendering_begin(_opts, _info) {
    var _s = __webxr_state();
    _s.fb_w = _info.framebuffer_width;
    _s.fb_h = _info.framebuffer_height;
    if (!_opts.manage_rendering) return;
    _s.managed = true;
    _s.saved = {
        win_w: window_get_width(), win_h: window_get_height(),
        app_surf: application_surface_is_enabled(),
        app_w: surface_get_width(application_surface), app_h: surface_get_height(application_surface),
        game_fps: game_get_speed(gamespeed_fps),
        views_on: view_enabled,
    };
    // The XR framebuffer is "the screen" while the session runs: GameMaker must believe the window has its size.
    if (window_get_width() != _s.fb_w || window_get_height() != _s.fb_h) window_set_size(_s.fb_w, _s.fb_h);
    if (_opts.use_application_surface) {
        application_surface_enable(true);
        surface_resize(application_surface, _s.fb_w, _s.fb_h);
    } else {
        // draw straight into the XR framebuffer: no extra full-screen copy, and the headset's antialiasing applies
        application_surface_enable(false);
    }
    // The headset sets the frame rate: GameMaker must never wait between two XR frames.
    if (_opts.uncap_game_speed) game_set_speed(1000, gamespeed_fps);
}

function __webxr_rendering_end() {
    var _s = __webxr_state();
    if (!_s.managed) return;
    _s.managed = false;
    var _sv = _s.saved;
    for (var _i = 0; _i < _s.view_count; _i++) view_set_visible(_i, false);
    _s.view_count = 0;
    view_enabled = _sv.views_on;
    window_set_size(_sv.win_w, _sv.win_h);
    application_surface_enable(_sv.app_surf);
    if (_sv.app_surf && surface_exists(application_surface)) surface_resize(application_surface, _sv.app_w, _sv.app_h);
    game_set_speed(_sv.game_fps, gamespeed_fps);
}

function __webxr_matrix_or_identity(_m) {
    return array_length(_m) == 16 ? _m : matrix_build_identity();
}

// ---------------------------------------------------------------------------------------------------------------------
// general
// ---------------------------------------------------------------------------------------------------------------------

/// @function webxr_get_version()
/// @returns {String} the extension's version
function webxr_get_version() {
    return WEBXR_VERSION;
}

/// @function webxr_last_error()
/// @returns {String} the text of the last error
function webxr_last_error() {
    if (!__webxr_on_web()) return __webxr_state().last_error;
    var _js = __webxr_last_error();
    return _js != "" ? _js : __webxr_state().last_error;
}

/// @function webxr_is_available()
/// @returns {Bool} true when the browser has WebXR (navigator.xr) on a secure page (https or localhost)
function webxr_is_available() {
    if (!__webxr_on_web()) return false;
    __webxr_hook();
    return __webxr_available() == 1;
}

/// @function webxr_is_secure_context()
/// @returns {Bool} false when the page is served over plain http from another machine (WebXR is then hidden)
function webxr_is_secure_context() {
    if (!__webxr_on_web()) return false;
    return __webxr_secure_context() == 1;
}

/// @function webxr_is_session_supported(mode, callback)
/// @param {String} mode WEBXR_MODE_VR, WEBXR_MODE_AR or WEBXR_MODE_INLINE
/// @param {Function} callback called once with {success, mode, supported, error}
/// @returns {Real} WEBXR_OK or an error code
function webxr_is_session_supported(_mode, _cb) {
    if (!__webxr_on_web()) return __webxr_unsupported(_cb, { mode: _mode, supported: 0 });
    __webxr_hook();
    return __webxr_is_session_supported(_mode, __webxr_wrap(_cb));
}

/// @function webxr_set_event_callback(callback)
/// @param {Function} callback called with one struct per event, or undefined to stop. Events (field "type"):
///   "select", "selectstart", "selectend", "squeeze", "squeezestart", "squeezeend" {input, input_id, handedness, target_ray_mode};
///   "inputsourceschange" {added, removed, count}; "visibilitychange" {visibility}; "end" {by_app};
///   "reset" (the reference space was re-centred); "frameratechange" {frame_rate}
function webxr_set_event_callback(_cb) {
    __webxr_state().user_event_cb = _cb;
    if (__webxr_on_web()) __webxr_hook();
    return WEBXR_OK;
}

// ---------------------------------------------------------------------------------------------------------------------
// session
// ---------------------------------------------------------------------------------------------------------------------

/// @function webxr_session_request(mode, [options], [callback])
/// @description Starts an immersive (or inline) session. Browsers only allow this right after a user gesture: call it
///   in the step after a click, tap or key press (within a few seconds).
/// @param {String} mode WEBXR_MODE_VR, WEBXR_MODE_AR or WEBXR_MODE_INLINE
/// @param {Struct} [options] {
///     reference_space: "local-floor" (tried first), reference_space_fallback: ["local-floor", "local", "viewer"],
///     required_features: [], optional_features: [] (e.g. "hand-tracking", "hit-test", "anchors", "bounded-floor"),
///     manage_rendering: true (window = XR framebuffer size, one view per eye, restored at the end),
///     use_application_surface: false (draw straight into the XR framebuffer; true keeps the application surface),
///     uncap_game_speed: true (the headset paces the game), framebuffer_scale: 0 (browser default),
///     antialias: true, depth_buffer: true, stencil_buffer: false, depth_near: 0.05, depth_far: 1000,
///     frame_rate: 0 (browser default), clear_colour: undefined ([r, g, b, a] 0-1; AR defaults to [0, 0, 0, 0]) }
/// @param {Function} [callback] called once with {success, error, mode, reference_space, framebuffer_width,
///   framebuffer_height, blend_mode, interaction_mode, frame_rate, features}
/// @returns {Real} WEBXR_OK or an error code (WEBXR_ERROR_BUSY while a session runs or is being requested)
function webxr_session_request(_mode, _options = {}, _cb = undefined) {
    if (!__webxr_on_web()) return __webxr_unsupported(_cb);
    __webxr_hook();
    var _o = {
        reference_space: WEBXR_SPACE_LOCAL_FLOOR,
        reference_space_fallback: [WEBXR_SPACE_LOCAL_FLOOR, WEBXR_SPACE_LOCAL, WEBXR_SPACE_VIEWER],
        required_features: [], optional_features: [],
        manage_rendering: true, use_application_surface: false, uncap_game_speed: true,
        framebuffer_scale: 0, antialias: true, depth_buffer: true, stencil_buffer: false,
        depth_near: 0.05, depth_far: 1000, frame_rate: 0,
    };
    if (is_struct(_options)) {
        var _names = struct_get_names(_options);
        for (var _i = 0; _i < array_length(_names); _i++) _o[$ _names[_i]] = _options[$ _names[_i]];
    }
    if (_mode == WEBXR_MODE_INLINE) _o.manage_rendering = false;
    var _wrapped = method({ user_cb: _cb, opts: _o }, function(_json) {
        var _info = json_parse(_json);
        if (_info.success) __webxr_rendering_begin(opts, _info);
        if (user_cb != undefined) user_cb(_info);
    });
    return __webxr_session_request(_mode, json_stringify(_o), _wrapped);
}

/// @function webxr_session_end()
/// @returns {Real} WEBXR_OK or WEBXR_ERROR_NO_SESSION. The "end" event follows.
function webxr_session_end() {
    if (!__webxr_on_web()) return WEBXR_ERROR_NO_SESSION;
    return __webxr_session_end();
}

/// @function webxr_session_is_active()
/// @returns {Bool}
function webxr_session_is_active() { return __webxr_on_web() && __webxr_session_is_active() == 1; }

/// @function webxr_session_is_requesting()
/// @returns {Bool} true between webxr_session_request and its callback
function webxr_session_is_requesting() { return __webxr_on_web() && __webxr_session_is_requesting() == 1; }

/// @function webxr_session_get_mode()
/// @returns {String} the running session's mode, or ""
function webxr_session_get_mode() { return __webxr_on_web() ? __webxr_session_get_mode() : ""; }

/// @function webxr_session_get_visibility()
/// @returns {String} "visible", "visible-blurred" (a system menu is over the game: pause input), "hidden", or ""
function webxr_session_get_visibility() { return __webxr_on_web() ? __webxr_session_get_visibility() : ""; }

/// @function webxr_session_get_blend_mode()
/// @returns {String} "opaque" (VR), "alpha-blend" (passthrough AR), "additive" (see-through AR), or ""
function webxr_session_get_blend_mode() { return __webxr_on_web() ? __webxr_session_get_blend_mode() : ""; }

/// @function webxr_session_get_interaction_mode()
/// @returns {String} "world-space" (headsets) or "screen-space" (AR on a phone: taps on the screen)
function webxr_session_get_interaction_mode() { return __webxr_on_web() ? __webxr_session_get_interaction_mode() : ""; }

/// @function webxr_session_get_frame_rate()
/// @returns {Real} the headset's refresh rate, or 0 when the browser doesn't say
function webxr_session_get_frame_rate() { return __webxr_on_web() ? __webxr_session_get_frame_rate() : 0; }

/// @function webxr_session_get_supported_frame_rates()
/// @returns {Array<Real>}
function webxr_session_get_supported_frame_rates() { return __webxr_on_web() ? __webxr_session_get_supported_frame_rates() : []; }

/// @function webxr_session_set_frame_rate(rate, [callback])
/// @param {Real} rate one of webxr_session_get_supported_frame_rates()
/// @param {Function} [callback] called once with {success, error, frame_rate}
function webxr_session_set_frame_rate(_rate, _cb = undefined) {
    if (!__webxr_on_web()) return __webxr_unsupported(_cb, { frame_rate: 0 });
    return __webxr_session_set_frame_rate(_rate, __webxr_wrap(_cb));
}

/// @function webxr_session_get_features()
/// @returns {Array<String>} the features the browser granted (e.g. "local-floor", "hand-tracking", "hit-test")
function webxr_session_get_features() { return __webxr_on_web() ? __webxr_session_get_features() : []; }

/// @function webxr_session_has_feature(name)
/// @returns {Bool}
function webxr_session_has_feature(_name) { return __webxr_on_web() && __webxr_session_has_feature(_name) == 1; }

/// @function webxr_framebuffer_get_width()
/// @returns {Real} width of the XR framebuffer (all eyes side by side), 0 without a session
function webxr_framebuffer_get_width() { return __webxr_on_web() ? __webxr_framebuffer_size()[0] : 0; }

/// @function webxr_framebuffer_get_height()
/// @returns {Real}
function webxr_framebuffer_get_height() { return __webxr_on_web() ? __webxr_framebuffer_size()[1] : 0; }

/// @function webxr_set_clear(enabled, [colour], [alpha])
/// @description Clears the XR framebuffer at the start of every XR frame, before GameMaker draws. AR sessions start
///   with this on, colour black, alpha 0 (the real world shows wherever the game draws nothing).
///   While it is on, GameMaker's own colour clears of the XR framebuffer (the room or view background, draw_clear)
///   are dropped and only their depth / stencil part runs, so this colour is the background. Surfaces are untouched.
///   Turn it off to let the room's background colour clear each eye instead (VR only: AR must stay transparent).
function webxr_set_clear(_enabled, _colour = c_black, _alpha = 1) {
    if (!__webxr_on_web()) return WEBXR_ERROR_NOT_SUPPORTED;
    return __webxr_set_clear(colour_get_red(_colour) / 255, colour_get_green(_colour) / 255, colour_get_blue(_colour) / 255, _alpha, _enabled ? 1 : 0);
}

/// @function webxr_set_foveation(level)
/// @param {Real} level 0 (off) to 1 (strongest): renders the edges of each eye at lower resolution (Quest)
/// @returns {Real} WEBXR_OK, WEBXR_ERROR_NO_SESSION or WEBXR_ERROR_NOT_SUPPORTED
function webxr_set_foveation(_level) { return __webxr_on_web() ? __webxr_set_foveation(_level) : WEBXR_ERROR_NOT_SUPPORTED; }

// ---------------------------------------------------------------------------------------------------------------------
// frame and views
// ---------------------------------------------------------------------------------------------------------------------

/// @function webxr_frame_is_active()
/// @returns {Bool} true while GameMaker runs inside an XR frame (all events of a frame while a session runs)
function webxr_frame_is_active() { return __webxr_on_web() && __webxr_frame_is_active() == 1; }

/// @function webxr_frame_get_time()
/// @returns {Real} the XR frame's time stamp in milliseconds
function webxr_frame_get_time() { return __webxr_on_web() ? __webxr_frame_get_time() : 0; }

/// @function webxr_view_get_count()
/// @returns {Real} number of views (eyes) this frame: 2 on headsets, 1 on phones, 0 without a pose
function webxr_view_get_count() { return __webxr_on_web() ? __webxr_view_count() : 0; }

/// @function webxr_view_get_eye(view)
/// @returns {String} "left", "right" or "none"
function webxr_view_get_eye(_v) { return __webxr_on_web() ? __webxr_view_get_eye(_v) : ""; }

/// @function webxr_view_get_viewport(view)
/// @returns {Array<Real>} [x, y, width, height] in the XR framebuffer, y from the top (GameMaker view ports)
function webxr_view_get_viewport(_v) {
    if (!__webxr_on_web()) return [0, 0, 0, 0];
    var _vp = __webxr_view_get(_v, 0);
    if (array_length(_vp) < 4) return [0, 0, 0, 0];
    var _h = __webxr_framebuffer_size()[1];
    return [_vp[0], _h - (_vp[1] + _vp[3]), _vp[2], _vp[3]];
}

/// @function webxr_view_get_view_matrix(view)
/// @returns {Array<Real>} the eye's view matrix (for camera_set_view_mat / matrix_view)
function webxr_view_get_view_matrix(_v) { return __webxr_on_web() ? __webxr_matrix_or_identity(__webxr_view_get(_v, 1)) : matrix_build_identity(); }

/// @function webxr_view_get_projection_matrix(view)
/// @returns {Array<Real>} the eye's projection matrix, ready for camera_set_proj_mat (Y already flipped for GameMaker)
function webxr_view_get_projection_matrix(_v) { return __webxr_on_web() ? __webxr_matrix_or_identity(__webxr_view_get(_v, 2)) : matrix_build_identity(); }

/// @function webxr_view_get_matrix(view)
/// @returns {Array<Real>} the eye's pose in the world (inverse of the view matrix)
function webxr_view_get_matrix(_v) { return __webxr_on_web() ? __webxr_matrix_or_identity(__webxr_view_get(_v, 3)) : matrix_build_identity(); }

/// @function webxr_view_get_position(view)
/// @returns {Array<Real>} [x, y, z]
function webxr_view_get_position(_v) { return __webxr_on_web() ? __webxr_view_get(_v, 4) : []; }

/// @function webxr_view_get_orientation(view)
/// @returns {Array<Real>} quaternion [x, y, z, w]
function webxr_view_get_orientation(_v) { return __webxr_on_web() ? __webxr_view_get(_v, 5) : []; }

/// @function webxr_view_get_camera(view)
/// @returns {Id.Camera} the camera webxr_views_apply uses for this view
function webxr_view_get_camera(_v) {
    var _s = __webxr_state();
    while (array_length(_s.cameras) <= _v) array_push(_s.cameras, camera_create());
    return _s.cameras[_v];
}

/// @function webxr_views_apply()
/// @description Sets GameMaker views 0..n-1 to this frame's eyes: view ports, cameras, view and projection matrices.
///   With manage_rendering (the default) it runs by itself at the start of every XR frame; then just draw the scene
///   in the Draw event (it runs once per eye). Without a pose this frame it hides the views.
function webxr_views_apply() {
    if (!__webxr_on_web()) return 0;
    var _s = __webxr_state();
    var _n = min(__webxr_view_count(), 8);
    var _h = __webxr_framebuffer_size()[1];
    view_enabled = true;
    for (var _i = 0; _i < _n; _i++) {
        var _vp = __webxr_view_get(_i, 0);
        var _cam = webxr_view_get_camera(_i);
        camera_set_view_mat(_cam, __webxr_view_get(_i, 1));
        camera_set_proj_mat(_cam, __webxr_view_get(_i, 2));
        view_set_camera(_i, _cam);
        view_set_xport(_i, _vp[0]);
        view_set_yport(_i, _h - (_vp[1] + _vp[3]));
        view_set_wport(_i, _vp[2]);
        view_set_hport(_i, _vp[3]);
        view_set_visible(_i, true);
    }
    for (var _j = _n; _j < max(_s.view_count, 1); _j++) view_set_visible(_j, false);
    _s.view_count = _n;
    return _n;
}

// ---------------------------------------------------------------------------------------------------------------------
// viewer (the head)
// ---------------------------------------------------------------------------------------------------------------------

/// @function webxr_viewer_is_tracked()
/// @returns {Bool} false when the headset has no pose this frame (tracking lost)
function webxr_viewer_is_tracked() { return __webxr_on_web() && __webxr_viewer_is_tracked() == 1; }

/// @function webxr_viewer_is_emulated()
/// @returns {Bool} true when the position is estimated (3DoF devices, or tracking is degraded)
function webxr_viewer_is_emulated() { return __webxr_on_web() && __webxr_viewer_is_emulated() == 1; }

/// @function webxr_viewer_get_matrix()
/// @returns {Array<Real>} the head's pose in the world
function webxr_viewer_get_matrix() { return __webxr_on_web() ? __webxr_matrix_or_identity(__webxr_viewer_get(0)) : matrix_build_identity(); }

/// @function webxr_viewer_get_position()
/// @returns {Array<Real>} [x, y, z]
function webxr_viewer_get_position() { return __webxr_on_web() ? __webxr_viewer_get(1) : []; }

/// @function webxr_viewer_get_orientation()
/// @returns {Array<Real>} quaternion [x, y, z, w]
function webxr_viewer_get_orientation() { return __webxr_on_web() ? __webxr_viewer_get(2) : []; }

/// @function webxr_viewer_get_forward()
/// @returns {Array<Real>} unit vector [x, y, z] the head looks along
function webxr_viewer_get_forward() { return __webxr_on_web() ? __webxr_viewer_get(3) : []; }

// ---------------------------------------------------------------------------------------------------------------------
// reference space
// ---------------------------------------------------------------------------------------------------------------------

/// @function webxr_reference_space_get_type()
/// @returns {String} the reference space the session got ("local-floor", "local", ...)
function webxr_reference_space_get_type() { return __webxr_on_web() ? __webxr_reference_space_get_type() : ""; }

/// @function webxr_reference_space_set_origin(x, y, z, yaw)
/// @description Places the player's tracking origin in the game world (teleport, snap turn): everything the
///   extension returns afterwards (views, input, hit tests, anchors) is in game-world coordinates.
/// @param {Real} yaw degrees, counterclockwise seen from above
function webxr_reference_space_set_origin(_x, _y, _z, _yaw) {
    return __webxr_on_web() ? __webxr_reference_space_set_origin(_x, _y, _z, _yaw) : WEBXR_ERROR_NOT_SUPPORTED;
}

/// @function webxr_reference_space_get_origin()
/// @returns {Array<Real>} [x, y, z, yaw]
function webxr_reference_space_get_origin() { return __webxr_on_web() ? __webxr_reference_space_get_origin() : [0, 0, 0, 0]; }

/// @function webxr_reference_space_get_bounds()
/// @returns {Array<Real>} the play area outline as [x0, z0, x1, z1, ...] ("bounded-floor" only, else empty)
function webxr_reference_space_get_bounds() { return __webxr_on_web() ? __webxr_reference_space_get_bounds() : []; }

// ---------------------------------------------------------------------------------------------------------------------
// input sources (controllers, hands, gaze, screen taps)
// ---------------------------------------------------------------------------------------------------------------------

/// @function webxr_input_get_count()
/// @returns {Real} number of input sources now; indexes 0..count-1 can change when sources come and go (see input_id)
function webxr_input_get_count() { return __webxr_on_web() ? __webxr_input_count() : 0; }

/// @function webxr_input_find(handedness)
/// @param {String} handedness "left", "right" or "none"
/// @returns {Real} the index of the first input source with that handedness, or -1
function webxr_input_find(_handedness) { return __webxr_on_web() ? __webxr_input_find(_handedness) : -1; }

/// @function webxr_input_get_id(input)
/// @returns {Real} a number that stays the same for this input source while it is connected (-1 if none)
function webxr_input_get_id(_i) { return __webxr_on_web() ? __webxr_input_info(_i, 0) : -1; }

/// @function webxr_input_get_handedness(input)
/// @returns {String} "left", "right" or "none"
function webxr_input_get_handedness(_i) { return __webxr_on_web() ? __webxr_input_info(_i, 1) : ""; }

/// @function webxr_input_get_target_ray_mode(input)
/// @returns {String} "tracked-pointer" (controllers, hands), "gaze", "screen" (phone taps) or "transient-pointer"
function webxr_input_get_target_ray_mode(_i) { return __webxr_on_web() ? __webxr_input_info(_i, 2) : ""; }

/// @function webxr_input_get_profiles(input)
/// @returns {Array<String>} input profile names, most specific first (e.g. "meta-quest-touch-plus", "generic-trigger-squeeze-thumbstick")
function webxr_input_get_profiles(_i) { return __webxr_on_web() ? __webxr_input_info(_i, 3) : []; }

/// @function webxr_input_has_grip(input)
/// @returns {Bool} true when the source has a grip pose (where a held object sits)
function webxr_input_has_grip(_i) { return __webxr_on_web() && __webxr_input_info(_i, 4) == 1; }

/// @function webxr_input_is_hand(input)
/// @returns {Bool} true for a tracked hand (joints available with webxr_hand_*)
function webxr_input_is_hand(_i) { return __webxr_on_web() && __webxr_input_info(_i, 5) == 1; }

/// @function webxr_input_has_gamepad(input)
/// @returns {Bool} true when the source has buttons / axes
function webxr_input_has_gamepad(_i) { return __webxr_on_web() && __webxr_input_info(_i, 6) == 1; }

/// @function webxr_input_is_tracked(input)
/// @returns {Bool} true when the source's target ray has a pose this frame
function webxr_input_is_tracked(_i) { return __webxr_on_web() && __webxr_input_info(_i, 7) == 1; }

/// @function webxr_input_get_ray_matrix(input)
/// @returns {Array<Real>} the pointing ray's pose (it points along its -Z axis)
function webxr_input_get_ray_matrix(_i) { return __webxr_on_web() ? __webxr_matrix_or_identity(__webxr_input_pose(_i, 0, 0)) : matrix_build_identity(); }
/// @function webxr_input_get_ray_position(input)
/// @returns {Array<Real>} [x, y, z], empty when not tracked
function webxr_input_get_ray_position(_i) { return __webxr_on_web() ? __webxr_input_pose(_i, 0, 1) : []; }
/// @function webxr_input_get_ray_orientation(input)
/// @returns {Array<Real>} quaternion [x, y, z, w], empty when not tracked
function webxr_input_get_ray_orientation(_i) { return __webxr_on_web() ? __webxr_input_pose(_i, 0, 2) : []; }
/// @function webxr_input_get_ray_direction(input)
/// @returns {Array<Real>} unit vector [x, y, z] of the ray, empty when not tracked
function webxr_input_get_ray_direction(_i) { return __webxr_on_web() ? __webxr_input_pose(_i, 0, 3) : []; }

/// @function webxr_input_get_grip_matrix(input)
/// @returns {Array<Real>} the grip pose (identity when there is none)
function webxr_input_get_grip_matrix(_i) { return __webxr_on_web() ? __webxr_matrix_or_identity(__webxr_input_pose(_i, 1, 0)) : matrix_build_identity(); }
/// @function webxr_input_get_grip_position(input)
/// @returns {Array<Real>} [x, y, z], empty when not tracked
function webxr_input_get_grip_position(_i) { return __webxr_on_web() ? __webxr_input_pose(_i, 1, 1) : []; }
/// @function webxr_input_get_grip_orientation(input)
/// @returns {Array<Real>} quaternion [x, y, z, w], empty when not tracked
function webxr_input_get_grip_orientation(_i) { return __webxr_on_web() ? __webxr_input_pose(_i, 1, 2) : []; }

/// @function webxr_input_get_button_count(input)
/// @returns {Real}
function webxr_input_get_button_count(_i) { return __webxr_on_web() ? __webxr_input_button(_i, 0, 0) : 0; }
/// @function webxr_input_button_check(input, button)
/// @returns {Bool} true while the button is held (WEBXR_BUTTON_*)
function webxr_input_button_check(_i, _b) { return __webxr_on_web() && __webxr_input_button(_i, _b, 1) == 1; }
/// @function webxr_input_button_check_pressed(input, button)
/// @returns {Bool} true in the frame the button went down
function webxr_input_button_check_pressed(_i, _b) { return __webxr_on_web() && __webxr_input_button(_i, _b, 4) == 1; }
/// @function webxr_input_button_check_released(input, button)
/// @returns {Bool} true in the frame the button went up
function webxr_input_button_check_released(_i, _b) { return __webxr_on_web() && __webxr_input_button(_i, _b, 5) == 1; }
/// @function webxr_input_button_is_touched(input, button)
/// @returns {Bool} true while a finger rests on the button (capacitive buttons)
function webxr_input_button_is_touched(_i, _b) { return __webxr_on_web() && __webxr_input_button(_i, _b, 2) == 1; }
/// @function webxr_input_button_get_value(input, button)
/// @returns {Real} 0 to 1 (analog triggers)
function webxr_input_button_get_value(_i, _b) { return __webxr_on_web() ? __webxr_input_button(_i, _b, 3) : 0; }
/// @function webxr_input_get_axis_count(input)
/// @returns {Real}
function webxr_input_get_axis_count(_i) { return __webxr_on_web() ? __webxr_input_button(_i, 0, 6) : 0; }
/// @function webxr_input_get_axis(input, axis)
/// @returns {Real} -1 to 1 (WEBXR_AXIS_*; up on a thumbstick is negative Y)
function webxr_input_get_axis(_i, _a) { return __webxr_on_web() ? __webxr_input_button(_i, _a, 7) : 0; }

/// @function webxr_input_haptic_pulse(input, intensity, duration_ms)
/// @param {Real} intensity 0 to 1
/// @returns {Real} WEBXR_OK, WEBXR_ERROR_INVALID_HANDLE or WEBXR_ERROR_NOT_SUPPORTED (no haptics on this source)
function webxr_input_haptic_pulse(_i, _intensity, _ms) { return __webxr_on_web() ? __webxr_input_haptic(_i, _intensity, _ms) : WEBXR_ERROR_NOT_SUPPORTED; }

// ---------------------------------------------------------------------------------------------------------------------
// hands (optional feature "hand-tracking")
// ---------------------------------------------------------------------------------------------------------------------

/// @function webxr_hand_get_joint_count(input)
/// @returns {Real} 25 for a tracked hand this frame, else 0
function webxr_hand_get_joint_count(_i) { return __webxr_on_web() ? __webxr_hand_joint_count(_i) : 0; }
/// @function webxr_hand_get_joint_matrix(input, joint)
/// @returns {Array<Real>} the joint's pose (WEBXR_JOINT_*), identity when not tracked
function webxr_hand_get_joint_matrix(_i, _j) { return __webxr_on_web() ? __webxr_matrix_or_identity(__webxr_hand_joint(_i, _j, 0)) : matrix_build_identity(); }
/// @function webxr_hand_get_joint_position(input, joint)
/// @returns {Array<Real>} [x, y, z], empty when not tracked
function webxr_hand_get_joint_position(_i, _j) { return __webxr_on_web() ? __webxr_hand_joint(_i, _j, 1) : []; }
/// @function webxr_hand_get_joint_radius(input, joint)
/// @returns {Real} meters
function webxr_hand_get_joint_radius(_i, _j) { return __webxr_on_web() ? __webxr_hand_joint(_i, _j, 3) : 0; }
/// @function webxr_hand_get_joints(input)
/// @returns {Array<Real>} every joint as [x, y, z, radius], 25 * 4 values, empty when not tracked
function webxr_hand_get_joints(_i) { return __webxr_on_web() ? __webxr_hand_joint(_i, 0, 2) : []; }

// ---------------------------------------------------------------------------------------------------------------------
// hit tests (immersive-ar with optional or required feature "hit-test")
// ---------------------------------------------------------------------------------------------------------------------

/// @function webxr_hit_test_create_viewer(callback)
/// @description Casts a ray from the centre of the view (the head) at the real world, every frame.
/// @param {Function} callback called once with {success, error, hit_test}
/// @returns {Real} the hit test handle (results start after the callback), or an error code (< 0)
function webxr_hit_test_create_viewer(_cb) {
    if (!__webxr_on_web()) return __webxr_unsupported(_cb, { hit_test: -1 });
    return __webxr_hit_test_create("viewer", 0, __webxr_wrap(_cb));
}

/// @function webxr_hit_test_create_input(input, callback)
/// @description Casts a ray along an input source's target ray (a controller), every frame.
function webxr_hit_test_create_input(_i, _cb) {
    if (!__webxr_on_web()) return __webxr_unsupported(_cb, { hit_test: -1 });
    return __webxr_hit_test_create("input", _i, __webxr_wrap(_cb));
}

/// @function webxr_hit_test_create_transient(profile, callback)
/// @description Casts rays from screen taps (AR on phones), profile usually "generic-touchscreen".
function webxr_hit_test_create_transient(_profile, _cb) {
    if (!__webxr_on_web()) return __webxr_unsupported(_cb, { hit_test: -1 });
    return __webxr_hit_test_create("transient", _profile, __webxr_wrap(_cb));
}

/// @function webxr_hit_test_exists(hit_test)
/// @returns {Bool}
function webxr_hit_test_exists(_h) { return __webxr_on_web() && __webxr_hit_test_exists(_h) == 1; }
/// @function webxr_hit_test_is_ready(hit_test)
/// @returns {Bool} true once the browser has started the hit test
function webxr_hit_test_is_ready(_h) { return __webxr_on_web() && __webxr_hit_test_is_ready(_h) == 1; }
/// @function webxr_hit_test_get_result_count(hit_test)
/// @returns {Real} hits this frame, nearest first
function webxr_hit_test_get_result_count(_h) { return __webxr_on_web() ? __webxr_hit_test_result_count(_h) : 0; }
/// @function webxr_hit_test_get_result_matrix(hit_test, result)
/// @returns {Array<Real>} the hit's pose: its +Y axis is the surface normal
function webxr_hit_test_get_result_matrix(_h, _k) { return __webxr_on_web() ? __webxr_matrix_or_identity(__webxr_hit_test_result(_h, _k, 0)) : matrix_build_identity(); }
/// @function webxr_hit_test_get_result_position(hit_test, result)
/// @returns {Array<Real>} [x, y, z], empty when there is no such result
function webxr_hit_test_get_result_position(_h, _k) { return __webxr_on_web() ? __webxr_hit_test_result(_h, _k, 1) : []; }
/// @function webxr_hit_test_get_result_orientation(hit_test, result)
/// @returns {Array<Real>} quaternion [x, y, z, w]
function webxr_hit_test_get_result_orientation(_h, _k) { return __webxr_on_web() ? __webxr_hit_test_result(_h, _k, 2) : []; }
/// @function webxr_hit_test_destroy(hit_test)
/// @returns {Real} WEBXR_OK or WEBXR_ERROR_INVALID_HANDLE. Hit tests end with their session.
function webxr_hit_test_destroy(_h) { return __webxr_on_web() ? __webxr_hit_test_destroy(_h) : WEBXR_ERROR_INVALID_HANDLE; }

// ---------------------------------------------------------------------------------------------------------------------
// anchors (optional or required feature "anchors"): points the headset keeps fixed to the real world
// ---------------------------------------------------------------------------------------------------------------------

/// @function webxr_anchor_create(position, orientation, callback)
/// @description Call it from an event while a session runs (it needs the current XR frame).
/// @param {Array<Real>} position [x, y, z]
/// @param {Array<Real>} orientation quaternion [x, y, z, w]
/// @param {Function} callback called once with {success, error, anchor}
/// @returns {Real} the anchor handle (tracked after the callback), or an error code (< 0)
function webxr_anchor_create(_p, _q, _cb) {
    if (!__webxr_on_web()) return __webxr_unsupported(_cb, { anchor: -1 });
    return __webxr_anchor_create(_p[0], _p[1], _p[2], _q[0], _q[1], _q[2], _q[3], __webxr_wrap(_cb));
}

/// @function webxr_anchor_create_from_hit_test(hit_test, result, callback)
/// @description Anchors a hit test result of this frame (better than webxr_anchor_create: tied to the surface).
function webxr_anchor_create_from_hit_test(_h, _k, _cb) {
    if (!__webxr_on_web()) return __webxr_unsupported(_cb, { anchor: -1 });
    return __webxr_anchor_create_from_hit(_h, _k, __webxr_wrap(_cb));
}

/// @function webxr_anchor_exists(anchor)
/// @returns {Bool}
function webxr_anchor_exists(_a) { return __webxr_on_web() && __webxr_anchor_exists(_a) == 1; }
/// @function webxr_anchor_is_tracked(anchor)
/// @returns {Bool} true when the anchor has a pose this frame
function webxr_anchor_is_tracked(_a) { return __webxr_on_web() && __webxr_anchor_is_tracked(_a) == 1; }
/// @function webxr_anchor_get_matrix(anchor)
/// @returns {Array<Real>} the anchor's last known pose (identity before the first)
function webxr_anchor_get_matrix(_a) { return __webxr_on_web() ? __webxr_matrix_or_identity(__webxr_anchor_pose(_a, 0)) : matrix_build_identity(); }
/// @function webxr_anchor_get_position(anchor)
/// @returns {Array<Real>} [x, y, z], empty before the first pose
function webxr_anchor_get_position(_a) { return __webxr_on_web() ? __webxr_anchor_pose(_a, 1) : []; }
/// @function webxr_anchor_get_orientation(anchor)
/// @returns {Array<Real>} quaternion [x, y, z, w]
function webxr_anchor_get_orientation(_a) { return __webxr_on_web() ? __webxr_anchor_pose(_a, 2) : []; }
/// @function webxr_anchor_destroy(anchor)
/// @returns {Real} WEBXR_OK or WEBXR_ERROR_INVALID_HANDLE. Anchors end with their session.
function webxr_anchor_destroy(_a) { return __webxr_on_web() ? __webxr_anchor_destroy(_a) : WEBXR_ERROR_INVALID_HANDLE; }

// ---------------------------------------------------------------------------------------------------------------------
// helpers
// ---------------------------------------------------------------------------------------------------------------------

/// @function webxr_matrix_from_pose(position, orientation, [scale])
/// @param {Array<Real>} position [x, y, z]
/// @param {Array<Real>} orientation quaternion [x, y, z, w]
/// @param {Real} [scale] uniform scale, default 1
/// @returns {Array<Real>} a world matrix (scale, then rotate, then move)
function webxr_matrix_from_pose(_p, _q, _scale = 1) {
    var _x = _q[0], _y = _q[1], _z = _q[2], _w = _q[3];
    var _s = _scale;
    return [
        (1 - 2 * (_y * _y + _z * _z)) * _s, (2 * (_x * _y + _z * _w)) * _s, (2 * (_x * _z - _y * _w)) * _s, 0,
        (2 * (_x * _y - _z * _w)) * _s, (1 - 2 * (_x * _x + _z * _z)) * _s, (2 * (_y * _z + _x * _w)) * _s, 0,
        (2 * (_x * _z + _y * _w)) * _s, (2 * (_y * _z - _x * _w)) * _s, (1 - 2 * (_x * _x + _y * _y)) * _s, 0,
        _p[0], _p[1], _p[2], 1
    ];
}
