import re,sys,json
L=open(sys.argv[1]).read().splitlines()
pay={}
for l in L:
    m=re.match(r'\s*[0-9a-f]+: ((?:[0-9a-f]{4} ?)+)\s*\|([0-9a-f]{4}): array-data',l)
    if m:
        w=m.group(1).split()
        # ident, width, size(2 units), then elements
        vals=[int(x[2:4]+x[0:2],16) for x in w[4:]]
        pay[int(m.group(2),16)]=vals
out={};cur=[]
for l in L:
    m=re.search(r'fill-array-data v\d+, ([0-9a-f]{8})',l)
    if m: cur.append(pay.get(int(m.group(1),16)))
    m=re.search(r'sput-object v\d+, .*Lenovo;\.(\w+):\[\[S',l)
    if m: out[m.group(1)]=cur; cur=[]
for k,v in out.items(): print(k,len(v),v[:12])
json.dump(out,open(sys.argv[2],'w'))
