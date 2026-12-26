/* Prints the chip ID (register 0) of the speaker amplifier at 0x34. Read only. */
#include <fcntl.h>
#include <linux/i2c.h>
#include <linux/i2c-dev.h>
#include <stdio.h>
#include <sys/ioctl.h>
#include <unistd.h>

int main(void)
{
	for (int bus = 0; bus < 8; bus++) {
		char path[32];
		unsigned char reg = 0, val[2] = {0, 0};
		struct i2c_msg m[2] = {
			{ .addr = 0x34, .flags = 0, .len = 1, .buf = &reg },
			{ .addr = 0x34, .flags = I2C_M_RD, .len = 2, .buf = val },
		};
		struct i2c_rdwr_ioctl_data d = { .msgs = m, .nmsgs = 2 };

		snprintf(path, sizeof(path), "/dev/i2c-%d", bus);
		int fd = open(path, O_RDWR);
		if (fd < 0)
			continue;
		if (ioctl(fd, I2C_RDWR, &d) == 2)
			printf("speaker amp: bus %d id 0x%02x%02x\n", bus, val[0], val[1]);
		close(fd);
	}
	puts("speaker amp: scan done");
	return 0;
}
