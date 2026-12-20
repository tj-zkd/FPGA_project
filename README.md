# FPGA_project

这个仓库主要用于曾匡栋和任禹帆的FPGA大作业

## AX7020 纯狐离线启动

下载 [BOOT.BIN](FPGA_project/sd_boot/effects/BOOT.BIN) 并复制到已有 FAT16 或 FAT32 启动分区根目录。若已有同名文件，请先备份。断电后把 J13 拨至 SD 档，接好 HDMI 和 J3 USB 键盘，重新上电即可运行。

公开版包含游戏音效，背景音乐由使用者自行提供。详见[启动包构建说明](FPGA_project/sd_boot/README.md)和[音频说明](FPGA_project/AUDIO.md)。

JTAG 调试使用 [start_junko.cmd](FPGA_project/start_junko.cmd)。现有 Vivado 工程为 [FPGA_project.xpr](FPGA_project/FPGA_project.xpr)。

WASD / 方向键：移动

Enter / P：暂停、继续，结束后重开