#define _GNU_SOURCE
#include <dlfcn.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef unsigned long GType;
typedef unsigned int guint;
typedef int gboolean;
typedef uint16_t guint16;
typedef void (*GBaseInitFunc)(void *g_class);
typedef void (*GBaseFinalizeFunc)(void *g_class);
typedef void (*GClassInitFunc)(void *g_class, void *class_data);
typedef void (*GClassFinalizeFunc)(void *g_class, void *class_data);
typedef void (*GInstanceInitFunc)(void *instance, void *g_class);

typedef struct {
    guint16 class_size;
    GBaseInitFunc base_init;
    GBaseFinalizeFunc base_finalize;
    GClassInitFunc class_init;
    GClassFinalizeFunc class_finalize;
    const void *class_data;
    guint16 instance_size;
    guint16 n_preallocs;
    GInstanceInitFunc instance_init;
    const void *value_table;
} GTypeInfo;

typedef gboolean (*ProcessKeyEventFn)(void *engine, guint keyval, guint keycode, guint state);

/* Offset of IBusEngineClass.process_key_event on 64-bit Linux (IBus 1.5 ABI) */
#define IBUS_ENGINE_CLASS_PROCESS_KEY_EVENT_OFFSET 0x108

/* IBusModifierType bitmasks */
#define IBUS_CONTROL_MASK (1u << 2)
#define IBUS_MOD4_MASK    (1u << 6)
#define IBUS_SUPER_MASK   (1u << 26)
#define IBUS_HYPER_MASK   (1u << 27)
#define IBUS_META_MASK    (1u << 28)
#define IBUS_RELEASE_MASK (1u << 30)

#define SUPER_MODIFIER_MASK (IBUS_MOD4_MASK | IBUS_SUPER_MASK | IBUS_HYPER_MASK | IBUS_META_MASK)

static GClassInitFunc orig_class_init = NULL;
static ProcessKeyEventFn orig_process_key_event = NULL;
static GTypeInfo patched_type_info;

__attribute__((constructor))
static void cleanup_ld_preload(void) {
    /* Prevent child processes (e.g. ibus-setup-unikey) from inheriting this preload */
    const char *preload = getenv("LD_PRELOAD");
    if (preload && strstr(preload, "ibus-unikey-super-fix.so")) {
        unsetenv("LD_PRELOAD");
    }
}

static gboolean wrapped_process_key_event(void *engine, guint keyval, guint keycode, guint state) {
    if (!(state & IBUS_RELEASE_MASK) && (state & SUPER_MODIFIER_MASK)) {
        /*
         * ibus-unikey 0.7.0~beta1 only checks IBUS_CONTROL_MASK | IBUS_MOD1_MASK
         * and ignores Mod4/Super/Hyper/Meta, swallowing Super+<key> shortcuts
         * like Super+Space. Passing IBUS_CONTROL_MASK makes ibus-unikey commit
         * any pending preedit text cleanly and return FALSE so GNOME/Mutter
         * handles the shortcut.
         */
        return orig_process_key_event(engine, keyval, keycode, state | IBUS_CONTROL_MASK);
    }
    return orig_process_key_event(engine, keyval, keycode, state);
}

static void wrapped_class_init(void *g_class, void *class_data) {
    if (orig_class_init) {
        orig_class_init(g_class, class_data);
    }
    ProcessKeyEventFn *slot =
        (ProcessKeyEventFn *)((char *)g_class + IBUS_ENGINE_CLASS_PROCESS_KEY_EVENT_OFFSET);
    if (*slot && *slot != wrapped_process_key_event) {
        orig_process_key_event = *slot;
        *slot = wrapped_process_key_event;
    }
}

GType g_type_register_static(GType parent_type, const char *type_name, const GTypeInfo *info, int flags) {
    typedef GType (*RealFn)(GType, const char *, const GTypeInfo *, int);
    RealFn real_fn = (RealFn)dlsym(RTLD_NEXT, "g_type_register_static");
    if (type_name && strcmp(type_name, "IBusUnikeyEngine") == 0 && info && info->class_init) {
        patched_type_info = *info;
        orig_class_init = info->class_init;
        patched_type_info.class_init = wrapped_class_init;
        return real_fn(parent_type, type_name, &patched_type_info, flags);
    }
    return real_fn(parent_type, type_name, info, flags);
}
