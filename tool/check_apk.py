"""Check the release APK for Android registration needed before opening SQLite."""
import sys
import zipfile

with zipfile.ZipFile(sys.argv[1]) as apk:
    dex = [apk.read(name) for name in apk.namelist() if name.endswith('.dex')]
    for symbol in (b'Lio/flutter/plugins/GeneratedPluginRegistrant;', b'getApplicationSupportPath'):
        if not any(symbol in data for data in dex):
            sys.exit(f'Missing startup dependency {symbol!r}')
    apk.getinfo('lib/arm64-v8a/libsqlite3.so')
    apk.getinfo('assets/flutter_assets/assets/drills.json')
print('Startup dependencies present')
