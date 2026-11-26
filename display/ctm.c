// ctm: aplica una matriz de color (CTM) a todas las pantallas por el
// protocolo hyprland-ctm-control-v1. La usa services/Pantalla (luz nocturna
// y escala de grises): la matriz la hace el hardware de la placa, sin
// shader, sin costo de GPU y sin cortar el direct scanout de un juego.
//
// Lee de stdin una línea por cambio con 9 números (la matriz por filas) y la
// aplica a cada monitor, también a los que se conecten después. Mientras el
// proceso vive la matriz queda; al cerrarse stdin (EOF) sale y Hyprland
// vuelve a la identidad. Si otro cliente ya maneja el CTM (hyprsunset),
// Hyprland avisa `blocked`: se informa por stderr y sale con 2.
//
// Construir: pantalla/construir.sh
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
        fprintf(stderr, "ctm: sin conexión a Wayland\n");
        return 1;
    }
    struct wl_registry *reg = wl_display_get_registry(dpy);
    wl_registry_add_listener(reg, &reg_listener, NULL);
    wl_display_roundtrip(dpy);
    if (!mgr) {
        fprintf(stderr, "ctm: el compositor no ofrece hyprland_ctm_control_manager_v1\n");
        return 1;
    }
    wl_display_roundtrip(dpy);
    if (blocked) {
        fprintf(stderr, "ctm: bloqueado (otro cliente, ¿hyprsunset?, maneja el CTM)\n");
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
            fprintf(stderr, "ctm: bloqueado (otro cliente maneja el CTM)\n");
            return 2;
        }
    }
    hyprland_ctm_control_manager_v1_destroy(mgr);
    wl_display_roundtrip(dpy);
    wl_display_disconnect(dpy);
    return 0;
}
