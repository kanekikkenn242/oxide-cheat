// language: C++, file: src/dump.mm
// build-derivation helper. logs candidate classes and every member of the
// resolved player class, then writes the same to Documents/ocd_dump.txt.
#include "core.h"
#include "config.h"
#include "il2cpp_api.h"
#import <Foundation/Foundation.h>
#include <cstring>
#include <cstdio>
#include <string>
#include <vector>

void ocd_dump_classes() {
    if (!ocd::il2cpp_ready()) {
        NSLog(@"[OCD] dump: il2cpp not ready");
        return;
    }

    static const char* needles[] = { "Player", "Character", "Pawn", "Survivor", "Entity", "Camera",
                                     "Chest", "Crate", "Airdrop", "Supply", "Loot", "Pickup",
                                     "Drop", "Item", "Box" };

    std::string out = "===== OCD class dump =====\n";
    std::vector<std::string> candidates;

    ocd::for_each_class([&](void* klass) {
        if (!klass) return;
        const char* name = ocd::api.class_get_name ? ocd::api.class_get_name(klass) : nullptr;
        if (!name || !name[0]) return;
        for (const char* n : needles) {
            if (strstr(name, n)) { candidates.emplace_back(name); return; }
        }
    });

    out += "candidates:\n";
    for (const auto& c : candidates) out += "  " + c + "\n";
    out += "\nentity esp own class search: chest keywords (chest/crate/airdrop/supplybox), "
           "loot keywords (loot/pickup/droppeditem/worlditem/dropitem)\n";

    static const char* player_names[] = { OCD_PLAYER_CLASS, OCD_PLAYER_CLASS_ALT_1,
                                          OCD_PLAYER_CLASS_ALT_2, OCD_PLAYER_CLASS_ALT_3 };
    void* player = ocd::find_class_any(player_names, 4);

    if (player) {
        out += "\nplayer class resolved: ";
        out += ocd::api.class_get_name ? ocd::api.class_get_name(player) : OCD_PLAYER_CLASS;
        out += "\nfields:\n";

        if (ocd::api.class_get_field_from_name) {
            // no field iterator bound -- probe the configured names plus common ones
            const char* fields[] = { OCD_FIELD_HEALTH, OCD_FIELD_MAX_HEALTH, OCD_FIELD_IS_LOCAL,
                                     OCD_FIELD_IS_DEAD, "hp", "maxHp", "Health", "IsLocal",
                                     "isMine", "photonView", "view", "playerName", "nickname" };
            for (const char* f : fields) {
                void* fi = ocd::find_field(player, f);
                if (!fi) continue;
                char line[256];
                snprintf(line, sizeof(line), "  %-16s offset=0x%X\n", f, ocd::field_offset(fi));
                out += line;
            }
        }

        out += "methods:\n";
        void* iter = nullptr;
        if (ocd::api.class_get_methods && ocd::api.method_get_name) {
            int guard = 0;
            while (guard++ < 512) {
                void* m = ocd::api.class_get_methods(player, &iter);
                if (!m) break;
                const char* mn = ocd::api.method_get_name(m);
                if (mn) { out += "  "; out += mn; out += "\n"; }
            }
        }
    } else {
        out += "\nplayer class NOT resolved -- adjust src/config.h\n";
    }

    NSLog(@"[OCD] %s", out.c_str());

    NSArray* dirs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    if (dirs.count > 0) {
        NSString* path = [dirs.firstObject stringByAppendingPathComponent:@"ocd_dump.txt"];
        [[NSString stringWithUTF8String:out.c_str()] writeToFile:path
                                                      atomically:YES
                                                        encoding:NSUTF8StringEncoding
                                                           error:nil];
        NSLog(@"[OCD] dump written: %@", path);
    }
}
