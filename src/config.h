// language: C++, file: src/config.h
// per-build knobs. everything here is filled from an Il2CppDumper pass over
// the decrypted Oxide binary. defaults are common Unity names.
#pragma once

#define OCD_VERSION "1.0.0"

// ---------------------------------------------------------------------------
// player class -- first one found wins (scanned across every loaded image)
// ---------------------------------------------------------------------------
#define OCD_PLAYER_CLASS       "Player"
#define OCD_PLAYER_CLASS_ALT_1 "PlayerController"
#define OCD_PLAYER_CLASS_ALT_2 "SurvivorPlayer"
#define OCD_PLAYER_CLASS_ALT_3 "OnlinePlayer"

// instance fields on the player class (leave "" if the build does not have it)
#define OCD_FIELD_HEALTH     "health"
#define OCD_FIELD_MAX_HEALTH "maxHealth"
#define OCD_FIELD_IS_LOCAL   "isLocal"
#define OCD_FIELD_IS_DEAD    "isDead"

// eye-to-crown offset in metres, used for the esp head anchor + aim bone
#define OCD_HEAD_HEIGHT 1.55f

// ---------------------------------------------------------------------------
// optional camera controller hook. when resolved, the game's LateUpdate is
// wrapped so aimbot/freecam write the camera after the game touches it.
// set both to "" to force pure displaylink polling mode.
// ---------------------------------------------------------------------------
#define OCD_CAMERA_CLASS  "CameraController"
#define OCD_CAMERA_METHOD "LateUpdate"

// FieldInfo::offset fallback when il2cpp_field_get_offset is not exported.
// FieldInfo = { type*, name*, parent*, int32 offset, uint32 token } -> 0x18
#define OCD_FIELDINFO_OFFSET 0x18
