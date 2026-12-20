// language: C++, file: src/core.h
// shared state between the unity layer, the features and the overlay.
#pragma once
#include <vector>
#include <cstdint>
#include <cmath>

struct Vector3 { float x, y, z; };
struct Vector2 { float x, y; };
struct Quaternion { float x, y, z, w; };

inline Vector3 v3(float x, float y, float z) { return Vector3{x, y, z}; }
inline Vector3 operator+(Vector3 a, Vector3 b) { return v3(a.x + b.x, a.y + b.y, a.z + b.z); }
inline Vector3 operator-(Vector3 a, Vector3 b) { return v3(a.x - b.x, a.y - b.y, a.z - b.z); }
inline Vector3 operator*(Vector3 a, float s) { return v3(a.x * s, a.y * s, a.z * s); }
inline float dot(Vector3 a, Vector3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline float length(Vector3 a) { return sqrtf(dot(a, a)); }
inline Vector3 normalize(Vector3 a) { float l = length(a); return l > 1e-6f ? a * (1.0f / l) : v3(0, 0, 0); }

struct Settings {
    bool  esp_player     = true;
    bool  esp_box        = true;
    bool  esp_line       = true;
    bool  esp_distance   = true;
    bool  esp_health     = true;
    bool  esp_visible_only = false;

    bool  esp_chest      = true;
    bool  esp_loot       = true;
    float entity_dist    = 120.0f;

    bool  aimbot         = false;
    float aim_fov        = 140.0f;   // radius in screen points
    float aim_smooth     = 7.0f;     // 1 = snap, 20 = slow

    bool  freecam        = false;
    float freecam_speed  = 6.0f;     // m/s
};

extern Settings g_settings;

struct PlayerView {
    void*     obj = nullptr;
    Vector3   world_head;
    Vector3   world_foot;
    Vector3   screen_head;   // unity screen pixels (origin bottom-left)
    Vector3   screen_foot;
    bool      visible = false;   // in front of camera + on screen
    float     distance = 0.0f;
    bool      has_health = false;
    float     health_frac = 1.0f;
};

enum EntityKind { ENTITY_CHEST = 1, ENTITY_LOOT = 2 };

struct EntityView {
    void*     obj = nullptr;
    int       kind = ENTITY_LOOT;
    Vector3   world;
    Vector3   screen;        // unity screen pixels (origin bottom-left)
    bool      visible = false;
    float     distance = 0.0f;
};

namespace ocd {
    void settings_load();
    void settings_save();
}

namespace players {
    void update();                                              // rescans + rebuilds the snapshot
    const std::vector<PlayerView>& snapshot();
    void request_rescan();
}

namespace entities {
    void update();                                              // rescans + rebuilds chest/loot markers
    const std::vector<EntityView>& snapshot();
    void request_rescan();
}

namespace aimbot {
    void update(float dt);        // picks a target from the latest snapshot
    void apply();                 // writes camera rotation (used by the camera hook)
    bool has_target();
    Vector3 target_world();
}

namespace freecam {
    void enable(bool on);
    bool enabled();
    void tick(float dt);          // integrates stick/look input
    void apply(void* camera_transform);
    void add_look(float dx, float dy);
    void set_stick(float x, float y);   // x/y normalized, y+ = down (UIKit)
    void set_vertical(float v);
}

namespace hooks {
    bool install_camera();
    bool camera_hooked();
}

// diagnostics -- dumps candidate classes + fields to NSLog and a sandbox file
void ocd_dump_classes();
