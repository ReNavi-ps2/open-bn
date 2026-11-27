#!/bin/sh
# Downloads the proprietary PSBBN libraries (Sony/PSBBN Definitive Patch) into docker/proprietary/dp41/.
# They are third-party binaries: never push them to Docker Hub or git.
# Extraction is done in python: bsdtar (macOS) has no --transform.
set -e
cd "$(dirname "$0")"
mkdir -p dp41
[ -f dp.tar.gz ] || curl -fL https://archive.org/download/psbbn-definitive-patch-v4.1/psbbn-definitive-patch-v4.1.0.tar.gz -o dp.tar.gz
python3 - <<'PY'
import tarfile, os
want = {'./__linux.1/lib/libc-2.2.2.so', './__linux.1/lib/ld-2.2.2.so',
        './__linux.1/usr/lib/libstdc++-3-libc6.2-2-2.10.0.so',
        './__linux.4/bn/openmg/libocm.so.1.3', './__linux.4/bn/usr/lib/libfreetype.so.6.1.0'}
with tarfile.open('dp.tar.gz') as t:
    for m in t:
        if m.name in want:
            open('dp41/' + os.path.basename(m.name), 'wb').write(t.extractfile(m).read())
PY
rm dp.tar.gz; ls -l dp41
