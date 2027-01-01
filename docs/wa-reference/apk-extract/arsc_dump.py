#!/usr/bin/env python3
"""قارئ resources.arsc مستقل — بيطلّع ألوان واتساب ومقاساته من الـAPK.

ليه سكربت خاص ومش مكتبة جاهزة؟
1. androguard (4.1.4) بيفشل في حل موارد واتساب: بيرجّع قيمة غلط للـresId.
2. واتساب بيشيل أسماء الموارد، فأغلب المفاتيح اسمها "(name removed)".
   فالمخرج هنا مفهرس بالـ(resId) + الـconfig، والاسم لو موجود.

الاستخدام:
    python3 arsc_dump.py WhatsApp.apk colors   > colors.json
    python3 arsc_dump.py WhatsApp.apk dimens   > dimens.json
    python3 arsc_dump.py WhatsApp.apk strings  > strings.json

الـconfig: 'default' = الوضع الفاتح، 'night' = الدارك، 'v34' = أندرويد 14، إلخ.
الوحدة في المقاسات: unit 1 = dp، unit 2 = sp (الـ4 بت الأخيرة من القيمة).
"""
import json
import struct
import sys
import zipfile

# أنواع قيم Res_value
TYPE_REFERENCE = 0x01
TYPE_ATTRIBUTE = 0x02
TYPE_STRING = 0x03
TYPE_FLOAT = 0x04
TYPE_DIMENSION = 0x05
TYPE_FRACTION = 0x06
TYPE_INT_DEC = 0x10
TYPE_INT_HEX = 0x11
TYPE_INT_COLOR_ARGB8 = 0x1C
TYPE_INT_COLOR_RGB8 = 0x1D
TYPE_INT_COLOR_ARGB4 = 0x1E
TYPE_INT_COLOR_RGB4 = 0x1F

DIM_UNIT = {0: 'px', 1: 'dp', 2: 'sp', 3: 'pt', 4: 'in', 5: 'mm'}


def u16(b, o):
    return struct.unpack_from('<H', b, o)[0]


def u32(b, o):
    return struct.unpack_from('<I', b, o)[0]


def u8(b, o):
    return b[o]


class StringPool:
    def __init__(self, buf, off):
        self.buf = buf
        self.count = u32(buf, off + 8)
        self.flags = u32(buf, off + 16)
        self.strings_start = off + u32(buf, off + 20)
        self.utf8 = bool(self.flags & 0x100)
        hs = u16(buf, off + 2)
        self.offsets = [u32(buf, off + hs + 4 * i) for i in range(self.count)]

    def get(self, i):
        if i is None or i < 0 or i >= self.count:
            return None
        b = self.buf
        p = self.strings_start + self.offsets[i]
        if self.utf8:
            # طول UTF-16 بعدين طول UTF-8، كل واحد متغير الطول
            p += 2 if b[p] & 0x80 else 1
            n = b[p]
            if n & 0x80:
                n = ((n & 0x7F) << 8) | b[p + 1]
                p += 2
            else:
                p += 1
            return b[p:p + n].decode('utf-8', 'replace')
        n = u16(b, p)
        p += 2
        if n & 0x8000:
            n = ((n & 0x7FFF) << 16) | u16(b, p)
            p += 2
        return b[p:p + n * 2].decode('utf-16-le', 'replace')


def parse_config(buf, off):
    """وصف مختصر للـconfig: لغة/دارك/كثافة/حجم شاشة."""
    size = u32(buf, off)
    d = buf[off:off + size]

    def h(o):
        return struct.unpack_from('<H', d, o)[0] if o + 2 <= len(d) else 0

    parts = []
    lang, country = d[8:10], d[10:12]
    if lang and lang != b'\x00\x00':
        parts.append(lang.decode('ascii', 'replace'))
    if country and country != b'\x00\x00':
        parts.append(country.decode('ascii', 'replace'))
    ui_mode = h(29) if len(d) > 29 else 0
    night = (ui_mode >> 4) & 3
    if night == 2:
        parts.append('night')
    elif night == 1:
        parts.append('notnight')
    density = h(14)
    if density:
        parts.append('dpi%d' % density)
    sdk = h(24)
    if sdk:
        parts.append('v%d' % sdk)
    if len(d) > 32:
        sw = h(32)
        if sw:
            parts.append('sw%ddp' % sw)
    return ','.join(parts) if parts else 'default'


