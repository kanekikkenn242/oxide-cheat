// language: C++, file: src/aimbot.mm
// target = closest projected head inside the fov radius. rotation is written
// from the camera hook when available, otherwise from the displaylink tick.
#include "core.h"
#include "unity_api.h"
#import <UIKit/UIKit.h>
#include <cmath>

namespace aimbot {

static bool    g_has_target = false;
static Vector3 g_target_world;
static Vector3 g_target_screen;

static float screen_scale_px_per_point() {
    int sw, sh;
    unity::screen_size(&sw, &sh);
    CGFloat pts = UIScreen.mainScreen.bounds.size.width;
    if (pts <= 1.0) return 1.0f;
    return (float)sw / (float)pts;
}

void update(float dt) {
    g_has_target = false;
    if (!g_settings.aimbot) return;

    const auto& snap = players::snapshot();
    if (snap.empty()) return;

    void* camera = unity::camera_main();
    if (!camera) return;

    int sw = 0, sh = 0;
    unity::screen_size(&sw, &sh);
    if (sw <= 0 || sh <= 0) return;

    float cx = sw * 0.5f, cy = sh * 0.5f;
    float radius = g_settings.aim_fov * screen_scale_px_per_point();
    float best = radius;

    for (const PlayerView& v : snap) {
        if (!v.visible) continue;
        float dx = v.screen_head.x - cx;
        float dy = v.screen_head.y - cy;
        float d = sqrtf(dx * dx + dy * dy);
        if (d > best) continue;
        best = d;
        g_has_target = true;
        g_target_world = v.world_head;
        g_target_screen = v.screen_head;
    }

    if (!g_has_target) return;

    // polling fallback -- the hook path supersedes this when installed
    if (!hooks::camera_hooked()) {
        void* cam_t = unity::get_transform(camera);
        if (!cam_t) return;

        Vector3 eye = unity::get_position(cam_t);
        Vector3 dir = normalize(g_target_world - eye);
        Quaternion want = unity::look_rotation(dir);
        Quaternion cur = unity::get_rotation(cam_t);

        float k = fmaxf(1.0f, g_settings.aim_smooth);
        float alpha = 1.0f - expf(-k * fmaxf(0.0005f, dt));
        unity::set_rotation(cam_t, unity::slerp(cur, want, alpha));
    }
}

void apply() {
    if (!g_has_target) return;
    void* camera = unity::camera_main();
    if (!camera) return;
    void* cam_t = unity::get_transform(camera);
    if (!cam_t) return;

    Vector3 eye = unity::get_position(cam_t);
    Vector3 dir = normalize(g_target_world - eye);
    Quaternion want = unity::look_rotation(dir);
    Quaternion cur = unity::get_rotation(cam_t);

    float alpha = fminf(1.0f, 0.18f + g_settings.aim_smooth * 0.02f);
    unity::set_rotation(cam_t, unity::slerp(cur, want, alpha));
}

bool has_target() { return g_has_target; }
Vector3 target_world() { return g_target_world; }

} // namespace aimbot
