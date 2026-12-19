"""FlynnTools' stand-in for symbolicator-server, which is published without a licence and so cannot be bundled.

pymobiledevice3 imports it, through pycrashreport and apple-symbols, only to look crash symbols up on a remote
server. FlynnTools never does that: it reads reports on the Mac. These names exist so the imports succeed;
using them raises an error that says why. Part of FlynnTools, GPL-3.0-or-later.
"""
