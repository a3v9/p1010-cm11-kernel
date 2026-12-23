/* Minimal static insmod for the P1010 stage 1 ramdisk: insmod FILE */
static char image[2 * 1024 * 1024];

static long sys3(long nr, long a, long b, long c)
{
	register long r7 __asm__("r7") = nr;
	register long r0 __asm__("r0") = a;
	register long r1 __asm__("r1") = b;
	register long r2 __asm__("r2") = c;
	__asm__ volatile("svc 0" : "+r"(r0) : "r"(r7), "r"(r1), "r"(r2) : "memory", "cc");
	return r0;
}

__attribute__((used)) void start_c(long *sp)
{
	long argc = sp[0], fd, n, len = 0, ret = 1;
	char **argv = (char **)(sp + 1);

	if (argc == 2) {
		fd = sys3(5 /* open */, (long)argv[1], 0, 0);
		if (fd >= 0) {
			while ((n = sys3(3 /* read */, fd, (long)(image + len), sizeof(image) - len)) > 0)
				len += n;
			/* EEXIST: the kernel already has it */
			n = n < 0 ? n : sys3(128 /* init_module */, (long)image, len, (long)"");
			ret = (n == 0 || n == -17) ? 0 : 2;
		}
	}
	sys3(1 /* exit */, ret, 0, 0);
	for (;;)
		;
}

__asm__(".globl _start\n.type _start, %function\n_start:\n\tmov r0, sp\n\tbic sp, sp, #7\n\tb start_c\n");
