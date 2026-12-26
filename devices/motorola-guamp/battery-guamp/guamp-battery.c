// SPDX-License-Identifier: GPL-2.0
/*
 * Moto G9 Play: no driver for the PM6125 fuel gauge (QG) yet, so the charge is
 * estimated from the battery voltage. Rough: it drops under load and rises
 * while charging. It never reports less than 5%, so that a wrong estimate
 * does not make the system shut itself down.
 */
#include <linux/iio/consumer.h>
#include <linux/module.h>
#include <linux/platform_device.h>
#include <linux/power_supply.h>
#include <linux/property.h>

static const struct { int mv, pct; } curve[] = {
	{ 3550, 5 }, { 3680, 10 }, { 3730, 20 }, { 3780, 30 }, { 3820, 40 },
	{ 3870, 50 }, { 3940, 60 }, { 4030, 70 }, { 4130, 80 }, { 4250, 90 },
	{ 4350, 100 },
};

static int percent(int mv)
{
	int i;

	if (mv <= curve[0].mv)
		return curve[0].pct;
	for (i = 1; i < ARRAY_SIZE(curve); i++)
		if (mv < curve[i].mv)
			return curve[i - 1].pct + (mv - curve[i - 1].mv) *
			       (curve[i].pct - curve[i - 1].pct) /
			       (curve[i].mv - curve[i - 1].mv);
	return 100;
}

static int guamp_bat_get(struct power_supply *psy, enum power_supply_property psp,
			 union power_supply_propval *val)
{
	struct iio_channel *vbat = power_supply_get_drvdata(psy);
	int raw, ret;

	switch (psp) {
	case POWER_SUPPLY_PROP_PRESENT:
		val->intval = 1;
		return 0;
	case POWER_SUPPLY_PROP_STATUS:
		val->intval = POWER_SUPPLY_STATUS_UNKNOWN;
		return 0;
	case POWER_SUPPLY_PROP_CAPACITY:
	case POWER_SUPPLY_PROP_VOLTAGE_NOW:
		ret = iio_read_channel_processed(vbat, &raw);
		if (ret < 0)
			return ret;
		/* the Qualcomm ADC answers in microvolts, IIO says millivolts */
		if (raw < 100000)
			raw *= 1000;
		val->intval = psp == POWER_SUPPLY_PROP_VOLTAGE_NOW ?
			      raw : percent(raw / 1000);
		return 0;
	default:
		return -EINVAL;
	}
}

static enum power_supply_property guamp_bat_props[] = {
	POWER_SUPPLY_PROP_PRESENT,
	POWER_SUPPLY_PROP_STATUS,
	POWER_SUPPLY_PROP_CAPACITY,
	POWER_SUPPLY_PROP_VOLTAGE_NOW,
};

static const struct power_supply_desc guamp_bat_desc = {
	.name = "battery",
	.type = POWER_SUPPLY_TYPE_BATTERY,
	.properties = guamp_bat_props,
	.num_properties = ARRAY_SIZE(guamp_bat_props),
	.get_property = guamp_bat_get,
};

static int guamp_bat_probe(struct platform_device *pdev)
{
	struct power_supply_config cfg = {};
	struct iio_channel *vbat;

	vbat = devm_iio_channel_get(&pdev->dev, "voltage");
	if (IS_ERR(vbat))
		return PTR_ERR(vbat);
	cfg.drv_data = vbat;
	cfg.fwnode = dev_fwnode(&pdev->dev);
	return PTR_ERR_OR_ZERO(devm_power_supply_register(&pdev->dev,
							  &guamp_bat_desc, &cfg));
}

static const struct of_device_id guamp_bat_match[] = {
	{ .compatible = "motorola,guamp-battery-estimate" },
	{ }
};
MODULE_DEVICE_TABLE(of, guamp_bat_match);

static struct platform_driver guamp_bat_driver = {
	.driver = { .name = "guamp-battery", .of_match_table = guamp_bat_match },
	.probe = guamp_bat_probe,
};
module_platform_driver(guamp_bat_driver);

MODULE_DESCRIPTION("Moto G9 Play battery estimate from voltage");
MODULE_LICENSE("GPL");
