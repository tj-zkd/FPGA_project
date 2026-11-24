# AX7020 板载 USB-UART 键盘控制

## 使用步骤

1. 开发板供电，连接 HDMI 屏幕；使用 JTAG 调试启动方式，连接电脑与开发板的 JTAG 下载口。
2. 另外用数据线连接开发板的板载 USB-UART（CP2102）Micro-USB 口。JTAG 口和串口不是同一个接口，两个都要接。电脑设备管理器应出现 CP210x USB to UART 的 COM 端口。
3. 双击本目录 start_board.cmd。它会复位 PS、初始化 PS、下载 touhou_uart.bit，然后将 keyboard.elf 下载到 ARM 片上 OCM 并启动。此操作不写 Flash；断电后需要重新执行。
4. 双击 ../pc_control/start_keyboard.cmd，选中 CP2102 对应 COM 端口，点“连接 / 断开”。控制窗口必须保持焦点。不要同时让串口终端占用同一个 COM 口。
5. Enter 或 P：开始、暂停/继续、胜负后重新开始。WASD 或方向键：移动，支持斜向。按住 Shift 低速移动并显示判定点。射击仍为自动。切换窗口会松开方向键。

只在 Vivado Program Device 下载 bit 文件不足以启用串口控制，还必须运行 ARM 程序。start_board.cmd 会完成两部分加载。
板载四个按键保留备用：KEY1上、KEY2下、KEY3左、KEY4右，KEY3+KEY4开始/暂停。

## 文件

- ../touhou_uart.bit：本版本 FPGA 配置，使用 1080P30 HDMI。
- keyboard.elf：ARM Cortex-A9 裸机程序，运行地址 0x00010000，不使用 DDR/Linux。
- ps7_init.tcl：与本版本 PS 配置配套的初始化文件。
- run_keyboard.tcl：XSCT/JTAG 加载过程。
- main.c、start.S、linker.ld、parser.h：ARM 程序与数据包解析源码。
- ../FPGA_project.srcs/sources_1/new/ps_keyboard.v：PS→PL 同步和 300ms 失联保护。
- ../pc_control/keyboard_uart.py：电脑键盘控制窗口，串口库在 vendor/ 中。
- ../setup_uart.tcl：Vivado 2019.1 构建脚本；串口所在 BANK501 设置为1.8V。

PS 的 UART1 在 MIO48(TX)/MIO49(RX)，板上电平转换后连接 CP2102。串口不能通过 PL 的 XDC 直接绑定到这两个 MIO。
本版本 GPIO EMIO[4:0] 为上、下、左、右、开始，EMIO[5] 为更新翻转标记；未使用额外板外连线。PS 的寄存器更新是原子写，PL经过两级同步和额外一拍后捕获稳定的掩码。

## 通信协议与保护

115200 baud，8N1，无流控。电脑每20ms发送三字节：A5、mask、mask XOR FF。mask仅低5位有效。
开始位是按住状态，游戏自行检测上升沿；持续按住不会反复切换暂停。
ARM只转发范围和校验均正确的数据包。PL端约300ms未检测到新的有效包就自动清零，防止拔线、进程退出或ARM停止后角色持续移动。该保护不依赖ARM程序继续运行。

## 重新构建

先关闭 Vivado 中的该工程，再在 Tcl Console 执行：
source E:/FPGA/FPGA_project/FPGA_project/setup_uart.tcl
然后在 PowerShell 执行本目录 build_firmware.ps1。需要本机 Vivado/SDK 2019.1。
初始化文件必须和硬件配置配套；不要用旧 setup_game.tcl / setup_hdmi.tcl 重建这个带 PS 的版本。

## 验证范围

ARM 程序已编译；主机单元测试覆盖所有按键组合、校验错误、重新同步。
控制窗口测试使用模拟串口，检查组合键、自动重复、松键、失焦和断开。
FPGA仿真覆盖掩码同步、心跳刷新、超时、松键、复位与重连。
完整游戏顶层仿真覆盖1080P有效画面、无未知RGB像素，以及模拟PS GPIO后的开始、移动、暂停/继续。
这些测试不等于真实CP2102链路和ARM执行验证；仍需接板后按使用步骤确认。

最终构建（2026-11-10）：WNS 3.705 ns，WHS 0.055 ns，建立/保持失败端点均为0。
DRC无错误，保留原游戏DSP流水线建议和BRAM异步控制等59项警告，未通过降级严重性隐藏检查。
已核对PS生成配置：UART参考时钟100MHz，MIO48/49为LVCMOS 1.8V；初始化文件与本次bit配套。
当前电脑枚举未看到CP2102，仅有其他COM端口，所以没有自动下载到实物板或宣称实机串口验证通过。
