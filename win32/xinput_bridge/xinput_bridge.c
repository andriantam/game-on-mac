#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <string.h>
#include "shm_protocol.h"

/* Standard XInput structures & constants */
#ifndef ERROR_DEVICE_NOT_CONNECTED
#define ERROR_DEVICE_NOT_CONNECTED 1167L
#endif
#ifndef ERROR_EMPTY
#define ERROR_EMPTY 4306L
#endif

#define XINPUT_DEVTYPE_GAMEPAD          0x01
#define XINPUT_DEVSUBTYPE_GAMEPAD       0x01
#define XINPUT_CAPS_FFB_SUPPORTED       0x0001
#define BATTERY_TYPE_WIRED              0x01
#define BATTERY_LEVEL_FULL              0x03

typedef struct _XINPUT_GAMEPAD {
    WORD  wButtons;
    BYTE  bLeftTrigger;
    BYTE  bRightTrigger;
    SHORT sThumbLX;
    SHORT sThumbLY;
    SHORT sThumbRX;
    SHORT sThumbRY;
} XINPUT_GAMEPAD;

typedef struct _XINPUT_STATE {
    DWORD          dwPacketNumber;
    XINPUT_GAMEPAD Gamepad;
} XINPUT_STATE;

typedef struct _XINPUT_VIBRATION {
    WORD wLeftMotorSpeed;
    WORD wRightMotorSpeed;
} XINPUT_VIBRATION;

typedef struct _XINPUT_CAPABILITIES {
    BYTE             Type;
    BYTE             SubType;
    WORD             Flags;
    XINPUT_GAMEPAD   Gamepad;
    XINPUT_VIBRATION Vibration;
} XINPUT_CAPABILITIES;

typedef struct _XINPUT_BATTERY_INFORMATION {
    BYTE BatteryType;
    BYTE BatteryLevel;
} XINPUT_BATTERY_INFORMATION;

typedef struct _XINPUT_KEYSTROKE {
    WORD  VirtualKey;
    WCHAR Unicode;
    WORD  Flags;
    BYTE  UserIndex;
    BYTE  HidCode;
} XINPUT_KEYSTROKE;

/* Global SHM state */
static HANDLE g_file_handle = INVALID_HANDLE_VALUE;
static HANDLE g_map_handle = NULL;
static volatile WinEmuXInputSHM *g_shm = NULL;
static BOOL g_xinput_enabled = TRUE;
static DWORD g_last_open_attempt = 0;
static CRITICAL_SECTION g_lock;
static BOOL g_lock_init = FALSE;

static void ensure_lock(void) {
    if (!g_lock_init) {
        InitializeCriticalSection(&g_lock);
        g_lock_init = TRUE;
    }
}

static void close_shm_locked(void) {
    if (g_shm) {
        UnmapViewOfFile((LPCVOID)g_shm);
        g_shm = NULL;
    }
    if (g_map_handle) {
        CloseHandle(g_map_handle);
        g_map_handle = NULL;
    }
    if (g_file_handle != INVALID_HANDLE_VALUE) {
        CloseHandle(g_file_handle);
        g_file_handle = INVALID_HANDLE_VALUE;
    }
}

