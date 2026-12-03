"""Check every preview byte and both exports of a generated 10,000-paragraph file."""
from hashlib import sha256
from pathlib import Path
import shutil
import subprocess
import sys
import time
from zipfile import ZipFile, ZIP_DEFLATED

runner, sample, portable, dll, out = (Path(arg).resolve() for arg in sys.argv[1:])
out.mkdir()
host = out / 'portable'
plugin = host / 'plugins' / 'DocxReader'
plugin.mkdir(parents=True)
for name in ('notepad++.exe', 'langs.model.xml', 'stylers.model.xml'):
    shutil.copyfile(portable/name, host/name)
for name in ('doLocalConf.xml', 'disableNppAutoUpdate.xml'):
    (host/name).touch()
shutil.copyfile(dll, plugin/'DocxReader.dll')
lines = [f'Záznam {i:05} 🧪' for i in range(10000)]
expected = ('\n\n'.join(lines)+'\n').encode()
body = ''.join(f'<w:p><w:r><w:t>{line}</w:t></w:r></w:p>' for line in lines)
xml = '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>' + body + '</w:body></w:document>'
fixture = out/'large-10000.docx'
with ZipFile(sample) as template, ZipFile(fixture, 'x', ZIP_DEFLATED) as archive:
    assert 'word/document.xml' in template.namelist()
    for entry in template.namelist():
        archive.writestr(entry, xml.encode() if entry=='word/document.xml' else template.read(entry))
before = sha256(fixture.read_bytes()).digest()
(out/'expected.preview').write_bytes(expected)
start = time.monotonic()
subprocess.run([runner, host/'notepad++.exe', fixture, out], check=True, timeout=600)
for channel in ('txt', 'md'):
    assert (out/f'packed.{channel}').read_bytes() == expected, channel
assert before == sha256(fixture.read_bytes()).digest()
print(f'PASS large preview, TXT, Markdown and source hash in {time.monotonic()-start:.1f} s')

