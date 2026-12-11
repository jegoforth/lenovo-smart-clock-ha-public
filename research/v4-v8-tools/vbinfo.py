import struct,sys
def parse(d,label):
    assert d[:4]==b'AVB0',d[:4]
    (maj,minr,auth,aux,alg,hoff,hsz,soff,ssz,pkoff,pksz,pmoff,pmsz,doff,dsz,rb,flags)=struct.unpack('>2I2QI8Q2Q I'.replace(' ',''),d[4:4+8+16+4+64+16+4][:])  if False else (None,)*17
    maj,minr=struct.unpack('>2I',d[4:12]); auth,aux=struct.unpack('>2Q',d[12:28]); alg,=struct.unpack('>I',d[28:32])
    hoff,hsz,soff,ssz,pkoff,pksz,pmoff,pmsz,doff,dsz,rb=struct.unpack('>11Q',d[32:120]); flags,=struct.unpack('>I',d[120:124])
    rel=d[128:176].rstrip(b'\0')
    print(f'[{label}] avb {maj}.{minr} alg={alg} auth={auth} aux={aux} flags=0x{flags:x} rollback={rb} release={rel}')
    A=256+auth; ds=d[A+doff:A+doff+dsz]; p=0
    while p<len(ds):
        tag,nb=struct.unpack('>2Q',ds[p:p+16]); body=ds[p+16:p+16+nb]
        if tag==0: k,v=struct.unpack('>2Q',body[:16]); print('  prop',body[16:16+k],'=',body[17+k:17+k+v])
        elif tag==1:
            ver,isz,toff,tsz,dbs,hbs,fecn,fecoff,fecsz=struct.unpack('>IQQQIIIQQ',body[:56]); alg_=body[56:88].rstrip(b'\0'); pl,sl,rl,fl=struct.unpack('>4I',body[88:104])
            q=104+60; name=body[q:q+pl]; salt=body[q+pl:q+pl+sl]; root=body[q+pl+sl:q+pl+sl+rl]
            print(f'  HASHTREE part={name} image_size={isz} tree_off={toff} tree_size={tsz} dbs={dbs} hbs={hbs} fec_roots={fecn} fec_off={fecoff} fec_size={fecsz} alg={alg_} flags={fl}\n    salt={salt.hex()}\n    root={root.hex()}')
        elif tag==2:
            isz,=struct.unpack('>Q',body[:8]); alg_=body[8:40].rstrip(b'\0'); pl,sl,dl,fl=struct.unpack('>4I',body[40:56]); q=56+60
            print(f'  HASH part={body[q:q+pl]} size={isz} alg={alg_} flags={fl} digest={body[q+pl+sl:q+pl+sl+dl].hex()}')
        elif tag==3:
            fl,cl=struct.unpack('>2I',body[:8]); print(f'  CMDLINE flags={fl}: {body[8:8+cl].decode()}')
        elif tag==4:
            rbi,pl,kl=struct.unpack('>3I',body[:12]); print(f'  CHAIN part={body[76:76+pl]} rollback_idx={rbi} keylen={kl}')
        else: print('  tag',tag,nb)
        p+=16+nb
for fn in sys.argv[1:]:
    d=open(fn,'rb').read()
    if d[:4]==b'AVB0': parse(d,fn)
    else:
        f=d[-64:]; assert f[:4]==b'AVBf',fn
        osz,vo,vs=struct.unpack('>3Q',f[12:36]); print(fn,'footer original_size',osz,'vbmeta_off',vo,'size',vs); parse(d[vo:vo+vs],fn)
