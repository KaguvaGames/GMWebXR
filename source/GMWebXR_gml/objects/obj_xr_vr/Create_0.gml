// GMWebXR demo: an astronomer's tower in VR. Point at a planet and hold the trigger (or pinch): it comes to your hand. Let go, or throw it,
// and its orbit takes it back. The left thumbstick walks, the right one turns; B or Y ends the session.
webxr_set_clear(true, make_colour_rgb(8, 10, 26), 1);
xr_tower_load();
planets = new XrPlanets([0, 1.3, -0.35]);
clock = 0;
rays = [];                      // per input: how far its ray goes, and whether it points at a planet
turn_ready = true;              // the turn works again when the stick comes back
origin = [0, 0, 1.4, 0];        // the player starts in front of the planets, not among them
moved = true;

webxr_set_event_callback(method(self, function(_e) {
    switch (_e.type) {
        case "selectstart":
            var _hit = planets.pick(webxr_input_get_ray_position(_e.input), webxr_input_get_ray_direction(_e.input));
            if (_hit[0] < 0) break;
            planets.take(_hit[0], webxr_input_get_id(_e.input));
            webxr_input_haptic_pulse(_e.input, 0.6, 60);
            show_debug_message("GMXR-DEMO: took " + planets.planets[_hit[0]].label);
            break;
        case "selectend":
            var _name = planets.let_go(_e.input_id);
            if (_name != "") show_debug_message("GMXR-DEMO: let go of " + _name);
            break;
        case "end":
            room_goto(rm_xr_menu);
            break;
    }
}));
show_debug_message("GMXR-DEMO: VR room, " + string(webxr_view_get_count()) + " views, space " + webxr_reference_space_get_type());
