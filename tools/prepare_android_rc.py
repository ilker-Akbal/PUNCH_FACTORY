"""Install the exact Godot template plus the project's native SDK bridge. No accounts/uploads."""
import android_env
from pathlib import Path
import os, zipfile, shutil, json, re
SOURCE=Path(__file__).resolve().parents[1]
ROOT=Path(os.environ.get("PF_ANDROID_STAGE",SOURCE)).resolve()
assert ROOT==SOURCE or ROOT.is_relative_to(SOURCE/'build')
template=Path(os.environ['APPDATA'])/'Godot/export_templates/4.7.2.stable/android_source.zip'
dest=ROOT/'android/build'
if not (dest/'build.gradle').exists():
    with zipfile.ZipFile(template) as z: z.extractall(dest)
else:
    for mode in ('debug','release'):
        member=f'libs/{mode}/godot-lib.template_{mode}.aar'
        if not (dest/member).is_file():
            with zipfile.ZipFile(template) as z: z.extract(member,dest)
(ROOT/'android/.build_version').write_text('4.7.2.stable',encoding='utf-8')
(ROOT/'android/.gdignore').touch()
source=dest/'src/main/java/com/ilkerakbal/punchfactory/mobile'
source.mkdir(parents=True,exist_ok=True)
for f in (SOURCE/'native/android').glob('*.java'): shutil.copy2(f,source)
gradle=dest/'build.gradle'
s=gradle.read_text(encoding='utf-8')
marker='// PUNCH_FACTORY_MOBILE'
if marker not in s:
    s+='''\n// PUNCH_FACTORY_MOBILE\ndependencies {
    implementation 'com.android.billingclient:billing:9.2.1'
    implementation 'com.google.android.gms:play-services-ads:25.5.0'
    implementation 'com.google.android.ump:user-messaging-platform:4.0.0'
}\n'''
gradle.write_text(s,encoding='utf-8')
if "// ACCOUNT_BRIDGE" not in s:
    s+="""
// ACCOUNT_BRIDGE
dependencies {
    implementation 'com.google.firebase:firebase-auth:24.0.1'
    implementation 'androidx.credentials:credentials:1.5.0'
    implementation 'androidx.credentials:credentials-play-services-auth:1.5.0'
    implementation 'com.google.android.libraries.identity.googleid:googleid:1.1.1'
}
"""
    gradle.write_text(s,encoding="utf8")
if ROOT!=SOURCE:
    (ROOT/'native/android').mkdir(exist_ok=True,parents=True)
    shutil.copy2(SOURCE/'native/android/dependency-inventory.gradle',ROOT/'native/android')
inventory="apply from: '../../native/android/dependency-inventory.gradle'"
if inventory not in s:
    gradle.write_text(s+'\n'+inventory+'\n',encoding='utf-8')
config=json.loads((ROOT/'data/mobile_services.json').read_text(encoding='utf-8'))
manifest=dest/'src/main/AndroidManifest.xml'
s=manifest.read_text(encoding='utf-8')
if 'org.godotengine.plugin.v2.PunchFactoryMobile' not in s:
    s=s.replace('</application>', '''<meta-data android:name="org.godotengine.plugin.v2.PunchFactoryMobile" android:value="com.ilkerakbal.punchfactory.mobile.PunchFactoryMobile" />
        <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="'''+config['android_admob_app_id']+'''" />
        <meta-data android:name="com.google.android.gms.ads.DELAY_APP_MEASUREMENT_INIT" android:value="true" />
    </application>''')
s=re.sub(r'(<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value=")[^"]+("\s*/>)',lambda m:m.group(1)+config['android_admob_app_id']+m.group(2),s)
if 'android:name="com.google.firebase.provider.FirebaseInitProvider"' not in s:
    s=s.replace('</application>', """<provider android:name="com.google.firebase.provider.FirebaseInitProvider" android:authorities="${applicationId}.firebaseinitprovider" tools:node="remove"/>
        <provider android:name="com.google.android.gms.ads.MobileAdsInitProvider" android:authorities="${applicationId}.mobileadsinitprovider" tools:node="remove"/>
        <meta-data android:name="firebase_analytics_collection_deactivated" android:value="true"/>
        <meta-data android:name="google_analytics_adid_collection_enabled" android:value="false"/>
        <meta-data android:name="firebase_data_collection_default_enabled" android:value="false"/>
    </application>""")
    for permission in ["com.google.android.gms.permission.AD_ID","android.permission.ACCESS_ADSERVICES_AD_ID","android.permission.ACCESS_ADSERVICES_ATTRIBUTION","android.permission.ACCESS_ADSERVICES_TOPICS","android.permission.ACCESS_COARSE_LOCATION","android.permission.ACCESS_FINE_LOCATION"]:
        s=s.replace("</manifest>",f'<uses-permission android:name="{permission}" tools:node="remove"/>\n</manifest>')
manifest.write_text(s,encoding='utf-8')
(dest/'local.properties').write_text('sdk.dir='+str(android_env.shared_sdk()).replace('\\','/')+'\n',encoding='utf-8')
print('Native SDK source and pinned dependencies prepared; no store configuration fabricated.')
