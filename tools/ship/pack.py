import binascii, math, os, stat, struct, sys, zipfile, zlib


def read_png(path):
    data = open(path, 'rb').read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        sys.exit(f'{path} is not a PNG file')
    at, parts, palette, clear = 8, [], b'', b''
    while at < len(data):
        size, kind = struct.unpack('>I4s', data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if kind == b'IHDR':
            width, height, bits, color, _, _, laced = struct.unpack('>IIBBBBB', body)
        elif kind == b'PLTE':
            palette = body
        elif kind == b'tRNS':
            clear = body
        elif kind == b'IDAT':
            parts.append(body)
        at += 12 + size
    if bits != 8 or laced:
        sys.exit(f'{path} must have 8 bits a channel and no interlacing')
    step = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[color]
    raw = zlib.decompress(b''.join(parts))
    row = width * step
    before, out = bytearray(row), bytearray()
    for y in range(height):
        kind = raw[y * (row + 1)]
        line = bytearray(raw[y * (row + 1) + 1:(y + 1) * (row + 1)])
        for i in range(row):
            left = line[i - step] if i >= step else 0
            up = before[i]
            corner = before[i - step] if i >= step else 0
            if kind == 1:
                line[i] = (line[i] + left) & 255
            elif kind == 2:
                line[i] = (line[i] + up) & 255
            elif kind == 3:
                line[i] = (line[i] + (left + up) // 2) & 255
            elif kind == 4:
                guess = left + up - corner
                near = min((abs(guess - left), 0, left), (abs(guess - up), 1, up), (abs(guess - corner), 2, corner))
                line[i] = (line[i] + near[2]) & 255
        before = line
        for x in range(width):
            p = line[x * step:(x + 1) * step]
            if color == 0:
                out += bytes((p[0], p[0], p[0], 255))
            elif color == 2:
                out += p + b'\xff'
            elif color == 3:
                k = p[0]
                out += palette[k * 3:k * 3 + 3] + bytes((clear[k] if k < len(clear) else 255,))
            elif color == 4:
                out += bytes((p[0], p[0], p[0], p[1]))
            else:
                out += p
    return width, height, bytes(out)


def write_png(size, pixels):
    def chunk(kind, body):
        return struct.pack('>I', len(body)) + kind + body + struct.pack('>I', binascii.crc32(kind + body))
    lines = b''.join(b'\0' + pixels[y * size * 4:(y + 1) * size * 4] for y in range(size))
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', size, size, 8, 6, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(lines, 9)) + chunk(b'IEND', b'')


def plain_icon(name):
    size, seed = 256, zlib.crc32(name.encode())
    turn = (seed % 360) / 60
    ink = [int(255 * (0.35 + 0.45 * min(max(min((turn + k) % 6, 4 - (turn + k) % 6), 0), 1))) for k in (2, 0, 4)]
    out = bytearray()
    for y in range(size):
        for x in range(size):
            u, v = abs(x - 127.5), abs(y - 127.5)
            edge = math.hypot(max(u - 72, 0), max(v - 72, 0)) - 48
            cover = min(max(0.5 - edge, 0), 1)
            ring = abs(math.hypot(u, v) - 52) - 14
            light = min(max(0.5 - ring, 0), 1)
            shade = 1.08 - 0.3 * y / size
            out += bytes(int(min(c * shade, 255) * (1 - light) + 246 * light) for c in ink) + bytes((int(255 * cover),))
    return size, size, bytes(out)


def resized(picture, size):
    width, height, pixels = picture
    side = max(width, height)
    shift_x, shift_y = (side - width) / 2, (side - height) / 2
    scale, out = side / size, bytearray()

    def spans(shift, count):
        found = []
        for k in range(size):
            low, high = k * scale - shift, (k + 1) * scale - shift
            if scale < 1:
                middle = (low + high) / 2 - 0.5
                first = math.floor(middle)
                found.append([(i, w) for i, w in ((first, 1 - (middle - first)), (first + 1, middle - first)) if 0 <= i < count])
            else:
                found.append([(i, (min(high, i + 1) - max(low, i)) / scale) for i in range(max(math.floor(low), 0), min(math.ceil(high), count))])
        return found

    across, down = spans(shift_x, width), spans(shift_y, height)
    for rows in down:
        for columns in across:
            total = [0.0, 0.0, 0.0, 0.0]
            for y, wy in rows:
                for x, wx in columns:
                    at = (y * width + x) * 4
                    a = pixels[at + 3] * wx * wy
                    total[3] += a
                    for c in range(3):
                        total[c] += pixels[at + c] * a
            a = total[3]
            out += bytes(min(int(c / a + 0.5), 255) if a > 0 else 0 for c in total[:3]) + bytes((min(int(a + 0.5), 255),))
    return write_png(size, bytes(out))


def picture_of(path, name):
    return read_png(path) if path and os.path.exists(path) else plain_icon(name)


def write_icns(picture, path):
    kinds = [(b'icp4', 16), (b'icp5', 32), (b'icp6', 64), (b'ic07', 128), (b'ic08', 256), (b'ic09', 512)]
    body = b''.join(kind + struct.pack('>I', len(data) + 8) + data for kind, data in ((k, resized(picture, s)) for k, s in kinds))
    open(path, 'wb').write(b'icns' + struct.pack('>I', len(body) + 8) + body)


def read_resources(data, base, at=0, depth=0):
    named, plain = struct.unpack('<HH', data[at + 12:at + 16])
    found = {}
    for k in range(named + plain):
        key, to = struct.unpack('<II', data[at + 16 + k * 8:at + 24 + k * 8])
        if key & 0x80000000:
            place = key & 0x7fffffff
            count = struct.unpack('<H', data[place:place + 2])[0]
            key = data[place + 2:place + 2 + count * 2].decode('utf-16-le')
        if to & 0x80000000:
            found[key] = read_resources(data, base, to & 0x7fffffff, depth + 1)
        else:
            address, size = struct.unpack('<II', data[to:to + 8])
            found[key] = data[address - base:address - base + size]
    return found


def write_resources(tree, base):
    tables, leaves, words = [], [], []

    def visit(node):
        place = len(tables)
        tables.append(None)
        rows = []
        for key in sorted(node, key=lambda k: (isinstance(k, int), k)):
            child = node[key]
            if isinstance(child, dict):
                rows.append((key, 'table', visit(child)))
            else:
                leaves.append(child)
                rows.append((key, 'leaf', len(leaves) - 1))
        tables[place] = rows
        return place

    visit(tree)
    starts, at = [], 0
    for rows in tables:
        starts.append(at)
        at += 16 + 8 * len(rows)
    first_leaf = at
    at += 16 * len(leaves)
    names = {}
    for rows in tables:
        for key, _, _ in rows:
            if isinstance(key, str) and key not in names:
                names[key] = at
                words.append(struct.pack('<H', len(key)) + key.encode('utf-16-le'))
                at += len(words[-1])
    at = (at + 7) & ~7
    places = []
    for leaf in leaves:
        places.append(at)
        at = (at + len(leaf) + 7) & ~7
    out = bytearray()
    for rows in tables:
        named = sum(isinstance(key, str) for key, _, _ in rows)
        out += struct.pack('<IIHHHH', 0, 0, 0, 0, named, len(rows) - named)
        for key, kind, to in rows:
            out += struct.pack('<II', names[key] | 0x80000000 if isinstance(key, str) else key, starts[to] | 0x80000000 if kind == 'table' else first_leaf + 16 * to)
    for place, leaf in zip(places, leaves):
        out += struct.pack('<IIII', base + place, len(leaf), 0, 0)
    out += b''.join(words)
    for place, leaf in zip(places, leaves):
        out += b'\0' * (place - len(out)) + leaf
    return bytes(out)


def dress_exe(path, picture):
    data = bytearray(open(path, 'rb').read())
    head = struct.unpack('<I', data[0x3c:0x40])[0]
    if data[head:head + 4] != b'PE\0\0':
        sys.exit(f'{path} is not a Windows program')
    count, optional = struct.unpack('<H', data[head + 6:head + 8])[0], struct.unpack('<H', data[head + 20:head + 22])[0]
    base = head + 24
    section_step, file_step = struct.unpack('<II', data[base + 32:base + 40])
    headers = struct.unpack('<I', data[base + 60:base + 64])[0]
    struct.pack_into('<H', data, base + 68, 2)
    folder = base + 112 + 2 * 8
    sections = base + optional
    rows = [struct.unpack('<8sIIII', data[sections + 40 * k:sections + 40 * k + 24]) for k in range(count)]
    address, size = struct.unpack('<II', data[folder:folder + 8])
    tree = {}
    for _, _, start, length, place in rows:
        if size and start <= address < start + length:
            tree = read_resources(bytes(data[place + address - start:place + length]), address)
    if sections + 40 * (count + 1) > headers:
        sys.exit(f'{path} has no room for one more section')
    images, rows_of_icon = {}, []
    for k, side in enumerate((16, 24, 32, 48, 64, 128, 256), 1):
        images[k] = {1033: resized(picture, side)}
        rows_of_icon.append(struct.pack('<BBBBHHIH', side & 255, side & 255, 0, 0, 1, 32, len(images[k][1033]), k))
    tree[3] = images
    tree[14] = {1: {1033: struct.pack('<HHH', 0, 1, len(rows_of_icon)) + b''.join(rows_of_icon)}}
    start = max((r[2] + max(r[1], r[3]) + section_step - 1) // section_step * section_step for r in rows)
    body = write_resources(tree, start)
    data += b'\0' * (-len(data) % file_step)
    place, length = len(data), len(body) + -len(body) % file_step
    data += body + b'\0' * (length - len(body))
    struct.pack_into('<8sIIIIIIHHI', data, sections + 40 * count, b'.icons', len(body), start, length, place, 0, 0, 0, 0, 0x40000040)
    struct.pack_into('<H', data, head + 6, count + 1)
    struct.pack_into('<II', data, folder, start, len(body))
    struct.pack_into('<I', data, base + 56, (start + len(body) + section_step - 1) // section_step * section_step)
    struct.pack_into('<I', data, base + 64, 0)
    open(path, 'wb').write(data)


def add_files(folder, path):
    with zipfile.ZipFile(path, 'a') as out:
        for place, folders, files in os.walk(folder):
            folders.sort()
            for name in sorted(files):
                full = os.path.join(place, name)
                inside = os.path.relpath(full, folder).replace(os.sep, '/')
                row = zipfile.ZipInfo(inside, (1980, 1, 1, 0, 0, 0))
                row.compress_type = zipfile.ZIP_STORED if inside.endswith('.so') else zipfile.ZIP_DEFLATED
                out.writestr(row, open(full, 'rb').read())


def list_files(folder, path):
    rows, mark = [], 0
    for place, folders, files in os.walk(folder):
        folders.sort()
        for name in sorted(files):
            full = os.path.join(place, name)
            data = open(full, 'rb').read()
            mark = zlib.crc32(data, mark)
            rows.append(os.path.relpath(full, folder).replace(os.sep, '/'))
            mark = zlib.crc32(rows[-1].encode(), mark)
    open(path, 'w', newline='\n').write('\n'.join([str(mark), *rows]) + '\n')


def archive(folder, path, top):
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as out:
        for place, folders, files in os.walk(folder):
            folders.sort()
            links = [f for f in folders if os.path.islink(os.path.join(place, f))]
            for name in sorted(files + links):
                if name == '.shipped':
                    continue
                full = os.path.join(place, name)
                row = zipfile.ZipInfo(os.path.join(top, os.path.relpath(full, folder)).replace(os.sep, '/'), (1980, 1, 1, 0, 0, 0))
                row.create_system = 3
                row.compress_type = zipfile.ZIP_DEFLATED
                if os.path.islink(full):
                    row.external_attr = (stat.S_IFLNK | 0o755) << 16
                    out.writestr(row, os.readlink(full))
                else:
                    ran = os.stat(full).st_mode & 0o111 or name.endswith(('.exe', '.dll'))
                    row.external_attr = (stat.S_IFREG | (0o755 if ran else 0o644)) << 16
                    out.writestr(row, open(full, 'rb').read())


def main():
    what, *rest = sys.argv[1:]
    if what == 'png':
        source, name, size, path = rest
        open(path, 'wb').write(resized(picture_of(source, name), int(size)))
    elif what == 'icns':
        source, name, path = rest
        write_icns(picture_of(source, name), path)
    elif what == 'exe':
        source, name, path = rest
        dress_exe(path, picture_of(source, name))
    elif what == 'zip':
        archive(*rest)
    elif what == 'add':
        path, folder = rest
        add_files(folder, path)
    elif what == 'list':
        list_files(*rest)
    else:
        sys.exit('usage: pack.py png|icns|exe|zip|add|list ...')


main()
