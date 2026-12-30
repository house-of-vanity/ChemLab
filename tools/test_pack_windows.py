import tempfile
import unittest
from pathlib import Path
import hashlib
import zipfile
from pack_windows import pack


class WindowsArchiveTests(unittest.TestCase):
    def test_exact_payload_and_checksums(self):
        with tempfile.TemporaryDirectory() as test:
            stage = Path(test) / 'stage'
            dist = Path(test) / 'dist'
            stage.mkdir()
            dist.mkdir()
            required = ('ChemLab.exe', 'ChemLab.pck', 'chemlab_godot.dll', 'README.md', 'build.json', 'licenses/Cargo-NOTICES.txt')
            with self.assertRaises(ValueError):
                pack(stage, dist, '0.1.1-rc1')
            for name in required:
                f = stage / name
                f.parent.mkdir(exist_ok=True, parents=True)
                f.write_bytes(b'fixture')
            pack(stage, dist, '0.1.1-rc1')
            archive = dist / 'chemlab-windows-x86_64-0.1.1-rc1.zip'
            with zipfile.ZipFile(archive) as z:
                self.assertEqual(set(z.namelist()), set(required))
                self.assertIsNone(z.testzip())
            self.assertEqual((dist / 'SHA256SUMS').read_text(), f'{hashlib.sha256(archive.read_bytes()).hexdigest()}  {archive.name}\n')
            with self.assertRaises(ValueError):
                pack(stage, dist, '0.1.1-rc1')
