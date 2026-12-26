#!/bin/sh
# guamp Wi-Fi, part 2 (hooks-cleanup: the system is mounted on /sysroot):
# install the file server the modem needs and the script that starts it all
mkdir -p /sysroot/usr/local/bin /sysroot/etc/local.d
cp /wifi/tqftpserv /sysroot/usr/local/bin/tqftpserv
cp /wifi/guamp-wifi.start /sysroot/etc/local.d/guamp-wifi.start
chmod 755 /sysroot/usr/local/bin/tqftpserv /sysroot/etc/local.d/guamp-wifi.start
cp /wifi/guamp-ampid /sysroot/usr/local/bin/guamp-ampid
chmod 755 /sysroot/usr/local/bin/guamp-ampid

# Portuguese, once: the language list in Settings comes up empty (bug), so
# set the preference in the file where the interface keeps it
f=/sysroot/home/cheip/.local/share/cheip/data.json
mark=/sysroot/var/lib/guamp-lang-set
if [ -f "$f" ] && [ ! -e $mark ]; then
	cp -p "$f" "$f.bak"
	if grep -q '"lang": *"' "$f"; then
		sed 's/"lang": *"[^"]*"/"lang": "pt"/' "$f.bak" > "$f"
	elif grep -q '"prefs": *{}' "$f"; then
		sed 's/"prefs": *{}/"prefs": {"lang": "pt"}/' "$f.bak" > "$f"
	else
		sed 's/"prefs": *{/"prefs": {"lang": "pt",/' "$f.bak" > "$f"
	fi
	mkdir -p /sysroot/var/lib && touch $mark
fi
