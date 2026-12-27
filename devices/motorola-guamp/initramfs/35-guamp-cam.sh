#!/bin/sh
# guamp: camera power chip (PM8008) and the front sensor check; the result is
# in dmesg (guamp-camprobe)
for m in qcom-pm8008 qcom-pm8008-regulator guamp-camprobe; do
	insmod /cam/$m.ko
done
