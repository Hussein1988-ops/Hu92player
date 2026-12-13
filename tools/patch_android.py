"""يُشغَّل بعد flutter create: صلاحيات + خدمة التشغيل بالخلفية + MainActivity + R8."""
import glob
import os
import re

# ---------- AndroidManifest ----------
mp = 'android/app/src/main/AndroidManifest.xml'
s = open(mp, encoding='utf-8').read()

if 'xmlns:tools' not in s:
    s = s.replace('<manifest ', '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)

perms = '''    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
    <uses-permission android:name="android.permission.READ_MEDIA_AUDIO"/>
    <uses-permission android:name="android.permission.READ_MEDIA_VIDEO"/>
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>
'''
if 'READ_MEDIA_AUDIO' not in s:
    s = s.replace('<application', perms + '    <application android:usesCleartextTraffic="true"', 1)

s = re.sub(r'android:label="[^"]*"', 'android:label="Hu92player"', s, count=1)

svc = '''
        <service android:name="com.ryanheise.audioservice.AudioService"
            android:foregroundServiceType="mediaPlayback"
            android:exported="true" tools:ignore="Instantiatable">
            <intent-filter>
                <action android:name="android.media.browse.MediaBrowserService" />
            </intent-filter>
        </service>
        <receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver"
            android:exported="true" tools:ignore="Instantiatable">
            <intent-filter>
                <action android:name="android.intent.action.MEDIA_BUTTON" />
            </intent-filter>
        </receiver>
'''
if 'com.ryanheise.audioservice.AudioService' not in s:
    s = s.replace('</application>', svc + '    </application>', 1)
open(mp, 'w', encoding='utf-8').write(s)

# ---------- MainActivity -> AudioServiceActivity ----------
for f in glob.glob('android/app/src/main/**/MainActivity.kt', recursive=True):
    src = open(f, encoding='utf-8').read()
    pkg = re.search(r'^package\s+([\w.]+)', src, re.M).group(1)
    open(f, 'w', encoding='utf-8').write(
        'package %s\n\n'
        'import com.ryanheise.audioservice.AudioServiceActivity\n\n'
        'class MainActivity : AudioServiceActivity()\n' % pkg)
    print('MainActivity patched:', f)

# ---------- R8: لا تشفير/تقليص ----------
open('android/app/proguard-rules.pro', 'w').write(
    '-dontobfuscate\n-dontoptimize\n'
    '-keep class com.alexmercerind.** { *; }\n'
    '-keep class com.ryanheise.** { *; }\n'
    '-keep class androidx.media.** { *; }\n'
    '-dontwarn **\n')
gp = 'android/app/build.gradle.kts' if os.path.exists('android/app/build.gradle.kts') else 'android/app/build.gradle'
kts = gp.endswith('.kts')
g = open(gp, encoding='utf-8').read()
if 'proguard-rules.pro' not in g:
    add = ('            isMinifyEnabled = false\n            isShrinkResources = false\n            proguardFiles("proguard-rules.pro")\n'
           if kts else
           '            minifyEnabled false\n            shrinkResources false\n            proguardFiles "proguard-rules.pro"\n')
    g, n = re.subn(r'(^\s*release\s*\{[ \t]*\n)', lambda m: m.group(1) + add, g, count=1, flags=re.M)
    print('release block patched:', n)
    open(gp, 'w', encoding='utf-8').write(g)
print('android patch done')
