import gzip,hashlib,json
from pathlib import Path
root=Path(__file__).resolve().parents[1]
manifest=json.loads((root/'demo-tests/bear-variants-manifest.json').read_text())
assert len(manifest)==32
assert len({e['sha256'] for e in manifest})==32
for e in manifest:
    data=(root/'submodules/TelegramUI/Resources'/(e['resource']+'.tgs')).read_bytes()
    assert hashlib.sha256(data).hexdigest()==e['sha256']
    assert len(data)<=65536
    d=json.loads(gzip.decompress(data))
    assert (d['w'],d['h'],d['fr'],d['op']-d['ip'])==(512,512,60,180)
    assert not d.get('assets')
    assert e['monochrome']==(e['style']<8)
print('PASS: 32 distinct vector animations, checksums, 60 FPS and TGS size limits')
