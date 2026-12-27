import io, pathlib, shutil, urllib.request, zipfile
URL='https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz'
DEST=pathlib.Path('target/web-tools/templates')
DEST.mkdir(parents=True, exist_ok=True)
class RangeFile(io.RawIOBase):
    def __init__(self,url):
        self.url=url
        req=urllib.request.Request(url,headers={'Range':'bytes=0-0','User-Agent':'ChemLab-web-build'})
        with urllib.request.urlopen(req,timeout=60) as r:
            if r.status != 206: raise RuntimeError('Server did not honor Range')
            self.length=int(r.headers['Content-Range'].split('/')[-1])
            self.url=r.geturl()
        self.pos=0
    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.pos
    def seek(self,offset,whence=0):
        self.pos=offset if whence==0 else self.pos+offset if whence==1 else self.length+offset
        return self.pos
    def read(self,n=-1):
        start=self.pos
        if n<0:n=self.length-start
        n=min(n,self.length-start)
        if n<=0:return b''
        req=urllib.request.Request(self.url,headers={'Range':f'bytes={start}-{start+n-1}','User-Agent':'ChemLab-web-build'})
        with urllib.request.urlopen(req,timeout=120) as r:
            if r.status!=206: raise RuntimeError(f'Bad Range response {r.status}')
            actual=r.headers.get('Content-Range','')
            if not actual.startswith(f'bytes {start}-{start+n-1}/'):raise RuntimeError('Unexpected range '+actual)
            data=r.read()
        if len(data)!=n:raise RuntimeError('Short response')
        self.pos+=n
        return data
try:
    with zipfile.ZipFile(RangeFile(URL)) as z:
        names=[x for x in z.namelist() if '/web_' in x and x.endswith('.zip')]
        print('Official web templates:',names,flush=True)
        selected=[n for n in names if 'dlink' in n and 'nothreads' in n]
        if not selected:raise RuntimeError('No non-threaded dlink release! '+repr(names))
        for name in selected:
            target=DEST/pathlib.Path(name).name
            if target.exists() and target.stat().st_size==z.getinfo(name).file_size:continue
            print('Downloading',name,z.getinfo(name).file_size,flush=True)
            # Read one bounded range at a time with zip CRC validation.
            with z.open(name) as src,target.open('wb') as dst:shutil.copyfileobj(src,dst,4*1024*1024)
            print('Saved',target,target.stat().st_size,flush=True)
except Exception as e:
    print('Range extraction failed:',e,flush=True)
    raise


