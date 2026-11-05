import sys
import math
import mido
import wave
import struct

def convert_midi_to_verilog_and_audio(midi_path, txt_path="verilog_bgm.txt", wav_path="bgm_preview.wav", step_ms=150):
    """
    读取 MIDI 文件，提取主旋律
    1. 生成 verilog_bgm.txt (包含 Verilog 代码块)
    2. 生成 bgm_preview.wav (供 PC 试听的方波音频)
    """
    try:
        mid = mido.MidiFile(midi_path)
    except Exception as e:
        print(f"读取 MIDI 文件失败: {e}")
        return

    # 1. 提取所有 Note-on / Note-off 时间线 (单位: 秒)
    timeline = []  
    active_notes = {}  
    current_time = 0.0

    for msg in mid:
        current_time += msg.time
        if msg.type == 'note_on' and msg.velocity > 0:
            active_notes[msg.note] = current_time
        elif msg.type == 'note_off' or (msg.type == 'note_on' and msg.velocity == 0):
            if msg.note in active_notes:
                start_time = active_notes.pop(msg.note)
                timeline.append((start_time, current_time, msg.note))

    if not timeline:
        print("未在 MIDI 文件中检测到任何有效的 Note 数据！")
        return

    total_duration = current_time
    step_sec = step_ms / 1000.0
    num_steps = int(total_duration / step_sec) + 1

    # 2. 时域离散重采样与单音化 (取重叠音符中的最高音)
    song_notes = [0] * num_steps  
    used_midi_notes = set()

    for step_idx in range(num_steps):
        t_sample = step_idx * step_sec
        active_at_step = []
        for start, end, note in timeline:
            if start <= t_sample < end:
                active_at_step.append(note)
        if active_at_step:
            max_note = max(active_at_step)
            song_notes[step_idx] = max_note
            used_midi_notes.add(max_note)

    # 3. 自动计算对应音符的 FPGA 25.175MHz 硬件分频常数
    clk_fs = 25175000.0
    freq_map = {}
    for note in sorted(list(used_midi_notes)):
        freq = 440.0 * math.pow(2.0, (note - 69) / 12.0)
        div_value = int(round(clk_fs / (2.0 * freq)))
        freq_map[note] = div_value

    bgm_length = len(song_notes)
    idx_width = math.ceil(math.log2(bgm_length))
    bgm_frames = int(round(step_ms / 16.667))

    # 4. 写入本地 verilog_bgm.txt 文件
    with open(txt_path, 'w', encoding='utf-8') as f:
        f.write("################################################################\n")
        f.write("## 东方 Project 弹幕引擎 BGM 自动转换生成文件\n")
        f.write("################################################################\n\n")
        
        f.write("// ========================================== \n")
        f.write("// [第一部分]：FPGA 硬件配置参数说明 \n")
        f.write("// ========================================== \n")
        f.write(f"// BGM 旋律总步数 (BGM_LENGTH): {bgm_length}\n")
        f.write(f"// 索引寄存器推荐位宽 (r_bgm_idx): [{idx_width-1}:0]\n")
        f.write(f"// 单音符播放帧数 (BGM_TICK_LIMIT): 4'd{bgm_frames - 1}\n\n\n")

        f.write("// ========================================== \n")
        f.write("// [第二部分]：请替换 audio_engine.v 中的 note_half_period 函数 \n")
        f.write("// ========================================== \n")
        f.write("function [17:0] note_half_period(input [7:0] n);\n")
        f.write("    case (n)\n")
        f.write("        8'd0: note_half_period = 18'd0; // 休止符\n")
        
        # 保留原受击与特殊音效键值的计算
        special_sfx_notes = {48: 96088, 52: 76288, 55: 64222, 84: 12022, 88: 9543}
        for snote, sdiv in special_sfx_notes.items():
            if snote not in freq_map:
                f.write(f"        8'd{snote}: note_half_period = 18'd{sdiv}; // 预留音效音符\n")
        for note, div in freq_map.items():
            f.write(f"        8'd{note}: note_half_period = 18'd{div};\n")
        f.write("        default: note_half_period = 18'd0;\n")
        f.write("    endcase\n")
        f.write("endfunction\n\n\n")

        f.write("// ========================================== \n")
        f.write("// [第三部分]：请替换 audio_engine.v 中的 r_bgm_idx 寻址 case 块 \n")
        f.write("// ========================================== \n")
        f.write(f"reg [7:0] w_bgm_note;\n")
        f.write("always @(*) begin\n")
        f.write("    case (r_bgm_idx)\n")
        for idx, note in enumerate(song_notes):
            f.write(f"        {idx_width}'d{idx}: w_bgm_note = 8'd{note};\n")
        f.write(f"        default: w_bgm_note = 8'd0;\n")
        f.write("    endcase\n")
        f.write("end\n")

    print(f">>> FPGA 硬件代码转换成功！已保存至：{txt_path}")

    # 5. 生成本地可听的 16位单声道 WAV 音频文件（仿真方波合成音）
    sample_rate = 22050
    amplitude = 8000 # 适当的幅值大小，防止破音

    try:
        with wave.open(wav_path, 'w') as wav_file:
            wav_file.setnchannels(1)     # 单声道
            wav_file.setsampwidth(2)     # 16位 (2 字节)
            wav_file.setframerate(sample_rate)
            
            phase = 0.0
            for note in song_notes:
                num_samples = int(sample_rate * (step_ms / 1000.0))
                
                if note == 0:
                    # 写入静音
                    for _ in range(num_samples):
                        wav_file.writeframes(struct.pack('<h', 0))
                else:
                    freq = 440.0 * math.pow(2.0, (note - 69) / 12.0)
                    for _ in range(num_samples):
                        # 仿真 FPGA 蜂鸣器发出的方波：>=0 为正幅值，<0 为负幅值
                        val = amplitude if math.sin(2.0 * math.pi * freq * phase) >= 0.0 else -amplitude
                        wav_file.writeframes(struct.pack('<h', val))
                        phase += 1.0 / sample_rate
        print(f">>> 音频试听文件合成成功！已保存至：{wav_path}")
        print("    您可以在电脑上双击播放该文件，试听并确认节奏与音高是否完全符合您的预期。")
    except Exception as e:
        print(f"音频文件合成失败: {e}")

if __name__ == "__main__":
    # 执行转换
    convert_midi_to_verilog_and_audio("bgm.mid", step_ms=150)