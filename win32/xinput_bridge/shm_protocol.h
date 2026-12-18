#ifndef WINEMU_SHM_PROTOCOL_H
#define WINEMU_SHM_PROTOCOL_H

#include <stdint.h>

#define WINEMU_XINPUT_MAGIC   0x58494E50u /* 'XINP' */
#define WINEMU_XINPUT_VERSION 1u
#define WINEMU_MAX_SLOTS      4

/* Standard XInput button bitmasks (identical to xinput.h) */
#define WINEMU_GAMEPAD_DPAD_UP        0x0001
#define WINEMU_GAMEPAD_DPAD_DOWN      0x0002
#define WINEMU_GAMEPAD_DPAD_LEFT      0x0004
#define WINEMU_GAMEPAD_DPAD_RIGHT     0x0008
#define WINEMU_GAMEPAD_START          0x0010
#define WINEMU_GAMEPAD_BACK           0x0020
#define WINEMU_GAMEPAD_LEFT_THUMB     0x0040
#define WINEMU_GAMEPAD_RIGHT_THUMB    0x0080
#define WINEMU_GAMEPAD_LEFT_SHOULDER  0x0100
#define WINEMU_GAMEPAD_RIGHT_SHOULDER 0x0200
#define WINEMU_GAMEPAD_GUIDE          0x0400
#define WINEMU_GAMEPAD_A              0x1000
#define WINEMU_GAMEPAD_B              0x2000
#define WINEMU_GAMEPAD_X              0x4000
#define WINEMU_GAMEPAD_Y              0x8000

/* Naturally aligned 32-byte per-controller slot */
typedef struct {
    uint32_t packet_number;   /* offset 0  */
    uint16_t buttons;         /* offset 4  */
    uint8_t  left_trigger;    /* offset 6  */
    uint8_t  right_trigger;   /* offset 7  */
    int16_t  thumb_lx;        /* offset 8  */
    int16_t  thumb_ly;        /* offset 10 */
    int16_t  thumb_rx;        /* offset 12 */
    int16_t  thumb_ry;        /* offset 14 */
    uint8_t  connected;       /* offset 16 (0 = disconnected, 1 = connected) */
    uint8_t  controller_type; /* offset 17 (1 = Xbox 360 gamepad) */
    uint16_t rumble_left;     /* offset 18 (0..65535, written by Windows app) */
    uint16_t rumble_right;    /* offset 20 (0..65535, written by Windows app) */
    uint16_t reserved0;       /* offset 22 */
    uint32_t rumble_seq;      /* offset 24 (incremented on XInputSetState) */
    uint32_t reserved1;       /* offset 28 */
} WinEmuXInputSlot;

/* Naturally aligned 160-byte shared memory layout */
typedef struct {
    uint32_t magic;           /* offset 0  */
    uint32_t version;         /* offset 4  */
    uint8_t  enabled;         /* offset 8  (1 = bridge active) */
    uint8_t  slot_count;      /* offset 9  (WINEMU_MAX_SLOTS) */
    uint16_t flags;           /* offset 10 */
    uint32_t host_heartbeat;  /* offset 12 */
    uint8_t  reserved[16];    /* offset 16..31 */
    WinEmuXInputSlot slots[WINEMU_MAX_SLOTS]; /* offset 32..159 */
} WinEmuXInputSHM;

#endif /* WINEMU_SHM_PROTOCOL_H */
