// language: C++, file: src/hooks.mm
// one hook: the camera controller's LateUpdate. call original, then write
// aim/freecam on top so the game's own follow logic can't win the frame.
#include "core.h"
#include "config.h"
#include "unity_api.h"
#include "il2cpp_api.h"

#ifdef OCD_HAVE_DOBBY
#import "dobby.h"

namespace hooks {

static void (*g_orig_camera_update)(void*, void*) = nullptr;
static bool g_camera_hooked = false;

static void camera_update_hook(void* self, void* method) {
    if (g_orig_camera_update)
        g_orig_camera_update(self, method);

    void* camera = unity::camera_main();
    if (!camera) return;
    void* cam_t = unity::get_transform(camera);
    if (!cam_t) return;

    if (freecam::enabled())
        freecam::apply(cam_t);
    else
        aimbot::apply();
}

bool install_camera() {
    if (g_camera_hooked) return true;
    if (!OCD_CAMERA_CLASS[0] || !OCD_CAMERA_METHOD[0]) return false;

    void* klass = ocd::find_class(OCD_CAMERA_CLASS);
    if (!klass) return false;

    void* info = ocd::find_method(klass, OCD_CAMERA_METHOD, 0);
    if (!info) return false;

    void* fn = *(void**)info;   // MethodInfo::methodPointer is field 0
    if (!fn) return false;

    if (DobbyHook(fn, (void*)camera_update_hook, (void**)&g_orig_camera_update) != 0)
        return false;

    g_camera_hooked = true;
    return true;
}

bool camera_hooked() { return g_camera_hooked; }

} // namespace hooks

#else  // built without Dobby -- polling fallback only

namespace hooks {
bool install_camera() { return false; }
bool camera_hooked() { return false; }
}

#endif
