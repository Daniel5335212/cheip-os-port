# Motorola Moto G9 Play (guamp), SM6115

**Estado: não testado em hardware.** O que foi conferido: os dois device
trees compilam e o U-Boot de teste compila. Kernel e sistema ainda não foram
construídos.

## Arquivos
- `sm6115-motorola-guamp.dts`: etapa 1 (framebuffer do bootloader, botões, eMMC, SD, USB).
- `sm6115-motorola-guamp-holitech.dts`: etapa 2, driver real da tela (só painel Holitech/Himax).
- `build-uboot.sh`: U-Boot como boot.img.
- `build.sh`, `device-motorola-guamp/`: pacotes do postmarketOS (kernel do port gta4l, mesmo chip).

## Antes de começar
- Desbloquear o bootloader (código oficial da Motorola). **Isso apaga o telefone.**
- Fazer backup e baixar o firmware original do seu modelo, para poder voltar.

## Etapa 1: testar o U-Boot sem gravar nada
    fastboot boot uboot-guamp-teste.img

O bootloader da Motorola junta os overlays da partição `dtbo` ao nosso device
tree e volta pro fastboot se não conseguir. `*-abl-stubs.dtsi` existe pra essa
junção dar certo sem apagar o `dtbo` (conferido com `fdtoverlay` contra o dtbo
de um LineageOS; no aparelho ainda não). Esperado: menu do U-Boot na tela.

## Etapa 2: construir o sistema
1. Faça um fork do cheip-os, adicione esta pasta e, em Actions, rode
   "Port images" com `motorola-guamp`.
2. Embrulhe o `boot.img` gerado com o U-Boot, usando
   `u-boot-gta4l/UBOOT-BOOTIMG.py` de github.com/limonabisi/pmaports-gta4l
   (precisa de `u-boot-nodtb.bin.gz` e do DTB do U-Boot, gerados pelo build-uboot.sh).
3. Teste com `fastboot boot`. Só depois grave (`fastboot flash boot`,
   `fastboot flash userdata motorola-guamp.img`). **userdata apaga o Android.**

Acesso: USB (rede/SSH). Senha inicial das imagens de teste: 147147.

## Falta
Touch (Himax HX83102D via SPI, sem driver conferido no mainline para este uso),
Wi-Fi/Bluetooth, bateria e carregamento, GPU, áudio, modem, câmeras, sensores.
**Carregamento não funciona no Linux: não deixe a bateria baixar.**

## Créditos
Valores da placa: moto-sm6115/kernel_devicetree. Kernel: LinuxForGta4l e
limonabisi. Val Packett enviou em 11/2026 um device tree do guamp testado
(lista phone-devel): quando disponível, use o dela.
