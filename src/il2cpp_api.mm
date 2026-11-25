// language: C++, file: src/il2cpp_api.mm
// dlsym on RTLD_DEFAULT first, UnityFramework handle as fallback. iOS builds
// statically link libil2cpp but keep the il2cpp_* exports live.
#include "il2cpp_api.h"
#include "config.h"
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <cstring>
#include <cstdio>
#include <string>
#include <unordered_map>

namespace ocd {

Il2CppApi api{};

static void* g_unity_handle = nullptr;
static std::unordered_map<std::string, void*> g_class_cache;

static void* sym(const char* name) {
    void* p = dlsym(RTLD_DEFAULT, name);
    if (p) return p;

    if (!g_unity_handle) {
        g_unity_handle = dlopen("@executable_path/Frameworks/UnityFramework.framework/UnityFramework", RTLD_LAZY);
        if (!g_unity_handle) g_unity_handle = dlopen("UnityFramework", RTLD_LAZY);
    }
    if (g_unity_handle) p = dlsym(g_unity_handle, name);
    return p;
}

bool il2cpp_ready() {
    if (!api.domain_get) {
        api.domain_get                  = (void* (*)())sym("il2cpp_domain_get");
        api.domain_get_assemblies       = (const void** (*)(void*, size_t*))sym("il2cpp_domain_get_assemblies");
        api.assembly_get_image          = (void* (*)(const void*))sym("il2cpp_assembly_get_image");
        api.class_from_name             = (void* (*)(void*, const char*, const char*))sym("il2cpp_class_from_name");
        api.class_get_name              = (const char* (*)(void*))sym("il2cpp_class_get_name");
        api.class_get_method_from_name  = (void* (*)(void*, const char*, int))sym("il2cpp_class_get_method_from_name");
        api.class_get_field_from_name   = (void* (*)(void*, const char*))sym("il2cpp_class_get_field_from_name");
        api.class_get_methods           = (void* (*)(void*, void**))sym("il2cpp_class_get_methods");
        api.method_get_name             = (const char* (*)(void*))sym("il2cpp_method_get_name");
        api.field_get_name              = (const char* (*)(void*))sym("il2cpp_field_get_name");
        api.class_get_type              = (void* (*)(void*))sym("il2cpp_class_get_type");
        api.type_get_object             = (void* (*)(void*))sym("il2cpp_type_get_object");
        api.thread_attach               = (void* (*)(void*))sym("il2cpp_thread_attach");
        api.image_get_class_count       = (size_t (*)(void*))sym("il2cpp_image_get_class_count");
        api.image_get_class             = (void* (*)(void*, size_t))sym("il2cpp_image_get_class");
        api.field_get_offset            = (int32_t (*)(void*))sym("il2cpp_field_get_offset");

        if (!api.domain_get || !api.domain_get_assemblies || !api.assembly_get_image)
            return false;
    }

    void* domain = api.domain_get();
    if (!domain) return false;

    static bool attached = false;
    if (!attached && api.thread_attach) {
        api.thread_attach(domain);
        attached = true;
    }
    return true;
}

void for_each_class(const std::function<void(void*)>& fn) {
    if (!il2cpp_ready()) return;
    size_t n = 0;
    const void** asms = api.domain_get_assemblies(api.domain_get(), &n);
    if (!asms) return;

    for (size_t i = 0; i < n; i++) {
        void* image = api.assembly_get_image(asms[i]);
        if (!image) continue;

        if (api.image_get_class_count && api.image_get_class) {
            size_t count = api.image_get_class_count(image);
            for (size_t c = 0; c < count; c++)
                fn(api.image_get_class(image, c));
        } else {
            fn(api.class_from_name(image, "", ""));
        }
    }
}

void* find_class(const char* name) {
    if (!name || !name[0]) return nullptr;
    auto it = g_class_cache.find(name);
    if (it != g_class_cache.end()) return it->second;

    void* found = nullptr;
    for_each_class([&](void* klass) {
        if (found || !klass) return;
        const char* cn = api.class_get_name(klass);
        if (cn && strcmp(cn, name) == 0) found = klass;
    });

    // last resort: empty namespace lookup in every image
    if (!found && api.class_from_name) {
        size_t n = 0;
        const void** asms = api.domain_get_assemblies(api.domain_get(), &n);
        for (size_t i = 0; !found && asms && i < n; i++) {
            void* image = api.assembly_get_image(asms[i]);
            if (image) found = api.class_from_name(image, "", name);
        }
    }

    // cache hits only -- misses must stay retryable while the game loads images
    if (found) g_class_cache[name] = found;
    return found;
}

void* find_class_any(const char* const* names, int count) {
    for (int i = 0; i < count; i++) {
        if (!names[i] || !names[i][0]) continue;
        void* k = find_class(names[i]);
        if (k) return k;
    }
    return nullptr;
}

void* find_method(void* klass, const char* name, int argc) {
    if (!klass || !name || !name[0] || !api.class_get_method_from_name) return nullptr;
    return api.class_get_method_from_name(klass, name, argc);
}

void* find_field(void* klass, const char* name) {
    if (!klass || !name || !name[0] || !api.class_get_field_from_name) return nullptr;
    return api.class_get_field_from_name(klass, name);
}

int field_offset(void* field) {
    if (!field) return -1;
    if (api.field_get_offset) return api.field_get_offset(field);
    return *(int32_t*)((char*)field + OCD_FIELDINFO_OFFSET);
}

size_t array_count(void* array) {
    if (!array) return 0;
    return *(uint32_t*)((char*)array + 0x18);
}

void* array_at(void* array, size_t index) {
    if (!array || index >= array_count(array)) return nullptr;
    return *(void**)((char*)array + 0x20 + index * 8);
}

} // namespace ocd
