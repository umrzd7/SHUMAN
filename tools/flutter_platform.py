"""Пас аз `flutter create` танзимоти Android-ро барои SHUMAN мегузорад (ҳам дар GitHub, ҳам дар компютер).

  • applicationId: tj.shuman.app (бо барномаи кӯҳнаи Python якҷо насб мешавад)
  • иҷозати интернет дар версияи release
  • бозгашт аз Google: tj.shuman.app://login-callback
  • номи барнома: SHUMAN
  • имзо: агар файли android/key.properties бошад (калиди доимӣ)
  • бе нусхаи эҳтиётии Android (анбори рамзгузоришуда пас аз барқарорсозӣ вайрон намешавад)
  • иҷозати камера барои фиристодани акс дар чат лозим нест (интихоб аз галерея)
"""
import os
import re
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "flutter_app")
APP = os.path.join(ROOT, "android", "app")


def patch(path, fn):
    if not os.path.exists(path):
        print("skip", path)
        return
    with open(path, encoding="utf-8") as f:
        s = f.read()
    out = fn(s)
    with open(path, "w", encoding="utf-8") as f:
        f.write(out)
    print("patched", os.path.relpath(path, ROOT))


def manifest(s):
    if "android.permission.INTERNET" not in s:
        s = s.replace("<application", '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
    # хабарҳо дар телефон (Android 13+ иҷозат мепурсад)
    if "POST_NOTIFICATIONS" not in s:
        s = s.replace("<application", '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application', 1)
    s = re.sub(r'android:label="[^"]*"', 'android:label="SHUMAN"', s, count=1)
    # Нусхаи эҳтиётии Android калидҳои рамзгузориро барқарор намекунад → пас аз барқарорсозии телефон
    # анбори рамзгузоришуда вайрон мешуд. Нусхаи эҳтиётиро хомӯш мекунем (сессия аз нав ворид шуда мешавад).
    # пайванди tj.shuman.app://login-callback-ро Supabase (app_links) мегирад; Flutter набояд онро ҳамчун
    # номи саҳифа кушояд (вагарна «Null check operator» дар _onUnknownRoute)
    if "flutter_deeplinking_enabled" not in s:
        s = s.replace("</activity>", '    <meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>\n        </activity>', 1)
    if "android:allowBackup" not in s:
        s = s.replace("<application", '<application\n        android:allowBackup="false"\n        android:fullBackupContent="false"', 1)
    if "login-callback" not in s:
        intent = '''
            <intent-filter>
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="tj.shuman.app" android:host="login-callback"/>
            </intent-filter>'''
        s = s.replace("</activity>", intent + "\n        </activity>", 1)
    return s


SIGN_KTS = '''
import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}
'''


def gradle_kts(s):
    s = re.sub(r'applicationId\s*=\s*"[^"]*"', 'applicationId = "tj.shuman.app"', s)
    # flutter_local_notifications: Android 7.0+ (API 24)
    s = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = maxOf(flutter.minSdkVersion, 24)', s)
    # flutter_local_notifications ба desugaring ниёз дорад
    if "isCoreLibraryDesugaringEnabled" not in s:
        s = s.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
        s = s.rstrip() + '\n\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    if "keystoreProperties" not in s:
        s = s.replace("android {", SIGN_KTS + "\nandroid {", 1)
        s = s.replace("    buildTypes {", '''    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }
    buildTypes {''', 1)
        s = s.replace('signingConfig = signingConfigs.getByName("debug")',
                      'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") '
                      'else signingConfigs.getByName("debug")', 1)
    return s


def gradle_groovy(s):
    return re.sub(r'applicationId\s+"[^"]*"', 'applicationId "tj.shuman.app"', s)


def win_main(s):
    return s.replace('L"shuman"', 'L"SHUMAN"')


def win_rc(s):
    for k in ("FileDescription", "InternalName", "ProductName"):
        s = re.sub(r'(VALUE "%s", )"[^"]*"' % k, r'\1"SHUMAN"', s)
    return s


patch(os.path.join(APP, "src", "main", "AndroidManifest.xml"), manifest)
patch(os.path.join(ROOT, "windows", "runner", "main.cpp"), win_main)
patch(os.path.join(ROOT, "windows", "runner", "Runner.rc"), win_rc)
patch(os.path.join(APP, "build.gradle.kts"), gradle_kts)
patch(os.path.join(APP, "build.gradle"), gradle_groovy)
