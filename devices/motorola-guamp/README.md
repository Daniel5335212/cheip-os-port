# Motorola Moto G9 Play (guamp), SM6115

**Estado: experimental, ainda não inicia o Linux no aparelho.** O que foi conferido: os dois device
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
    sh build-uboot.sh uboot-guamp-teste.img boot.img   # boot.img do LineageOS
    fastboot boot uboot-guamp-teste.img

Testado num XT2083-1 com LineageOS:
- o bootloader aceita o empacotamento com o device tree do LineageOS;
- com o nosso device tree no lugar, ele volta pro fastboot.

Por isso a imagem leva o do LineageOS pro bootloader e o nosso dentro do
U-Boot. Confirmado no aparelho: o U-Boot inicia, mostra o menu na tela e os botões
funcionam. **O Linux ainda não foi testado.** Essa imagem
não deve ser distribuída junto com o repositório: contém o DTB do LineageOS.

## Etapa 2: construir o sistema
1. Faça um fork do cheip-os, adicione esta pasta e, em Actions, rode
   "Port images" com `motorola-guamp`.
2. Junte o `boot.img` gerado com o U-Boot (o LineageOS vem em segundo):
   `sh build-uboot.sh linux-guamp.img boot.img motorola-guamp-boot.img`
3. Teste com `fastboot boot linux-guamp.img`: nada é gravado, e sem o sistema
   no userdata o Linux deve parar antes de abrir o Cheip OS. Testado num
   XT2083-1: chega ao shell de depuração do postmarketOS, com a tela ligada.
   Gravar `motorola-guamp.img` no userdata **apaga o Android**.

O bootloader da Motorola recusa o `flash userdata` (`flash permission denied`).
Grave pelo U-Boot, o que funciona num XT2083-1:
`sh build-uboot.sh uboot-gravar.img boot.img`, `fastboot boot uboot-gravar.img`,
menu `Enable fastboot mode`, `fastboot flash userdata motorola-guamp.img`.

Acesso: USB (rede/SSH). Senha inicial das imagens de teste: 147147.

## Touch
Funciona no XT2083-1 (painel Holitech, Himax HX83102D via SPI), testado no
shell de depuração com o driver `himax-hx83102e-spi` carregado com
`panel=hx83102d_hlt`. O firmware vem de
github.com/TheMuppets/proprietary_vendor_motorola_guamp
(`proprietary/vendor/firmware/hlt_Himax_firmware.bin`), passado por
`himax-firmware.py`, e vai como `/lib/firmware/Himax_firmware.bin`.
Para o sistema
instalado, por enquanto, um hook no initramfs da imagem de boot carrega o
driver (ele continua carregado depois). **Ainda falta** pôr isso no pacote do
aparelho.

## Falta
Wi-Fi/Bluetooth, bateria e carregamento, GPU, áudio, modem, câmeras, sensores.
**Carregamento não funciona no Linux: não deixe a bateria baixar.**

## Créditos
Valores da placa: moto-sm6115/kernel_devicetree. Kernel: LinuxForGta4l e
limonabisi. Val Packett enviou em 11/2026 um device tree do guamp testado
(lista phone-devel): quando disponível, use o dela.
