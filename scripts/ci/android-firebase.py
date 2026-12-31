#!/usr/bin/env python3
"""
Write the Firebase identifiers of the game (project "tengri-war-of-khans", app net.ocaq.tengri) into the Godot
Android build template as string resources: what Google's Gradle plugin makes out of google-services.json.
The Firebase library reads them by these names when the app starts (godot/addons/tengri_push, godot/scripts/push.gd).

    python3 scripts/ci/android-firebase.py godot/android/build

They are identifiers, not secrets: every installed copy of the game carries them, and Firebase's documentation says
they may be public. They let nobody send a notification; that needs the server's Google service account.
"""
import os
import sys

VALUES = {
    'google_app_id': '1:435994960178:android:c2222a4a05c4964e07772b',
    'gcm_defaultSenderId': '435994960178',
    'project_id': 'tengri-war-of-khans',
    'google_api_key': 'AIzaSyBAYlp1xiIgqCwNMbTO03SIqPBexf-iP1g',
}


def main() -> int:
    build = sys.argv[1] if len(sys.argv) > 1 else 'godot/android/build'
    out = os.path.join(build, 'res', 'values')
    os.makedirs(out, exist_ok=True)
    lines = [f'    <string name="{k}" translatable="false">{v}</string>' for k, v in VALUES.items()]
    path = os.path.join(out, 'tengri_firebase.xml')
    with open(path, 'w', encoding='utf-8') as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n' + '\n'.join(lines) + '\n</resources>\n')
    print(f'Firebase identifiers written to {path}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
