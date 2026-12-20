from pathlib import Path
import struct
from fdt import parse, pack

root = Path(__file__).resolve().parent
# Each row starts on a 128-byte AXI burst boundary. RGB444 or palette index.
image = bytearray(0x50000)
for name, base, width, height, stride in [
    ('boss', 0, 280, 74, 1024),
    ('player', 0x20000, 112, 92, 256),
    ('ui', 0x30000, 128, 256, 256),
]:
    data = [int(x,16) for x in (root.parent/'game_assets'/f'{name}_rom.mem').read_text().split()]
    assert len(data) == width*height
    for y in range(height):
        struct.pack_into(f'<{width}H', image, base+y*stride, *data[y*width:(y+1)*width])
(root/'junko_textures.bin').write_bytes(image)
# Exclude the upper 80 MiB for audio and textures from Linux. No changes to the original device tree.
dt = parse((root/'system.dtb').read_bytes())
args = dt.child('chosen').props['bootargs']
assert b'mem=512M' in args
dt.child('chosen').props['bootargs'] = args.replace(b'mem=512M', b'mem=432M')
dt.child('memory@0').props['reg'] = struct.pack('>II', 0, 0x1b000000)
(root/'junko.dtb').write_bytes(pack(dt))
