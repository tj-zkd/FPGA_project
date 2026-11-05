from PIL import Image

def image_to_coe(image_path, coe_path):
    # 1. 打开图片
    img = Image.open(image_path).convert('RGBA')
    width, height = img.size
    
    print(f"检测到图片尺寸: {width}x{height}")
    if width != 32 or height != 48:
        print("警告: 图片尺寸不是 32x48，建议先调整图片。")

    # 2. 准备写入 COE 文件
    with open(coe_path, 'w') as f:
        # COE 文件头
        f.write("memory_initialization_radix=16;\n")
        f.write("memory_initialization_vector=\n")
        
        pixels = []
        for y in range(height):
            for x in range(width):
                r, g, b, a = img.getpixel((x, y))
                
                # 处理透明度：如果像素完全透明(a=0)，设为魔术色 F0F (亮紫色)
                if a < 128:
                    hex_val = "f0f"
                else:
                    # 将 8位(0-255) 转换为 4位(0-15)
                    r4 = r >> 4
                    g4 = g >> 4
                    b4 = b >> 4
                    # 格式化为 3位16进制字符串 (RGB444)
                    hex_val = f"{r4:x}{g4:x}{b4:x}"
                
                pixels.append(hex_val)
        
        # 3. 写入像素数据，用逗号隔开，最后一个用分号结尾
        for i, p in enumerate(pixels):
            if i == len(pixels) - 1:
                f.write(p + ";")
            else:
                f.write(p + ", " + ("\n" if (i+1) % 16 == 0 else ""))

    print(f"转换完成！文件保存为: {coe_path}")

# 使用示例
if __name__ == "__main__":
    image_to_coe("reimu.png", "player.coe") # 这里改你的文件名