/** tablet-osk: show/hide the on-screen keyboard (`osk show`/`osk hide`) on
 * SW_TABLET_MODE lid-switch transitions; exits 0 quietly if no such device
 * exists. Build: make. Usage: tablet-osk [-v].
 */

#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <poll.h>

#include <signal.h>
#include <stdarg.h>
#include <stdio.h>

#include <stdlib.h>
#include <string.h>

#include <dirent.h>
#include <sys/types.h>
#include <unistd.h>

#include <libevdev/libevdev.h>

static int verbose = 0;

static void logv(const char *fmt, ...)
{
    va_list ap;

    if (!verbose)
        return;
    va_start(ap, fmt);
    vfprintf(stderr, fmt, ap);
    fputc('\n', stderr);
    va_end(ap);
}

static void run_osk(const char *subcmd, int value)
{
    pid_t pid = fork();

    if (pid < 0) {
        perror("fork");
        return;
    }
    if (pid == 0) {
        execlp("osk", "osk", subcmd, (char *)NULL);
        _exit(127);
    }
    /* SIGCHLD is ignored, so the child is auto-reaped and the loop never
     * blocks: osk starts wvkbd detached and returns immediately. */
    logv("spawned osk %s (value %d)", subcmd, value);
}

/* Open the first /dev/input/event* device with EV_SW/SW_TABLET_MODE.
 * Returns an owned struct libevdev, or NULL if none was found. */
static struct libevdev *find_tablet_switch(int *fd_out)
{
    DIR *dir = opendir("/dev/input");
    if (!dir) {
        perror("opendir /dev/input");
        return NULL;
    }

    struct libevdev *dev = NULL;
    struct dirent *ent;
    while ((ent = readdir(dir)) != NULL) {
        if (strncmp(ent->d_name, "event", 5) != 0)
            continue;

        char path[64];
        snprintf(path, sizeof(path), "/dev/input/%s", ent->d_name);

        int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0)
            continue;

        struct libevdev *candidate = NULL;
        if (libevdev_new_from_fd(fd, &candidate) < 0) {
            close(fd);
            continue;
        }
        if (libevdev_has_event_code(candidate, EV_SW, SW_TABLET_MODE)) {
            dev = candidate;
            *fd_out = fd;
            logv("found %s: %s", path, libevdev_get_name(candidate));
            break;
        }
        libevdev_free(candidate);
        close(fd);
    }
    closedir(dir);
    return dev;
}

int main(int argc, char **argv)
{
    int opt;
    while ((opt = getopt(argc, argv, "v")) != -1) {
        switch (opt) {
        case 'v':
            verbose = 1;
            break;
        default:
            return 2;
        }
    }

    /* Auto-reap osk children so they never become zombies or block us. */
    signal(SIGCHLD, SIG_IGN);

    int fd = -1;
    struct libevdev *dev = find_tablet_switch(&fd);
    if (!dev) {
        logv("no SW_TABLET_MODE device found, exiting");
        return 0;
    }

    int state = libevdev_get_event_value(dev, EV_SW, SW_TABLET_MODE);
    logv("initial tablet mode: %d", state);
    if (state == 1)
        run_osk("show", state);

    for (;;) {
        struct input_event ev;
        int rc = libevdev_next_event(dev, LIBEVDEV_READ_FLAG_BLOCKING, &ev);
        if (rc == -EINTR)
            continue;
        /* libevdev still returns EAGAIN on an O_NONBLOCK fd, so wait for
         * readability instead of returning (or spinning).
         */
        if (rc == -EAGAIN) {
            struct pollfd pfd = { .fd = fd, .events = POLLIN };
            int prc;
            do {
                prc = poll(&pfd, 1, -1);
            } while (prc < 0 && errno == EINTR);
            if (prc < 0)
                break;
            continue;
        }
        if (rc == LIBEVDEV_READ_STATUS_SYNC) {
            /* The kernel dropped events: drain the sync queue, then re-read
             * the switch state, which may have changed while we were behind.
             */
            do {
                rc = libevdev_next_event(dev, LIBEVDEV_READ_FLAG_SYNC, &ev);
            } while (rc == LIBEVDEV_READ_STATUS_SYNC || rc == -EINTR);
            if (rc == -ENODEV) {
                logv("device vanished during sync, exiting");
                break;
            }
            if (rc == LIBEVDEV_READ_STATUS_SUCCESS) {
                int cur = libevdev_get_event_value(dev, EV_SW, SW_TABLET_MODE);
                if (cur != state) {
                    state = cur;
                    run_osk(state == 1 ? "show" : "hide", state);
                }
            }
            continue;
        }
        if (rc != LIBEVDEV_READ_STATUS_SUCCESS) {
            if (rc == -ENODEV)
                logv("device removed, exiting");
            else
                logv("read error %d, exiting", rc);
            break;
        }
        if (ev.type == EV_SW && ev.code == SW_TABLET_MODE) {
            if (ev.value == state)
                continue;
            state = ev.value;
            run_osk(state == 1 ? "show" : "hide", state);
        }
    }

    libevdev_free(dev);
    close(fd);
    return 0;
}
