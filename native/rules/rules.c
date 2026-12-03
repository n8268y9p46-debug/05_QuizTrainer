#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define API __declspec(dllexport)
#else
#define API __attribute__((visibility("default")))
#endif

typedef struct { size_t used; unsigned ticks; } Budget;
static void *limited_alloc(void *data, void *ptr, size_t old, size_t size) {
    Budget *b = data;
    if (!ptr) old = 0;
    if (!size) { free(ptr); b->used -= old; return NULL; }
    if (size > 48 * 1024 * 1024 - (b->used - old)) return NULL;
    void *next = realloc(ptr, size);
    if (next) b->used = b->used - old + size;
    return next;
}
static void interrupt(lua_State *L, lua_Debug *ar) {
    (void) ar;
    void *data;
    lua_getallocf(L, &data);
    if (++((Budget *)data)->ticks > 5000) luaL_error(L, "instruction limit");
}
static int environment(lua_State *L) {
    luaL_requiref(L, "string", luaopen_string, 1);
    lua_pop(L, 1);
    luaL_requiref(L, "table", luaopen_table, 1);
    lua_pop(L, 1);
    lua_pushstring(L, lua_touserdata(L, 1));
    lua_setglobal(L, "text");
    return 0;
}
// Caller owns the UTF-8 result, including error messages.
API char *quiz_rule(const char *script, const char *text, int *ok) {
    Budget budget = {0};
    *ok = 0;
    lua_State *L = lua_newstate(limited_alloc, &budget);
    if (!L) return NULL;
    lua_sethook(L, interrupt, LUA_MASKCOUNT, 1000);
    lua_pushcfunction(L, environment);
    lua_pushlightuserdata(L, (void *)text);
    int status = lua_pcall(L, 1, 0, 0);
    if (!status) status = luaL_loadbufferx(L, script, strlen(script), "bank-rule", "t");
    if (!status) status = lua_pcall(L, 0, 1, 0);
    size_t len = 0;
    const char *value = lua_type(L, -1) == LUA_TSTRING ? lua_tolstring(L, -1, &len) : NULL;
    if (!value || len > 16*1024*1024 || memchr(value, 0, len)) {
        value = "expected UTF-8 text under 16 MB"; len = strlen(value);
    } else { *ok = !status; }
    char *result = malloc(len + 1);
    if (result) { memcpy(result, value, len); result[len] = 0; }
    lua_close(L);
    return result;
}
API void quiz_rule_free(char *value) { free(value); }
