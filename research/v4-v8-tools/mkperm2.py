import struct,sys
a=open(sys.argv[1],'rb').read(); b=open(sys.argv[2],'rb').read()
def ebend(d,o):
    n=struct.unpack('<I',d[o+8:o+12])[0]; return o+12+n*12
assert a[:56]==b[:56]
ea=ebend(a,56); eb_=ebend(b,56)
print('stock perm map',a[56:ea].hex(),'| donor map bytes',eb_-56, struct.unpack('<3I',b[56:68]))
out=a[:56]+b[56:eb_]+a[ea:]
open(sys.argv[3],'wb').write(out); print('wrote',len(out),'delta',len(out)-len(a))
