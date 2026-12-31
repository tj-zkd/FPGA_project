# 纯狐 AX7020 · 运算单元复用版

Compared with 3be570f. Verified in simulation and routed implementation only. No board test. Published bitstream: ../junko_usb_bd.bit (SHA-256 4427ad8c82cd91b31a7f35fa2f8ac492ba9d9b7f935fa202da7dc76a8a433e40). SD image includes effects only.

## 资源对照
| 项目 | 激光复用版 | 本版 | 差值 |
|---|---:|---:|---:|
| LUT | 30339 | 29636 | -703.000 |
| FF | 12120 | 12123 | +3.000 |
| Slice | 8841 | 8769 | -72.000 |
| BRAM36 等效 | 86.5 | 86.5 | +0.000 |
| DSP48 | 80 | 55 | -25.000 |
| WNS (ns) | 14.139 | 10.018 | -4.121 |
| WHS (ns) | 0.044 | 0.064 | +0.020 |

## 电路与约束

- 一非和二符使用同一个 Boss 移动控制器。按阶段选择边界、RNG 初值、速度表、启动条件和结果寄存器。保留二符原有的乘积寄存时刻，速度表采用原整数公式逐项求值。统一 steering_client 继续读取 CORDIC 初始化后的方向表。
- 普通弹幕、一符和终符在游戏核心中共用一个圆形判定器。普通弹幕内部按 S_CHECK 选择已寄存的一非坐标，其余时间使用更新坐标。终符仍按弹型选择阈值，阶段切换时屏蔽非工作模块的结果。未改动曲线激光线段判定。单模块仿真默认保留本地圆形判定，顶层通过 EXTERNAL_CIRCLE 选择共享电路。
- 二符边界弹与主通道并发，另设一套圆形判定器。在两个帧脉冲之间轮询 6 个槽位。自机及种子弹坐标均按帧更新，判定在下一帧边界消费。要求坐标稳定至少 6 个时钟。不能直接用于每拍改变坐标的其他接口。
- 开局米弹、三发狙和旋转弹共用一套二维旋转乘加。速度乘法在一非 S_MOVE_DIR 与其他弹体更新之间复用，保留原 34 位和 36 位的截断点。由 Vivado 推断 DSP，未改 BD 内终符的两个 DSP48 Macro。使用当前固定角度表范围。对 7 倍缩放使用移位减法。

## 复现

Vivado 2019.1，XC7Z020-2。从 FPGA_project 目录运行 vivado -mode batch -source math_share/run.tcl，在 math_share/out 生成本版位流。工程根目录与 tdm/out 的旧位流保留，不能混用。请先生成 BD 仿真目标。下列脚本假设 Vivado 位于 D 盘。压缩包保留 PL 工程、固件、对照测试与实现报告，不含 Linux 系统和背景音乐。板端完整运行另需 PS 初始化、键盘服务与 DDR 素材。

1. math_share/motion.cmd 对照原版两套 Boss 算法，注入相同的 Q14 表响应。
2. math_share/gpu.cmd 以相同 RISC-V 发射决定并行驱动新旧 512 槽引擎。按阶段预设计时器触发关键波次，比较活动位、判定、状态写回及绘制输出。该用例是模块级激励，并不等同于完整游戏回放。
3. math_share/circle.cmd 用实际顶层和 IP 模型、定向坐标覆盖阶段选择、两类半径和 6 个边界弹槽位。
4. math_share/contact/test.cmd -testplusarg contact 验证二符接触、MISS 和清弹。
5. math_share/final.cmd 验证 CORDIC 表、终符、共享缓存和 120 帧无敌。

```text
PASS Boss Q13, RNG, direction and steering: frames=4440 cycles=     133200 moving=       1632
PASS circle routing=      16384 seed comparisons=3600 positives=       2145
MISS raised at          29
PASS contact, observed MISS and cleared all curves
phase=0 cumulative shots=         80 writes=       4021 pixels=     691342
phase=1 cumulative shots=        176 writes=      10973 pixels=    2006466
phase=2 cumulative shots=        198 writes=      11325 pixels=    2006466
phase=3 cumulative shots=        306 writes=      19417 pixels=    3395254
phase=4 cumulative shots=        360 writes=      21019 pixels=    3702908
phase=5 cumulative shots=        510 writes=      23869 pixels=    4264508
phase=6 cumulative shots=        522 writes=      24301 pixels=    4264508
PASS frames=        444 shots=        522 writes=      24301 stamps=    4264508 hit_cycles=     142919
PASS 5425 exact Q14 direction pairs
PASS one sound for complete final volley
Shared framebuffer visible pixels:         376
PASS spell phases 2/4/6, single miss and boss defeat
PASS phase entry, shared VRAM and 120 frame invulnerability
```

资源收益主要来自 DSP48。当前关键路径从普通弹幕状态机经速度乘法、共享距离平方判断，到弹体活动位写回。建立余量降低 4.121 ns。DRC 有 162 项警告和 2 项建议，主要涉及 DSP 流水级和既有 BRAM 异步控制。静态时序仅覆盖已声明约束，原 TMDS 正端缺失输出延时，详见 constraints.txt。实际 HDMI、音频、USB 输入和冷启动未验证。
