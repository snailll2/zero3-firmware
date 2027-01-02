"""Index fixed-name images. Never execute package code."""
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
def refresh_commands(base, filenames):
    """Pin the actual bootstrap files, independently of the firmware version."""
    doc = base / "README.md"
    text = doc.read_text(encoding="utf-8")
    for name in filenames:
        path = base / name
        if path.is_symlink() or not path.is_file() or not path.stat().st_size:
            raise ValueError(f"Invalid bootstrap file: {path}")
        if name.endswith(".sh"):
            subprocess.run(["sh", "-n", str(path)], check=True)
        sha = hashlib.sha256(path.read_bytes()).hexdigest()
        text, count = re.subn(rf"^get {re.escape(name)} [0-9a-f]{{64}}$",
                              f"get {name} {sha}", text, flags=re.MULTILINE)
        if count != 1:
            raise ValueError(f"Expected one checksum for {name} in {doc}")
    if text != doc.read_text(encoding="utf-8"):
        doc.write_text(text, encoding="utf-8")


index=json.loads((root/'version.json').read_text())
names={'zero3s':'z3-zero3s.signed.tar.gz', 'zero3': 'z3-zero3.signed.tar.gz', 'android720': 'z3-android720.apk', 'moore4c': 'z3-moore4c.tar.gz', 'z6': 'z3-z6-mtd4.img'}
for device,file in names.items():
    base=root/'devices'/device
    rel=base/'release'
    image=rel/file
    require(image.is_file() and not image.is_symlink(),image)
    require({p.name for p in rel.iterdir()} <= {file,'version.json'},rel)
    data=image.read_bytes()
    sha=digest(data)
    info=dict(file=file,size=len(data),sha256=sha)
    path=rel/'version.json' if device.startswith('zero3') else base/'version.json'
    index['devices'][device]=dict(dir='devices/'+device,version=str(path.relative_to(root)),**info)
    url='https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/'+device+'/release/'+file
    if device not in ('zero3','zero3s'):
        meta=json.loads(path.read_text())
        require(meta['device']==device and meta['size']==len(data) and meta['sha256']==sha, f'{device}: update version.json with the build')
        meta.update(info,url=url)
        meta.pop('sha256_file',None)
        write(path,meta)
        continue
    require(len(data)<=33554432,image)
    tina=device=='zero3s'
    with tarfile.open(fileobj=io.BytesIO(data),mode='r:gz') as t:
        payload=member(t,"payload.tar.gz")
        meta=json.loads(member(t,'version.json',65536))
        ver=meta['version']
        require(re.fullmatch(r'3[.]\d+[.]\d+[+]\d{8}',ver),ver)
        date=datetime.datetime.strptime(ver.split('+')[1],'%Y%m%d').date().isoformat()
        require(meta['version']==ver and meta['file'] in (file,f'z3-{device}-{ver}.signed.tar.gz') and meta['release_date']==date and meta['size']==len(payload) and meta['md5']==hashlib.md5(payload).hexdigest(),'signed metadata mismatch')
        with tempfile.TemporaryDirectory() as tmp:
            d=Path(tmp)
            (d/'sig').write_bytes(bytes.fromhex(meta['sig']))
            (d/'msg').write_text(''.join(f'{k}={meta[k]}\n' for k in ('version','release_date','size','md5')))
            subprocess.run(['openssl','pkeyutl','-verify','-pubin','-inkey',root/'tools/nx5-public.pem','-rawin','-in',d/'msg','-sigfile',d/'sig'],check=True)
        with tarfile.open(fileobj=io.BytesIO(payload),mode='r:gz') as inner:
            board=json.loads(member(inner,'DEPLOY-METADATA.json',65536))
            require(board['version']==ver and b'@SHA256@' in member(inner,'deploy_runtime.sh',32768),'invalid installer')
            if tina:
                require(board['model']=='zero3-zero3s' and board.get('storage_layout')==3,'wrong Tina payload')
                require(member(inner,'zero3s/test/release-version',64)==(ver+'\n').encode(),'wrong version marker')
                for name in ('zero3s/start.sh','zero3s/runtime/bin/zero3-ui','zero3s/runtime/bin/zero3-pkg',
                             'zero3s/runtime/lib/ld-linux.so.3','provision/zero3s.init','provision/publisher.pem'):
                    require(member(inner,name),name)
                require(any(n.startswith('provision/plugins/') and n.endswith('.z3pkg') for n in inner.getnames()),'missing plugins')
                for entry in inner:
                    require(entry.isfile() and not entry.name.startswith('/') and '..' not in Path(entry.name).parts,entry.name)
            else:
                require(board['model']==device and b'@SHA256@' in member(inner,'deploy_runtime.sh',32768),'wrong payload')
        meta.update(file=file,archive_sha256=sha,payload_sha256=digest(payload),device=device)
        meta.update(offline=dict(info),installer='installer.sh',install_script='install.sh',uninstall='uninstall.sh')
        info.update(offline=file,offline_sha256=sha)
        if not tina:
            index.update(version=ver,release_date=date,notes=meta.get('notes',[]))
            index.pop('release_tag',None)
        meta["package"]="release/"+file
        write(path,meta)
    index['devices'][device]=dict(dir='devices/'+device,version='devices/'+device+'/release/version.json',**info)
    print(device,ver,sha)
write(root/'version.json',index)

for board in ("zero3", "zero3s"):
    files = ["installer.sh", "uninstall.sh"]
    if board == "zero3s":
        files.append("cacert.pem")
    refresh_commands(root / "devices" / board, files)
