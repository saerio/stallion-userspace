#!/usr/bin/env python3
"""Read-only, narrowly scoped LP map discovery for a matching Stallion."""
import hashlib, os, pathlib as P, re, stat, struct, sys
S=512

def expect(ok, why):
    if not ok: raise ValueError(why)

def name(b):
    a,_,tail=b.partition(b'\0'); expect(not any(tail),'nonzero partition name padding'); return a.decode('ascii')

def checksum(data,offset):
    return hashlib.sha256(data[:offset]+bytes(32)+data[offset+32:]).digest()==data[offset:offset+32]

def read_board():
    x=P.Path('/proc/device-tree/compatible').read_bytes().split(b'\0')[0]
    expect(x==b'google,zumapro-stallion','not a Pixel 10a Stallion')
    b=P.Path('/proc/bootconfig').read_text() if P.Path('/proc/bootconfig').exists() else ''
    ss=re.findall(r'(?m)^androidboot\.slot_suffix\s*=\s*"(_[ab])"\s*$',b)
    cs=re.findall(r'(?:^|\s)androidboot\.slot_suffix=(_[ab])(?=\s|$)',P.Path('/proc/cmdline').read_text())
    vals=set(ss+cs); expect(len(vals)==1,'no consistent active A/B suffix'); return vals.pop()

def super_node():
    choices=[]
    for f in P.Path('/sys/class/block').glob('*/uevent'):
        props=dict(l.split('=',1) for l in f.read_text().splitlines() if '=' in l)
        if props.get('DEVTYPE')=='partition' and props.get('PARTNAME')=='super':
            node=P.Path('/dev')/props['DEVNAME']; expect(re.fullmatch('/dev/[A-Za-z0-9]+',str(node)) is not None,'unsafe devnode'); st=node.stat()
            expect(stat.S_ISBLK(st.st_mode),'super is not a block device')
            expect((os.major(st.st_rdev),os.minor(st.st_rdev))==(int(props['MAJOR']),int(props['MINOR'])),'super sysfs device number differs')
            choices.append((node,int((f.parent/'size').read_text()),st.st_rdev))
    expect(len(choices)==1,'expected one unslotted super partition'); return choices[0]

suffix=read_board(); dev,ns,rdev=super_node(); slot='ab'.index(suffix[-1]); target='vendor'+suffix
fd=os.open(dev,os.O_RDONLY|os.O_CLOEXEC|os.O_NOFOLLOW)
expect(os.fstat(fd).st_rdev==rdev,'opened device changed')

def read(n,o):
    expect(0<=o<ns*S and 0<n<=ns*S-o,'read out of super bounds')
    data=os.pread(fd,n,o); expect(len(data)==n,'short read'); return data

good=[]
for off in (4096,8192):
    gp=read(52,off)
    if struct.unpack_from('<2I',gp)==(0x616c4467,52) and checksum(gp,8): good.append(struct.unpack_from('<3I',gp,40))
expect(good and len(set(good))==1,'invalid/inconsistent LP geometry')
maxsize,slots,lbs=good[0]
expect(slots in (2,3) and 4096<=maxsize<=1024*1024 and maxsize%S==0 and lbs in (512,1024,2048,4096),'unsupported geometry')


def meta(off):
    h=read(maxsize,off); magic,major,minor,hs=struct.unpack_from('<IHHI',h)
    expect(magic==0x414c5030 and major==10 and minor<=2 and hs==(256 if minor==2 else 128),'unexpected LP header')
    expect(checksum(h[:hs],12),'LP header checksum')
    ts=struct.unpack_from('<I',h,44)[0]; expect(ts<=maxsize-hs,'tables exceed slot span')
    tab=h[hs:hs+ts]; expect(hashlib.sha256(tab).digest()==h[48:80],'LP table checksum')
    spans=[]
    def rows(off,entry):
        start,count,size=struct.unpack_from('<III',h,off)
        expect(size==entry and start<=ts and count<65536 and count*size<=ts-start,'table descriptor outside validated bytes')
        spans.append((start,start+count*size))
        return [tab[start+i*size:start+(i+1)*size] for i in range(count)]
    p,ext,groups,blocks=rows(80,52),rows(92,24),rows(104,48),rows(116,64)
    for a,b in zip(sorted(spans),sorted(spans)[1:]): expect(a[1]<=b[0],'overlapping LP tables')
    matches=[x for x in p if name(x[:36])==target]
    expect(len(matches)==1,'missing or ambiguous '+target)
    attr,i,k,group=struct.unpack_from('<4I',matches[0],36)
    # An UPDATED extent can be read as base data, not a claim of a composed snapshot.
    expect(attr in (0,1,4,5) and 0<=group<len(groups) and 0<k<=64 and i+k<=len(ext),'unsupported vendor attributes or extents')
    expect(len(blocks)==1,'multi-device super unsupported')
    block=blocks[0]; first,_,_,sz=struct.unpack_from('<QIIQ',block)
    flags=struct.unpack_from('<I',block,60)[0]
    expect(name(block[24:60])=='super' and flags==0 and sz==ns*S,'metadata super geometry differs from live block device')
    expect(first*S>=12288+2*slots*maxsize and first<ns,'bad first data sector')
    end=0; rows=[]; phys=[]
    for e in ext[i:i+k]:
        length,kind,start,source=struct.unpack('<QIQI',e)
        expect(kind==0 and source==0 and length>0 and start>=first and start+length<=ns,'vendor must be bounded linear extents')
        expect(length*S%lbs==0,'bad extent alignment'); rows.append((end,length,start)); phys.append((start,start+length)); end+=length
    expect(32*1024**2<=end*S<=2*1024**3,'unexpected vendor size')
    for a,b in zip(sorted(phys),sorted(phys)[1:]): expect(a[1]<=b[0],'vendor has overlapping extents')
    return (attr,rows)

maps=[]; errs=[]
for off in (12288+slot*maxsize,12288+(slots+slot)*maxsize):
    try: maps.append(meta(off))
    except ValueError as e: errs.append(str(e))
expect(maps and all(m==maps[0] for m in maps),'no mutually consistent vendor mapping: '+','.join(errs))
attr,rows=maps[0]; h=read(4096,rows[0][2]*S)
if h[1080:1082]==b'\x53\xef': fs='ext4'
elif h[1024:1028]==b'\xe2\xe1\xf5\xe0': fs='erofs'
else: raise ValueError('unrecognized vendor filesystem magic')
os.close(fd)
print(f'BOARD=google,zumapro-stallion SLOT={suffix} PARTITION={target} SOURCE={dev} FS={fs} RAW_VENDOR_ATTR={attr:#x} VALID_METADATA_COPIES={len(maps)}',file=sys.stderr)
for logical,length,start in rows:
    print(f'{logical} {length} linear {dev} {start}')
