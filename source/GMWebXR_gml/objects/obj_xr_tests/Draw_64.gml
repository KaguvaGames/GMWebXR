if (webxr_session_is_active()) exit;   // GUI would cover both eyes
xr_text(20, 20, "GMWebXR autotest: " + stage + "   pass " + string(pass) + "  fail " + string(fail) + "  skip " + string(skip));
if (string_pos("click", stage) > 0) xr_text(20, 60, "Click to continue (the browser needs a user gesture to start a session)", c_yellow);
