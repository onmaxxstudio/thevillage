import tempfile
import unittest
from pathlib import Path

from version_flutter_parts import version_parts


class VersionPartsTest(unittest.TestCase):
    def test_versions_all_references_without_altering_part_files(self):
        with tempfile.TemporaryDirectory() as directory:
            build = Path(directory)
            main = build / 'main.dart.js'
            main.write_text('var chunks=["main.dart.js_1.part.js",\'main.dart.js_2.part.js\'];')
            for index in [1, 2]:
                (build / f'main.dart.js_{index}.part.js').write_text('chunk')
            self.assertEqual(version_parts(build, 'abcdef012345'), 2)
            self.assertEqual(main.read_text(), 'var chunks=["main.dart.js_1.part.js?v=abcdef012345",\'main.dart.js_2.part.js?v=abcdef012345\'];')
            self.assertEqual((build / 'main.dart.js_1.part.js').read_text(), 'chunk')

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


if __name__ == '__main__':
    unittest.main()
