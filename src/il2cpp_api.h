// language: C++, file: src/il2cpp_api.h
// minimal libil2cpp runtime binding, resolved with dlsym at boot.
#pragma once
#include <cstddef>
#include <cstdint>
#include <functional>

namespace ocd {

struct Il2CppApi {
    void*        (*domain_get)();
    const void** (*domain_get_assemblies)(void* domain, size_t* count);
    void*        (*assembly_get_image)(const void* assembly);
    void*        (*class_from_name)(void* image, const char* ns, const char* name);
    const char*  (*class_get_name)(void* klass);
    void*        (*class_get_method_from_name)(void* klass, const char* name, int argc);
    void*        (*class_get_field_from_name)(void* klass, const char* field);
    void*        (*class_get_methods)(void* klass, void** iter);
    const char*  (*method_get_name)(void* method);
    const char*  (*field_get_name)(void* field);
    void*        (*class_get_type)(void* klass);
    void*        (*type_get_object)(void* type);
    void*        (*thread_attach)(void* domain);
    size_t       (*image_get_class_count)(void* image);
    void*        (*image_get_class)(void* image, size_t index);
    int32_t      (*field_get_offset)(void* field);
};

extern Il2CppApi api;

bool  il2cpp_ready();                       // resolve API + attach the thread
void* find_class(const char* name);         // name match across every image
void* find_class_any(const char* const* names, int count);
void* find_method(void* klass, const char* name, int argc);  // MethodInfo*
void* find_field(void* klass, const char* name);
int   field_offset(void* field);

size_t array_count(void* array);
void*  array_at(void* array, size_t index);

// class iteration for diagnostics
void for_each_class(const std::function<void(void* klass)>& fn);

} // namespace ocd
