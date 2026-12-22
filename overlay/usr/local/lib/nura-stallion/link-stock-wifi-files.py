#!/usr/bin/env python3
import os, pathlib as P, stat, sys
v, dst = map(P.Path, sys.argv[1:])
source = {
    'bin': 'fw_bcmdhd.bin',
    'txt': 'bcmdhd.cal_4383_a3',
    'clm_blob': 'bcmdhd_clm.blob_4383_a3',
    'txcap_blob': 'bcmdhd_txcap.blob_4383_a3',
}


def in_vendor(relpath):
    todo=list(relpath.parts)
    seen=[]
    hops=0
    while todo:
        p=todo.pop(0)
        if p in ('', '.'):
            continue
        if p=='..':
            if not seen:
                raise ValueError('path leaves stock vendor')
            seen.pop()
            continue
        here=v.joinpath(*seen,p)
        if here.is_symlink():
            hops+=1
            if hops>16:
                raise ValueError('too many links')
            target=P.PurePosixPath(os.readlink(here))
            if target.is_absolute():
                if target.parts[:2]!=('/', 'vendor'):
                    raise ValueError('absolute link outside /vendor')
                seen=[]
                todo=list(target.parts[2:])+todo
            else:
                todo=list(target.parts)+todo
        else:
            seen.append(p)
    return v.joinpath(*seen)


def main():
    build=in_vendor(P.PurePosixPath('build.prop'))
    if not any(line.startswith(('ro.vendor.build.fingerprint=google/stallion/stallion:',
                                'ro.vendor.build.fingerprint=google/stallion_beta/stallion:'))
               for line in build.read_text().splitlines()):
        raise ValueError('stock vendor fingerprint does not match Pixel 10a')
    paths={}
    for suffix, filename in source.items():
        rel=P.PurePosixPath('firmware')/filename
        try:
            src=in_vendor(rel)
            st=src.stat()
            if not stat.S_ISREG(st.st_mode) or not 0<st.st_size<=12*1024*1024:
                raise ValueError('not a bounded nonempty regular file')
        except (OSError, ValueError) as e:
            raise ValueError(f'missing or unsafe /vendor/{rel}: {e.__class__.__name__}') from e
        paths[suffix]=src
    dst.mkdir(mode=0o700)
    for suffix, src in paths.items():
        (dst/f'brcmfmac4383-pcie.google,zumapro-stallion.{suffix}').symlink_to(src)


try:
    main()
except (OSError, ValueError) as e:
    print(f'Wi-Fi unavailable: {e}', file=sys.stderr)
    sys.exit(1)
