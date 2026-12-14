webxr_set_event_callback(undefined);
var _names = struct_get_names(hit_inputs);
for (var _i = 0; _i < array_length(_names); _i++) if (hit_inputs[$ _names[_i]] >= 0) webxr_hit_test_destroy(hit_inputs[$ _names[_i]]);
if (hit_viewer >= 0) webxr_hit_test_destroy(hit_viewer);
if (hit_screen >= 0) webxr_hit_test_destroy(hit_screen);
for (var _i = 0; _i < array_length(placed); _i++) if (placed[_i].anchor >= 0) webxr_anchor_destroy(placed[_i].anchor);
