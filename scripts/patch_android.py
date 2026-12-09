#!/usr/bin/env python3
"""Patch the generated Flutter Android project and record_android Gradle file."""
import re
import sys
from pathlib import Path

AGP_VERSION = "8.3.0"
KOTLIN_VERSION = "1.9.24"
GRADLE_VERSION = "8.4"
COMPILE_SDK_VERSION = 35
MIN_SDK_VERSION = 21
NDK_VERSION = "25.1.8937393"


def die(message):
    sys.exit("ERROR: " + message)


def read(path):
    if not path.exists():
        die(f"{path} not found — run flutter create first")
    return path.read_text(encoding="utf-8")


settings = Path("android/settings.gradle")
s = read(settings)
s2, n1 = re.subn(
    r'(id\s+"com\.android\.application"\s+version\s+")[^"]+(";?)',
    rf"\g<1>{AGP_VERSION}\2", s)
s2, n2 = re.subn(
    r'(id\s+"org\.jetbrains\.kotlin\.android"\s+version\s+")[^"]+(";?)',
    rf"\g<1>{KOTLIN_VERSION}\2", s2)
if n1 != 1 or n2 != 1:
    die("Could not find AGP/Kotlin plugin versions in android/settings.gradle")
if s2 != s:
    settings.write_text(s2, encoding="utf-8")

wrapper = Path("android/gradle/wrapper/gradle-wrapper.properties")
w = read(wrapper)
w2, n = re.subn(r"gradle-[0-9.]+-(all|bin)\.zip", rf"gradle-{GRADLE_VERSION}-\1.zip", w)
if n != 1:
    die("Could not find distributionUrl in gradle-wrapper.properties")
if w2 != w:
    wrapper.write_text(w2, encoding="utf-8")

app_gradle = Path("android/app/build.gradle")
app_src = read(app_gradle)
app_out, count = re.subn(
    r"(compileSdkVersion\s+|compileSdk\s*=\s*)flutter\.compileSdkVersion",
    rf"\g<1>{COMPILE_SDK_VERSION}", app_src)
if count != 1:
    die("Could not find the Flutter compileSdk setting in android/app/build.gradle")
app_src = app_out
app_out, count = re.subn(
    r"(ndkVersion\s*(?:=\s*)?)flutter\.ndkVersion",
    rf'\g<1>"{NDK_VERSION}"', app_src)
if count != 1:
    die("Could not find the Flutter ndkVersion setting in android/app/build.gradle")
app_src = app_out

# record_android is an Android library, so the app's Flutter Gradle extension is
# not available in its Android DSL. Patch those values after pub get downloads it.
record_gradles = list(Path.home().glob(
    ".pub-cache/hosted/pub.dev/record_android-*/android/build.gradle"))
for path in record_gradles:
    source = path.read_text(encoding="utf-8")
    patched = re.sub(r"flutter\.compileSdkVersion", str(COMPILE_SDK_VERSION), source)
    patched = re.sub(r"flutter\.minSdkVersion", str(MIN_SDK_VERSION), patched)
    if patched != source:
        path.write_text(patched, encoding="utf-8")
        print(f"Patched {path}")
if "--require-record" in sys.argv and not record_gradles:
    die("record_android Gradle file not found; run flutter pub get first")

# Keep the library SDK fallback for plugins that omit compileSdk entirely.
root_build = Path("android/build.gradle")
root_src = read(root_build)
marker = "// Set a fallback compile SDK for Android library plugins."
if marker not in root_src:
    root_src = root_src.rstrip() + f'''\n\n{marker}
subprojects {{ subproject ->
    subproject.plugins.withId("com.android.library") {{
        subproject.android {{ compileSdkVersion {COMPILE_SDK_VERSION} }}
    }}
}}
'''
    root_build.write_text(root_src, encoding="utf-8")

out = app_src
if "coreLibraryDesugaringEnabled" not in out:
    out, count = re.subn(r"(compileOptions\s*\{)", r"\1\n        coreLibraryDesugaringEnabled = true", out, count=1)
    if count != 1:
        die("Could not find compileOptions block in android/app/build.gradle")
if "multiDexEnabled" not in out:
    out, count = re.subn(r"(defaultConfig\s*\{)", r"\1\n        multiDexEnabled = true", out, count=1)
    if count != 1:
        die("Could not find defaultConfig block in android/app/build.gradle")
if "desugar_jdk_libs" not in out:
    out = out.rstrip() + '\n\ndependencies {\n    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.0.4"\n}\n'
app_gradle.write_text(out, encoding="utf-8")
print("Android patch OK")
