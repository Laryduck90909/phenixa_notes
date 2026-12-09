#!/usr/bin/env python3
"""
يصلح مشروع iOS الذي ينشئه flutter create:
1) Info.plist: إضافة أذونات الكاميرا والمايكروفون ومكتبة الصور (مطلوبة لحزم image_picker/record)
2) Podfile: ضبط الحد الأدنى لإصدار iOS على 13.0
"""
import re
import sys
from pathlib import Path


def die(msg):
    sys.exit("ERROR: " + msg)


# 1) Info.plist
plist = Path("ios/Runner/Info.plist")
if not plist.exists():
    die("ios/Runner/Info.plist غير موجود — شغّل flutter create أولاً")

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
        die("لم أجد </dict> في Info.plist")
    content = content.replace("</dict>", perms + "</dict>", 1)
    plist.write_text(content, encoding="utf-8")
    print("Info.plist: أذونات الكاميرا/المايك/الصور أضيفت")

# 2) Podfile
podfile = Path("ios/Podfile")
if not podfile.exists():
    die("ios/Podfile غير موجود — شغّل flutter create أولاً")

p = podfile.read_text(encoding="utf-8")
if "platform :ios" in p:
    p2, n = re.subn(r"#?\s*platform :ios, '[0-9.]+'", "platform :ios, '13.0'", p, count=1)
    if n != 1:
        die("لم أستطع تعديل سطر platform في Podfile")
else:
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
    print("Podfile: iOS 13.0 + post_install hook")

print("ios patch OK")
