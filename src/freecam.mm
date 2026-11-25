// language: C++, file: src/freecam.mm
// detaches the camera from the game's follow logic. movement comes from the
// on-screen stick, vertical from the two buttons, look from drag deltas.
#include "core.h"
#include "unity_api.h"
#include <cmath>

namespace freecam {

static bool    g_enabled = false;
static bool    g_initialized = false;
static Vector3 g_pos;
static float   g_yaw = 0, g_pitch = 0;
static float   g_stick_x = 0, g_stick_y = 0, g_vertical = 0;
static float   g_look_dx = 0, g_look_dy = 0;

static void forward_from_quat(Quaternion q, float* yaw, float* pitch) {
    // R * (0,0,1) for Unity's quaternion layout
    float fw_x = 2.0f * (q.x * q.z + q.w * q.y);
    float fw_y = 2.0f * (q.y * q.z - q.w * q.x);
    float fw_z = 1.0f - 2.0f * (q.x * q.x + q.y * q.y);
    *yaw = atan2f(fw_x, fw_z);
    *pitch = asinf(fmaxf(-1.0f, fminf(1.0f, fw_y)));
}

static Vector3 forward_vec() {
    float cp = cosf(g_pitch);
    return v3(sinf(g_yaw) * cp, sinf(g_pitch), cosf(g_yaw) * cp);
}

static Vector3 right_vec() {
    return v3(cosf(g_yaw), 0.0f, -sinf(g_yaw));
}

void enable(bool on) {
    g_enabled = on;
    g_initialized = false;
    if (!on) return;

    void* camera = unity::camera_main();
    if (!camera) return;
    void* cam_t = unity::get_transform(camera);
    if (!cam_t) return;

    g_pos = unity::get_position(cam_t);
    forward_from_quat(unity::get_rotation(cam_t), &g_yaw, &g_pitch);
    g_stick_x = g_stick_y = g_vertical = 0;
    g_look_dx = g_look_dy = 0;
    g_initialized = true;
}

bool enabled() { return g_enabled; }

void add_look(float dx, float dy) {
    g_look_dx += dx;
    g_look_dy += dy;
}

void set_stick(float x, float y) {
    g_stick_x = fmaxf(-1.0f, fminf(1.0f, x));
    g_stick_y = fmaxf(-1.0f, fminf(1.0f, y));
}

void set_vertical(float v) { g_vertical = v; }

void tick(float dt) {
    if (!g_enabled) return;

    if (!g_initialized) {
        enable(true);            // camera may not have existed when toggled
        if (!g_initialized) return;
    }

    const float look_sens = 0.0045f;
    g_yaw += g_look_dx * look_sens;
    g_pitch = fmaxf(-1.54f, fminf(1.54f, g_pitch - g_look_dy * look_sens));
    g_look_dx = g_look_dy = 0;

    float speed = g_settings.freecam_speed;
    Vector3 delta = right_vec() * (g_stick_x * speed * dt)
                  + forward_vec() * (-g_stick_y * speed * dt)
                  + v3(0.0f, g_vertical * speed * dt, 0.0f);
    g_pos = g_pos + delta;

    if (!hooks::camera_hooked()) {
        // polling fallback -- can fight the follow script, hook path is clean
        void* camera = unity::camera_main();
        if (!camera) return;
        void* cam_t = unity::get_transform(camera);
        if (cam_t) apply(cam_t);
    }
}

void apply(void* camera_transform) {
    if (!g_enabled || !g_initialized || !camera_transform) return;
    unity::set_position(camera_transform, g_pos);
    unity::set_rotation(camera_transform, unity::look_rotation(forward_vec()));
}

} // namespace freecam
