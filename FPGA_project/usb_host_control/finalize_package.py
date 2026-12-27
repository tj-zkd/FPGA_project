"""Validate and pin the matching hardware and Linux boot assets."""
from pathlib import Path
import gzip,hashlib,json,struct,xml.etree.ElementTree as ET
from build_assets import unpack_cpio,KERNEL_ADDR,DTB_ADDR,INITRD_ADDR,inner_kernel
from fdt import parse,pack
B=Path(__file__).resolve().parent

def elf(path,entry=None):
    b=path.read_bytes();assert b[:6]==b'\x7fELF\x01\x01','expected ELF32 little endian'
    assert struct.unpack_from('<H',b,18)[0]==40,'expected ARM'
    e,phoff=struct.unpack_from('<II',b,24);size,count=struct.unpack_from('<HH',b,42)
    types=[struct.unpack_from('<I',b,phoff+i*size)[0] for i in range(count)]
    assert 3 not in types,'unexpected dynamic interpreter'
    if entry is not None:assert e==entry
    return e

def main():
    ns='{http://www.spiritconsortium.org/XMLSchema/SPIRIT/1685-2009}'
    xci=B.parent/'FPGA_project.srcs/sources_1/bd/uart_ps/ip/uart_ps_ps7_0/uart_ps_ps7_0.xci'
    root=ET.parse(xci).getroot()
    props={e.attrib.get(ns+'referenceId'):e.text for e in root.iter() if e.tag.endswith('configurableElementValue')}
    for key,value in {'PCW_USB0_PERIPHERAL_ENABLE':'1','PCW_USB_RESET_ENABLE':'1',
                      'PCW_USB0_RESET_IO':'MIO 46','PCW_MIO_46_IOTYPE':'LVCMOS 1.8V',
                      'PCW_UIPARAM_DDR_ENABLE':'1','PCW_GPIO_EMIO_GPIO_ENABLE':'1'}.items():
        assert props['PARAM_VALUE.'+key]==value,(key,props.get('PARAM_VALUE.'+key))
    # Freeze the exact PS init delivered with this hardware build.
    init=xci.parent/'ps7_init.tcl'
    assert (B/'ps7_init.tcl').read_bytes()==init.read_bytes(),'mismatched PS initialization'
    k=(B/'zImage').read_bytes();dt=(B/'system.dtb').read_bytes();rd=(B/'keyboard_initramfs.cpio.gz').read_bytes()
    assert 0x8000+len(inner_kernel(k))<KERNEL_ADDR
    assert KERNEL_ADDR+len(k)<DTB_ADDR and DTB_ADDR+len(dt)<INITRD_ADDR
    assert INITRD_ADDR+len(rd)<0x20000000
    tree=parse(dt);assert parse(pack(tree))==tree
    usb=next(n for path,n in tree.walk() if path=='/axi/usb@e0002000')
    phy_handle=usb.props['usb-phy']
    phy=next(n for _,n in tree.walk() if n.props.get('phandle')==phy_handle)
    assert phy.props['compatible']==b'ulpi-phy\0'
    assert phy.props['view-port']==struct.pack('>I',0x170)
    assert usb.props['dr_mode']==b'host\0'
    chosen=tree.child('chosen').props
    assert struct.unpack('>I',chosen['linux,initrd-start'])[0]==INITRD_ADDR
    assert struct.unpack('>I',chosen['linux,initrd-end'])[0]==INITRD_ADDR+len(rd)
    cpio=unpack_cpio(gzip.decompress(rd));assert b'\r' not in cpio['init'][1]
    assert cpio['usr/bin/touhou-usb-keyboard'][1]==(B/'touhou-usb-keyboard').read_bytes()
    elf(B/'touhou-usb-keyboard');elf(B/'boot_linux.elf',0x01000000)
    manifest=json.loads((B/'boot_manifest.json').read_text())
    for name in ['../junko_usb_bd.bit','../touhou_usb_keyboard.bit','junko.dtb','junko_textures.bin','zImage','system.dtb','keyboard_initramfs.cpio.gz','touhou-usb-keyboard','ps7_init.tcl','boot_linux.elf','start_usb_keyboard.tcl']:
        p=B/name;manifest['files'][name]={'size':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}
    manifest['validation']='offline validated; physical USB/DDR/Linux boot requires board test'
    (B/'boot_manifest.json').write_text(json.dumps(manifest,indent=2))
    print('PASS: USB PHY MIO46, 1.8V, DDR/EMIO config, init match, static ARM ELF, boot memory map, initramfs, DTB')
if __name__=='__main__':main()
