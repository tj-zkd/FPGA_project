import sys
from PIL import Image

def convert_bg_to_palette_coe(image_path, coe_path):
    # 1. 读取并转换为 16 色索引调色板格式
    img = Image.open(image_path).convert('RGBA')
    width, height = img.size
    
    if width != 256 or height != 256:
        print("错误: 背景图片必须是 256x256 像素！")
        return
        
    # 转换为 16 色索引图像 (P 模式，限制 16 色)
    indexed_img = img.convert('P', palette=Image.Palette.ADAPTIVE, colors=16)
    
    # 2. 提取调色板并转化为 12-bit RGB444 十六进制数据
    palette = indexed_img.getpalette() # 含有 256x3 字节的调色板
    verilog_palette = []
    
    print("\n================== [复制以下代码到 Verilog 顶层] ==================")
    print("reg [11:0] w_bg_pixel_rgb;")
    print("always @(*) begin")
    print("    case (r_bg_pixel_index_d1)  // 4拍对齐的 4-bit 索引值")
    
    for idx in range(16):
        r = palette[idx * 3]
        g = palette[idx * 3 + 1]
        b = palette[idx * 3 + 2]
        # 转换为 RGB444
        r4 = r >> 4
        g4 = g >> 4
        b4 = b >> 4
        hex_color = f"{r4:x}{g4:x}{b4:x}"
        verilog_palette.append(hex_color)
        print(f"        4'h{idx:x}: w_bg_pixel_rgb = 12'h{hex_color};")
        
    print("        default: w_bg_pixel_rgb = 12'h000;")
    print("    endcase")
    print("end")
    print("==================================================================\n")

    # 3. 准备写入 COE 文件
    with open(coe_path, 'w') as f:
        f.write("memory_initialization_radix=16;\n")
        f.write("memory_initialization_vector=\n")
        
        pixels = []
        for y in range(height):
            for x in range(width):
                # 读出每个像素点的调色板索引值 (0~15)
                color_index = indexed_img.getpixel((x, y))
                pixels.append(f"{color_index:x}")
                
        # 写入数据
        for i, p in enumerate(pixels):
            if i == len(pixels) - 1:
                f.write(p + ";")
            else:
                f.write(p + ", " + ("\n" if (i+1) % 16 == 0 else ""))
                
    print(f"转换完成！4-bit COE 文件已保存至: {coe_path}")

if __name__ == "__main__":
    convert_bg_to_palette_coe("stg4bg.png", "bg_index.coe")