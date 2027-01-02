#!/usr/bin/env python3
"""Version Dart2JS deferred chunk URLs with the same id as main.dart.js.

GitHub Pages serves the generated filenames with a short cache TTL; never let
an old cached chunk get mixed with a new main bundle after a deployment.
"""
import argparse
import re
from pathlib import Path


def version_parts(build: Path, release: str) -> int:
    if not re.fullmatch(r'[0-9a-f]{12}', release):
        raise ValueError('Expected a 12-character release commit identifier')
    main = build / 'main.dart.js'
    parts = sorted(build.glob('main.dart.js_*.part.js'))
    if not main.is_file() or not parts:
        raise ValueError('Expected main.dart.js and deferred member app chunks')
    # Only replace emitted file-name string literals; never alter the chunks or
    # their filenames on disk (Dart checks integrity at load time).
    bundle = main.read_bytes()
    for part in parts:
        name = part.name.encode('ascii')
        pattern = rb'([\'\"])' + re.escape(name) + rb'\1'
        bundle, count = re.subn(
            pattern,
            lambda m: m[1] + name + b'?v=' + release.encode('ascii') + m[1],
            bundle,
        )
        if count == 0:
            raise ValueError(f'Compiled main bundle does not reference {part.name}')
    main.write_bytes(bundle)
    return len(parts)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('build', type=Path)
    parser.add_argument('release')
    args = parser.parse_args()
    print(f'Versioned {version_parts(args.build, args.release)} deferred parts')