static volatile WinEmuXInputSHM *get_shm(void) {
    if (g_shm != NULL) {
        if (g_shm->magic == WINEMU_XINPUT_MAGIC && g_shm->version == WINEMU_XINPUT_VERSION) {
            return g_shm;
        }
    }

    ensure_lock();
    EnterCriticalSection(&g_lock);

    if (g_shm != NULL && g_shm->magic == WINEMU_XINPUT_MAGIC) {
        LeaveCriticalSection(&g_lock);
        return g_shm;
    }

    DWORD now = GetTickCount();
    if (g_last_open_attempt != 0 && (now - g_last_open_attempt) < 250) {
        LeaveCriticalSection(&g_lock);
        return NULL;
    }
    g_last_open_attempt = now;

    close_shm_locked();

    char path[MAX_PATH];
    DWORD len = GetEnvironmentVariableA("WINEMU_XINPUT_SHM", path, sizeof(path));
    if (len == 0 || len >= sizeof(path)) {
        lstrcpynA(path, "C:\\winemu_xinput.shm", sizeof(path));
    }

    HANDLE hFile = CreateFileA(
        path,
        GENERIC_READ | GENERIC_WRITE,
        FILE_SHARE_READ | FILE_SHARE_WRITE,
        NULL,
        OPEN_EXISTING,
        FILE_ATTRIBUTE_NORMAL,
        NULL
    );

    if (hFile == INVALID_HANDLE_VALUE) {
        /* Try read-only fallback in case of restricted permissions */
        hFile = CreateFileA(
            path,
            GENERIC_READ,
            FILE_SHARE_READ | FILE_SHARE_WRITE,
            NULL,
            OPEN_EXISTING,
            FILE_ATTRIBUTE_NORMAL,
            NULL
        );
        if (hFile == INVALID_HANDLE_VALUE) {
            LeaveCriticalSection(&g_lock);
            return NULL;
        }
        HANDLE hMap = CreateFileMappingA(hFile, NULL, PAGE_READONLY, 0, sizeof(WinEmuXInputSHM), NULL);
        if (!hMap) {
            CloseHandle(hFile);
            LeaveCriticalSection(&g_lock);
            return NULL;
        }
        void *view = MapViewOfFile(hMap, FILE_MAP_READ, 0, 0, sizeof(WinEmuXInputSHM));
        if (!view) {
            CloseHandle(hMap);
            CloseHandle(hFile);
            LeaveCriticalSection(&g_lock);
            return NULL;
        }
        g_file_handle = hFile;
        g_map_handle = hMap;
        g_shm = (volatile WinEmuXInputSHM *)view;
        LeaveCriticalSection(&g_lock);
        return g_shm;
    }

    HANDLE hMap = CreateFileMappingA(hFile, NULL, PAGE_READWRITE, 0, sizeof(WinEmuXInputSHM), NULL);
    if (!hMap) {
        CloseHandle(hFile);
        LeaveCriticalSection(&g_lock);
        return NULL;
    }

    void *view = MapViewOfFile(hMap, FILE_MAP_ALL_ACCESS, 0, 0, sizeof(WinEmuXInputSHM));
    if (!view) {
        CloseHandle(hMap);
        CloseHandle(hFile);
        LeaveCriticalSection(&g_lock);
        return NULL;
    }

    g_file_handle = hFile;
    g_map_handle = hMap;
    g_shm = (volatile WinEmuXInputSHM *)view;

    LeaveCriticalSection(&g_lock);
    return g_shm;
}

static DWORD read_state_internal(DWORD dwUserIndex, XINPUT_STATE *pState, BOOL include_guide) {
    if (!pState) {
        return ERROR_BAD_ARGUMENTS;
    }
    if (dwUserIndex >= WINEMU_MAX_SLOTS) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }

    volatile WinEmuXInputSHM *shm = get_shm();
    if (!shm || !shm->enabled) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }

    volatile WinEmuXInputSlot *slot = &shm->slots[dwUserIndex];
    if (!slot->connected) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }

    if (!g_xinput_enabled) {
        memset(pState, 0, sizeof(XINPUT_STATE));
        pState->dwPacketNumber = slot->packet_number;
        return ERROR_SUCCESS;
    }

    WORD buttons = slot->buttons;
    if (!include_guide) {
        buttons &= (WORD)(~WINEMU_GAMEPAD_GUIDE);
    }

    pState->dwPacketNumber        = slot->packet_number;
    pState->Gamepad.wButtons      = buttons;
    pState->Gamepad.bLeftTrigger  = slot->left_trigger;
    pState->Gamepad.bRightTrigger = slot->right_trigger;
    pState->Gamepad.sThumbLX      = slot->thumb_lx;
    pState->Gamepad.sThumbLY      = slot->thumb_ly;
    pState->Gamepad.sThumbRX      = slot->thumb_rx;
    pState->Gamepad.sThumbRY      = slot->thumb_ry;

    return ERROR_SUCCESS;
}

