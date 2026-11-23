#!/usr/bin/env python3
"""Convert extracted TH11 player/pl00/pl00.png and stgenm/stg7enm.png to FPGA ROMs."""
import argparse
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
KEY = 0xF0F

def frame(source, box, width, height):
    image = source.crop(box).resize((width, height), Image.Resampling.NEAREST)
    return image

def save(path, image):
    with path.open('w', encoding='ascii') as out:
        for r, g, b, a in image.getdata():
            if a < 128:
                value = KEY
            else:
                value = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4)
                if value == KEY:
                    value = 0xE0F
            out.write(f'{value:03x}\n')

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('extract_dir', type=Path, help='directory containing the extracted player/ and stgenm/ folders')
    args = parser.parse_args()
    player = Image.open(args.extract_dir / 'player/pl00/pl00.png').convert('RGBA')
    boss = Image.open(args.extract_dir / 'stgenm/stg7enm.png').convert('RGBA')
    if player.size != (256, 256) or boss.size != (256, 256):
        raise ValueError('Unexpected TH11 texture dimensions; expected 256x256 for both.')
    psheet = Image.new('RGBA', (112, 92))
    # Preserve the RTL frame sequence; row 0 is idle, row 1 is left movement.
    for i in range(4):
        for row, sy in enumerate((1, 49)):
            x = 1 + 32 * i
            psheet.paste(frame(player, (x, sy, x + 30, sy + 46), 28, 46), (28*i, 46*row))
    bsheet = Image.new('RGBA', (280, 74))
    # Four idle frames; fifth is the movement pose mirrored by current RTL.
    for i in range(5):
        sx, sy = (64*i, 0) if i < 4 else (192, 64)
        bsheet.paste(frame(boss, (sx, sy, sx + 64, sy + 64), 56, 64), (56*i, 5))
    save(ROOT / 'game_assets/player_rom.mem', psheet)
    save(ROOT / 'game_assets/boss_rom.mem', bsheet)

if __name__ == '__main__':
    main()
