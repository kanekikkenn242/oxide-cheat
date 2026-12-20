// language: C++, file: src/settings.mm
// persisted with NSUserDefaults so the menu survives relaunches.
#include "core.h"
#include "config.h"
#import <Foundation/Foundation.h>

Settings g_settings;

namespace ocd {

static NSString* const kPrefix = @"ocd.";

static id get(NSString* key) {
    return [[NSUserDefaults standardUserDefaults] objectForKey:[kPrefix stringByAppendingString:key]];
}

void settings_load() {
    NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
    if (![d objectForKey:[kPrefix stringByAppendingString:@"loaded"]]) return;

    g_settings.esp_box          = [d boolForKey:[kPrefix stringByAppendingString:@"esp_box"]];
    g_settings.esp_line         = [d boolForKey:[kPrefix stringByAppendingString:@"esp_line"]];
    g_settings.esp_distance     = [d boolForKey:[kPrefix stringByAppendingString:@"esp_distance"]];
    g_settings.esp_health       = [d boolForKey:[kPrefix stringByAppendingString:@"esp_health"]];
    g_settings.esp_visible_only = [d boolForKey:[kPrefix stringByAppendingString:@"esp_visible"]];
    g_settings.esp_player       = [d boolForKey:[kPrefix stringByAppendingString:@"esp_player"]];
    g_settings.esp_chest        = [d boolForKey:[kPrefix stringByAppendingString:@"esp_chest"]];
    g_settings.esp_loot         = [d boolForKey:[kPrefix stringByAppendingString:@"esp_loot"]];
    g_settings.entity_dist      = [d floatForKey:[kPrefix stringByAppendingString:@"entity_dist"]];
    g_settings.aimbot           = [d boolForKey:[kPrefix stringByAppendingString:@"aimbot"]];
    g_settings.aim_fov          = [d floatForKey:[kPrefix stringByAppendingString:@"aim_fov"]];
    g_settings.aim_smooth       = [d floatForKey:[kPrefix stringByAppendingString:@"aim_smooth"]];
    g_settings.freecam          = [d boolForKey:[kPrefix stringByAppendingString:@"freecam"]];
    g_settings.freecam_speed    = [d floatForKey:[kPrefix stringByAppendingString:@"freecam_speed"]];

    if (g_settings.aim_fov < 20.0f)   g_settings.aim_fov = 140.0f;
    if (g_settings.aim_smooth < 1.0f) g_settings.aim_smooth = 7.0f;
    if (g_settings.freecam_speed < 0.5f) g_settings.freecam_speed = 6.0f;
    if (g_settings.entity_dist < 20.0f) g_settings.entity_dist = OCD_ENTITY_MAX_DIST;
}

void settings_save() {
    NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
    [d setBool:YES forKey:[kPrefix stringByAppendingString:@"loaded"]];
    [d setBool:g_settings.esp_box          forKey:[kPrefix stringByAppendingString:@"esp_box"]];
    [d setBool:g_settings.esp_line         forKey:[kPrefix stringByAppendingString:@"esp_line"]];
    [d setBool:g_settings.esp_distance     forKey:[kPrefix stringByAppendingString:@"esp_distance"]];
    [d setBool:g_settings.esp_health       forKey:[kPrefix stringByAppendingString:@"esp_health"]];
    [d setBool:g_settings.esp_visible_only forKey:[kPrefix stringByAppendingString:@"esp_visible"]];
    [d setBool:g_settings.esp_player       forKey:[kPrefix stringByAppendingString:@"esp_player"]];
    [d setBool:g_settings.esp_chest        forKey:[kPrefix stringByAppendingString:@"esp_chest"]];
    [d setBool:g_settings.esp_loot         forKey:[kPrefix stringByAppendingString:@"esp_loot"]];
    [d setFloat:g_settings.entity_dist     forKey:[kPrefix stringByAppendingString:@"entity_dist"]];
    [d setBool:g_settings.aimbot           forKey:[kPrefix stringByAppendingString:@"aimbot"]];
    [d setFloat:g_settings.aim_fov         forKey:[kPrefix stringByAppendingString:@"aim_fov"]];
    [d setFloat:g_settings.aim_smooth      forKey:[kPrefix stringByAppendingString:@"aim_smooth"]];
    [d setBool:g_settings.freecam          forKey:[kPrefix stringByAppendingString:@"freecam"]];
    [d setFloat:g_settings.freecam_speed   forKey:[kPrefix stringByAppendingString:@"freecam_speed"]];
}

} // namespace ocd