DWORD WINAPI XInputGetState(DWORD dwUserIndex, XINPUT_STATE *pState) {
    return read_state_internal(dwUserIndex, pState, FALSE);
}

DWORD WINAPI XInputGetStateEx(DWORD dwUserIndex, XINPUT_STATE *pState) {
    return read_state_internal(dwUserIndex, pState, TRUE);
}

DWORD WINAPI XInputSetState(DWORD dwUserIndex, XINPUT_VIBRATION *pVibration) {
    if (!pVibration) {
        return ERROR_BAD_ARGUMENTS;
    }
    if (dwUserIndex >= WINEMU_MAX_SLOTS) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }

    volatile WinEmuXInputSHM *shm = get_shm();
    if (!shm || !shm->enabled) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }

    volatile WinEmuXInputSlot *slot = &shm->slots[dwUserIndex];
    if (!slot->connected) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }

    if (g_xinput_enabled) {
        slot->rumble_left  = pVibration->wLeftMotorSpeed;
        slot->rumble_right = pVibration->wRightMotorSpeed;
    } else {
        slot->rumble_left  = 0;
        slot->rumble_right = 0;
    }
    slot->rumble_seq = slot->rumble_seq + 1;

    return ERROR_SUCCESS;
}

DWORD WINAPI XInputGetCapabilities(DWORD dwUserIndex, DWORD dwFlags, XINPUT_CAPABILITIES *pCapabilities) {
    (void)dwFlags;
    if (!pCapabilities) {
        return ERROR_BAD_ARGUMENTS;
    }
    if (dwUserIndex >= WINEMU_MAX_SLOTS) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }

    volatile WinEmuXInputSHM *shm = get_shm();
    if (!shm || !shm->enabled || !shm->slots[dwUserIndex].connected) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }

    memset(pCapabilities, 0, sizeof(XINPUT_CAPABILITIES));
    pCapabilities->Type    = XINPUT_DEVTYPE_GAMEPAD;
    pCapabilities->SubType = XINPUT_DEVSUBTYPE_GAMEPAD;
    pCapabilities->Flags   = XINPUT_CAPS_FFB_SUPPORTED;

    pCapabilities->Gamepad.wButtons      = 0xF3FF;
    pCapabilities->Gamepad.bLeftTrigger  = 0xFF;
    pCapabilities->Gamepad.bRightTrigger = 0xFF;
    pCapabilities->Gamepad.sThumbLX      = (SHORT)0xFFC0;
    pCapabilities->Gamepad.sThumbLY      = (SHORT)0xFFC0;
    pCapabilities->Gamepad.sThumbRX      = (SHORT)0xFFC0;
    pCapabilities->Gamepad.sThumbRY      = (SHORT)0xFFC0;
    pCapabilities->Vibration.wLeftMotorSpeed  = 0xFFFF;
    pCapabilities->Vibration.wRightMotorSpeed = 0xFFFF;

    return ERROR_SUCCESS;
}

void WINAPI XInputEnable(BOOL enable) {
    g_xinput_enabled = enable ? TRUE : FALSE;
    if (!g_xinput_enabled && g_shm && g_shm->enabled) {
        for (int i = 0; i < WINEMU_MAX_SLOTS; i++) {
            g_shm->slots[i].rumble_left = 0;
            g_shm->slots[i].rumble_right = 0;
            g_shm->slots[i].rumble_seq = g_shm->slots[i].rumble_seq + 1;
        }
    }
}

