import numpy as np, sys
raw=np.fromfile(sys.argv[1],dtype=np.uint8)
n=len(raw)//12; b=raw[:n*12].reshape(n,4,3).astype(np.int32)
x=(b[:,:,0]|(b[:,:,1]<<8)|(b[:,:,2]<<16)); x=np.where(x>=1<<23,x-(1<<24),x).astype(np.float64)/(1<<23)
m0,m1,r0,r1=x.T
def db(v): return 10*np.log10(np.mean(v**2)+1e-20)
sec=16000
print("per-second dBFS  mic0  mic1  ref0  ref1")
for s in range(0,n//sec):
    sl=slice(s*sec,(s+1)*sec); print(s, *["%6.1f"%db(c[sl]) for c in (m0,m1,r0,r1)])
# delay estimate per 2 s block where ref active
print("delay (samples) mic0 vs ref0 by block, corr peak")
for s in range(0,n//sec-2,2):
    sl=slice(s*sec,(s+2)*sec); a=m0[sl]; r=r0[sl]
    if db(r)<-60: continue
    L=1024; F=np.fft.rfft(a,len(a)+L); G=np.fft.rfft(r,len(a)+L)
    c=np.fft.irfft(F*np.conj(G)); c=np.concatenate([c[-L:],c[:L]])
    k=np.argmax(np.abs(c)); print(s, k-L, "%.3f"%(np.abs(c[k])/np.sqrt(np.sum(a**2)*np.sum(r**2))))
