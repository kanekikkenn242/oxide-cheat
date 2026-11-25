#!/usr/bin/env python3
# language: Python 3, file: tools/inject_ipa.py
# injects @executable_path/Frameworks/OxideCheat.dylib into a *decrypted* IPA
# by appending one LC_LOAD_DYLIB inside the existing __TEXT padding.
# signing is not done here -- Sideloadly/ESign/TrollFools re-sign afterwards.
import argparse
import plistlib
import shutil
import struct
import sys
import tempfile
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


def inject(binary: Path, dry_run: bool) -> None:
    data = bytearray(binary.read_bytes())
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic != MH_MAGIC_64:
        raise ValueError(f"{binary.name}: not a 64-bit thin Mach-O (magic {magic:#x})")

    ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
    if already_loaded(data, ncmds, sizeofcmds):
        print(f"[=] {binary.name}: OxideCheat already loaded, skipping")
        return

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
            f"{binary.name}: no room after load commands "
            f"(cmds end {end:#x}, first section {first:#x}, need {len(lc):#x}).\n"
            "    use Sideloadly's tweak-injection box or TrollFools instead of this script."
        )

    if dry_run:
        print(f"[i] {binary.name}: room {first - end} bytes, LC needs {len(lc)} -- OK")
        return

    data[end:end + len(lc)] = lc
    struct.pack_into("<II", data, 16, ncmds + 1, sizeofcmds + len(lc))
    binary.write_bytes(bytes(data))
    print(f"[+] {binary.name}: LC_LOAD_DYLIB added ({len(lc)} bytes at {end:#x})")


def bundle_dylib(app: Path, dylib: Path) -> None:
    fw = app / "Frameworks"
    fw.mkdir(exist_ok=True)
    shutil.copy2(dylib, fw / "OxideCheat.dylib")
    print(f"[+] bundled {fw / 'OxideCheat.dylib'}")


def zip_dir(root: Path, out: Path) -> None:
    if out.exists():
        out.unlink()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for p in root.rglob("*"):
            if p.is_file():
                z.write(p, p.relative_to(root).as_posix())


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

    with tempfile.TemporaryDirectory(prefix="oxide_ipa_") as tmp:
        root = Path(tmp)
        with zipfile.ZipFile(args.ipa) as z:
            z.extractall(root)
            for info in z.infolist():
                if info.is_dir():
                    (root / info.filename).mkdir(parents=True, exist_ok=True)

        payload = root / "Payload"
        apps = [p for p in payload.glob("*.app") if p.is_dir()] if payload.is_dir() else []
        if len(apps) != 1:
            print(f"[!] expected one .app under Payload, found {len(apps)}")
            return 1
        app = apps[0]

        info_plist = app / "Info.plist"
        with open(info_plist, "rb") as f:
            exe_name = plistlib.load(f).get("CFBundleExecutable")
        if not exe_name:
            print("[!] CFBundleExecutable missing from Info.plist")
            return 1

        binary = app / exe_name
        if not binary.is_file():
            print(f"[!] executable {binary} missing")
            return 1

        inject(binary, args.dry_run)
        if args.dry_run:
            print("[i] dry run complete -- nothing written")
            return 0

        bundle_dylib(app, args.dylib)
        zip_dir(root, out)

    print(f"[+] {out}")
    print("    next: sign with Sideloadly (Apple ID) or ESign; TrollFools path skips signing entirely")
    return 0


if __name__ == "__main__":
    sys.exit(main())
