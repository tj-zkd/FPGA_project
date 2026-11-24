# AX7020 直接连接 USB 键盘

## 接线与启动

1. 断电后，在 J5、J6 两处都安装跳线帽，选择 HOST 模式。键盘插在 J3 的 USB HOST（普通 USB-A）接口。J4 USB SLAVE 和 UART 接口不用于插键盘。接口和跳线定义来自 AX7020 用户手册第6.4节。
2. 接好开发板电源、HDMI 和 JTAG 下载线，使用 JTAG 调试启动模式。USB-UART 线仅用于查看启动日志，可不接；不需要电脑键盘控制窗口。
3. 双击本目录 start_usb_keyboard.cmd，等待脚本加载游戏和 Linux，随后再等待 USB 键盘枚举。启动时可能需要数十秒，实际取决于 JTAG 速度。
4. 在直接连接开发板的键盘上按 Enter 开始；WASD 或方向键移动，按住左或右 Shift 低速移动并显示判定点，Enter/P 暂停、继续、胜负后重开。射击自动进行，支持斜向移动；相反方向同时按下时抵消。普通有线 USB 键盘作为首选验证设备。

电脑仅负责这次 JTAG 加载。加载完成后，不运行 PC 控制程序，游戏按键来自板子的 USB HOST。
当前包不写 Flash、不生成 SD 卡自启动镜像；断电后仍需要电脑重新运行加载脚本。
**不能只在 Program Device 下载 bit 文件**，必须同时启动配套 Linux 和键盘服务；加载脚本会完成这些操作。
旧串口版 touhou_uart.bit、uart_control/keyboard.elf 和配套初始化文件仍保留。

## 包内文件

- ../touhou_usb_keyboard.bit：启用了 PS DDR、USB0、MIO GPIO 和 EMIO 控制接口的游戏电路。
- ps7_init.tcl：与该版本匹配的 DDR/USB PHY 初始化。
- zImage：从用户已有的 ALINX PetaLinux 2023.1 资料包提取的 Linux 6.1.5 内核，含原内置 rootfs。
- system.dtb：基于配套设备树修改；USB0强制HOST，禁用本游戏不存在的旧PL AXI外设。
- keyboard_initramfs.cpio.gz：启动覆盖层，自动运行本项目的USB键盘服务。
- touhou-usb-keyboard：ARM Linux静态链接程序，通过USB evdev读取按键，通过GPIO字符设备请求EMIO0..6。
- boot_linux.elf：设置ARM Linux入口状态并跳转至zImage。
- boot_manifest.json：启动文件的大小、地址及SHA256记录。
- ../setup_usb_host.tcl：当前版本Vivado构建脚本。旧setup_uart.tcl/setup_game.tcl不能直接重建当前带DDR的顶层。

启动占用低512MiB DDR范围，未将板卡全部DDR都交给Linux。游戏图像仍由PL的BRAM渲染，输出保持1080P30。
软件根据GPIO芯片名称识别Zynq GPIO，申请偏移54..60，也就是EMIO0..6；低5位是游戏按键，第5位是心跳翻转标记，第6位是低速键。板载按键仍能备用。
20ms发送一次完整按住状态。拔掉键盘会释放所有按键并等待重新接入；若Linux服务或整个ARM停止发送，原PL的约300ms超时保护会清零按键。

## 可选调试

连接UART口，用115200、8N1查看Linux启动日志和“USB keyboard: /dev/input/event...”信息。
若出现“Waiting for a USB keyboard”，先确认J5/J6均已安装、键盘插J3 HOST。
若脚本报告DDR检查失败，不继续启动；检查是否使用本包的ps7_init.tcl与bit，而非旧串口版初始化文件。
若一直看不到USB枚举，记录UART的USB/PHY相关日志；无实机日志时不能判断是跳线、电源、键盘还是驱动问题。

## 重新构建

本机SDK/Vivado路径为E:/vivado/.../2019.1。
关闭Vivado中当前工程，在Tcl Console执行：
source E:/FPGA/FPGA_project/FPGA_project/setup_usb_host.tcl

然后在PowerShell执行本目录build_bridge.ps1、build_boot_stub.ps1，使用Python执行build_assets.py和finalize_package.py。
Linux来源：E:/FPGA/resource/AX7020_2023.1/course_s4_linux/01~07_ax_peta/sd_boot/image.ub。
DDR参数来自同资料包的course_s2_vitis/09_ps_xadc/Vivado/auto_create_project/ps_config.tcl。
内核驱动配置在kernel.config中，提取脚本验证所需驱动均为内置，且校验原FIT的hash。

## 验证范围与资料

原始内核配置确认内置：USB ChipIdea HOST、USB HID、Generic HID、evdev、Zynq GPIO字符设备以及gzip initramfs。
键盘映射测试覆盖所有组合、相反方向、方向键、Enter/P、小键盘Enter和松键。
启动包检查覆盖FIT哈希、ARM zImage头、设备树重编码、initramfs权限/内容、内存地址不重叠及ARM ELF结构。
电路仍需通过Vivado建立/保持时序和DRC，结果以../usb_timing_summary.txt、../usb_drc.txt为准。
当前电脑尚未识别到CP2102设备，未宣称真实USB枚举、Linux启动和物理按键已验证。

参考：
- 用户提供的AX7020UserManualV2.2.rst，第6.4节。
- AMD裸机USB驱动不支持Host模式：https://xilinx-wiki.atlassian.net/wiki/spaces/A/pages/18842117/Zynq+Standalone+USB+device+driver
- ARM Linux启动协议：https://kernel.org/doc/html/v5.17/arm/booting.html
- LinuxGPIO字符设备v1 API：https://www.kernel.org/doc/html/latest/userspace-api/gpio/chardev_v1.html

最终构建验证（2026-11-10）：建立/保持检查通过，失败端点为0；DRC无错误，保留原游戏DSP流水线和BRAM异步控制等建议。具体余量见usb_timing_summary.txt。
USB0、MIO GPIO和PHY全局复位已启用，复位为MIO46、1.8V；PS初始化文件与最终硬件匹配。
finalize_package.py通过；加载脚本使用模拟硬件验证了初始化、OCM重映射、DDR检查、下载地址和ARM入口顺序。
实机DDR训练、Linux启动、USB枚举和键盘操作尚未验证；首次试运行若失败，请保留加载窗口与UART启动日志。

## 实机排查记录

已通过COM7确认两项启动修正：
- OCM移高后还必须将SCU过滤起始地址0xF8F00040设为0，内核才能使用低地址DDR，否则ARM会落在异常向量。
- Linux 6.1的Zynq ChipIdea驱动需要usb-phy引用。设备树已补充ULPI PHY、0x170 viewport和VBUS控制。

修正后已实机看到Linux启动、Zynq GPIO服务运行，以及Compx 2.4G Wireless Receiver成功枚举为HID键盘，并由服务打开/dev/input/event0。
实机启动日志：serial_latest.log；用户按键记录：key_test.log。
