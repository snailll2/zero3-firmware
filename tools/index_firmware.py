"""Index the highest version of each supported full image. Never execute package code."""
from pathlib import Path
import hashlib, io, json, re, tarfile, subprocess, tempfile, datetime
root=Path(__file__).resolve().parents[1]
def digest(b): return hashlib.sha256(b).hexdigest()
def write(p,obj): p.write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n')
def member(t,name,limit=32*1024**2):
    entries=[x for x in t if x.name==name]
    if len(entries)!=1 or not entries[0].isfile() or entries[0].size>limit: raise ValueError(name)
    return t.extractfile(entries[0]).read()
def require(ok,label):
    if not ok: raise ValueError(label)
index=json.loads((root/'version.json').read_text())
for device in ('zero3','zero3s'):
    base=root/'devices'/device
    rel=base/'release'
    tina=device=='zero3s'
    suffix='.tar.gz' if tina else '.signed.tar.gz'
    pattern=r'z3-'+device+r'-(\d+\.\d+\.\d+\+\d{8})'+re.escape(suffix)
    candidates={}
    for p in rel.glob('*.tar.gz'):
        m=re.fullmatch(pattern,p.name)
        if not m: continue
        v=m[1]
        key=tuple(map(int,re.split(r'[.+]',v)))
        require(p.is_file() and not p.is_symlink() and p.stat().st_size<=33554432,p)
        candidates[key]=(p,v)
    image,ver=candidates[max(candidates)]
    date=datetime.datetime.strptime(ver.split('+')[1],'%Y%m%d').date().isoformat()
    data=image.read_bytes()
    sha=digest(data)
    file=image.name
    info=dict(file=file,size=len(data),sha256=sha)
    with tarfile.open(fileobj=io.BytesIO(data),mode='r:gz') as t:
        if tina:
            for name in ('runtime/bin/zero3-core','runtime/bin/zero3-ui','runtime/bin/zero3-web','start.sh','zero3s.init','runtime/config/board.json'):
                require(member(t,name),name)
            for e in t:
                require((e.isfile() or e.isdir() or (e.issym() and e.name.startswith('runtime/lib/liblvgl.so') and re.fullmatch(r'liblvgl[.]so[.0-9]+',e.linkname))) and not e.name.startswith('/') and '..' not in Path(e.name).parts,e.name)
            meta=dict(device=device,version=ver,release_date=date,installer='installer-zero3s.sh',**info)
            meta['url']='https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/zero3s/release/'+file
            write(rel/'version.json',meta)
            (rel/(file+'.sha256')).write_text(f'{sha}  {file}\n')
            names=['installer-zero3s.sh','release/'+file,'release/cacert.pem','uninstall.sh']
            (base/'SHA256SUMS').write_text(''.join(digest((base/n).read_bytes())+'  '+n+'\n' for n in names))
            line=f'{sha} {file}'
        else:
            payload=member(t,'payload.tar.gz')
            meta=json.loads(member(t,'version.json',65536))
            require(meta['version']==ver and meta['file']==file and meta['release_date']==date and meta['size']==len(payload) and meta['md5']==hashlib.md5(payload).hexdigest(),'signed metadata mismatch')
            with tempfile.TemporaryDirectory() as tmp:
                d=Path(tmp)
                (d/'sig').write_bytes(bytes.fromhex(meta['sig']))
                (d/'msg').write_text(''.join(f'{k}={meta[k]}\n' for k in ('version','release_date','size','md5')))
                subprocess.run(['openssl','pkeyutl','-verify','-pubin','-inkey',root/'tools/nx5-public.pem','-rawin','-in',d/'msg','-sigfile',d/'sig'],check=True)
            with tarfile.open(fileobj=io.BytesIO(payload),mode='r:gz') as inner:
                board=json.loads(member(inner,'DEPLOY-METADATA.json',65536))
                require(board['model']==device and board['version']==ver and b'@SHA256@' in member(inner,'deploy_runtime.sh',32768),'wrong payload')
            meta.update(device=device,offline=info,installer='installer.sh',install_script='install.sh',uninstall='uninstall.sh',package='release/'+file)
            write(rel/'version.json',meta)
            index.update(version=ver,release_date=date,notes=meta.get('notes',[]))
            index.pop('release_tag',None)
            info.update(offline=file,offline_sha256=sha)
            line=f'{sha} {file} {digest(payload)}'
    (rel/'latest.txt').write_text(line+'\n')
    index['devices'][device]=dict(dir='devices/'+device,version='devices/'+device+'/release/version.json',**info)
    print(device,ver,sha)
write(root/'version.json',index)
