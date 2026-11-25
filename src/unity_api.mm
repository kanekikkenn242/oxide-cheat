// language: C++, file: src/unity_api.mm
// every call goes through MethodInfo::methodPointer (first field of the
// struct) with the implicit MethodInfo* appended -- the generated IL2CPP ABI.
#include "unity_api.h"
#include "il2cpp_api.h"
#import <UIKit/UIKit.h>
#include <cmath>

namespace unity {

struct Method { void* fn = nullptr; void* info = nullptr; };
static inline bool valid(const Method& m) { return m.fn && m.info; }

static void* c_component  = nullptr;
static void* c_transform  = nullptr;
static void* c_camera     = nullptr;
static void* c_object     = nullptr;
static void* c_quaternion = nullptr;
static void* c_screen     = nullptr;

static Method m_get_transform, m_get_position, m_set_position,
              m_get_rotation, m_set_rotation,
              m_camera_main, m_world_to_screen,
              m_look_rotation, m_look_rotation2, m_slerp,
              m_screen_w, m_screen_h,
              m_find_by_type, m_find_of_type;

static Method resolve(void* klass, const char* name, int argc) {
    void* info = ocd::find_method(klass, name, argc);
    Method m;
    if (info) { m.info = info; m.fn = *(void**)info; }
    return m;
}

bool init() {
    c_component  = ocd::find_class("Component");
    c_transform  = ocd::find_class("Transform");
    c_camera     = ocd::find_class("Camera");
    c_object     = ocd::find_class("Object");
    c_quaternion = ocd::find_class("Quaternion");
    c_screen     = ocd::find_class("Screen");

    if (!c_transform || !c_camera || !c_object) return false;

    if (c_component)  m_get_transform = resolve(c_component, "get_transform", 0);
    m_get_position    = resolve(c_transform, "get_position", 0);
    m_set_position    = resolve(c_transform, "set_position", 1);
    m_get_rotation    = resolve(c_transform, "get_rotation", 0);
    m_set_rotation    = resolve(c_transform, "set_rotation", 1);
    m_camera_main     = resolve(c_camera, "get_main", 0);
    m_world_to_screen = resolve(c_camera, "WorldToScreenPoint", 1);

    if (c_quaternion) {
        // optional parameter compiles to a 2-arg method, not a 1-arg overload
        m_look_rotation  = resolve(c_quaternion, "LookRotation", 1);
        m_look_rotation2 = resolve(c_quaternion, "LookRotation", 2);
        m_slerp          = resolve(c_quaternion, "Slerp", 3);
    }
    if (c_screen) {
        m_screen_w = resolve(c_screen, "get_width", 0);
        m_screen_h = resolve(c_screen, "get_height", 0);
    }
    // Unity 2022+: FindObjectsByType(Type, FindObjectsSortMode)
    m_find_by_type = resolve(c_object, "FindObjectsByType", 2);
    // older builds: FindObjectsOfType(Type)
    if (!valid(m_find_by_type))
        m_find_of_type = resolve(c_object, "FindObjectsOfType", 1);

    return valid(m_get_position) && valid(m_world_to_screen) && valid(m_camera_main);
}

void* camera_main() {
    if (!valid(m_camera_main)) return nullptr;
    return ((void* (*)(void*))m_camera_main.fn)(m_camera_main.info);
}

void* get_transform(void* component) {
    if (!component || !valid(m_get_transform)) return nullptr;
    return ((void* (*)(void*, void*))m_get_transform.fn)(component, m_get_transform.info);
}

Vector3 get_position(void* transform) {
    if (!transform || !valid(m_get_position)) return v3(0, 0, 0);
    return ((Vector3 (*)(void*, void*))m_get_position.fn)(transform, m_get_position.info);
}

void set_position(void* transform, Vector3 p) {
    if (!transform || !valid(m_set_position)) return;
    ((void (*)(void*, Vector3, void*))m_set_position.fn)(transform, p, m_set_position.info);
}

Quaternion get_rotation(void* transform) {
    if (!transform || !valid(m_get_rotation)) return Quaternion{0, 0, 0, 1};
    return ((Quaternion (*)(void*, void*))m_get_rotation.fn)(transform, m_get_rotation.info);
}

void set_rotation(void* transform, Quaternion q) {
    if (!transform || !valid(m_set_rotation)) return;
    ((void (*)(void*, Quaternion, void*))m_set_rotation.fn)(transform, q, m_set_rotation.info);
}

Quaternion look_rotation(Vector3 forward) {
    if (valid(m_look_rotation2))
        return ((Quaternion (*)(Vector3, Vector3, void*))m_look_rotation2.fn)(
            forward, v3(0.0f, 1.0f, 0.0f), m_look_rotation2.info);
    if (valid(m_look_rotation))
        return ((Quaternion (*)(Vector3, void*))m_look_rotation.fn)(forward, m_look_rotation.info);
    return Quaternion{0, 0, 0, 1};
}

Quaternion slerp(Quaternion a, Quaternion b, float t) {
    if (!valid(m_slerp)) return b;
    return ((Quaternion (*)(Quaternion, Quaternion, float, void*))m_slerp.fn)(a, b, t, m_slerp.info);
}

Vector3 world_to_screen(void* camera, Vector3 world) {
    if (!camera || !valid(m_world_to_screen)) return v3(0, 0, -1);
    return ((Vector3 (*)(void*, Vector3, void*))m_world_to_screen.fn)(camera, world, m_world_to_screen.info);
}

void screen_size(int* w, int* h) {
    int sw = 0, sh = 0;
    if (valid(m_screen_w)) sw = ((int32_t (*)(void*))m_screen_w.fn)(m_screen_w.info);
    if (valid(m_screen_h)) sh = ((int32_t (*)(void*))m_screen_h.fn)(m_screen_h.info);
    if (sw <= 0 || sh <= 0) {
        CGRect b = UIScreen.mainScreen.bounds;
        CGFloat s = UIScreen.mainScreen.scale;
        sw = (int)(b.size.width * s);
        sh = (int)(b.size.height * s);
    }
    *w = sw; *h = sh;
}

std::vector<void*> find_objects(void* klass) {
    std::vector<void*> out;
    if (!klass) return out;

    void* type = ocd::api.class_get_type ? ocd::api.class_get_type(klass) : nullptr;
    void* type_obj = (type && ocd::api.type_get_object) ? ocd::api.type_get_object(type) : nullptr;
    if (!type_obj) return out;

    void* arr = nullptr;
    if (valid(m_find_by_type)) {
        // FindObjectsSortMode.None == 0
        arr = ((void* (*)(void*, int32_t, void*))m_find_by_type.fn)(type_obj, 0, m_find_by_type.info);
    } else if (valid(m_find_of_type)) {
        arr = ((void* (*)(void*, void*))m_find_of_type.fn)(type_obj, m_find_of_type.info);
    }
    if (!arr) return out;

    size_t n = ocd::array_count(arr);
    out.reserve(n);
    for (size_t i = 0; i < n; i++) {
        void* obj = ocd::array_at(arr, i);
        if (obj) out.push_back(obj);
    }
    return out;
}

bool project(void* camera, Vector3 world, Vector3* out) {
    if (!camera) return false;
    Vector3 s = world_to_screen(camera, world);
    if (s.z <= 0.0f) return false;             // behind the camera
    int sw, sh; screen_size(&sw, &sh);
    if (s.x < -sw * 0.25f || s.x > sw * 1.25f) return false;
    if (s.y < -sh * 0.25f || s.y > sh * 1.25f) return false;
    *out = s;
    return true;
}

} // namespace unity