DWORD WINAPI XInputGetDSoundAudioDeviceGuids(DWORD dwUserIndex, GUID *pDSoundRenderGuid, GUID *pDSoundCaptureGuid) {
    if (dwUserIndex >= WINEMU_MAX_SLOTS) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }
    volatile WinEmuXInputSHM *shm = get_shm();
    if (!shm || !shm->enabled || !shm->slots[dwUserIndex].connected) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }
    if (pDSoundRenderGuid) {
        memset(pDSoundRenderGuid, 0, sizeof(GUID));
    }
    if (pDSoundCaptureGuid) {
        memset(pDSoundCaptureGuid, 0, sizeof(GUID));
    }
    return ERROR_SUCCESS;
}

DWORD WINAPI XInputGetAudioDeviceIds(DWORD dwUserIndex, LPWSTR pRenderDeviceId, UINT *pRenderCount, LPWSTR pCaptureDeviceId, UINT *pCaptureCount) {
    if (dwUserIndex >= WINEMU_MAX_SLOTS) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }
    volatile WinEmuXInputSHM *shm = get_shm();
    if (!shm || !shm->enabled || !shm->slots[dwUserIndex].connected) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }
    if (pRenderDeviceId && pRenderCount && *pRenderCount > 0) {
        pRenderDeviceId[0] = 0;
        *pRenderCount = 1;
    }
    if (pCaptureDeviceId && pCaptureCount && *pCaptureCount > 0) {
        pCaptureDeviceId[0] = 0;
        *pCaptureCount = 1;
    }
    return ERROR_SUCCESS;
}

DWORD WINAPI XInputGetBatteryInformation(DWORD dwUserIndex, BYTE devType, XINPUT_BATTERY_INFORMATION *pBatteryInformation) {
    (void)devType;
    if (!pBatteryInformation) {
        return ERROR_BAD_ARGUMENTS;
    }
    if (dwUserIndex >= WINEMU_MAX_SLOTS) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }
    volatile WinEmuXInputSHM *shm = get_shm();
    if (!shm || !shm->enabled || !shm->slots[dwUserIndex].connected) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }
    pBatteryInformation->BatteryType  = BATTERY_TYPE_WIRED;
    pBatteryInformation->BatteryLevel = BATTERY_LEVEL_FULL;
    return ERROR_SUCCESS;
}

DWORD WINAPI XInputGetKeystroke(DWORD dwUserIndex, DWORD dwReserved, XINPUT_KEYSTROKE *pKeystroke) {
    (void)dwReserved;
    (void)pKeystroke;
    if (dwUserIndex >= WINEMU_MAX_SLOTS && dwUserIndex != 0xFF) {
        return ERROR_DEVICE_NOT_CONNECTED;
    }
    return ERROR_EMPTY;
}

DWORD WINAPI XInputWaitForGuideButton(DWORD dwUserIndex, DWORD dwFlag, LPVOID pVoid) {
    (void)dwUserIndex;
    (void)dwFlag;
    (void)pVoid;
    return ERROR_SUCCESS;
}

DWORD WINAPI XInputCancelGuideButtonWait(DWORD dwUserIndex) {
    (void)dwUserIndex;
    return ERROR_SUCCESS;
}

DWORD WINAPI XInputPowerOffController(DWORD dwUserIndex) {
    (void)dwUserIndex;
    return ERROR_SUCCESS;
}

BOOL WINAPI DllMain(HINSTANCE hinstDLL, DWORD fdwReason, LPVOID lpvReserved) {
    (void)hinstDLL;
    (void)lpvReserved;
    if (fdwReason == DLL_PROCESS_ATTACH) {
        ensure_lock();
        DisableThreadLibraryCalls(hinstDLL);
    } else if (fdwReason == DLL_PROCESS_DETACH) {
        if (g_lock_init) {
            EnterCriticalSection(&g_lock);
            close_shm_locked();
            LeaveCriticalSection(&g_lock);
            DeleteCriticalSection(&g_lock);
            g_lock_init = FALSE;
        }
    }
    return TRUE;
}
