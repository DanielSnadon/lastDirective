#!/usr/bin/env python3
"""Release version tooling regression tests; never modifies the real project."""
import tempfile
import unittest
from pathlib import Path
from version import read, bump

class Versions(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root/'docs').mkdir()
        (self.root/'project.godot').write_text('config/version="0.9.2"\n', encoding='utf-8')
        (self.root/'README.md').write_text('# Last Directive · Последняя директива · 0.9.2\n', encoding='utf-8')
        (self.root/'docs/CHANGELOG.md').write_text('# History\n\n## 0.9.2\n\n## 0.9.1\n', encoding='utf-8')

    def test_check(self):
        self.assertEqual(read(self.root)[0], '0.9.2')

    def test_bump(self):
        self.assertEqual(bump(self.root, 'patch', 'Fix'), '0.9.3')
        self.assertEqual(bump(self.root, 'minor', 'New mode'), '0.10.0')
        self.assertEqual(bump(self.root, 'major', 'Stable'), '1.0.0')
        self.assertEqual(read(self.root)[0], '1.0.0')

    def test_drift(self):
        (self.root/'README.md').write_text('# Last Directive · Последняя директива · 0.9.1\n', encoding='utf-8')
        with self.assertRaises(ValueError):
            read(self.root)

    def test_blank_note(self):
        with self.assertRaises(ValueError):
            bump(self.root, 'patch', '')
        self.assertEqual(read(self.root)[0], '0.9.2')

if __name__ == '__main__':
    unittest.main()
