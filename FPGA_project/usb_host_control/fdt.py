"""Small flattened-device-tree reader/writer for local FIT extraction."""
import struct
from dataclasses import dataclass, field

def align(n): return (n+3)&~3
@dataclass
class Node:
    name: str
    props: dict = field(default_factory=dict)
    children: list = field(default_factory=list)
    def child(self,name): return next(n for n in self.children if n.name==name)
    def walk(self,path=''):
        path=path+'/'+self.name if self.name else ''
        yield path or '/',self
        for c in self.children: yield from c.walk(path)

def parse(blob):
    magic,total,off,strings_off,rsv,version,last,cpuid,strings_len,struct_len=struct.unpack_from('>10I',blob)
    if magic!=0xd00dfeed or total>len(blob): raise ValueError('invalid FDT')
    strings=blob[strings_off:strings_off+strings_len]
    stack=[];root=None;pos=off
    while True:
        token=struct.unpack_from('>I',blob,pos)[0];pos+=4
        if token==1:
            end=blob.index(b'\0',pos);node=Node(blob[pos:end].decode());pos=align(end+1)
            if stack:stack[-1].children.append(node)
            else:root=node
            stack.append(node)
        elif token==2:stack.pop()
        elif token==3:
            length,nameoff=struct.unpack_from('>2I',blob,pos);pos+=8
            end=strings.index(b'\0',nameoff);name=strings[nameoff:end].decode()
            stack[-1].props[name]=blob[pos:pos+length];pos=align(pos+length)
        elif token==4:pass
        elif token==9:break
        else:raise ValueError('invalid FDT token')
    return root

def pack(root):
    names={};strings=bytearray();body=bytearray()
    def emit(n):
        body.extend(struct.pack('>I',1));body.extend(n.name.encode()+b'\0')
        body.extend(b'\0'*((-len(body))%4))
        for key,value in n.props.items():
            if key not in names:names[key]=len(strings);strings.extend(key.encode()+b'\0')
            body.extend(struct.pack('>3I',3,len(value),names[key]));body.extend(value);body.extend(b'\0'*((-len(body))%4))
        for c in n.children:emit(c)
        body.extend(struct.pack('>I',2))
    emit(root);body.extend(struct.pack('>I',9))
    offset=56;total=offset+len(body)+len(strings)
    return struct.pack('>10I',0xd00dfeed,total,offset,offset+len(body),40,17,16,0,len(strings),len(body))+b'\0'*16+body+strings

def text(value):return value.rstrip(b'\0').decode(errors='replace')
if __name__=='__main__':
    import sys
    from pathlib import Path
    fit=parse(Path(sys.argv[1]).read_bytes())
    for path,n in fit.walk():
        print(path,{k:(text(v) if k!='data' else f'<{len(v)} bytes>') for k,v in n.props.items() if k in ['description','compression','kernel','fdt','ramdisk','default','data','load','entry']})
    images=fit.child('images')
    dt=next(n.props['data'] for n in images.children if n.props.get('type')==b'flat_dt\0')
    root=parse(dt)
    for path,n in root.walk():
        if any(x in path for x in ['usb','phy','gpio','chosen','memory','fpga']):print(path,{k:text(v) for k,v in n.props.items() if k in ['compatible','status','bootargs','dr_mode','label']})
