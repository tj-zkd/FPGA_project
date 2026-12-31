from pathlib import Path as P
import subprocess,struct,os
os.chdir(P(__file__).resolve().parent)
zig=os.environ.get("ZIG","../../../rv_tools/ziglang/zig.exe")
for name,second in [("rules",29),("alternate",27)]:
 subprocess.run([zig,"cc","-target","riscv32-freestanding-none","-mcpu=generic_rv32","-mabi=ilp32","-Os","-ffreestanding","-nostdlib","-fno-stack-protector","-fno-sanitize=all","-Wl,-T,link.ld","-DSECOND="+str(second),"rules.c","-o",name+".elf"],check=True)
 x=P(name+".elf").read_bytes()
 u=lambda i:struct.unpack_from("<I",x,i)[0]
 assert u(24)==0
 data=bytearray(32768)
 end=0
 for j in range(struct.unpack_from("<H",x,44)[0]):
  p=u(28)+32*j
  if u(p)!=1:continue
  a=u(p+8);size=u(p+16);b=u(p+4)
  assert a+size<=32768 and size==u(p+20)
  data[a:a+size]=x[b:b+size];end=max(end,a+size)
 assert end and end%4==0 and all(u32[0]&3==3 for u32 in struct.iter_unpack("<I",data[:end]))
 P(name+".bin").write_bytes(data[:end])
 P(name+".mem").write_text("".join("%08x\n"%i for i, in struct.iter_unpack("<I",data)))
 print(name,end)

 import zlib
 P(name+".rv").write_bytes(struct.pack("<4I",0x31305652,1,end,zlib.crc32(data[:end]))+data[:end])
