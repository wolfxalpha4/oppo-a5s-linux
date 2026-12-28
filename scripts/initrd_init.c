#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/loop.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>

static int try_loop_squashfs(const char *sqfs_path, const char *ro_mnt) {
    int ffd = open(sqfs_path, O_RDONLY);
    if (ffd < 0)
        return -1;
    mknod("/dev/loop0", S_IFBLK | 0660, makedev(7, 0));
    int lfd = open("/dev/loop0", O_RDONLY);
    if (lfd < 0) {
        close(ffd);
        return -1;
    }
    ioctl(lfd, LOOP_CLR_FD, 0);
    if (ioctl(lfd, LOOP_SET_FD, ffd) < 0) {
        close(lfd);
        close(ffd);
        return -1;
    }
    close(lfd);
    close(ffd);
    mkdir(ro_mnt, 0755);
    return mount("/dev/loop0", ro_mnt, "squashfs", MS_RDONLY, NULL);
}

static int mount_cache_overlay(void) {
    mkdir("/mnt/cache", 0755);
    if (mount("/dev/mmcblk0p37", "/mnt/cache", "ext4", 0, NULL) != 0)
        return -1;
    if (try_loop_squashfs("/mnt/cache/linux/rootfs.sqfs", "/mnt/ro") != 0)
        return -1;

    mkdir("/mnt/cache/linux/upper", 0755);
    mkdir("/mnt/cache/linux/work", 0755);
    mkdir("/mnt/newroot", 0755);

    if (mount("overlay", "/mnt/newroot", "overlay", 0,
              "lowerdir=/mnt/ro,upperdir=/mnt/cache/linux/upper,workdir=/mnt/cache/linux/work") == 0) {
        mkdir("/mnt/newroot/media", 0755);
        mkdir("/mnt/newroot/media/cache", 0755);
        mount("/mnt/cache", "/mnt/newroot/media/cache", NULL, MS_MOVE, NULL);
        return 0;
    }

    mkdir("/mnt/ram", 0755);
    if (mount("tmpfs", "/mnt/ram", "tmpfs", 0, "size=256M") == 0) {
        mkdir("/mnt/ram/upper", 0755);
        mkdir("/mnt/ram/work", 0755);
        if (mount("overlay", "/mnt/newroot", "overlay", 0,
                  "lowerdir=/mnt/ro,upperdir=/mnt/ram/upper,workdir=/mnt/ram/work") == 0)
            return 0;
    }
    return -1;
}

int main(void) {
    mkdir("/dev", 0755);
    mkdir("/proc", 0755);
    mkdir("/sys", 0755);
    mkdir("/mnt", 0755);

    mount("devtmpfs", "/dev", "devtmpfs", 0, NULL);
    mount("proc", "/proc", "proc", 0, NULL);
    mount("sysfs", "/sys", "sysfs", 0, NULL);

    struct stat st;
    for (int i = 0; i < 60; i++) {
        if (stat("/dev/mmcblk1p2", &st) == 0 || stat("/dev/mmcblk0p37", &st) == 0)
            break;
        usleep(100000);
    }

    int ready = 0;
    if (stat("/dev/mmcblk1p2", &st) == 0) {
        mkdir("/mnt/newroot", 0755);
        if (mount("/dev/mmcblk1p2", "/mnt/newroot", "ext4", 0, NULL) == 0 ||
            mount("/dev/mmcblk1p2", "/mnt/newroot", "ext2", 0, NULL) == 0) {
            ready = 1;
        }
    }

    if (!ready && mount_cache_overlay() == 0)
        ready = 1;

    if (!ready) {
        fprintf(stderr, "initrd: failed to mount mmcblk1p2 or /cache/linux/rootfs.sqfs: %s\n", strerror(errno));
        for (;;) sleep(10);
    }

    if (stat("/dev/mmcblk0p35", &st) == 0) {
        mkdir("/mnt/newroot/vendor", 0755);
        mount("/dev/mmcblk0p35", "/mnt/newroot/vendor", "ext4", MS_RDONLY, NULL);
    }

    umount("/proc");
    umount("/sys");
    mkdir("/mnt/newroot/dev", 0755);
    mount("/dev", "/mnt/newroot/dev", NULL, MS_MOVE, NULL);

    if (chdir("/mnt/newroot") != 0 ||
        mount(".", "/", NULL, MS_MOVE, NULL) != 0 ||
        chroot(".") != 0 ||
        chdir("/") != 0) {
        fprintf(stderr, "initrd: switch_root failed: %s\n", strerror(errno));
        for (;;) sleep(10);
    }

    char *argv[] = { "/sbin/init", NULL };
    char *envp[] = { "HOME=/root", "TERM=linux", "PATH=/bin:/sbin:/usr/bin:/usr/sbin", NULL };
    execve("/sbin/init", argv, envp);
    fprintf(stderr, "initrd: execve /sbin/init failed: %s\n", strerror(errno));
    for (;;) sleep(10);
    return 1;
}
