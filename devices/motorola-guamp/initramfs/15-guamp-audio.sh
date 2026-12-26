#!/bin/sh
# guamp: sound card and speaker amplifier; the card appears once the audio
# DSP is up. The register file is the phone's own, kept where it can be read.
mkdir -p /dev/guamp-fw
cp /audio/aw882xx_spk_reg.bin /dev/guamp-fw/
for m in soundwire-bus snd-soc-qcom-sdw snd-soc-sm8250 guamp-amp; do
	insmod /audio/$m.ko
done
