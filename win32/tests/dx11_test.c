#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d11.h>
#include <dxgi.h>
#include <stdio.h>

typedef HRESULT (WINAPI *PFN_D3D11CreateDevice)(
    IDXGIAdapter *pAdapter,
    D3D_DRIVER_TYPE DriverType,
    HMODULE Software,
    UINT Flags,
    const D3D_FEATURE_LEVEL *pFeatureLevels,
    UINT FeatureLevels,
    UINT SDKVersion,
    ID3D11Device **ppDevice,
    D3D_FEATURE_LEVEL *pFeatureLevel,
    ID3D11DeviceContext **ppImmediateContext
);

int main(void) {
    HMODULE hD3D11 = LoadLibraryA("d3d11.dll");
    if (!hD3D11) {
        printf("ERROR: Could not load d3d11.dll (err=%lu)\n", GetLastError());
        return 1;
    }

    char dllPath[MAX_PATH] = {0};
    GetModuleFileNameA(hD3D11, dllPath, sizeof(dllPath));
    printf("Loaded d3d11.dll from: %s\n", dllPath);

    PFN_D3D11CreateDevice pCreate = (PFN_D3D11CreateDevice)GetProcAddress(hD3D11, "D3D11CreateDevice");
    if (!pCreate) {
        printf("ERROR: D3D11CreateDevice not found\n");
        return 2;
    }

    D3D_FEATURE_LEVEL levels[] = {
        D3D_FEATURE_LEVEL_11_1,
        D3D_FEATURE_LEVEL_11_0,
        D3D_FEATURE_LEVEL_10_1,
        D3D_FEATURE_LEVEL_10_0
    };
    D3D_FEATURE_LEVEL achieved = (D3D_FEATURE_LEVEL)0;
    ID3D11Device *device = NULL;
    ID3D11DeviceContext *ctx = NULL;

    HRESULT hr = pCreate(
        NULL,
        D3D_DRIVER_TYPE_HARDWARE,
        NULL,
        0,
        levels,
        4,
        D3D11_SDK_VERSION,
        &device,
        &achieved,
        &ctx
    );

    if (FAILED(hr) || !device) {
        printf("ERROR: D3D11CreateDevice failed: HRESULT=0x%08lX\n", (unsigned long)hr);
        return 3;
    }

    printf("SUCCESS: DirectX 11 Device created! FeatureLevel=0x%04X\n", (unsigned int)achieved);

    IDXGIDevice *dxgiDev = NULL;
    if (SUCCEEDED(device->lpVtbl->QueryInterface(device, &IID_IDXGIDevice, (void **)&dxgiDev)) && dxgiDev) {
        IDXGIAdapter *adapter = NULL;
        if (SUCCEEDED(dxgiDev->lpVtbl->GetAdapter(dxgiDev, &adapter)) && adapter) {
            DXGI_ADAPTER_DESC desc;
            if (SUCCEEDED(adapter->lpVtbl->GetDesc(adapter, &desc))) {
                wprintf(L"GPU Adapter: %ls (VRAM: %llu MB)\n",
                        desc.Description,
                        (unsigned long long)(desc.DedicatedVideoMemory / (1024ULL * 1024ULL)));
            }
            adapter->lpVtbl->Release(adapter);
        }
        dxgiDev->lpVtbl->Release(dxgiDev);
    }

    if (ctx) ctx->lpVtbl->Release(ctx);
    device->lpVtbl->Release(device);
    FreeLibrary(hD3D11);
    return 0;
}
