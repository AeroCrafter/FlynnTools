# Other people's work

FlynnTools is GPL 3.0. Everything below is used under its own licence, all of which allow this.

## Data

`Mac/Core/JailbreakData.swift` and `Mac/Resources/Data/appledb-iphone.json` are made from [AppleDB](https://appledb.dev) by `Tools/appledb.py`. AppleDB is community-maintained: FlynnTools labels its figures as AppleDB's, not Apple's. Its licence:

```
MIT License

Copyright (c) 2022 emiyl

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

iOS signing status is fetched on request from [ipsw.me](https://ipsw.me). Firmware downloads come directly from Apple's servers. FlynnTools does not host or redistribute firmware.

Model specifications (sizes, screens, cameras, colours, storage, battery ratings) are facts taken from Apple's published technical specification pages, linked from each model's page in the app. No Apple text, images or artwork are copied.

## The built-in device helper

The Mac app ships a private copy of Python so it works without installing anything. It is built by `Tools/python.sh`:

- **Python 3.13** from [python-build-standalone](https://github.com/astral-sh/python-build-standalone) (Astral, MIT and the PSF licence). Python itself is under the PSF licence. The libraries built into it (OpenSSL, SQLite, libffi, zlib, bzip2, xz, mpdecimal, libedit, ncurses, expat, zstd and others) each keep their licence. Their texts are in the app at `Contents/Resources/python-licenses`.
- **[pymobiledevice3](https://github.com/doronz88/pymobiledevice3)** (GPL 3.0) and the packages it needs. Each is unchanged and its source is included in the app under `Contents/Resources/python`. Every package's name, version, licence and licence text is listed in `Contents/Resources/BUNDLED-LICENSES.md`.
- **symbolicator-server** is replaced. That package carries no licence, so it cannot be passed on. FlynnTools ships its own small stand-in (`Tools/stubs/symbolicator_server`, GPL 3.0) that provides the same names and refuses to run. FlynnTools never uses it.

## Trademarks

FlynnTools is independent. It is not made, sponsored or endorsed by Apple Inc. iPhone, iOS, Mac, macOS, Finder, Face ID, Touch ID, MagSafe and Lightning are trademarks of Apple Inc., used here only to say which products FlynnTools works with. The phone pictures in FlynnTools are drawn from its own 3D models. They are illustrations, not Apple's designs or photographs.
