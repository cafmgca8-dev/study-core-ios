"""Verify the Flutter inputs or the asset bytes actually embedded in an iOS build."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import sqlite3
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1]
expected = json.loads((root / 'tools/ios020_assets.json').read_text())
parser = argparse.ArgumentParser()
parser.add_argument('bundle', nargs='?', type=Path, help='Runner.app or exported .ipa')
bundle = parser.parse_args().bundle
def verify(read):
    for name, digest in expected.items():
        if sha256(read(name)).hexdigest() != digest:
            raise SystemExit(f'Android 0.2.0 asset mismatch: {name}')
if bundle is None:
    verify(lambda name: (root / name).read_bytes())
    with sqlite3.connect((root / 'assets/bank.sqlite').as_uri()+'?mode=ro',uri=True) as db:
        if db.execute('SELECT count(*),count(DISTINCT id) FROM q').fetchone() != (31300,31300):
            raise SystemExit('Unexpected question count')
elif bundle.is_dir():
    verify(lambda name: (bundle / 'Frameworks/App.framework/flutter_assets' / name).read_bytes())
else:
    with ZipFile(bundle) as archive:
        matches = [p for p in archive.namelist() if p.startswith('Payload/') and p.endswith('.app/Frameworks/App.framework/flutter_assets/assets/bank.sqlite')]
        if len(matches) != 1:
            raise SystemExit('Expected one application question bank')
        prefix = matches[0][:-len('assets/bank.sqlite')]
        verify(lambda name: archive.read(prefix + name))
print('Android 0.2.0 parity verified: 31,300 questions and all content packs.')
