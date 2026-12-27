// SPDX-License-Identifier: GPL-2.0
/*
 * Moto G9 Play: first camera step. Powers the front sensor (S5K4H7) as the
 * phone's Android does, lists what answers on its I2C bus, then powers it
 * off. Not a camera driver.
 */
#include <linux/clk.h>
#include <linux/delay.h>
#include <linux/gpio/consumer.h>
#include <linux/i2c.h>
#include <linux/module.h>
#include <linux/regulator/consumer.h>

/* register 0x0000 (16-bit address) of whatever sits at addr: the sensor id */
static int read_id(struct i2c_adapter *adap, u8 addr, u8 *id)
{
	u8 reg[2] = { 0, 0 };
	struct i2c_msg msg[2] = {
		{ .addr = addr, .len = 2, .buf = reg },
		{ .addr = addr, .len = 2, .buf = id, .flags = I2C_M_RD },
	};

	return i2c_transfer(adap, msg, 2) == 2 ? 0 : -ENXIO;
}

static int camprobe_probe(struct i2c_client *client)
{
	struct device *dev = &client->dev;
	struct regulator_bulk_data supplies[] = {
		{ .supply = "vio" }, { .supply = "vana" }, { .supply = "vdig" },
	};
	struct gpio_desc *reset;
	struct clk *mclk;
	int ret, addr, found = 0;
	u8 id[2];

	ret = devm_regulator_bulk_get(dev, ARRAY_SIZE(supplies), supplies);
	if (ret)
		return dev_err_probe(dev, ret, "no supplies\n");
	mclk = devm_clk_get(dev, NULL);
	if (IS_ERR(mclk))
		return dev_err_probe(dev, PTR_ERR(mclk), "no clock\n");
	reset = devm_gpiod_get(dev, "reset", GPIOD_OUT_HIGH);
	if (IS_ERR(reset))
		return dev_err_probe(dev, PTR_ERR(reset), "no reset pin\n");

	ret = regulator_bulk_enable(ARRAY_SIZE(supplies), supplies);
	if (ret)
		return dev_err_probe(dev, ret, "power on failed\n");
	clk_set_rate(mclk, 24000000);
	ret = clk_prepare_enable(mclk);
	if (ret)
		goto off;
	usleep_range(2000, 3000);
	gpiod_set_value_cansleep(reset, 0);
	msleep(20);

	for (addr = 0x08; addr < 0x78; addr++) {
		if (read_id(client->adapter, addr, id))
			continue;
		dev_info(dev, "answers at 0x%02x, id %02x%02x\n",
			 addr, id[0], id[1]);
		found++;
	}
	dev_info(dev, "done, %d device(s), clock %lu Hz\n",
		 found, clk_get_rate(mclk));

	gpiod_set_value_cansleep(reset, 1);
	clk_disable_unprepare(mclk);
off:
	regulator_bulk_disable(ARRAY_SIZE(supplies), supplies);
	return ret;
}

static const struct of_device_id camprobe_match[] = {
	{ .compatible = "motorola,guamp-camprobe" },
	{ }
};
MODULE_DEVICE_TABLE(of, camprobe_match);

static struct i2c_driver camprobe_driver = {
	.driver = { .name = "guamp-camprobe", .of_match_table = camprobe_match },
	.probe = camprobe_probe,
};
module_i2c_driver(camprobe_driver);

MODULE_DESCRIPTION("Moto G9 Play front camera sensor check");
MODULE_LICENSE("GPL");
