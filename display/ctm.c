// ctm: applies a color matrix (CTM) to every screen through the
// hyprland-ctm-control-v1 protocol. services/Display uses it (night light and
// grayscale): the matrix is done by the GPU's display hardware, with no shader,
// no GPU cost and without breaking a game's direct scanout.
//
// Reads from stdin one line per change with 9 numbers (the matrix by rows) and
// applies it to every monitor, also to those connected later. While the process
// lives the matrix stays; when stdin closes (EOF) it exits and Hyprland goes
// back to the identity. If another client already drives the CTM (hyprsunset),
// Hyprland sends `blocked`: it is reported on stderr and it exits with 2.
//
// Build: display/build.sh
#include <errno.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wayland-client.h>

#include "hyprland-ctm-control-v1-client.h"

#define MAX_OUTPUTS 16

static struct hyprland_ctm_control_manager_v1 *mgr;
static struct wl_output *outputs[MAX_OUTPUTS];
static uint32_t output_names[MAX_OUTPUTS];
static int n_outputs;
static double mat[9] = {1, 0, 0, 0, 1, 0, 0, 0, 1};
static int blocked;

static void apply(void) {
    if (!mgr)
        return;
    for (int i = 0; i < n_outputs; i++) {
        if (!outputs[i])
            continue;
        hyprland_ctm_control_manager_v1_set_ctm_for_output(mgr, outputs[i],
            wl_fixed_from_double(mat[0]), wl_fixed_from_double(mat[1]), wl_fixed_from_double(mat[2]),
            wl_fixed_from_double(mat[3]), wl_fixed_from_double(mat[4]), wl_fixed_from_double(mat[5]),
            wl_fixed_from_double(mat[6]), wl_fixed_from_double(mat[7]), wl_fixed_from_double(mat[8]));
    }
    hyprland_ctm_control_manager_v1_commit(mgr);
}

static void on_blocked(void *data, struct hyprland_ctm_control_manager_v1 *m) {
    (void)data;
    (void)m;
    blocked = 1;
}
static const struct hyprland_ctm_control_manager_v1_listener mgr_listener = {.blocked = on_blocked};

static void global_add(void *data, struct wl_registry *reg, uint32_t name, const char *iface, uint32_t version) {
    (void)data;
    if (strcmp(iface, hyprland_ctm_control_manager_v1_interface.name) == 0) {
        mgr = wl_registry_bind(reg, name, &hyprland_ctm_control_manager_v1_interface, version < 2 ? version : 2);
        if (version >= 2)
            hyprland_ctm_control_manager_v1_add_listener(mgr, &mgr_listener, NULL);
    } else if (strcmp(iface, wl_output_interface.name) == 0 && n_outputs < MAX_OUTPUTS) {
        output_names[n_outputs] = name;
        outputs[n_outputs++] = wl_registry_bind(reg, name, &wl_output_interface, 1);
        apply();
    }
}
static void global_remove(void *data, struct wl_registry *reg, uint32_t name) {
    (void)data;
    (void)reg;
    for (int i = 0; i < n_outputs; i++)
        if (outputs[i] && output_names[i] == name) {
            wl_output_destroy(outputs[i]);
            outputs[i] = NULL;
        }
}
static const struct wl_registry_listener reg_listener = {.global = global_add, .global_remove = global_remove};

int main(void) {
    struct wl_display *dpy = wl_display_connect(NULL);
    if (!dpy) {
        fprintf(stderr, "ctm: no Wayland connection\n");
        return 1;
    }
    struct wl_registry *reg = wl_display_get_registry(dpy);
    wl_registry_add_listener(reg, &reg_listener, NULL);
    wl_display_roundtrip(dpy);
    if (!mgr) {
        fprintf(stderr, "ctm: the compositor does not offer hyprland_ctm_control_manager_v1\n");
        return 1;
    }
    wl_display_roundtrip(dpy);
    if (blocked) {
        fprintf(stderr, "ctm: blocked (another client, hyprsunset?, drives the CTM)\n");
        return 2;
    }

    char line[512];
    struct pollfd fds[2] = {{.fd = 0, .events = POLLIN}, {.fd = wl_display_get_fd(dpy), .events = POLLIN}};
    for (;;) {
        wl_display_flush(dpy);
        if (poll(fds, 2, -1) < 0) {
            if (errno == EINTR)
                continue;
            break;
        }
        if (fds[1].revents & POLLIN) {
            if (wl_display_dispatch(dpy) < 0)
                break;
        }
        if (fds[1].revents & (POLLERR | POLLHUP))
            break;
        if (fds[0].revents & (POLLIN | POLLHUP)) {
            if (!fgets(line, sizeof line, stdin))
                break;
            double m[9];
            if (sscanf(line, "%lf %lf %lf %lf %lf %lf %lf %lf %lf", &m[0], &m[1], &m[2], &m[3], &m[4], &m[5], &m[6], &m[7], &m[8]) == 9) {
                memcpy(mat, m, sizeof mat);
                apply();
                printf("ok\n");
                fflush(stdout);
            }
        }
        if (blocked) {
            fprintf(stderr, "ctm: blocked (another client drives the CTM)\n");
            return 2;
        }
    }
    hyprland_ctm_control_manager_v1_destroy(mgr);
    wl_display_roundtrip(dpy);
    wl_display_disconnect(dpy);
    return 0;
}
