# RISC-V 子系统

详见 [新版实现报告](../tdm/Laser-TDM.pdf)。本目录 out 下保留激光优化前的对照报告。

## 阅读顺序

1. 完整 Block Design 见 block.svg。
2. FPGA_project.srcs/sources_1/new/design_file.v 在 BD 外实例化 schedule。rv_rules.v 封装 VexRiscv_Min.v，后者来自 pythondata-cpu-vexriscv 1.0.1.post407，保留原文件和 LICENSE.VexRiscv。核使用 RV32I、32 KiB 指令 RAM、16 KiB 数据 RAM，时钟 25.2 MHz。指令 RAM 上电由 rules.mem 初始化。
3. PS7 经 M_AXI_GP0、rv_axi、rv_mem 到达 loader。原有 EMIO 键盘、HP0 贴图及音频、HP1 视频通道继续工作在各自原路径。软核未直接访问外部 DDR。
4. C 程序按状态变化提交发射决定。标签等于 2 位存活状态拼接 9 位计时器。高存活位为右，低位为左。每个时点只需一次提交，使用单条带标签寄存器。未实现提案中 64 条通用 FIFO、整套符卡脚本和通用 FIRE_RING。0、5、20 是目前支持的三种决定，5 表示米弹，20 表示环弹。前半周期由左侧发射，后半周期由右侧发射。不能仅改数量就改变扇形几何。
5. 若标签不匹配、软核复位或手动选择旧规则，按原 RTL 发射。标签没有独立递增帧号，适用于当前只依赖计时和存活状态的无历史规则。未来迁移依赖随机数或历史的规则时需增加帧号、提交确认和超时处理。

## 复现

- Vivado 2019.1 的 Tcl 批处理命令为 vivado -mode batch -source rv/run.tcl。需要从工程根目录运行。脚本复用 setup_usb_host.tcl，并将实现输出隔离在 rv/out。直接运行 setup_usb_host.tcl 会覆盖工程根级两份位流。若移动工程，检查 XPR 内 XPM 库的位置，脚本也从 XILINX_VIVADO 读取该库。
- rv/sim.cmd 运行双固件测试。rv/pair.cmd 对比原始模块副本 old.v 和新模块。两者从工程根目录依次执行，使用本机 D 盘安装路径。检查 sim.log 和 pair.log 的 PASS 行和 Fatal 字样，不能只看进程返回值。XSim 使用缩短的帧间等待，时间用周期数和实际 25.2 MHz 折算。仿真覆盖双妖精开局，未对整局或 HDMI 输出逐帧验证。
- 默认 rules.c 在 23、29 时点发射左侧米弹。左侧阵亡后由右侧在 53、59 发射。第二份固件将 29 改为 27，59 改为 57。环弹仍按各自 20、50 时点发射。用 Zig 0.13.0，环境变量 ZIG 指向 zig.exe，执行 python rv/build.py 可重建两份固件。编译目标 generic_rv32。当前链接脚本与镜像打包只支持代码和立即数，不支持从指令 RAM 执行数据读取，勿使用常量表或初始化全局变量。
- RV32I 内部数据总线的 0x8000 至 0xBFFF 为数据 RAM。0x10000 读取状态，0x10004 写入 (状态 << 8) | 数量，0x10008 写入诊断值 SECOND。该值用于区分固件。
- ARM 侧 rvload.c 已用 SDK 2019.1 arm-linux-gnueabihf-gcc -O2 -Wall -static -s rv/rvload.c -o rv/rvload 编译。仅匹配本次位流，需有访问该 GP0 地址窗口的 Linux 环境，尚未集成进启动镜像。rvload status 查询，rvload alternate.rv 更换固件，rvload rules.rv 恢复，rvload legacy 强制旧逻辑。载入前检查 RV01、格式版本、长度与 CRC32。保持核复位，按字写入并完整回读，再释放。板端总线、操作系统权限与时序仍须实测。
- ARM 物理基址 0x42000000。偏移 0x0000 至 0x7FFF 仅在保持复位时读写代码。0xF000 写 0x52560001 复位，0x52560000 运行，0x52560002 选择旧逻辑。读状态位 0 为保持复位，1 为旧规则，2 为命令有效，3 为已就绪，4 为视频故障锁存，12:5 为 SECOND。0xF004、F008、F00C、F010、F014 分别为快照、命令、提交次数、未就绪回退次数、非零发射请求次数。
- 公开启动包不含背景音乐。位流只负责 PL 配置，完整游戏仍依赖原工程匹配的 PS 初始化、DDR 资源加载及键盘服务。未上板，不能从仿真推断实板 HDMI、USB 或 TF 卡启动成功。

