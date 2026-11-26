#!/usr/bin/env python3
# language: Python 3, file: tools/inject_ipa.py
# injects @executable_path/Frameworks/OxideCheat.dylib into a *decrypted* IPA
# by appending one LC_LOAD_DYLIB inside the existing __TEXT padding.
# The archive is copied entry-by-entry, so Windows MAX_PATH limits and huge
# payloads (hundreds of MB) are handled without extracting to disk.
import argparse
import plistlib
import shutil
import struct
import sys
import zipfile
from pathlib import Path

MH_MAGIC_64 = 0xFEEDFACF
LC_SEGMENT_64 = 0x19
LC_LOAD_DYLIB = 0xC
DYLIB_NAME = "@executable_path/Frameworks/OxideCheat.dylib"


def align8(n: int) -> int:
    return (n + 7) & ~7


def walk_load_commands(data: bytes, ncmds: int, sizeofcmds: int):
    off = 32
    end = 32 + sizeofcmds
    if end > len(data):
        raise ValueError("load commands run past EOF -- not a clean Mach-O")
    for _ in range(ncmds):
        if off + 8 > end:
            raise ValueError("truncated load command")
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmdsize < 8 or off + cmdsize > end:
            raise ValueError("bad cmdsize")
        yield off, cmd, cmdsize
        off += cmdsize


def first_section_offset(data: bytes, ncmds: int, sizeofcmds: int) -> int:
    first = None
    for off, cmd, cmdsize in walk_load_commands(data, ncmds, sizeofcmds):
        if cmd != LC_SEGMENT_64:
            continue
        nsects = struct.unpack_from("<I", data, off + 64)[0]
        sect = off + 72
        for _ in range(nsects):
            if sect + 80 > off + cmdsize:
                break
            file_off = struct.unpack_from("<I", data, sect + 48)[0]
            if file_off > 0 and (first is None or file_off < first):
                first = file_off
            sect += 80
    return first if first is not None else 0


def already_loaded(data: bytes, ncmds: int, sizeofcmds: int) -> bool:
    for off, cmd, cmdsize in walk_load_commands(data, ncmds, sizeofcmds):
        if cmd not in (LC_LOAD_DYLIB, 0x8000001C):  # dylib + weak dylib
            continue
        name_off = struct.unpack_from("<I", data, off + 8)[0]
        raw = data[off + name_off: off + cmdsize].split(b"\0", 1)[0]
        if raw.decode("utf-8", "ignore").endswith("OxideCheat.dylib"):
            return True
    return False


def inject(data: bytes, label: str, dry_run: bool):
    data = bytearray(data)
    if len(data) < 32:
        raise ValueError(f"{label}: too small to be a Mach-O")
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic != MH_MAGIC_64:
        raise ValueError(f"{label}: not a 64-bit thin Mach-O (magic {magic:#x})")

    ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
    if already_loaded(data, ncmds, sizeofcmds):
        print(f"[=] {label}: OxideCheat already loaded, skipping")
        return None

    name = DYLIB_NAME.encode() + b"\0"
    lc = bytearray(24 + len(name))
    cmdsize = align8(len(lc))
    lc.extend(b"\0" * (cmdsize - len(lc)))
    struct.pack_into("<IIIIII", lc, 0, LC_LOAD_DYLIB, cmdsize,
                     24,      # name offset
                     2,       # timestamp
                     0x10000, # current version 1.0.0
                     0x10000) # compat version 1.0.0
    lc[24:24 + len(name)] = name

    end = 32 + sizeofcmds
    first = first_section_offset(data, ncmds, sizeofcmds)
    if first <= 0 or end + len(lc) > first:
        raise ValueError(
            f"{label}: no room after load commands "
            f"(cmds end {end:#x}, first section {first:#x}, need {len(lc):#x}).\n"
            "    use Sideloadly's tweak-injection box instead of this script."
        )

    if dry_run:
        print(f"[i] {label}: room {first - end} bytes, LC needs {len(lc)} -- OK")
        return None

    data[end:end + len(lc)] = lc
    struct.pack_into("<II", data, 16, ncmds + 1, sizeofcmds + len(lc))
    print(f"[+] {label}: LC_LOAD_DYLIB added ({len(lc)} bytes at {end:#x})")

    # Drop the old FairPlay/code signature: our load command changed the binary,
    # so AltSign/ldid must build a fresh signature. A stale blob makes ldid
    # assert "end >= size - 0x10" while re-signing on device.
    for off, cmd, cmdsize in walk_load_commands(data, ncmds + 1, sizeofcmds + len(lc)):
        if cmd == 0x1D:  # LC_CODE_SIGNATURE
            sig_off, sig_size = struct.unpack_from("<II", data, off + 8)
            if 0 < sig_off <= len(data):
                if sig_off + sig_size == len(data):
                    del data[sig_off:]
                struct.pack_into("<II", data, off + 8, sig_off, 0)
                print(f"[+] {label}: old code signature removed")
            break
    return bytes(data)


def main() -> int:
    ap = argparse.ArgumentParser(description="Inject OxideCheat.dylib into a decrypted IPA")
    ap.add_argument("ipa", type=Path, help="input decrypted IPA")
    ap.add_argument("dylib", type=Path, help="path to OxideCheat.dylib")
    ap.add_argument("-o", "--out", type=Path, help="output IPA (default: <name>-oxide.ipa)")
    ap.add_argument("--dry-run", action="store_true", help="check padding only")
    args = ap.parse_args()

    if not args.ipa.is_file() or not args.dylib.is_file():
        print("[!] input ipa or dylib missing")
        return 1

    out = args.out or args.ipa.with_name(args.ipa.stem + "-oxide.ipa")

    with zipfile.ZipFile(args.ipa) as zin:
        infos = zin.infolist()
        plist = [i for i in infos if i.filename.startswith("Payload/")
                 and i.filename.count("/") == 2
                 and i.filename.endswith(".app/Info.plist")]
        if len(plist) != 1:
            print(f"[!] expected one .app under Payload, found {len(plist)}")
            return 1
        exe_name = plistlib.loads(zin.read(plist[0])).get("CFBundleExecutable")
        if not exe_name:
            print("[!] CFBundleExecutable missing from Info.plist")
            return 1
        binary_path = plist[0].filename.rsplit("/", 1)[0] + "/" + exe_name
        if binary_path not in zin.namelist():
            print(f"[!] executable {binary_path} missing")
            return 1

        binary = zin.read(binary_path)
        patched = inject(binary, binary_path, args.dry_run)
        if args.dry_run:
            print("[i] dry run complete -- nothing written")
            return 0

        if out.exists():
            out.unlink()
        with zipfile.ZipFile(out, "w") as zout:
            for info in infos:
                data = zin.read(info.filename)
                if info.filename == binary_path:
                    data = patched
                zi = zipfile.ZipInfo(info.filename, date_time=info.date_time)
                zi.compress_type = info.compress_type
                zi.external_attr = info.external_attr
                zi.internal_attr = info.internal_attr
                zi.create_system = info.create_system
                zout.writestr(zi, data)
            fw = binary_path.rsplit("/", 1)[0] + "/Frameworks/OxideCheat.dylib"
            zout.writestr(fw, args.dylib.read_bytes())

    print(f"[+] {out}")
    print("    next: sign with SideStore/AltStore on device")
    return 0


if __name__ == "__main__":
    sys.exit(main())
