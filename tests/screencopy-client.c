// Test client for the shell's wlr-screencopy: captures the output (or a
// region with --region X Y W H) and writes it as a PPM file. Exit 0 when the
// shell delivered a frame.
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>
#include "wlr-screencopy-unstable-v1-client-protocol.h"

static struct wl_shm *shm;
static struct wl_output *output;
static struct zwlr_screencopy_manager_v1 *manager;
static struct wl_buffer *buffer;
static void *pixels;
static uint32_t width, height, stride;
static int done, failed;

static void global(void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version) {
    if (!strcmp(interface, wl_shm_interface.name))
        shm = wl_registry_bind(registry, name, &wl_shm_interface, 1);
    else if (!strcmp(interface, wl_output_interface.name) && !output)
        output = wl_registry_bind(registry, name, &wl_output_interface, 1);
    else if (!strcmp(interface, zwlr_screencopy_manager_v1_interface.name))
        manager = wl_registry_bind(registry, name, &zwlr_screencopy_manager_v1_interface, version < 3 ? version : 3);
}
static void global_remove(void *data, struct wl_registry *registry, uint32_t name) {}
static const struct wl_registry_listener registry_listener = { global, global_remove };

static void on_buffer(void *data, struct zwlr_screencopy_frame_v1 *frame, uint32_t format, uint32_t w, uint32_t h, uint32_t s) {
    width = w; height = h; stride = s;
    int fd = memfd_create("screencopy", 0);
    if (fd < 0 || ftruncate(fd, (off_t)s * h) < 0) { failed = 1; return; }
    pixels = mmap(NULL, (size_t)s * h, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    struct wl_shm_pool *pool = wl_shm_create_pool(shm, fd, s * h);
    buffer = wl_shm_pool_create_buffer(pool, 0, w, h, s, format);
    wl_shm_pool_destroy(pool);
    close(fd);
    zwlr_screencopy_frame_v1_copy(frame, buffer);
}
static void on_flags(void *data, struct zwlr_screencopy_frame_v1 *frame, uint32_t flags) {}
static void on_ready(void *data, struct zwlr_screencopy_frame_v1 *frame, uint32_t hi, uint32_t lo, uint32_t ns) { done = 1; }
static void on_failed(void *data, struct zwlr_screencopy_frame_v1 *frame) { failed = 1; }
static void on_damage(void *data, struct zwlr_screencopy_frame_v1 *frame, uint32_t x, uint32_t y, uint32_t w, uint32_t h) {}
static void on_dmabuf(void *data, struct zwlr_screencopy_frame_v1 *frame, uint32_t format, uint32_t w, uint32_t h) {}
static void on_buffer_done(void *data, struct zwlr_screencopy_frame_v1 *frame) {}
static const struct zwlr_screencopy_frame_v1_listener frame_listener = {
    on_buffer, on_flags, on_ready, on_failed, on_damage, on_dmabuf, on_buffer_done,
};

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: %s OUT.ppm [--region X Y W H]\n", argv[0]); return 2; }
    struct wl_display *display = wl_display_connect(NULL);
    if (!display) { fprintf(stderr, "no display\n"); return 2; }
    struct wl_registry *registry = wl_display_get_registry(display);
    wl_registry_add_listener(registry, &registry_listener, NULL);
    wl_display_roundtrip(display);
    if (!manager || !shm || !output) { fprintf(stderr, "screencopy not offered\n"); return 3; }
    struct zwlr_screencopy_frame_v1 *frame = argc >= 7 && !strcmp(argv[2], "--region")
        ? zwlr_screencopy_manager_v1_capture_output_region(manager, 0, output, atoi(argv[3]), atoi(argv[4]), atoi(argv[5]), atoi(argv[6]))
        : zwlr_screencopy_manager_v1_capture_output(manager, 0, output);
    zwlr_screencopy_frame_v1_add_listener(frame, &frame_listener, NULL);
    while (!done && !failed && wl_display_dispatch(display) != -1) {}
    if (!done) { fprintf(stderr, "capture failed\n"); return 4; }
    FILE *f = fopen(argv[1], "wb");
    fprintf(f, "P6\n%u %u\n255\n", width, height);
    for (uint32_t y = 0; y < height; y++)
        for (uint32_t x = 0; x < width; x++) {
            const unsigned char *p = (const unsigned char *)pixels + y * stride + x * 4;
            unsigned char rgb[3] = { p[2], p[1], p[0] };
            fwrite(rgb, 1, 3, f);
        }
    fclose(f);
    printf("%ux%u\n", width, height);
    return 0;
}
