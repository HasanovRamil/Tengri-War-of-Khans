#!/usr/bin/env python3
"""
Does the Play build (.aab) really carry the notification library? python3 scripts/ci/check-aab-push.py build/godot/tengri.aab
Looks for the class and methods scripts/push.gd calls by name (R8 must not rename them), the service in the
manifest, the "no automatic start" switch and the Firebase identifiers. Fails when one is missing.
"""
import sys
import zipfile

z = zipfile.ZipFile(sys.argv[1])
names = z.namelist()
dex = b''.join(z.read(n) for n in names if n.endswith('.dex'))
manifest = z.read('base/manifest/AndroidManifest.xml')
res = z.read('base/resources.pb')
wanted = {
    'the FirebaseMessaging class': b'Lcom/google/firebase/messaging/FirebaseMessaging;' in dex,
    'its getToken method': b'getToken' in dex,
    'the messaging service in the manifest': b'com.google.firebase.messaging.FirebaseMessagingService' in manifest,
    'automatic start switched off': b'firebase_messaging_auto_init_enabled' in manifest,
    'the notification icon': b'default_notification_icon' in manifest and any('ic_default_notification' in n for n in names),
    'the Firebase app id': b'1:435994960178:android:' in res,
}
for what, ok in wanted.items():
    print(('✓ ' if ok else '✗ missing: ') + what)
sys.exit(0 if all(wanted.values()) else 1)
