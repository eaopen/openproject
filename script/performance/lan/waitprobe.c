// SPDX-License-Identifier: GPL-3.0-only
// Isolated Linux x86-64 probe for CRuby 4.0. Compile against the image's exact headers.
#include <ruby.h>
#include <ruby/thread.h>
#include <time.h>

static rb_internal_thread_specific_key_t ready, waited;

static uintptr_t ns(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (uintptr_t)t.tv_sec * 1000000000ull + t.tv_nsec;
}

// READY fires outside the GVL and may be reported on a different native thread.
static void on_event(rb_event_flag_t event, const rb_internal_thread_event_data_t *data, void *arg) {
    VALUE thread = data->thread;
    if (event == (RUBY_INTERNAL_THREAD_EVENT_READY)) {
        rb_internal_thread_specific_set(thread, ready, (void *)ns());
        return;
    }
    uintptr_t start = (uintptr_t)rb_internal_thread_specific_get(thread, ready);
    if (start) {
        uintptr_t sum = (uintptr_t)rb_internal_thread_specific_get(thread, waited);
        rb_internal_thread_specific_set(thread, waited, (void *)(sum + ns() - start));
        rb_internal_thread_specific_set(thread, ready, NULL);
    }
}

static VALUE elapsed(VALUE self) {
    return ULL2NUM((uintptr_t)rb_internal_thread_specific_get(rb_thread_current(), waited));
}

void Init_waitprobe(void) {
    ready = rb_internal_thread_specific_key_create();
    waited = rb_internal_thread_specific_key_create();
    rb_internal_thread_add_event_hook(on_event, (RUBY_INTERNAL_THREAD_EVENT_READY) |
                                               (RUBY_INTERNAL_THREAD_EVENT_RESUMED), NULL);
    rb_define_singleton_method(rb_define_module("BenchWait"), "ns", elapsed, 0);
}
