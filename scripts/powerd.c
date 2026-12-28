static inline long sc(long n, long a, long b, long c, long d, long e, long f) {
    register long x8 __asm__("x8") = n;
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    register long x2 __asm__("x2") = c;
    register long x3 __asm__("x3") = d;
    register long x4 __asm__("x4") = e;
    register long x5 __asm__("x5") = f;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8),"r"(x1),"r"(x2),"r"(x3),"r"(x4),"r"(x5) : "memory");
    return x0;
}

void *memset(void *dst, int c, unsigned long n) {
    unsigned char *p = (unsigned char *)dst;
    while (n--) *p++ = (unsigned char)c;
    return dst;
}

void _start(void) {
    int fd = -1;
    struct { long s; long ns; } ts = { 1, 0 };
    for (;;) {
        if (fd < 0) {
            fd = (int)sc(56, -100, (long)"/dev/input/event1", 0, 0, 0, 0);
            if (fd < 0)
                fd = (int)sc(56, -100, (long)"/dev/input/event0", 0, 0, 0, 0);
            if (fd < 0) { sc(101, (long)&ts, 0, 0, 0, 0, 0); continue; }
        }
        struct { long sec; long usec; unsigned short type; unsigned short code; int val; } ev[8];
        long n = sc(63, fd, (long)ev, sizeof(ev), 0, 0, 0);
        if (n <= 0) { sc(57, fd, 0, 0, 0, 0, 0); fd = -1; sc(101, (long)&ts, 0, 0, 0, 0, 0); continue; }
        long cnt = n / (long)sizeof(ev[0]);
        for (long i = 0; i < cnt; i++) {
            if (ev[i].type == 1 && ev[i].code == 116 && ev[i].val == 1) {
                long pid = sc(220, 17, 0, 0, 0, 0, 0);
                if (pid == 0) {
                    char *const argv[] = { "/usr/bin/sleep-toggle", 0 };
                    char *const envp[] = { "PATH=/bin:/sbin:/usr/bin:/usr/sbin", 0 };
                    sc(221, (long)"/usr/bin/sleep-toggle", (long)argv, (long)envp, 0, 0, 0);
                    sc(93, 127, 0, 0, 0, 0, 0);
                } else if (pid > 0) {
                    int st = 0;
                    sc(260, pid, (long)&st, 0, 0, 0, 0);
                }
            }
        }
    }
}
