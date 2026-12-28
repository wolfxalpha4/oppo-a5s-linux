#include <fcntl.h>
#include <linux/fb.h>
#include <sys/ioctl.h>
#include <unistd.h>

int main(void) {
    int fd = open("/dev/fb0", O_RDWR);
    if (fd < 0)
        return 1;

    struct fb_var_screeninfo v;
    if (ioctl(fd, FBIOGET_VSCREENINFO, &v) < 0)
        return 1;

    ioctl(fd, FBIOBLANK, FB_BLANK_UNBLANK);
    v.yoffset = 0;
    v.activate = FB_ACTIVATE_FORCE | FB_ACTIVATE_NOW;

    for (;;) {
        ioctl(fd, FBIOPAN_DISPLAY, &v);
        usleep(33000);
    }
    return 0;
}
