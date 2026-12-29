#ifndef RUNNER_PILL_H_
#define RUNNER_PILL_H_

#include <flutter_linux/flutter_linux.h>

// "Maya's phone is using this PC · Stop": a small bar above every other window for as long as a
// phone sees this computer (lib/core/pc_notice.dart). Only on X11: Wayland doesn't let apps
// place a window, so a notification does it there.
void pill_register(FlBinaryMessenger* messenger);

#endif  // RUNNER_PILL_H_
