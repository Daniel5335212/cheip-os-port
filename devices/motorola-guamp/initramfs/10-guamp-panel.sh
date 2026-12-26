#!/bin/sh
# guamp: panel driver (module), before the touch firmware is loaded: powering
# the panel resets the chip both share
printf /dev/guamp-fw > /sys/module/firmware_class/parameters/path
insmod /panel/panel-guamp.ko || echo "panel-guamp: insmod failed" > /dev/kmsg
sleep 5
insmod /panel/guamp-battery.ko || echo "guamp-battery: insmod failed" > /dev/kmsg
