import sys,hashlib
old=bytes.fromhex('08e61dc3a47d24d8a7c016bb6e1d4b97d12dab7a'); new=bytes.fromhex(sys.argv[1])
def patch(b):
    b=bytearray(b)
    n1=b.count(old); n2=b.count(old.hex().encode())
    b=b.replace(old,new).replace(old.hex().encode(),new.hex().encode()); return bytes(b),n1,n2
# vbmeta_a
v=open(sys.argv[2],'rb').read(); pv,a,c=patch(v); open(sys.argv[3],'wb').write(pv); print('vbmeta: binary',a,'hex',c)
# system footer region (last 1 MiB only)
s=bytearray(open(sys.argv[4],'rb').read()); tail=bytes(s[-1048576:]); pt,a,c=patch(tail); s[-1048576:]=pt
print('system footer: binary',a,'hex',c); open(sys.argv[5],'wb').write(s)
