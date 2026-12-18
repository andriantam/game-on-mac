#include <stdint.h>
#include <string.h>
#include <dlfcn.h>

typedef struct VkBaseInStructure {
    int32_t sType;
    const struct VkBaseInStructure *pNext;
} VkBaseInStructure;

typedef struct {
    int32_t sType;
    const void *pNext;
    uint32_t flags;
    uint64_t size;
    uint32_t usage;
    int32_t sharingMode;
    uint32_t queueFamilyIndexCount;
    const uint32_t *pQueueFamilyIndices;
} VkBufferCreateInfo;

typedef struct {
    int32_t sType;
    const void *pNext;
    uint32_t flags;
    int32_t imageType;
    int32_t format;
    uint32_t extent[3];
    uint32_t mipLevels;
    uint32_t arrayLayers;
    uint32_t samples;
    int32_t tiling;
    uint32_t usage;
    int32_t sharingMode;
    uint32_t queueFamilyIndexCount;
    const uint32_t *pQueueFamilyIndices;
    int32_t initialLayout;
} VkImageCreateInfo;

#define VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_BUFFER_CREATE_INFO 1000072000
#define VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_IMAGE_CREATE_INFO  1000072001

typedef struct {
    char extensionName[256];
    uint32_t specVersion;
} VkExtensionProperties;

typedef void* (*PFN_gipa)(void*, const char*);
typedef int32_t (*PFN_neg)(uint32_t*);
typedef int32_t (*PFN_enum)(void*, const char*, uint32_t*, VkExtensionProperties*);
typedef int32_t (*PFN_cb)(void*, const VkBufferCreateInfo*, const void*, void*);
typedef int32_t (*PFN_ci)(void*, const VkImageCreateInfo*, const void*, void*);

static void *g_real = NULL;
static PFN_gipa g_icd_gipa = NULL, g_icd_gpda = NULL, g_real_gdpa = NULL;
static PFN_neg g_icd_neg = NULL;
static PFN_enum g_real_enum = NULL;
static PFN_cb g_real_cb = NULL;
static PFN_ci g_real_ci = NULL;

static void init_real(void) {
    if (g_real) return;
    const char *paths[] = {
        "/Applications/Wine Staging.app/Contents/Resources/wine/lib/libMoltenVK.dylib",
        "/Applications/Wine Stable.app/Contents/Resources/wine/lib/libMoltenVK.dylib",
        "/Applications/Wine Crossover.app/Contents/Resources/wine/lib/libMoltenVK.dylib",
        "/opt/homebrew/lib/libMoltenVK.dylib",
        NULL
    };
    for (int i = 0; paths[i]; i++) {
        g_real = dlopen(paths[i], RTLD_LAZY | RTLD_GLOBAL);
        if (g_real) break;
    }
    if (!g_real) return;
    g_icd_gipa = (PFN_gipa)dlsym(g_real, "vk_icdGetInstanceProcAddr");
    g_icd_gpda = (PFN_gipa)dlsym(g_real, "vk_icdGetPhysicalDeviceProcAddr");
    g_icd_neg  = (PFN_neg)dlsym(g_real, "vk_icdNegotiateLoaderICDInterfaceVersion");
}

static int32_t my_vkCreateBuffer(void *device, const VkBufferCreateInfo *pCreateInfo, const void *pAllocator, void *pBuffer) {
    if (pCreateInfo && pCreateInfo->pNext) {
        const VkBaseInStructure *next = (const VkBaseInStructure *)pCreateInfo->pNext;
        if (next->sType == VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_BUFFER_CREATE_INFO) {
            VkBufferCreateInfo copy = *pCreateInfo;
            copy.pNext = next->pNext;
            return g_real_cb(device, &copy, pAllocator, pBuffer);
        }
    }
    return g_real_cb(device, pCreateInfo, pAllocator, pBuffer);
}

static int32_t my_vkCreateImage(void *device, const VkImageCreateInfo *pCreateInfo, const void *pAllocator, void *pImage) {
    if (pCreateInfo && pCreateInfo->pNext) {
        const VkBaseInStructure *next = (const VkBaseInStructure *)pCreateInfo->pNext;
        if (next->sType == VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_IMAGE_CREATE_INFO) {
            VkImageCreateInfo copy = *pCreateInfo;
            copy.pNext = next->pNext;
            return g_real_ci(device, &copy, pAllocator, pImage);
        }
    }
    return g_real_ci(device, pCreateInfo, pAllocator, pImage);
}

static void* my_vkGetDeviceProcAddr(void *device, const char *pName) {
    void *fn = g_real_gdpa ? g_real_gdpa(device, pName) : NULL;
    if (fn && pName) {
        if (strcmp(pName, "vkCreateBuffer") == 0) { g_real_cb = (PFN_cb)fn; return (void*)my_vkCreateBuffer; }
        if (strcmp(pName, "vkCreateImage") == 0)  { g_real_ci = (PFN_ci)fn; return (void*)my_vkCreateImage; }
    }
    return fn;
}

int32_t vk_icdNegotiateLoaderICDInterfaceVersion(uint32_t *v) {
    init_real();
    return g_icd_neg ? g_icd_neg(v) : -1;
}

void* vk_icdGetPhysicalDeviceProcAddr(void *i, const char *n) {
    init_real();
    return g_icd_gpda ? g_icd_gpda(i, n) : NULL;
}

void* vk_icdGetInstanceProcAddr(void *i, const char *n) {
    init_real();
    if (!g_icd_gipa) return NULL;
    void *fn = g_icd_gipa(i, n);
    if (i && fn && n && strcmp(n, "vkGetDeviceProcAddr") == 0) {
        g_real_gdpa = (PFN_gipa)fn;
        return (void*)my_vkGetDeviceProcAddr;
    }
    return fn;
}
