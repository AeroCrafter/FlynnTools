#!/bin/zsh
# Builds the device helper that ships inside FlynnTools: a self-contained Python for each processor type,
# with the tested pymobiledevice3 installed into it. Result: build/python/{arm64,x86_64} and build/python/LICENSES.md.
# Downloads are checked against the published SHA-256 sums and kept in build/downloads, so a rebuild is offline.
set -e
cd "${0:a:h}/.."
PBS=20261215                       # python-build-standalone release (Astral, MIT and PSF licences)
PY=3.13.18
PMD=$(grep -o 'version = "[0-9.]*"' Mac/Core/DeviceBridge.swift | head -1 | cut -d'"' -f2)
[ -n "$PMD" ] || { echo "Could not read the pymobiledevice3 version"; exit 1; }
D=build/downloads; O=build/python; mkdir -p $D
base=https://github.com/astral-sh/python-build-standalone/releases/download/$PBS
[ -f $D/SHA256SUMS-$PBS ] || curl -fsSL $base/SHA256SUMS -o $D/SHA256SUMS-$PBS
rm -rf $O; mkdir -p $O
for arch in arm64 x86_64; do
  triple=$([ $arch = arm64 ] && echo aarch64 || echo x86_64)
  f=cpython-$PY+$PBS-$triple-apple-darwin-install_only.tar.gz
  [ -f $D/$f ] || curl -fsSL "$base/${f//+/%2B}" -o $D/$f
  want=$(grep " $f\$" $D/SHA256SUMS-$PBS | cut -d' ' -f1)
  got=$(shasum -a 256 $D/$f | cut -d' ' -f1)
  [ -n "$want" ] && [ "$want" = "$got" ] || { echo "Checksum mismatch for $f"; exit 1; }
  mkdir -p $O/$arch && tar -xzf $D/$f -C $O/$arch --strip-components 1
  run=(); [ $arch = x86_64 ] && [ $(uname -m) = arm64 ] && run=(arch -x86_64)
  $run $O/$arch/bin/python3 -I -m pip install --quiet --disable-pip-version-check --no-input --no-warn-script-location \
      --only-binary :all: --cache-dir $D/pip-$arch "pymobiledevice3==$PMD"
  # Packages with no licence cannot be passed on. None of them is used by FlynnTools' helper.
  # symbolicator-server has no licence, so FlynnTools' own stand-in (Tools/stubs) takes its place.
  for unlicensed in symbolicator-server; do $run $O/$arch/bin/python3 -I -m pip uninstall --quiet --yes $unlicensed 2>/dev/null || true; done
  cp -R Tools/stubs/symbolicator_server $O/$arch/lib/python3.13/site-packages/
  $run $O/$arch/bin/python3 -I -c "import pymobiledevice3.lockdown, pymobiledevice3.restore.recovery, ipsw_parser" || { echo "$arch helper does not start"; exit 1; }
  # The real helper must answer a request, not just import.
  reply=$(printf '{"id":1,"cmd":"list"}\n' | $run $O/$arch/bin/python3 -I -u -B Mac/Resources/ft_device.py 2>/dev/null | head -1)
  [[ $reply == *'"ok": true'* ]] || { echo "$arch helper did not answer: $reply"; exit 1; }
  # Tests, headers and the bytecode cache are not needed to run, and the cache would differ between machines.
  rm -rf $O/$arch/include $O/$arch/share $O/$arch/lib/pkgconfig
  find $O/$arch -name __pycache__ -type d -prune -exec rm -rf {} +
  find $O/$arch/lib/python3.13 -maxdepth 1 -type d \( -name test -o -name idlelib -o -name tkinter -o -name turtledemo -o -name ensurepip \) -exec rm -rf {} +
  # Tcl/Tk is only for windowed Python programs. The helper has no window.
  rm -rf "${O:?}/${arch:?}"/lib/tcl9* "${O:?}/${arch:?}"/lib/tk9* "${O:?}/${arch:?}"/lib/itcl* "${O:?}/${arch:?}"/lib/thread3* "${O:?}/${arch:?}"/lib/libtcl9*.dylib "${O:?}/${arch:?}"/lib/python3.13/lib-dynload/_tkinter*.so
  # pip's launcher scripts and Python's cache files record the folder they were built in, which can name the person who built it.
  # The helper is started with python3 itself, so the launchers go. The cache is made again with paths that start inside the app.
  find "${O:?}/${arch:?}/bin" -type f ! -name 'python3.13' -delete
  # Links to those launchers now lead nowhere, and a strict signature check refuses an app that holds one.
  find "${O:?}/${arch:?}/bin" -type l ! -exec test -e {} \; -delete
  $run $O/$arch/bin/python3 -I -B -m compileall -f -q --invalidation-mode unchecked-hash -s "$O/$arch" $O/$arch/lib/python3.13 >/dev/null || true
  echo "$arch: $(du -sh $O/$arch | cut -f1)"
done
# Every licence that comes with what is bundled, so the download meets each one's terms.
python3 Tools/licences.py $O/arm64 > $O/LICENSES.md
# The libraries built into Python itself (OpenSSL, SQLite, libffi and others). Their licences ship only in the full archive.
full=cpython-$PY+$PBS-aarch64-apple-darwin-pgo+lto-full.tar.zst
[ -f $D/$full ] || curl -fsSL "$base/${full//+/%2B}" -o $D/$full
[ "$(grep " $full\$" $D/SHA256SUMS-$PBS | cut -d' ' -f1)" = "$(shasum -a 256 $D/$full | cut -d' ' -f1)" ] || { echo "Checksum mismatch for $full"; exit 1; }
mkdir -p $D/pbs-licences $O/licenses; tar -xf $D/$full -C $D/pbs-licences python/licenses
cp $D/pbs-licences/python/licenses/* $O/licenses/
echo "Built $O ($(du -sh $O | cut -f1)), pymobiledevice3 $PMD on Python $PY"
