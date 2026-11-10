# AX7020 当前游戏工程的 XDC 编写指南

## 从哪里查资料

1. 开发板用户手册：E:/FPGA/resource/AX7020_2023.1/hardware/AX7020UserManualV2.2/AX7020UserManualV2.2.rst。第5章时钟、第7.1节 HDMI、第7.7节按键。
2. 原理图：E:/FPGA/resource/AX7020_2023.1/hardware/01_SCH/AX7020开发板原理图V2.0.pdf。用于核对实际板卡版本、BANK电源与外围连接。
3. 板厂配套 HDMI 例程：E:/FPGA/resource/AX7020_2023.1/course_s1_fpga/13_hdmi_out/auto_create_project/src/constraints/hdmi_out_test.xdc。
4. AMD UG903（约束原理、时钟与例外）：https://download.amd.com/docnav/documents/UG903_2023.1_English.pdf
5. AMD UG912（引脚、电平等属性）：https://docs.amd.com/r/2023.1-English/ug912-vivado-properties/PACKAGE_PIN

这些板卡资料与当前工程核对后的结论：PL晶振50 MHz接U18，KEY1接N15。前面LED教程截图存在与本板手册不一致的分配，不能再把N15当作系统时钟。

## XDC约束什么

Verilog定义电路功能和顶层端口；XDC把这些端口绑定到封装引脚，设置电气标准，并描述时钟和有效的时序例外。
端口名必须和 design_file.v 一致；大小写有区别。get_ports只查顶层端口，内部引脚/寄存器分别用get_pins/get_cells。

```tcl
set_property PACKAGE_PIN U18 [get_ports {sys_clk}]
set_property IOSTANDARD LVCMOS33 [get_ports {sys_clk}]
create_clock -period 20.000 -waveform {0.000 10.000} [get_ports {sys_clk}]
```

第一行指定物理管脚；第二行指定I/O标准；第三行告诉时序分析器输入周期20 ns。周期(ns)=1000/频率(MHz)。create_clock不会产生时钟，也不会把50 MHz变为别的频率；实际变频由Clocking Wizard/MMCM实现。
数组位用花括号：`[get_ports {key_n[0]}]`，防止Tcl把内层方括号解释为命令。`{key_n[*]}`表示匹配各位。

## 当前可直接使用的约束

下面是当前工程实际使用的文件内容；已经包含在工程中，不要再同时添加一份重复约束。

```tcl
set_property PACKAGE_PIN U18 [get_ports {sys_clk}]
set_property IOSTANDARD LVCMOS33 [get_ports {sys_clk}]
create_clock -period 20.000 -waveform {0.000 10.000} [get_ports sys_clk]
set_property IOSTANDARD TMDS_33 [get_ports TMDS_clk_n]
set_property PACKAGE_PIN N18 [get_ports TMDS_clk_p]
set_property IOSTANDARD TMDS_33 [get_ports TMDS_clk_p]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_n[0]}]
set_property PACKAGE_PIN V20 [get_ports {TMDS_data_p[0]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_p[0]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_n[1]}]
set_property PACKAGE_PIN T20 [get_ports {TMDS_data_p[1]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_p[1]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_n[2]}]
set_property PACKAGE_PIN N20 [get_ports {TMDS_data_p[2]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_p[2]}]
set_property PACKAGE_PIN V16 [get_ports hdmi_oen]
set_property IOSTANDARD LVCMOS33 [get_ports hdmi_oen]

# AX7020 user manual section 7.7: KEY1..KEY4, active low.
set_property PACKAGE_PIN N15 [get_ports {key_n[0]}]
set_property PACKAGE_PIN N16 [get_ports {key_n[1]}]
set_property PACKAGE_PIN T17 [get_ports {key_n[2]}]
set_property PACKAGE_PIN R17 [get_ports {key_n[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {key_n[*]}]
set_false_path -from [get_ports {key_n[*]}] -to [get_cells -hier -filter {NAME =~ *key_meta_reg*}]

```

