#pragma once
#include <stdint.h>
#include <stdbool.h>
typedef struct NSHInstance NSHInstance;
typedef void (*NSHCallback)(uint64_t instance, const char *event, const char *json);
// Main-thread only. UTF-8 strings and callback payloads are borrowed during the call.
uint32_t nsh_swift_abi(void);
NSHInstance *nsh_mount(const char *source, const char *capabilities, const char *arguments,
                       const char *directory, const char *app_id, uint64_t instance, NSHCallback callback);
void *nsh_native_view(const NSHInstance *instance);
bool nsh_send(const NSHInstance *instance, const char *command, const char *json);
void nsh_unmount(NSHInstance *instance);
