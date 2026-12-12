import json, pathlib, struct, zlib
def chunk(key,data):
    return struct.pack(">I",len(data))+key+data+struct.pack(">I",zlib.crc32(key+data))
def pixel(x,y):
    c=0x11112b
    if 329**2<x*x+y*y<398**2: c=0x6451dc if y>0 else 0x9e8aff
    if -135<x<222 and abs(y)<(222-x)*.64: c=0x4ff1d4
    return c.to_bytes(3,'big')
data=b''.join(b'\0'+b''.join(pixel(x,y) for x in range(-512,512)) for y in range(-512,512))
png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',1024,1024,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(data))+chunk(b'IEND',b'')
for name,platform in [('Phone','ios'),('Watch','watchos')]:
    p=pathlib.Path(name+'.xcassets/AppIcon.appiconset')
    p.mkdir(parents=True,exist_ok=True)
    info=dict(version=1,author="xcode")
    (p.parent/'Contents.json').write_text(json.dumps(dict(info=info)))
    (p/'icon.png').write_bytes(png)
    item=dict(filename="icon.png",idiom="universal",platform=platform,size="1024x1024")
    (p/'Contents.json').write_text(json.dumps(dict(info=info,images=[item])))
