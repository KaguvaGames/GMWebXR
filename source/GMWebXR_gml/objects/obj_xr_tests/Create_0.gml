// GMWebXR autotest. Runs in the HTML5 export with an emulated headset (tools/web/run_tests.sh drives it):
// it checks the API off-session, then waits for clicks (the user gesture) and for the test plan to press buttons
// and move the emulated headset. Log lines start with "GMXR:"; the last one is "GMXR: RESULT".
pass = 0; fail = 0; skip = 0;
stage = "sync"; timer = 0; frames = 0;
cb_count = {};       // callback name -> times called
cb_data = {};        // callback name -> last payload
ev_count = {};       // event type -> count
ev_last = {};        // event type -> last event
draws = 0; draws_last = 0;
t = {};              // values carried between stages

check = function(_name, _ok, _info = "") {
    if (_ok) { pass++; show_debug_message("GMXR: ok " + _name); }
    else { fail++; show_debug_message("GMXR: FAIL " + _name + " " + string(_info)); }
};
near = function(_a, _b, _eps = 0.001) { return abs(_a - _b) <= _eps; };
near3 = function(_a, _b, _eps = 0.01) {
    return array_length(_a) >= 3 && abs(_a[0] - _b[0]) <= _eps && abs(_a[1] - _b[1]) <= _eps && abs(_a[2] - _b[2]) <= _eps;
};
// a callback that counts its calls
counted = function(_name) {
    cb_count[$ _name] = 0;
    return method({ owner: id, cb_name: _name }, function(_e) {
        owner.cb_count[$ cb_name] += 1;
        owner.cb_data[$ cb_name] = _e;
        show_debug_message("GMXR: cb " + cb_name + " " + json_stringify(_e));
    });
};
called = function(_name) { return struct_exists(cb_count, _name) ? cb_count[$ _name] : 0; };
data = function(_name) { return cb_data[$ _name]; };
goto_stage = function(_s) { stage = _s; timer = 0; show_debug_message("GMXR: stage " + _s); };

webxr_set_event_callback(method(self, function(_e) {
    ev_count[$ _e.type] = (struct_exists(ev_count, _e.type) ? ev_count[$ _e.type] : 0) + 1;
    ev_last[$ _e.type] = _e;
    if (_e.type != "visibilitychange") show_debug_message("GMXR: event " + json_stringify(_e));
}));
events = function(_type) { return struct_exists(ev_count, _type) ? ev_count[$ _type] : 0; };

show_debug_message("GMXR: start, version " + webxr_get_version() + ", browser " + string(os_browser));
