#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "quickjs.h"

#ifdef _WIN32
#include <windows.h>
#define API __declspec(dllexport)
static int64_t now_ms(void) { return (int64_t)GetTickCount64(); }
#else
#include <time.h>
#define API __attribute__((visibility("default")))
static int64_t now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (int64_t)t.tv_sec * 1000 + t.tv_nsec / 1000000;
}
#endif

static int interrupted(JSContext *ctx, void *opaque) {
    (void)ctx;
    return now_ms() >= *(const int64_t *)opaque;
}

API char *quiz_js_rule(const char *script, const char *text, int *ok) {
    *ok = 0;
    JSRuntime *rt = JS_NewRuntime();
    if (!rt) return NULL;
    JS_SetMemoryLimit(rt, 64 * 1024 * 1024);
    JS_SetMaxStackSize(rt, 256 * 1024);
    int64_t deadline = now_ms() + 2000;
    JS_SetInterruptHandler(rt, interrupted, &deadline);
    JSContext *ctx = JS_NewContext(rt);
    if (!ctx) { JS_FreeRuntime(rt); return NULL; }

    JSValue fn = JS_Eval(ctx, script, strlen(script), "bank-rule.js", JS_EVAL_TYPE_GLOBAL);
    JSValue result = JS_EXCEPTION;
    if (!JS_IsException(fn)) {
        JSValue arg = JS_NewString(ctx, text);
        if (!JS_IsException(arg)) result = JS_Call(ctx, fn, JS_UNDEFINED, 1, &arg);
        JS_FreeValue(ctx, arg);
    }
    JS_FreeValue(ctx, fn);

    if (JS_IsObject(result) && !JS_IsPromise(result)) {
        JSValue encoded = JS_JSONStringify(ctx, result, JS_UNDEFINED, JS_UNDEFINED);
        JS_FreeValue(ctx, result);
        result = encoded;
    }
    if (JS_IsException(result)) {
        result = JS_GetException(ctx);
    } else if (JS_IsString(result)) {
        *ok = 1;
    } else {
        JS_FreeValue(ctx, result);
        result = JS_NewString(ctx, "Return text or a JSON question array/object.");
    }
    size_t length = 0;
    const char *value = JS_ToCStringLen(ctx, &length, result);
    const char *message = value;
    if (!value || length > 16 * 1024 * 1024 || memchr(value, 0, length)) {
        *ok = 0;
        message = "Invalid or oversized script output.";
        length = strlen(message);
    }
    char *copy = malloc(length + 1);
    if (copy) { memcpy(copy, message, length); copy[length] = 0; }
    if (value) JS_FreeCString(ctx, value);
    JS_FreeValue(ctx, result);
    JS_FreeContext(ctx);
    JS_FreeRuntime(rt);
    return copy;
}
