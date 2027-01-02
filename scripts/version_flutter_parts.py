#!/usr/bin/env python3
"""Version Dart2JS deferred chunk *filenames*, not their URL query strings.

Dart2JS treats each chunk reference as a URI path segment and escapes ? and =.
Putting a query string in that literal breaks the real deferred loader. Use
only URI-path-safe characters, and retain the compiler-generated chunk bytes.
"""
import argparse
import re
from pathlib import Path


def version_parts(build: Path, release: str) -> int:
    if not re.fullmatch(r'[0-9a-f]{12}', release):
        raise ValueError('Expected a 12-character release commit identifier')
    main = build / 'main.dart.js'
    parts = sorted(p for p in build.glob('main.dart.js_*.part.js')
                   if re.fullmatch(r'main\.dart\.js_\d+\.part\.js', p.name))
    if not main.is_file() or not parts:
        raise ValueError('Expected main.dart.js and unversioned deferred parts')
    bundle = main.read_bytes()
    renames = []
    # Validate every reference and destination before modifying the build.
    for part in parts:
        new_name = part.name.removesuffix('.part.js') + '.' + release + '.part.js'
        destination = part.with_name(new_name)
        if destination.exists():
            raise ValueError(f'Already exists: {destination.name}')
        pattern = rb'([\'\"])' + re.escape(part.name.encode('ascii')) + rb'\1'
        bundle, count = re.subn(
            pattern, lambda m: m[1] + new_name.encode('ascii') + m[1], bundle)
        if count == 0:
            raise ValueError(f'Compiled main bundle does not reference {part.name}')
        renames.append((part, destination))
    for source, destination in renames:
        source.rename(destination)
    main.write_bytes(bundle)
    return len(renames)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('build', type=Path)
    parser.add_argument('release')
    args = parser.parse_args()
    print(f'Versioned {version_parts(args.build, args.release)} deferred part filenames')
