// SPDX-License-Identifier: GPL-2.0
/*
 * Moto G9 Play speaker amplifier, Awinic AW88258 (chip id 0x1852), I2S.
 * Small first driver: the register values come from the phone's own
 * aw882xx_spk_reg.bin (pairs of little endian register, value), and the
 * volume is held well down, as there is no speaker protection here.
 */
#include <linux/delay.h>
#include <linux/firmware.h>
#include <linux/gpio/consumer.h>
#include <linux/i2c.h>
#include <linux/module.h>
#include <linux/regmap.h>
#include <linux/unaligned.h>
#include <sound/pcm.h>
#include <sound/soc.h>

#define REG_ID		0x00
#define REG_SYSST	0x01
#define REG_SYSCTRL	0x04
#define REG_SYSCTRL2	0x05
#define REG_VOLUME	0x0c	/* bits 15:8, 0 is loudest */

#define CHIP_ID		0x1852
#define PWDN		BIT(0)
#define AMPPD		BIT(1)
#define HMUTE		BIT(4)	/* in SYSCTRL2 */
#define PLL_LOCKED	BIT(0)
#define CLK_STABLE	BIT(4)
/* 12 dB down: the upper nibble counts 6 dB steps */
#define VOLUME		0x2000

struct guamp_amp {
	struct regmap *map;
	struct gpio_desc *reset;
	bool loaded;
};

static int guamp_amp_load(struct snd_soc_component *c)
{
	struct guamp_amp *amp = snd_soc_component_get_drvdata(c);
	const struct firmware *fw;
	int i, ret;

	if (amp->loaded)
		return 0;
	ret = request_firmware(&fw, "aw882xx_spk_reg.bin", c->dev);
	if (ret)
		return ret;
	for (i = 0; i + 4 <= fw->size && !ret; i += 4) {
		unsigned int reg = get_unaligned_le16(fw->data + i);
		unsigned int val = get_unaligned_le16(fw->data + i + 2);

		if (reg == REG_SYSCTRL)
			val |= PWDN | AMPPD;
		if (reg == REG_SYSCTRL2)
			val |= HMUTE;
		if (reg == REG_VOLUME)
			val = (val & 0x00ff) | VOLUME;
		ret = regmap_write(amp->map, reg, val);
	}
	release_firmware(fw);
	amp->loaded = !ret;
	return ret;
}

static void guamp_amp_off(struct guamp_amp *amp)
{
	regmap_set_bits(amp->map, REG_SYSCTRL2, HMUTE);
	regmap_set_bits(amp->map, REG_SYSCTRL, AMPPD);
	regmap_set_bits(amp->map, REG_SYSCTRL, PWDN);
}

static int guamp_amp_mute(struct snd_soc_dai *dai, int mute, int stream)
{
	struct snd_soc_component *c = dai->component;
	struct guamp_amp *amp = snd_soc_component_get_drvdata(c);
	unsigned int st = 0;
	int ret;

	if (mute) {
		guamp_amp_off(amp);
		return 0;
	}
	ret = guamp_amp_load(c);
	if (ret) {
		dev_err(c->dev, "register file not loaded: %d\n", ret);
		return ret;
	}
	regmap_clear_bits(amp->map, REG_SYSCTRL, PWDN);
	ret = regmap_read_poll_timeout(amp->map, REG_SYSST, st,
				       (st & (PLL_LOCKED | CLK_STABLE)) ==
				       (PLL_LOCKED | CLK_STABLE), 2000, 100000);
	if (ret) {
		/* no I2S clock: stay off rather than play noise */
		dev_err(c->dev, "no clock at the amplifier, status %04x\n", st);
		guamp_amp_off(amp);
		return ret;
	}
	regmap_clear_bits(amp->map, REG_SYSCTRL, AMPPD);
	usleep_range(1000, 2000);
	regmap_clear_bits(amp->map, REG_SYSCTRL2, HMUTE);
	dev_info(c->dev, "speaker on\n");
	return 0;
}

static const struct snd_soc_dai_ops guamp_amp_dai_ops = {
	.mute_stream = guamp_amp_mute,
	.no_capture_mute = 1,
};

static struct snd_soc_dai_driver guamp_amp_dai = {
	.name = "guamp-amp",
	.playback = {
		.stream_name = "Speaker Playback",
		.channels_min = 1,
		.channels_max = 2,
		.rates = SNDRV_PCM_RATE_48000,
		.formats = SNDRV_PCM_FMTBIT_S16_LE,
	},
	.ops = &guamp_amp_dai_ops,
};

static const struct snd_soc_component_driver guamp_amp_component = {
	.name = "guamp-amp",
};

static const struct regmap_config guamp_amp_regmap = {
	.reg_bits = 8,
	.val_bits = 16,
	.val_format_endian = REGMAP_ENDIAN_BIG,
	.max_register = 0xff,
};

static int guamp_amp_probe(struct i2c_client *i2c)
{
	struct guamp_amp *amp;
	unsigned int id;
	int ret;

	amp = devm_kzalloc(&i2c->dev, sizeof(*amp), GFP_KERNEL);
	if (!amp)
		return -ENOMEM;
	amp->reset = devm_gpiod_get(&i2c->dev, "reset", GPIOD_OUT_HIGH);
	if (IS_ERR(amp->reset))
		return PTR_ERR(amp->reset);
	usleep_range(1000, 2000);
	gpiod_set_value_cansleep(amp->reset, 0);
	usleep_range(3000, 4000);

	amp->map = devm_regmap_init_i2c(i2c, &guamp_amp_regmap);
	if (IS_ERR(amp->map))
		return PTR_ERR(amp->map);
	ret = regmap_read(amp->map, REG_ID, &id);
	if (ret)
		return ret;
	if (id != CHIP_ID)
		return dev_err_probe(&i2c->dev, -ENODEV,
				     "unknown chip id %04x\n", id);
	i2c_set_clientdata(i2c, amp);
	return devm_snd_soc_register_component(&i2c->dev, &guamp_amp_component,
					       &guamp_amp_dai, 1);
}

static const struct of_device_id guamp_amp_match[] = {
	{ .compatible = "motorola,guamp-aw88258" },
	{ }
};
MODULE_DEVICE_TABLE(of, guamp_amp_match);

static struct i2c_driver guamp_amp_driver = {
	.driver = { .name = "guamp-amp", .of_match_table = guamp_amp_match },
	.probe = guamp_amp_probe,
};
module_i2c_driver(guamp_amp_driver);

MODULE_DESCRIPTION("Moto G9 Play speaker amplifier (AW88258)");
MODULE_LICENSE("GPL");
