// language: Objective-C++, file: src/entities.mm
// chest + loot markers: finds the world objects by class name (config.h) or by
// keyword scan, projects their transform with Camera.WorldToScreenPoint and
// keeps a small snapshot the overlay draws each frame.
#include "core.h"
#include "config.h"
#include "il2cpp_api.h"
#include "unity_api.h"
#import <QuartzCore/QuartzCore.h>
#include <cctype>
#include <string>
#include <vector>

namespace entities {

static std::vector<EntityView> g_snapshot;
static std::vector<void*> g_chests;
static std::vector<void*> g_loot;
static void* g_chest_class = nullptr;
static void* g_loot_class = nullptr;
static double g_last_scan = 0;
static bool g_force_rescan = true;

static const char* kChestKeywords[] = { "chest", "crate", "airdrop", "supplybox" };
static const char* kLootKeywords[]  = { "loot", "pickup", "droppeditem", "worlditem", "dropitem" };

static bool has_transform_method(void* klass) {
    return klass && ocd::find_method(klass, "get_transform", 0) != nullptr;
}

static bool instance_valid(void* obj, void* klass) {
    return obj && klass && *(void**)obj == klass;
}

static std::string lower_name(const char* name) {
    std::string out;
    if (!name) return out;
    for (const char* p = name; *p; ++p) out.push_back((char)tolower((unsigned char)*p));
    return out;
}

static void* find_keyword_class(const char* const* keywords, int count) {
    if (!ocd::il2cpp_ready()) return nullptr;
    void* found = nullptr;
    ocd::for_each_class([&](void* klass) {
        if (found || !klass) return;
        const char* name = ocd::api.class_get_name ? ocd::api.class_get_name(klass) : nullptr;
        std::string lower = lower_name(name);
        if (lower.empty()) return;
        for (int i = 0; i < count; i++) {
            if (lower.find(keywords[i]) == std::string::npos) continue;
            if (!has_transform_method(klass)) return;
            found = klass;
            return;
        }
    });
    return found;
}

static void* resolve_class(const char* const* names, int name_count,
                           const char* const* keywords, int keyword_count) {
    void* klass = ocd::find_class_any(names, name_count);
    if (klass && has_transform_method(klass)) return klass;
    return find_keyword_class(keywords, keyword_count);
}

static const char* class_label(void* klass) {
    if (!klass) return "none";
    const char* name = ocd::api.class_get_name ? ocd::api.class_get_name(klass) : nullptr;
    return (name && name[0]) ? name : "?";
}

static void rescan() {
    static const char* chest_names[] = {
        OCD_CHEST_CLASS, OCD_CHEST_CLASS_ALT_1, OCD_CHEST_CLASS_ALT_2, OCD_CHEST_CLASS_ALT_3
    };
    static const char* loot_names[] = {
        OCD_LOOT_CLASS, OCD_LOOT_CLASS_ALT_1, OCD_LOOT_CLASS_ALT_2, OCD_LOOT_CLASS_ALT_3
    };

    g_chest_class = resolve_class(chest_names, 4,
                                  kChestKeywords, (int)(sizeof(kChestKeywords) / sizeof(kChestKeywords[0])));
    g_loot_class  = resolve_class(loot_names, 4,
                                  kLootKeywords, (int)(sizeof(kLootKeywords) / sizeof(kLootKeywords[0])));

    g_chests = g_chest_class ? unity::find_objects(g_chest_class) : std::vector<void*>();
    g_loot   = g_loot_class  ? unity::find_objects(g_loot_class)   : std::vector<void*>();

    NSLog(@"[OCD] entities: chest=%s (%zu) loot=%s (%zu)",
          class_label(g_chest_class), g_chests.size(),
          class_label(g_loot_class), g_loot.size());
}

void request_rescan() { g_force_rescan = true; }

void update() {
    double now = CACurrentMediaTime();
    if (g_force_rescan || now - g_last_scan > 2.0) {
        rescan();
        g_last_scan = now;
        g_force_rescan = false;
    }

    g_snapshot.clear();
    if (!g_settings.esp_chest && !g_settings.esp_loot) return;

    void* camera = unity::camera_main();
    if (!camera) return;
    void* cam_t = unity::get_transform(camera);
    if (!cam_t) return;
    Vector3 eye = unity::get_position(cam_t);

    float max_dist = g_settings.entity_dist;
    if (max_dist < 1.0f) max_dist = OCD_ENTITY_MAX_DIST;

    auto collect = [&](const std::vector<void*>& objects, void* klass, int kind) {
        for (void* obj : objects) {
            if (!instance_valid(obj, klass)) continue;
            void* tr = unity::get_transform(obj);
            if (!tr) continue;
            Vector3 world = unity::get_position(tr);
            float dist = length(world - eye);
            if (dist > max_dist) continue;

            EntityView v;
            v.obj = obj;
            v.kind = kind;
            v.world = world;
            v.distance = dist;
            Vector3 s;
            if (unity::project(camera, world, &s)) {
                v.visible = true;
                v.screen = s;
            }
            g_snapshot.push_back(v);
        }
    };

    if (g_settings.esp_chest && g_chest_class) collect(g_chests, g_chest_class, ENTITY_CHEST);
    if (g_settings.esp_loot && g_loot_class)   collect(g_loot, g_loot_class, ENTITY_LOOT);
}

const std::vector<EntityView>& snapshot() { return g_snapshot; }

} // namespace entities
