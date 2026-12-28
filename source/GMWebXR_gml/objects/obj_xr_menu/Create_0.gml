// GMWebXR demo menu: checks what the browser supports, then enters VR or AR on a click (the click is the user
// gesture the browser asks for) and goes to the room of that mode.
if (XR_AUTOTEST) { room_goto(rm_xr_tests); exit; }

xr_tower_load();        // the room of the VR demo loads while this menu is open

status_vr = webxr_is_available() ? "checking..." : "no WebXR in this browser";
status_ar = status_vr;
message = "";
on_supported = function(_e) {
    var _s = _e.success ? (_e.supported ? "supported" : "not supported") : "error: " + _e.error;
    if (_e.mode == WEBXR_MODE_VR) status_vr = _s; else status_ar = _s;
    show_debug_message("GMXR-DEMO: " + _e.mode + " " + _s);
};
webxr_is_session_supported(WEBXR_MODE_VR, on_supported);
webxr_is_session_supported(WEBXR_MODE_AR, on_supported);

buttons = [
    { label: "Enter VR", mode: WEBXR_MODE_VR, target: rm_xr_vr, y: 300 },
    { label: "Enter AR", mode: WEBXR_MODE_AR, target: rm_xr_ar, y: 380 },
];

start = function(_b) {
    var _opts = (_b.mode == WEBXR_MODE_VR)
        ? { optional_features: ["hand-tracking", "bounded-floor"] }
        : { reference_space: WEBXR_SPACE_LOCAL_FLOOR, required_features: ["hit-test"], optional_features: ["anchors", "local-floor"] };
    var _r = webxr_session_request(_b.mode, _opts, method({ menu: id, target: _b.target }, function(_e) {
        show_debug_message("GMXR-DEMO: session " + (_e.success ? "started " + json_stringify(_e) : "failed: " + _e.error));
        if (_e.success) room_goto(target);
        else if (instance_exists(menu)) menu.message = "Could not start: " + _e.error;
    }));
    if (_r != WEBXR_OK) message = "Could not start: " + webxr_last_error();
};