### HDMI信号

HDMI时钟P/N分别为N18/P19；数据0为V20/W20，数据1为T20/U20，数据2为N20/P20。
当前文件沿用板厂例程，只显式指定P端的PACKAGE_PIN，N端由差分输出缓冲器和器件配对规则确定；P和N都设置TMDS_33。
如果希望显式注明N端，以下是对应写法（已有差分映射正确时不必额外添加）：

```tcl
set_property PACKAGE_PIN P19 [get_ports {TMDS_clk_n}]
set_property PACKAGE_PIN W20 [get_ports {TMDS_data_n[0]}]
set_property PACKAGE_PIN U20 [get_ports {TMDS_data_n[1]}]
set_property PACKAGE_PIN P20 [get_ports {TMDS_data_n[2]}]
```

hdmi_oen接V16，对应板上的HDMI_OUT_EN电源输出控制，不是图像有效信号DE。当前编码IP将其拉高。
SCL/SDA/HPD/CEC没有出现在当前顶层，不要为它们添加get_ports约束。以后实现EDID等功能时再加入端口和约束。

### 按键与同步器

KEY1..KEY4依次接N15/N16/T17/R17，都是低电平按下。
低电平有效由RTL解释，不是IOSTANDARD的含义。
按键先经过key_meta和key_sync两级同步，再消抖；RTL中还有ASYNC_REG属性。
文件末尾的set_false_path仅排除外部异步按键到第一级key_meta的路径。必须确认get_cells确实选中了这一级寄存器；重命名同步器后需要同步修改。
它不会实现消抖或消除亚稳态，不能替代两级同步器；不要把整个按键到后续逻辑都设为假路径。

### 内部时钟与IP约束

video_clock请求输出约74.25 MHz像素时钟、371.25 MHz串行时钟、37.125 MHz游戏时钟，实际频率以report_clocks为准。
这些是同一个MMCM产生的相关时钟，Vivado可以自动推导。不要对pclk等内部线再使用get_ports/create_clock，也不要把游戏时钟与像素时钟声明为异步组来隐藏交界路径。

当前setup_game.tcl禁用了rgb2dvi_clocks.xdc在综合和实现中的使用，因为它把SerialClk误设为由PixelClk直接生成，而当前两者实际为MMCM的并列输出。使用MMCM自动推导的时钟关系。
Clocking Wizard也可能附带输入时钟定义；若出现同名时钟重复警告，应核对两个定义相同并统一归属，不能通过添加更多create_clock解决。

## 添加新接口的步骤

1. 先在顶层声明端口，确定信号方向。
2. 查对应板卡版本的原理图与用户手册，确认管脚、BANK电源和外围电平。
3. 编写PACKAGE_PIN和IOSTANDARD。
4. 对同步外设按器件时序和板级延迟补充set_input_delay/set_output_delay的min/max值，不能随意填0。
5. 异步输入设计同步电路后，才选择合适的时序例外。
6. PS MIO由PS配置管理，不能当作普通PL端口随意分配。

## 在Vivado检查

打开综合或实现后的设计，再在Tcl Console检查：

```tcl
get_ports *
report_io
report_clocks
check_timing
report_clock_interaction
report_exceptions
report_timing_summary -report_unconstrained
report_drc
get_cells -hier -filter {NAME =~ *key_meta_reg*}
```

确认端口集合、管脚、电平与预期一致；同步器查询非空且只有目标寄存器；时钟频率正确；建立、保持和脉宽检查通过。对未约束路径逐项解释。固定电平的hdmi_oen与串行输出不能机械套用普通并行数据接口的延迟模型。
不要通过降低UCIO-1/NSTD-1的严重级别、随意添加false_path或multicycle_path掩盖缺失约束或真实时序问题。

本指南整理资料，没有修改现有XDC或重新生成比特流。
