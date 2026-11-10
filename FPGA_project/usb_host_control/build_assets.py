"""Build JTAG Linux boot assets from the supplied AX7020 PetaLinux FIT."""
from pathlib import Path
import gzip, hashlib, json, struct, zlib
from fdt import Node, parse, pack, text
BASE=Path(__file__).resolve().parent
SOURCE=Path('E:/FPGA/resource/AX7020_2023.1/course_s4_linux/01~07_ax_peta/sd_boot/image.ub')
KERNEL_ADDR=0x04000000
DTB_ADDR=0x08000000
INITRD_ADDR=0x09000000

def cpio_entry(name,data,mode,ino):
    name=name.encode()+b'\0'
    values=[ino,mode,0,0,1,0,len(data),0,0,0,0,len(name),0]
    out=b'070701'+b''.join(f'{v:08x}'.encode() for v in values)+name
    out+=b'\0'*((-len(out))%4);out+=data;out+=b'\0'*((-len(out))%4)
    return out

def unpack_cpio(data):
    pos=0;entries={}
    while True:
        if data[pos:pos+6]!=b'070701':raise ValueError('bad cpio magic')
        vals=[int(data[pos+6+i*8:pos+14+i*8],16) for i in range(13)]
        n=vals[11];name=data[pos+110:pos+110+n-1].decode();begin=(pos+110+n+3)&~3
        end=begin+vals[6];entries[name]=(vals[1],data[begin:end]);pos=(end+3)&~3
        if name=='TRAILER!!!':return entries

def inner_kernel(zimage):
    pos=0
    while True:
        pos=zimage.find(b'\x1f\x8b\x08',pos)
        if pos<0:raise ValueError('kernel compression not found')
        try:return zlib.decompress(zimage[pos:],31)
        except zlib.error:pos+=1

