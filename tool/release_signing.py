#!/usr/bin/env python3
"""Makes the release build sign with the Play Store upload key.

`flutter create` writes android/app/build.gradle.kts with the release build
signed by the debug key. This adds a "release" signing config that reads the
key from environment variables and uses it for the release build. Run after
`flutter create`, before `flutter build appbundle`.

Environment:
  UPLOAD_KEYSTORE_FILE      path of the .jks file
  UPLOAD_KEYSTORE_PASSWORD  its password
  UPLOAD_KEY_ALIAS          the key's alias (usually "upload")
  UPLOAD_KEY_PASSWORD       the key's password (often the same)

The values are read by Gradle at build time; none is written into a file.
"""
import pathlib
import sys

GRADLE = pathlib.Path("android/app/build.gradle.kts")

SIGNING = '''    signingConfigs {
        create("release") {
            storeFile = file(System.getenv("UPLOAD_KEYSTORE_FILE"))
            storePassword = System.getenv("UPLOAD_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("UPLOAD_KEY_ALIAS")
            keyPassword = System.getenv("UPLOAD_KEY_PASSWORD")
        }
    }

    buildTypes {'''


def main() -> int:
    text = GRADLE.read_text()
    if 'create("release")' in text:
        print("already patched")
        return 0
    debug_line = 'signingConfig = signingConfigs.getByName("debug")'
    if text.count("    buildTypes {") != 1 or text.count(debug_line) != 1:
        print(f"{GRADLE} does not look like the Flutter template; not changed", file=sys.stderr)
        return 1
    text = text.replace("    buildTypes {", SIGNING, 1)
    text = text.replace(debug_line, 'signingConfig = signingConfigs.getByName("release")', 1)
    GRADLE.write_text(text)
    print(f"{GRADLE}: release build signs with the upload key")
    return 0


if __name__ == "__main__":
    sys.exit(main())
