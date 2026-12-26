// SPDX-License-Identifier: GPL-2.0-only
// KianV Angstroem
// Copyright (c) 2026 Hirosh Dabui

#include <linux/delay.h>
#include <linux/init.h>
#include <linux/jiffies.h>
#include <linux/mtd/mtd.h>
#include <linux/mutex.h>
#include <linux/slab.h>
#include <linux/sizes.h>
#include <asm/io.h>
#include <asm/sbi.h>

enum {
	SBI_CONFIG_NOR = 0x094b5601,
	NOR_PROBE = 0, NOR_READ, NOR_PROGRAM, NOR_ERASE, NOR_STATUS,
	NOR_PAGE = 256, NOR_SECTOR = 4096,
};

static DEFINE_MUTEX(nor_lock);
static struct mtd_info nor;
static u8 *bounce;

static int nor_wait(void)
{
	unsigned long deadline = jiffies + 10 * HZ;
	struct sbiret ret;

	do {
		ret = sbi_ecall(SBI_CONFIG_NOR, NOR_STATUS);
		if (ret.error || !ret.value)
			return sbi_err_map_linux_errno(ret.error);
		usleep_range(1000, 2000);
	} while (time_before(jiffies, deadline));

	return -ETIMEDOUT;
}

static int nor_read(struct mtd_info *mtd, loff_t from, size_t len,
		    size_t *retlen, u8 *buf)
{
	int err = 0;

	mutex_lock(&nor_lock);
	*retlen = 0;
	while (len) {
		size_t count = min_t(size_t, len, NOR_PAGE);
		struct sbiret ret = sbi_ecall(SBI_CONFIG_NOR, NOR_READ,
					      (unsigned long)from,
					      virt_to_phys(bounce), count);

		err = sbi_err_map_linux_errno(ret.error);
		if (err)
			break;
		memcpy(buf, bounce, count);
		*retlen += count;
		from += count;
		buf += count;
		len -= count;
	}
	mutex_unlock(&nor_lock);
	return err;
}

static int nor_write(struct mtd_info *mtd, loff_t to, size_t len,
		     size_t *retlen, const u8 *buf)
{
	int err = 0;

	mutex_lock(&nor_lock);
	*retlen = 0;
	while (len) {
		size_t count = min_t(size_t, len, NOR_PAGE - (to & (NOR_PAGE - 1)));
		struct sbiret ret;

		memcpy(bounce, buf, count);
		ret = sbi_ecall(SBI_CONFIG_NOR, NOR_PROGRAM, (unsigned long)to,
				virt_to_phys(bounce), count);
		err = sbi_err_map_linux_errno(ret.error);
		if (!err)
			err = nor_wait();
		if (err)
			break;
		*retlen += count;
		to += count;
		buf += count;
		len -= count;
	}
	mutex_unlock(&nor_lock);
	return err;
}

static int nor_erase(struct mtd_info *mtd, struct erase_info *instr)
{
	int err = 0;
	u64 end = instr->addr + instr->len;

	if (!IS_ALIGNED(instr->addr | instr->len, NOR_SECTOR))
		return -EINVAL;
	mutex_lock(&nor_lock);
	for (u64 addr = instr->addr; addr < end; addr += NOR_SECTOR) {
		struct sbiret ret = sbi_ecall(SBI_CONFIG_NOR, NOR_ERASE,
					      (unsigned long)addr);

		err = sbi_err_map_linux_errno(ret.error);
		if (!err)
			err = nor_wait();
		if (err) {
			instr->fail_addr = addr;
			break;
		}
	}
	mutex_unlock(&nor_lock);
	return err;
}

static int __init kianv_nor_init(void)
{
	struct sbiret ret;
	int err;

	if (!sbi_probe_extension(SBI_CONFIG_NOR))
		return -ENODEV;

	ret = sbi_ecall(SBI_CONFIG_NOR, NOR_PROBE);
	if (ret.error || (ret.value != SZ_1M && ret.value != SZ_2M + SZ_1M))
		return -ENODEV;
	bounce = kmalloc(NOR_PAGE, GFP_KERNEL);
	if (!bounce)
		return -ENOMEM;

	nor.name = "data";
	nor.type = MTD_NORFLASH;
	nor.flags = MTD_CAP_NORFLASH;
	nor.size = ret.value;
	nor.erasesize = NOR_SECTOR;
	nor.writesize = 1;
	nor.writebufsize = NOR_PAGE;
	nor._read = nor_read;
	nor._write = nor_write;
	nor._erase = nor_erase;
	err = mtd_device_register(&nor, NULL, 0);
	if (err)
		kfree(bounce);
	return err;
}
device_initcall(kianv_nor_init);
