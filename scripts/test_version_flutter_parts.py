import tempfile
import unittest
from pathlib import Path

from version_flutter_parts import version_parts


class VersionPartsTest(unittest.TestCase):
    def test_versions_filenames_and_preserves_chunk_bytes(self):
        with tempfile.TemporaryDirectory() as directory:
            build = Path(directory)
            main = build / 'main.dart.js'
            main.write_text('var chunks=["main.dart.js_1.part.js",\'main.dart.js_2.part.js\'];')
            for index in [1, 2]:
                (build / f'main.dart.js_{index}.part.js').write_text('chunk')
            self.assertEqual(version_parts(build, 'abcdef012345'), 2)
            self.assertEqual(main.read_text(), 'var chunks=["main.dart.js_1.abcdef012345.part.js",\'main.dart.js_2.abcdef012345.part.js\'];')
            self.assertEqual((build / 'main.dart.js_1.abcdef012345.part.js').read_text(), 'chunk')
            self.assertEqual((build / 'main.dart.js_2.abcdef012345.part.js').read_text(), 'chunk')
            self.assertFalse((build / 'main.dart.js_1.part.js').exists())
            self.assertNotIn('?v=', main.read_text())

    def test_missing_chunks_fail_the_release(self):
        with tempfile.TemporaryDirectory() as directory:
            build = Path(directory)
            (build / 'main.dart.js').write_text('no chunks')
            with self.assertRaises(ValueError):
                version_parts(build, 'abcdef012345')

    def test_unreferenced_chunks_fail_without_mutating_main(self):
        with tempfile.TemporaryDirectory() as directory:
            build = Path(directory)
            main = build / 'main.dart.js'
            original = 'not referenced'
            main.write_text(original)
            (build / 'main.dart.js_1.part.js').write_text('chunk')
            with self.assertRaises(ValueError):
                version_parts(build, 'abcdef012345')
            self.assertEqual(main.read_text(), original)
            self.assertTrue((build / 'main.dart.js_1.part.js').exists())


if __name__ == '__main__':
    unittest.main()