def dim_value(raw):
    """قيمة dp/sp من الـcomplex: mantissa في 8.8 fixed point + الوحدة في آخر 4 بت."""
    m = raw & 0xFFFFFF00
    if m & 0x80000000:
        m -= 0x100000000
    return round(m / 256.0, 2), DIM_UNIT.get(raw & 0xF, 'u%d' % (raw & 0xF))


def parse_arsc(data):
    assert u16(data, 0) == 0x0002, 'not a ResTable'
    out = {}
    off = u16(data, 2)  # header size
    packages = []
    while off < len(data):
        ctype, chs, csize = u16(data, off), u16(data, off + 2), u32(data, off + 4)
        if ctype == 0x0200:
            packages.append(off)
        off += csize

    for po in packages:
        pkg_name = data[po + 12:po + 12 + 256].decode('utf-16-le', 'replace').split('\x00')[0]
        pkg_hs = u16(data, po + 2)
        pkg_size = u32(data, po + 4)
        tpool = StringPool(data, po + u32(data, po + 268))
        kpool = StringPool(data, po + u32(data, po + 276))
        # بعض الـAPKs (منها واتساب) بتحط إزاحة لأنواع فوق 0x7f
        type_id_offset = u32(data, po + 284) if pkg_hs >= 288 else 0

        res = {}
        o = po + pkg_hs
        end = po + pkg_size
        while o < end:
            ctype, chs, csize = u16(data, o), u16(data, o + 2), u32(data, o + 4)
            if csize == 0:
                break
            if ctype == 0x0201:  # ResTable_type
                type_id = u8(data, o + 8)
                entry_count = u32(data, o + 12)
                entries_start = u32(data, o + 16)
                cfg = parse_config(data, o + 20)
                type_name = tpool.get(type_id - 1 - type_id_offset)
                offsets = [u32(data, o + chs + 4 * i) for i in range(entry_count)]
                for idx, eo in enumerate(offsets):
                    if eo == 0xFFFFFFFF:
                        continue
                    ep = o + entries_start + eo
                    esize = u16(data, ep)
                    eflags = u16(data, ep + 2)
                    key_index = u32(data, ep + 4)
                    name = kpool.get(key_index)
                    if eflags & 0x0001:  # خريطة (bag) مش قيمة
                        continue
                    dtype = u8(data, ep + esize + 3)
                    raw = u32(data, ep + esize + 4)
                    rid = (0x7F << 24) | (type_id << 16) | idx
                    res.setdefault(rid, {'type': type_name, 'name': name, 'configs': {}})
                    res[rid]['configs'][cfg] = (dtype, raw)
            o += csize
        out[pkg_name] = res
    return out


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    apk_path, what = sys.argv[1], sys.argv[2]
    with zipfile.ZipFile(apk_path) as z:
        data = z.read('resources.arsc')
    packages = parse_arsc(data)
    result = {}
    for pkg, res in packages.items():
        for rid, item in res.items():
            tname = item['type']
            if what == 'colors' and tname != 'color':
                continue
            if what == 'dimens' and tname != 'dimen':
                continue
            if what == 'strings' and tname != 'string':
                continue
            entry = {'name': item['name'], 'type': tname}
            for cfg, (dtype, raw) in item['configs'].items():
                if what == 'colors':
                    if dtype in (TYPE_INT_COLOR_ARGB8, TYPE_INT_COLOR_RGB8):
                        entry.setdefault('values', {})[cfg] = '#%08x' % raw
                    elif dtype == TYPE_REFERENCE:
                        entry.setdefault('values', {})[cfg] = 'ref:0x%08x' % raw
                elif what == 'dimens':
                    if dtype == TYPE_DIMENSION:
                        v, unit = dim_value(raw)
                        entry.setdefault('values', {})[cfg] = '%s%s' % (v, unit)
                else:
                    if dtype == TYPE_STRING:
                        entry.setdefault('values', {})[cfg] = 'str:%d' % raw
            if entry.get('values'):
                result['0x%08x' % rid] = entry
    json.dump(result, sys.stdout, ensure_ascii=False, indent=1)
    return 0


if __name__ == '__main__':
    sys.exit(main())
