# AX7020 纯狐 SD 启动

将 effects/BOOT.BIN 复制到 TF 卡第一个 FAT 启动分区的根目录，文件名保持 BOOT.BIN。断电后将 J13 跳帽接到 SD 档（3–4 脚），再上电。J3 接 USB 键盘，J5 和 J6 保持安装。启动文件已经包含 PL 配置、Linux 内核、设备树、键盘服务和贴图。公开版保留游戏音效，背景音乐位置使用空头部。

## 重新打包

在 FPGA_project 目录运行以下命令，需要 Python 3 和 Xilinx SDK 2019.1 的 Bootgen。可通过 --bootgen 指定工具路径。脚本只在电脑上生成文件，不会写卡。

    python sd_boot/build.py

加入本地音乐时先按 AUDIO.md 生成 music.bin，再运行

    python sd_boot/build.py --music ../audio_tools/music.bin

带音乐的文件输出到 sd_boot/local/BOOT.BIN，仅供本地使用。每次换曲只需重新打包并替换卡上的 BOOT.BIN。修改 RTL 时先运行 Vivado 2019.1 的 setup_usb_host.tcl 更新 junko_usb_bd.bit。

本目录提供已编译的 AX7020 专用 junko_fsbl.elf 和 sd_linux.elf。前者启用 SD0、MIO40–45 和 MIO47，后者在 DDR 中完成 OCM 重映射后启动 Linux。sd_linux.S 对应的链接脚本为 usb_host_control/boot_linux.ld。更换开发板或修改 PS 时钟和 DDR 参数时需重新生成匹配的 FSBL。
