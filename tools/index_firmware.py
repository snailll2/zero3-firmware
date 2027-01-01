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
index=json.loads((root/'version.json').read_text())
names={'zero3': 'z3-zero3.signed.tar.gz', 'android720': 'z3-android720.apk', 'moore4c': 'z3-moore4c.tar.gz', 'z6': 'z3-z6-mtd4.img'}
# Zero3 S: release/version.json is the device OTA manifest (signed envelope,
# same contract as zero3); the legacy Tina bundle ships alongside with its
# hash in tina_sha256 for installer-zero3s.sh provisioning.
s3=root/'devices/zero3s'
srel=s3/'release'
smeta=json.loads((srel/'version.json').read_text())
sfile=smeta['file']
require(sfile.endswith('.signed.tar.gz'),'zero3s channel manifest is not an OTA envelope')
senv=srel/sfile
require(senv.is_file() and not senv.is_symlink(),senv)
sdata=senv.read_bytes(); ssha=digest(sdata)
require(len(sdata)<=33554432,senv)
require({p.name for p in srel.iterdir()} <= {sfile,smeta.get('tina_file','z3-zero3s.tar.gz'),'cacert.pem','version.json'},srel)
with tarfile.open(fileobj=io.BytesIO(sdata),mode='r:gz') as t:
    spayload=member(t,'payload.tar.gz')
    simeta=json.loads(member(t,'version.json',65536))
require(simeta['version']==smeta['version'] and simeta['size']==len(spayload) and simeta['md5']==hashlib.md5(spayload).hexdigest(),'zero3s signed metadata mismatch')
with tempfile.TemporaryDirectory() as tmp:
    d=Path(tmp)
    (d/'sig').write_bytes(bytes.fromhex(smeta['sig']))
    (d/'msg').write_text(''.join(f'{k}={smeta[k]}\n' for k in ('version','release_date','size','md5')))
    subprocess.run(['openssl','pkeyutl','-verify','-pubin','-inkey',root/'tools/nx5-public.pem','-rawin','-in',d/'msg','-sigfile',d/'sig'],check=True)
with tarfile.open(fileobj=io.BytesIO(spayload),mode='r:gz') as inner:
    sboard=json.loads(member(inner,'DEPLOY-METADATA.json',65536))
    require(sboard['model']=='zero3-zero3s' and sboard['version']==smeta['version'] and sboard.get('storage_layout')==3,'wrong zero3s payload')
    require(member(inner,'deploy_runtime.sh',32768) and member(inner,'DEPLOY-FILES',1048576),'zero3s payload members')
    require(member(inner,'zero3s/test/release-version',4096)==(smeta['version']+'\n').encode(),'zero3s version marker')
tina=smeta.get('tina_file')
if tina:
    tinap=srel/tina
    require(tinap.is_file(),'tina bundle missing')
    require(digest(tinap.read_bytes())==smeta.get('tina_sha256'),'tina bundle hash mismatch')
smeta.update(archive_sha256=ssha,payload_sha256=digest(spayload))
write(srel/'version.json',smeta)
index['devices']['zero3s']=dict(dir='devices/zero3s',version='devices/zero3s/release/version.json',file=sfile,size=smeta['size'],sha256=ssha)
checks=['installer-zero3s.sh','release/'+sfile,'release/'+tina,'release/cacert.pem','uninstall.sh']
(s3/'SHA256SUMS').write_text(''.join(digest((s3/n).read_bytes())+'  '+n+'\n' for n in checks))
print('zero3s',smeta['version'],ssha)
for device,file in names.items():
    base=root/'devices'/device
    rel=base/'release'
    image=rel/file
    require(image.is_file() and not image.is_symlink(),image)
    require({p.name for p in rel.iterdir()} <= {file,'cacert.pem','version.json'},rel)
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
        if tina:
            if 'VERSION' in t.getnames():
                ver=member(t,'VERSION',64).decode().strip()
            else:
                # The first Tina image predates embedded versions.
                previous=json.loads(path.read_text())
                require(previous['sha256']==sha,'missing Tina VERSION')
                ver=previous['version']
        else:
            meta=json.loads(member(t,'version.json',65536))
            ver=meta['version']
        require(re.fullmatch(r'3[.]\d+[.]\d+[+]\d{8}',ver),ver)
        date=datetime.datetime.strptime(ver.split('+')[1],'%Y%m%d').date().isoformat()
        if tina:
            for name in ('runtime/bin/zero3-core','runtime/bin/zero3-ui','runtime/bin/zero3-web','start.sh','zero3s.init','runtime/config/board.json'):
                require(member(t,name),name)
            for e in t:
                require((e.isfile() or e.isdir() or (e.issym() and e.name.startswith('runtime/lib/liblvgl.so') and re.fullmatch(r'liblvgl[.]so[.0-9]+',e.linkname))) and not e.name.startswith('/') and '..' not in Path(e.name).parts,e.name)
            meta=dict(device=device,version=ver,release_date=date,installer='installer-zero3s.sh',**info)
            meta['url']='https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/zero3s/release/'+file
            write(rel/'version.json',meta)
            checks=['installer-zero3s.sh','release/'+file,'release/cacert.pem','uninstall.sh']
            (base/'SHA256SUMS').write_text(''.join(digest((base/n).read_bytes())+'  '+n+'\n' for n in checks))
        else:
            payload=member(t,'payload.tar.gz')
            meta=json.loads(member(t,'version.json',65536))
            require(meta['version']==ver and meta['file'] in (file,f'z3-zero3-{ver}.signed.tar.gz') and meta['release_date']==date and meta['size']==len(payload) and meta['md5']==hashlib.md5(payload).hexdigest(),'signed metadata mismatch')
            with tempfile.TemporaryDirectory() as tmp:
                d=Path(tmp)
                (d/'sig').write_bytes(bytes.fromhex(meta['sig']))
                (d/'msg').write_text(''.join(f'{k}={meta[k]}\n' for k in ('version','release_date','size','md5')))
                subprocess.run(['openssl','pkeyutl','-verify','-pubin','-inkey',root/'tools/nx5-public.pem','-rawin','-in',d/'msg','-sigfile',d/'sig'],check=True)
            with tarfile.open(fileobj=io.BytesIO(payload),mode='r:gz') as inner:
                board=json.loads(member(inner,'DEPLOY-METADATA.json',65536))
                require(board['model']==device and board['version']==ver and b'@SHA256@' in member(inner,'deploy_runtime.sh',32768),'wrong payload')
            meta.update(file=file,archive_sha256=sha,payload_sha256=digest(payload),device=device,offline=info,installer='installer.sh',install_script='install.sh',uninstall='uninstall.sh',package='release/'+file)
            write(rel/'version.json',meta)
            index.update(version=ver,release_date=date,notes=meta.get('notes',[]))
            index.pop('release_tag',None)
            info.update(offline=file,offline_sha256=sha)
    index['devices'][device]=dict(dir='devices/'+device,version='devices/'+device+'/release/version.json',**info)
    print(device,ver,sha)
write(root/'version.json',index)