def main():
    fit_blob=SOURCE.read_bytes();fit=parse(fit_blob)
    confs=fit.child('configurations');conf=confs.child(text(confs.props['default']))
    images=fit.child('images')
    def image(prop):
        n=images.child(text(conf.props[prop]));data=n.props['data']
        for c in n.children:
            if c.name.startswith('hash'):
                assert hashlib.new(text(c.props['algo']),data).digest()==c.props['value'],'FIT hash mismatch'
        if text(n.props['compression'])=='gzip':data=gzip.decompress(data)
        else:assert text(n.props['compression'])=='none'
        return data
    kernel=image('kernel');original_dtb=image('fdt')
    assert struct.unpack_from('<I',kernel,36)[0]==0x016f2818,'expected ARM zImage'
    raw=inner_kernel(kernel);start=raw.index(b'IKCFG_ST')+8
    config=zlib.decompress(raw[start:],31).decode()
    for option in ['BLK_DEV_INITRD','RD_GZIP','INPUT_EVDEV','GPIO_CDEV','GPIO_CDEV_V1',
                   'GPIO_ZYNQ','USB_HID','HID_GENERIC','USB_CHIPIDEA_HOST','DEVTMPFS']:
        assert f'CONFIG_{option}=y\n' in config,option+' must be built in'
    (BASE/'kernel.config').write_text(config)
    # Built-in initramfs supplies the original root filesystem and /bin/sh.
    assert b'bin/bash.bash' in raw and b'bin/busybox.nosuid' in raw
    init=b"""#!/bin/sh
export PATH=/sbin:/bin:/usr/sbin:/usr/bin
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
mkdir -p /run /tmp
printf '\nAX7020 USB keyboard game: insert keyboard in J3 HOST; fit J5 and J6.\n'
while true; do
 /usr/bin/touhou-usb-keyboard
 echo 'Keyboard service stopped; retrying in one second.'
 sleep 1
done
"""
    archive=b''
    entries=[('usr',b'',0o40755),('usr/bin',b'',0o40755),
             ('usr/bin/touhou-usb-keyboard',(BASE/'touhou-usb-keyboard').read_bytes(),0o100755),
             ('init',init,0o100755),('TRAILER!!!',b'',0)]
    for i,(name,data,mode) in enumerate(entries,1):archive+=cpio_entry(name,data,mode,i)
    check=unpack_cpio(archive)
    assert check['init'][0]==0o100755 and check['init'][1]==init
    assert check['usr/bin/touhou-usb-keyboard'][1][:4]==b'\x7fELF'
    initrd=gzip.compress(archive,mtime=0)
    dt=parse(original_dtb)
    # This board DT has no non-empty reservation entries; reserved-memory nodes
    # are retained. Refuse to silently discard a header reservation in future FITs.
    rsv=struct.unpack_from('>I',original_dtb,16)[0]
    assert original_dtb[rsv:rsv+16]==b'\0'*16
    chosen=dt.child('chosen')
    chosen.props['bootargs']=b'console=ttyPS0,115200 earlycon rdinit=/init mem=512M loglevel=7 panic=0 clk_ignore_unused\0'
    chosen.props['linux,initrd-start']=struct.pack('>I',INITRD_ADDR)
    chosen.props['linux,initrd-end']=struct.pack('>I',INITRD_ADDR+len(initrd))
    # Only use the low 512MiB; safely within both the board DDR and PS mapping.
    dt.child('memory@0').props['reg']=struct.pack('>II',0,0x20000000)
    # This kernel requires an explicit legacy usb-phy phandle for Zynq.
    phandle=max([struct.unpack('>I',n.props['phandle'])[0] for _,n in dt.walk() if 'phandle' in n.props])+1
    dt.children.append(Node('usb-phy@e0002000',{
        'compatible':b'ulpi-phy\0','#phy-cells':struct.pack('>I',0),
        'reg':struct.pack('>II',0xe0002000,0x1000),'view-port':struct.pack('>I',0x170),
        'drv-vbus':b'', 'phandle':struct.pack('>I',phandle)}))
    found_usb=False
    for path,n in dt.walk():
        if path=='/axi/usb@e0002000':
            n.props['dr_mode']=b'host\0';n.props['status']=b'okay\0';n.props['usb-phy']=struct.pack('>I',phandle);found_usb=True
        if path in ['/amba_pl','/fpga-full']:
            n.props['status']=b'disabled\0'
        # Reference PL AXI GPIO/video hardware is absent from this game design.
        if path.startswith('/amba_pl/'):n.props['status']=b'disabled\0'
        if path.startswith('/axi/') and any(tag in path for tag in
            ['ethernet@','i2c@','spi@','sdhci@','can@']):n.props['status']=b'disabled\0'
    assert found_usb
    patched=pack(dt);roundtrip=parse(patched)
    assert roundtrip.child('chosen').props['linux,initrd-start']==struct.pack('>I',INITRD_ADDR)
    (BASE/'zImage').write_bytes(kernel);(BASE/'system.dtb').write_bytes(patched)
    (BASE/'keyboard_initramfs.cpio.gz').write_bytes(initrd)
    (BASE/'init').write_bytes(init)
    (BASE/'boot_addresses.tcl').write_text(
        f'set kernel_addr 0x{KERNEL_ADDR:08x}\nset dtb_addr 0x{DTB_ADDR:08x}\nset initrd_addr 0x{INITRD_ADDR:08x}\n')
    manifest={'source':str(SOURCE),'source_sha256':hashlib.sha256(fit_blob).hexdigest(),
              'kernel':'Linux 6.1.5, supplied ALINX AX7020 PetaLinux 2023.1 image',
              'load_addresses':{'zImage':KERNEL_ADDR,'system.dtb':DTB_ADDR,'keyboard_initramfs.cpio.gz':INITRD_ADDR},
              'files':{n:{'size':(BASE/n).stat().st_size,'sha256':hashlib.sha256((BASE/n).read_bytes()).hexdigest()}
                       for n in ['zImage','system.dtb','keyboard_initramfs.cpio.gz','touhou-usb-keyboard']}}
    (BASE/'boot_manifest.json').write_text(json.dumps(manifest,indent=2))
    print('PASS: FIT hashes, kernel config, zImage header, initramfs content, FDT round trip')
    print('Boot assets ready:', {n:v['size'] for n,v in manifest['files'].items()})
if __name__=='__main__':main()
