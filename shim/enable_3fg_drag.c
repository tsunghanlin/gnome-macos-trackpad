#define _GNU_SOURCE
#include <dlfcn.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* Opaque libinput types */
struct libinput;
struct libinput_event;
struct libinput_device;

enum {
    LI_EVENT_DEVICE_ADDED = 1,
    LI_CONFIG_3FG_DRAG_DISABLED = 0,
    LI_CONFIG_3FG_DRAG_ENABLED_3FG = 1,
};

typedef struct libinput_event *(*fn_get_event)(struct libinput *);
typedef int (*fn_event_get_type)(struct libinput_event *);
typedef struct libinput_device *(*fn_event_get_device)(struct libinput_event *);
typedef const char *(*fn_device_get_name)(struct libinput_device *);
typedef int (*fn_tap_set_enabled)(struct libinput_device *, int);
typedef int (*fn_3fg_get_finger_count)(struct libinput_device *);
typedef int (*fn_3fg_get_enabled)(struct libinput_device *);
typedef int (*fn_3fg_set_enabled)(struct libinput_device *, int);

static pthread_once_t init_once = PTHREAD_ONCE_INIT;
static fn_get_event real_get_event = NULL;
static fn_event_get_type real_event_get_type = NULL;
static fn_event_get_device real_event_get_device = NULL;
static fn_device_get_name real_device_get_name = NULL;
static fn_tap_set_enabled real_tap_set_enabled = NULL;
static fn_3fg_get_finger_count real_3fg_get_finger_count = NULL;
static fn_3fg_get_enabled real_3fg_get_enabled = NULL;
static fn_3fg_set_enabled real_3fg_set_enabled = NULL;

static void resolve_symbols(void) {
    real_get_event = (fn_get_event)dlsym(RTLD_NEXT, "libinput_get_event");
    real_event_get_type = (fn_event_get_type)dlsym(RTLD_NEXT, "libinput_event_get_type");
    real_event_get_device = (fn_event_get_device)dlsym(RTLD_NEXT, "libinput_event_get_device");
    real_device_get_name = (fn_device_get_name)dlsym(RTLD_NEXT, "libinput_device_get_name");
    real_tap_set_enabled = (fn_tap_set_enabled)dlsym(RTLD_NEXT, "libinput_device_config_tap_set_enabled");
    real_3fg_get_finger_count = (fn_3fg_get_finger_count)dlsym(RTLD_NEXT, "libinput_device_config_3fg_drag_get_finger_count");
    real_3fg_get_enabled = (fn_3fg_get_enabled)dlsym(RTLD_NEXT, "libinput_device_config_3fg_drag_get_enabled");
    real_3fg_set_enabled = (fn_3fg_set_enabled)dlsym(RTLD_NEXT, "libinput_device_config_3fg_drag_set_enabled");
}

static void maybe_enable_3fg_drag(struct libinput_device *dev) {
    if (!dev || !real_3fg_get_finger_count || !real_3fg_get_enabled || !real_3fg_set_enabled) {
        return;
    }
    if (real_3fg_get_finger_count(dev) < 3) {
        return;
    }
    if (real_3fg_get_enabled(dev) == LI_CONFIG_3FG_DRAG_ENABLED_3FG) {
        return;
    }
    int status = real_3fg_set_enabled(dev, LI_CONFIG_3FG_DRAG_ENABLED_3FG);
    const char *name = real_device_get_name ? real_device_get_name(dev) : "unknown";
    fprintf(stderr, "[enable-3fg-drag] enabled 3-finger drag on \"%s\" (status=%d)\n",
            name ? name : "unknown", status);
}

/* Strip a specific entry from a colon/space-separated env var */
static void scrub_env_var(const char *var_name, const char *needle, const char *delims) {
    const char *env = getenv(var_name);
    if (!env || !*env || !strstr(env, needle)) {
        return;
    }
    char *copy = strdup(env);
    if (!copy) {
        return;
    }
    char *out = calloc(strlen(env) + 1, 1);
    if (!out) {
        free(copy);
        return;
    }
    char *saveptr = NULL;
    char *tok = strtok_r(copy, delims, &saveptr);
    int first = 1;
    while (tok) {
        if (!strstr(tok, needle)) {
            if (!first) {
                strcat(out, ":");
            }
            strcat(out, tok);
            first = 0;
        }
        tok = strtok_r(NULL, delims, &saveptr);
    }
    if (*out) {
        setenv(var_name, out, 1);
    } else {
        unsetenv(var_name);
    }
    free(out);
    free(copy);
}

/* Strip our preload and private libinput path so child processes stay clean */
__attribute__((constructor))
static void scrub_child_env(void) {
    scrub_env_var("LD_PRELOAD", "libenable-3fg-drag.so", " :");
    scrub_env_var("LD_LIBRARY_PATH", "libinput-3fg", ":");
}

struct libinput_event *libinput_get_event(struct libinput *li) {
    pthread_once(&init_once, resolve_symbols);
    if (!real_get_event) {
        return NULL;
    }
    struct libinput_event *ev = real_get_event(li);
    if (ev && real_event_get_type && real_event_get_device) {
        if (real_event_get_type(ev) == LI_EVENT_DEVICE_ADDED) {
            maybe_enable_3fg_drag(real_event_get_device(ev));
        }
    }
    return ev;
}

int libinput_device_config_tap_set_enabled(struct libinput_device *dev, int enable) {
    pthread_once(&init_once, resolve_symbols);
    int status = 0;
    if (real_tap_set_enabled) {
        status = real_tap_set_enabled(dev, enable);
    }
    maybe_enable_3fg_drag(dev);
    return status;
}
