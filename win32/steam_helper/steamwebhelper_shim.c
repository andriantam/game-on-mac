#define UNICODE
#define _UNICODE
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <wchar.h>
#include <stdlib.h>

int WINAPI wWinMain(HINSTANCE hInst, HINSTANCE hPrev, LPWSTR lpCmdLine, int nCmdShow) {
    (void)hInst; (void)hPrev; (void)nCmdShow;

    wchar_t exePath[MAX_PATH];
    DWORD len = GetModuleFileNameW(NULL, exePath, MAX_PATH);
    if (len == 0 || len >= MAX_PATH) return 1;

    wchar_t *slash = wcsrchr(exePath, L'\\');
    if (!slash) return 1;
    *(slash + 1) = L'\0';

    wchar_t realExe[MAX_PATH];
    swprintf(realExe, MAX_PATH, L"%lssteamwebhelper_real.exe", exePath);

    /* Only inject --in-process-gpu on the main browser process (not child --type= processes) */
    int isChild = (lpCmdLine && wcsstr(lpCmdLine, L"--type=") != NULL);
    const wchar_t *extra = isChild ? L"" : L" --in-process-gpu --disable-gpu-sandbox";

    size_t cmdLen = wcslen(realExe) + (lpCmdLine ? wcslen(lpCmdLine) : 0) + wcslen(extra) + 16;
    wchar_t *fullCmd = (wchar_t *)calloc(cmdLen, sizeof(wchar_t));
    if (!fullCmd) return 1;

    swprintf(fullCmd, cmdLen, L"\"%ls\" %ls%ls", realExe, lpCmdLine ? lpCmdLine : L"", extra);

    STARTUPINFOW si;
    PROCESS_INFORMATION pi;
    ZeroMemory(&si, sizeof(si));
    ZeroMemory(&pi, sizeof(pi));
    si.cb = sizeof(si);

    BOOL ok = CreateProcessW(
        realExe,
        fullCmd,
        NULL,
        NULL,
        TRUE,
        0,
        NULL,
        NULL,
        &si,
        &pi
    );

    free(fullCmd);
    if (!ok) return (int)GetLastError();

    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD exitCode = 0;
    GetExitCodeProcess(pi.hProcess, &exitCode);
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return (int)exitCode;
}
