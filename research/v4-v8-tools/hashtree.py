import hashlib,sys
SALT=bytes.fromhex('48e1655e8c516b8174106635a1351f30ad9c0e9952ba4916fdb8c66ec74aba84')
IMG=528314368; TREE_OFF=528314368; TREE_SIZE=4165632; BS=4096
def gen(data):
    levels=[]; cur=data
    while True:
        out=bytearray()
        for i in range(0,len(cur),BS):
            out+=hashlib.sha1(SALT+cur[i:i+BS]).digest()+b'\0'*12
        if len(out)%BS: out+=b'\0'*(BS-len(out)%BS)
        levels.append(bytes(out))
        if len(out)==BS: break
        cur=out
    root=hashlib.sha1(SALT+levels[-1]).digest()
    tree=b''.join(reversed(levels))
    return root,tree
fn=sys.argv[1]
d=open(fn,'rb').read()
root,tree=gen(d[:IMG])
print(fn,'computed root',root.hex(),'tree',len(tree),'expected size',TREE_SIZE)
print(' tree matches on-image tree:', d[TREE_OFF:TREE_OFF+len(tree)]==tree)
if len(sys.argv)>2:
    out=bytearray(d); out[TREE_OFF:TREE_OFF+len(tree)]=tree
    open(sys.argv[2],'wb').write(out); print('wrote',sys.argv[2])
