"""Build the AX7020 SD image using Bootgen 2019.1. No device access."""
import argparse
from pathlib import Path
import shutil, struct, subprocess, sys, tempfile

here = Path(__file__).resolve().parent
project = here.parent
usb = project / "usb_host_control"
parser = argparse.ArgumentParser()
parser.add_argument("--bootgen", default=shutil.which("bootgen") or "D:/Xilinx/SDK/2019.1/bin/bootgen.bat")
parser.add_argument("--music", type=Path, help="Optional local DDR PCM file from render_music.py")
parser.add_argument("--output-dir",type=Path,help="Separate staging directory for experimental images")
args = parser.parse_args()
music = args.music.read_bytes() if args.music else bytes(128)
if len(music) < 128 or len(music) > 0x1FE80000-0x1B000000 or (struct.unpack_from("<I", music)[0]+1)*128 != len(music):
    parser.error("Invalid PCM header or size")
subprocess.run([sys.executable, str(usb / "pack_textures.py")], check=True)
sfx=(usb/"junko_sfx.bin").read_bytes()
if len(sfx)!=131072: parser.error("Invalid SFX size")
parts = [(0x04000000, (usb / "zImage").read_bytes()),
         (0x08000000, (usb / "junko.dtb").read_bytes()),
         (0x09000000, (usb / "keyboard_initramfs.cpio.gz").read_bytes()),
         (0x1B000000, music),
         (0x1FEE0000, sfx),
         (0x1FF00000, (usb / "junko_textures.bin").read_bytes())]
with tempfile.TemporaryDirectory(dir=here) as work:
    root = Path(work)
    for f in (here / "junko_fsbl.elf", project / "junko_usb_bd.bit", here / "sd_linux.elf"):
        shutil.copyfile(f, root / f.name)
    lines = ["the_ROM_image:", "{", " [bootloader] junko_fsbl.elf", " junko_usb_bd.bit", " sd_linux.elf"]
    for addr, data in parts:
        name = f"p{addr:x}.bin"
        (root/name).write_bytes(data + bytes(-len(data)%4))
        lines.append(f" [load=0x{addr:08X}] {name}")
    (root/"sd.bif").write_text("\n".join(lines+["}", ""]), encoding="ascii")
    subprocess.run([args.bootgen, "-arch", "zynq", "-image", "sd.bif", "-o", "BOOT.BIN", "-w", "on"], cwd=root, check=True)
    image = (root/"BOOT.BIN").read_bytes()
    table = struct.unpack_from("<I", image, 0x9c)[0]
    for i, (addr, data) in enumerate([(0,None),(0,None),(0x01000000,None)] + parts):
        h = struct.unpack_from("<16I", image, table + 64*i)
        if sum(h)&0xffffffff != 0xffffffff or h[3] != addr or (i == 2 and h[4] != addr):
            raise ValueError(f"Bad boot partition {i}")
        if data is not None and image[h[5]*4:h[5]*4+len(data)] != data:
            raise ValueError(f"Payload mismatch {i}")
    output = (args.output_dir or here) / ("local" if args.music else "effects") / "BOOT.BIN"
    output.parent.mkdir(parents=True,exist_ok=True)
    output.write_bytes(image)
    print(output, len(image))
