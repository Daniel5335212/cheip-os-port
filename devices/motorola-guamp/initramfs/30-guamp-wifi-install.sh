#!/bin/sh
# guamp Wi-Fi, part 2 (hooks-cleanup: the system is mounted on /sysroot):
# install the file server the modem needs and the script that starts it all
mkdir -p /sysroot/usr/local/bin /sysroot/etc/local.d
cp /wifi/tqftpserv /sysroot/usr/local/bin/tqftpserv
cp /wifi/guamp-wifi.start /sysroot/etc/local.d/guamp-wifi.start
chmod 755 /sysroot/usr/local/bin/tqftpserv /sysroot/etc/local.d/guamp-wifi.start
cp /wifi/guamp-ampid /sysroot/usr/local/bin/guamp-ampid
chmod 755 /sysroot/usr/local/bin/guamp-ampid
