#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

typedef struct {
    WORD  wButtons;
    BYTE  bLeftTrigger;
    BYTE  bRightTrigger;
    SHORT sThumbLX;
    SHORT sThumbLY;
    SHORT sThumbRX;
    SHORT sThumbRY;
} XINPUT_GAMEPAD_T;

typedef struct {
    DWORD            dwPacketNumber;
    XINPUT_GAMEPAD_T Gamepad;
} XINPUT_STATE_T;

typedef DWORD (WINAPI *PFN_XInputGetState)(DWORD, XINPUT_STATE_T *);

static void format_buttons(WORD b, char *out, size_t cap) {
    out[0] = '\0';
    struct { WORD mask; const char *name; } map[] = {
        { 0x1000, "A" }, { 0x2000, "B" }, { 0x4000, "X" }, { 0x8000, "Y" },
        { 0x0100, "LB" }, { 0x0200, "RB" },
        { 0x0010, "START" }, { 0x0020, "BACK" },
        { 0x0040, "LS" }, { 0x0080, "RS" },
        { 0x0001, "UP" }, { 0x0002, "DOWN" }, { 0x0004, "LEFT" }, { 0x0008, "RIGHT" },
    };
    int first = 1;
    for (size_t i = 0; i < sizeof(map)/sizeof(map[0]); i++) {
        if (b & map[i].mask) {
            if (!first && strlen(out) + 2 < cap) strcat(out, "+");
            if (strlen(out) + strlen(map[i].name) + 1 < cap) strcat(out, map[i].name);
            first = 0;
        }
    }
    if (first) snprintf(out, cap, "NONE");
}

int main(int argc, char **argv) {
    int watch = 0;
    int max_iters = 1;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--watch") == 0) {
            watch = 1;
            max_iters = 300; /* ~15s at 50ms */
        }
    }

    HMODULE hMod = LoadLibraryA("xinput1_4.dll");
    const char *loadedName = "xinput1_4.dll";
    if (!hMod) {
        hMod = LoadLibraryA("xinput1_3.dll");
        loadedName = "xinput1_3.dll";
    }
    if (!hMod) {
        printf("ERROR: Failed to load xinput1_4.dll or xinput1_3.dll (err=%lu)\n", GetLastError());
        return 1;
    }

    PFN_XInputGetState pGetState = (PFN_XInputGetState)GetProcAddress(hMod, "XInputGetState");
    if (!pGetState) {
        printf("ERROR: XInputGetState export not found in %s\n", loadedName);
        return 2;
    }

    printf("MacWinShell XInput Test loaded %s\n", loadedName);
    fflush(stdout);

    int connected_any = 0;
    for (int iter = 0; iter < max_iters; iter++) {
        for (DWORD slot = 0; slot < 4; slot++) {
            XINPUT_STATE_T st;
            memset(&st, 0, sizeof(st));
            DWORD res = pGetState(slot, &st);
            if (res == ERROR_SUCCESS) {
                connected_any = 1;
                char btns[128];
                format_buttons(st.Gamepad.wButtons, btns, sizeof(btns));
                printf("SLOT %lu: CONNECTED pkt=%lu buttons=0x%04X(%s) LT=%u RT=%u LX=%d LY=%d RX=%d RY=%d\n",
                       slot,
                       (unsigned long)st.dwPacketNumber,
                       (unsigned int)st.Gamepad.wButtons,
                       btns,
                       (unsigned int)st.Gamepad.bLeftTrigger,
                       (unsigned int)st.Gamepad.bRightTrigger,
                       (int)st.Gamepad.sThumbLX,
                       (int)st.Gamepad.sThumbLY,
                       (int)st.Gamepad.sThumbRX,
                       (int)st.Gamepad.sThumbRY);
                fflush(stdout);
            }
        }
        if (!watch) break;
        Sleep(50);
    }

    if (!connected_any) {
        printf("NO_CONTROLLERS_CONNECTED\n");
        fflush(stdout);
    }

    FreeLibrary(hMod);
    return connected_any ? 0 : 3;
}
