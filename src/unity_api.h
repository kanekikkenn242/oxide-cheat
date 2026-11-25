// language: C++, file: src/unity_api.h
// UnityEngine surface: direct method-pointer calls with the IL2CPP trailing
// MethodInfo argument. resolved by class/method name, never by RVA.
#pragma once
#include "core.h"
#include <vector>

namespace unity {

bool init();

void*     camera_main();
void*     get_transform(void* component);
Vector3   get_position(void* transform);
void      set_position(void* transform, Vector3 p);
Quaternion get_rotation(void* transform);
void      set_rotation(void* transform, Quaternion q);

Quaternion look_rotation(Vector3 forward);
Quaternion slerp(Quaternion a, Quaternion b, float t);
Vector3   world_to_screen(void* camera, Vector3 world);

void   screen_size(int* w, int* h);          // Unity Screen.width/height
std::vector<void*> find_objects(void* klass);

// convenience projection into unity screen space; false when behind/off-screen
bool project(void* camera, Vector3 world, Vector3* out);

} // namespace unity
