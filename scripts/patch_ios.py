#!/usr/bin/env python3
"""
Fixes the generated iOS scaffold: permissions, deployment target and disabled
code signing for CI builds that package an unsigned IPA.
"""
import re
import sys
from pathlib import Path


def die(message):
    sys.exit("ERROR: " + message)


plist = Path("ios/Runner/Info.plist")
if not plist.exists():
    die("ios/Runner/Info.plist not found — run flutter create first")
content = plist.read_text(encoding="utf-8")
perms = """
\t<key>NSCameraUsageDescription</key>
\t<string>نحتاج الكاميرا لإرفاق الصور والفيديو في مواعيدك</string>
\t<key>NSMicrophoneUsageDescription</key>
\t<string>نحتاج الميكروفون لتسجيل الملاحظات الصوتية</string>
\t<key>NSPhotoLibraryUsageDescription</key>
\t<string>نحتاج الوصول لصورك لإرفاقها في مواعيدك</string>
\t<key>NSPhotoLibraryAddUsageDescription</key>
\t<string>نحتاج الإذن لحفظ المرفقات</string>
"""
if "NSCameraUsageDescription" not in content:
    if "</dict>" not in content:
        die("Could not find </dict> in Info.plist")
    plist.write_text(content.replace("</dict>", perms + "</dict>", 1), encoding="utf-8")

podfile = Path("ios/Podfile")
if not podfile.exists():
    die("ios/Podfile not found — run flutter create first")
p = podfile.read_text(encoding="utf-8")
p2, n = re.subn(r"#?\s*platform :ios, '[0-9.]+'", "platform :ios, '13.0'", p, count=1)
if n == 0:
    p2 = p.replace("target 'Runner' do", "platform :ios, '13.0'\n\ntarget 'Runner' do", 1)
hook = """
post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '13.0'
    end
  end
end
"""
if "post_install" not in p2:
    p2 = p2.rstrip() + "\n" + hook
if p2 != p:
    podfile.write_text(p2, encoding="utf-8")

# Flutter's --no-codesign is supplemented with explicit Xcode build settings;
# this avoids Xcode demanding a Development Team on the GitHub-hosted runner.
pbx = Path("ios/Runner.xcodeproj/project.pbxproj")
if not pbx.exists():
    die("ios/Runner.xcodeproj/project.pbxproj not found")
project = pbx.read_text(encoding="utf-8")
settings = "\n\t\t\t\tCODE_SIGNING_ALLOWED = NO;\n\t\t\t\tCODE_SIGNING_REQUIRED = NO;\n\t\t\t\tCODE_SIGN_IDENTITY = \"\";"
project2, count = re.subn(r"(buildSettings = \{)", r"\1" + settings, project)
if count == 0:
    die("Could not locate Xcode build settings to disable signing")
if project2 != project:
    pbx.write_text(project2, encoding="utf-8")
print("iOS patch OK")
