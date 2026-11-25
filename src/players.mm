// language: C++, file: src/players.mm
// registry + per-frame snapshot. rescan is throttled; klass identity is
// re-validated on every read so a freed instance is skipped, not dereferenced.
#include "core.h"
#include "config.h"
#include "unity_api.h"
#include "il2cpp_api.h"
#import <QuartzCore/QuartzCore.h>
#include <cmath>

namespace players {

static std::vector<PlayerView> g_snapshot;
static std::vector<void*>      g_objects;
static double                  g_last_scan = 0;
static bool                    g_force_rescan = true;

static void*    g_player_class = nullptr;
static int      g_off_health = -1, g_off_max_health = -1,
                g_off_is_local = -1, g_off_is_dead = -1;

static bool instance_valid(void* obj) {
    return obj && g_player_class && *(void**)obj == g_player_class;
}

static void bind_fields() {
    g_off_health     = ocd::field_offset(ocd::find_field(g_player_class, OCD_FIELD_HEALTH));
    g_off_max_health = ocd::field_offset(ocd::find_field(g_player_class, OCD_FIELD_MAX_HEALTH));
    g_off_is_local   = ocd::field_offset(ocd::find_field(g_player_class, OCD_FIELD_IS_LOCAL));
    g_off_is_dead    = ocd::field_offset(ocd::find_field(g_player_class, OCD_FIELD_IS_DEAD));
}

static void rescan() {
    static const char* names[] = { OCD_PLAYER_CLASS, OCD_PLAYER_CLASS_ALT_1,
                                   OCD_PLAYER_CLASS_ALT_2, OCD_PLAYER_CLASS_ALT_3 };
    g_player_class = ocd::find_class_any(names, 4);
    if (!g_player_class) {
        g_objects.clear();
        return;
    }
    bind_fields();
    g_objects = unity::find_objects(g_player_class);
}

void request_rescan() { g_force_rescan = true; }

void update() {
    double now = CACurrentMediaTime();
    if (g_force_rescan || now - g_last_scan > 1.5) {
        rescan();
        g_last_scan = now;
        g_force_rescan = false;
    }

    g_snapshot.clear();

    void* camera = unity::camera_main();
    if (!camera) return;
    void* cam_t = unity::get_transform(camera);
    if (!cam_t) return;
    Vector3 eye = unity::get_position(cam_t);

    g_snapshot.reserve(g_objects.size());
    for (void* obj : g_objects) {
        if (!instance_valid(obj)) continue;

        if (g_off_is_local > 0 && *(uint8_t*)((char*)obj + g_off_is_local)) continue;
        if (g_off_is_dead > 0 && *(uint8_t*)((char*)obj + g_off_is_dead)) continue;

        void* tr = unity::get_transform(obj);
        if (!tr) continue;

        PlayerView v;
        v.obj = obj;
        v.world_foot = unity::get_position(tr);
        v.world_head = v.world_foot;
        v.world_head.y += OCD_HEAD_HEIGHT;
        v.distance = length(v.world_foot - eye);

        Vector3 head_s, foot_s;
        bool head_ok = unity::project(camera, v.world_head, &head_s);
        bool foot_ok = unity::project(camera, v.world_foot, &foot_s);
        v.visible = head_ok && foot_ok;
        if (v.visible) { v.screen_head = head_s; v.screen_foot = foot_s; }

        if (g_off_health > 0 && g_off_max_health > 0) {
            float hp = *(float*)((char*)obj + g_off_health);
            float mx = *(float*)((char*)obj + g_off_max_health);
            if (mx > 1.0f && hp >= 0.0f) {
                v.has_health = true;
                v.health_frac = fminf(1.0f, hp / mx);
            }
        }
        g_snapshot.push_back(v);
    }
}

const std::vector<PlayerView>& snapshot() { return g_snapshot; }

} // namespace players
