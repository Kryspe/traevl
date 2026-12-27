// For glide.py. niri calls a simulated touchpad "continuous" and never says that the fingers were lifted. Loaded into the browser, this turns
// "continuous" into "finger" and a scroll by 1/256 of a pixel into "lifted".
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
struct wl_proxy;
typedef void (*fn)(void);
extern const char *wl_proxy_get_class(struct wl_proxy *);
enum { AXIS = 4, SOURCE = 6, STOP = 7, EVENTS = 11 }; // places in wl_pointer_listener
static struct { struct wl_proxy *pointer; fn *real; } all[16];
static int count;
static fn *real(struct wl_proxy *p) { for (int i = count; i--;) if (all[i].pointer == p) return all[i].real; abort(); }
static void axis(void *d, struct wl_proxy *p, uint32_t time, uint32_t which, int32_t value) {
    if (value == 1) ((void (*)(void *, struct wl_proxy *, uint32_t, uint32_t))real(p)[STOP])(d, p, time, which);
    else ((void (*)(void *, struct wl_proxy *, uint32_t, uint32_t, int32_t))real(p)[AXIS])(d, p, time, which, value);
}
static void source(void *d, struct wl_proxy *p, uint32_t s) { ((void (*)(void *, struct wl_proxy *, uint32_t))real(p)[SOURCE])(d, p, s == 2 ? 1 : s); }
int wl_proxy_add_listener(struct wl_proxy *p, fn *listener, void *data) {
    int (*next)(struct wl_proxy *, fn *, void *) = dlsym(RTLD_NEXT, "wl_proxy_add_listener");
    if (strcmp(wl_proxy_get_class(p), "wl_pointer") || count == 16 || !listener[AXIS] || !listener[SOURCE] || !listener[STOP]) return next(p, listener, data);
    fn *mine = malloc(EVENTS * sizeof(fn));
    memcpy(mine, listener, EVENTS * sizeof(fn)); mine[AXIS] = (fn)axis; mine[SOURCE] = (fn)source;
    all[count].pointer = p; all[count++].real = listener;
    return next(p, mine, data);
}
