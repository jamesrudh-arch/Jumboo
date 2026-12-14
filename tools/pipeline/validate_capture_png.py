#!/usr/bin/env python3
"""Validate a rendered PNG's structure, checksums, and pixel data without external packages."""
import struct
import sys
import zlib

from district_light_gate import _png_to_grey_pure


def validate(path):
    with open(path, 'rb') as f:
        data = f.read()
    if not data.startswith(b'\x89PNG\r\n\x1a\n'):
        raise ValueError('bad PNG signature')
    pos = 8
    chunks = []
    while pos < len(data):
        if pos + 12 > len(data):
            raise ValueError('truncated chunk')
        length = struct.unpack_from('>I', data, pos)[0]
        end = pos + 12 + length
        if end > len(data):
            raise ValueError('truncated chunk data')
        kind = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        crc = struct.unpack_from('>I', data, pos + 8 + length)[0]
        if zlib.crc32(kind + body) & 0xffffffff != crc:
            raise ValueError('bad chunk checksum')
        chunks.append(kind)
        pos = end
        if kind == b'IEND':
            break
    if pos != len(data) or not chunks or chunks[0] != b'IHDR' or chunks[-1] != b'IEND' or b'IDAT' not in chunks:
        raise ValueError('incomplete PNG')
    pixels, (width, height) = _png_to_grey_pure(path)
    if width <= 0 or height <= 0 or len(pixels) != width * height:
        raise ValueError('invalid pixel dimensions')
    return width, height


if __name__ == '__main__':
    try:
        validate(sys.argv[1])
    except (Exception, SystemExit) as exc:
        print('Invalid capture PNG: %s' % exc, file=sys.stderr)
        sys.exit(1)
