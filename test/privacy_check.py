"""Run after :app:assembleDebug :app:assembleRelease with ANDROID_HOME set."""
import os
import re
from pathlib import Path
import subprocess
from xml.etree import ElementTree as ET
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1]
build = root / 'build/app'
android = '{http://schemas.android.com/apk/res/android}'
sdk = Path(os.environ['ANDROID_HOME'])
analyzer = sdk / 'cmdline-tools/latest/bin/apkanalyzer'
aapt = sdk / 'build-tools/35.0.0/aapt2'
package = 'com.mycleaningmemories.my_cleaning_memories'
version_name, version_code = re.search(
    r'^version:\s*([\d.]+)\+(\d+)$', (root / 'pubspec.yaml').read_text(), re.M,
).groups()


def check_manifest(manifest, release):
    assert manifest.get('package') == package
    assert manifest.get(android+'versionName') == version_name, 'Rebuild APK for pubspec versionName'
    assert manifest.get(android+'versionCode') == version_code, 'Rebuild APK for pubspec versionCode'
    assert manifest.find('application').get(android+'label') == 'Lega'
    assert manifest.find('uses-sdk').get(android+'minSdkVersion') == '30'
    assert manifest.find('uses-sdk').get(android+'targetSdkVersion') == '36'
    permissions = [node for node in manifest if node.tag.startswith('uses-permission')]
    required = {'android.permission.'+name for name in (
        'READ_EXTERNAL_STORAGE', 'READ_MEDIA_IMAGES', 'READ_MEDIA_VIDEO',
        'READ_MEDIA_VISUAL_USER_SELECTED', 'FOREGROUND_SERVICE', 'FOREGROUND_SERVICE_DATA_SYNC',
        'POST_NOTIFICATIONS', 'WAKE_LOCK', 'PACKAGE_USAGE_STATS', 'QUERY_ALL_PACKAGES')}
    allowed = required | {package+'.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'}
    actual = {p.get(android+'name') for p in permissions}
    assert required <= actual, f'Missing permissions: {required - actual}'
    assert actual <= allowed, f'Unexpected permissions: {actual - allowed}'
    assert 'android.permission.INTERNET' not in actual
    assert 'android.permission.MANAGE_EXTERNAL_STORAGE' not in actual
    for p in permissions:
        if p.get(android+'name') == 'android.permission.READ_EXTERNAL_STORAGE':
            assert p.get(android+'maxSdkVersion') == '32'
    app = manifest.find('application')
    scans = [s for s in app.findall('service') if s.get(android+'name') == package+'.ScanForegroundService']
    assert len(scans) == 1, 'Expected one scan service'
    assert scans[0].get(android+'exported') == 'false'
    # apkanalyzer prints the compiled dataSync flag as 0x1.
    assert scans[0].get(android+'foregroundServiceType') in {'dataSync', '0x1'}
    for flag in ('allowBackup', 'fullBackupContent', 'usesCleartextTraffic'):
        assert app.get(android+flag) == 'false', flag
    assert app.get(android+'dataExtractionRules'), 'Missing transfer exclusions'
    if release:
        assert app.get(android+'debuggable','false') == 'false'
    for node in app:
        name = node.get(android+'name','')
        assert not name.startswith('com.google.android.datatransport.')
        assert name != 'com.google.mlkit.vision.DEPENDENCIES'
        if node.get(android+'exported') == 'true' and name != package+'.MainActivity':
            assert name == 'androidx.profileinstaller.ProfileInstallReceiver'
            assert node.get(android+'permission') == 'android.permission.DUMP'


def check_apk(variant):
    apk = build / f'outputs/apk/{variant}/app-{variant}.apk'
    subprocess.run([aapt.with_name('apksigner'), 'verify', apk], check=True)
    xml = subprocess.check_output([analyzer, 'manifest', 'print', apk])
    manifest = ET.fromstring(xml)
    check_manifest(manifest, variant == 'release')
    # R8 may shorten the XML filename in release builds.
    resources = subprocess.check_output([aapt, 'dump', 'resources', apk], text=True)
    ref = manifest.find('application').get(android+'dataExtractionRules').removeprefix('@ref/')
    match = re.search(r'resource '+re.escape(ref)+r' xml/data_extraction_rules\s+\(\) \(file\) (\S+)', resources)
    assert match, 'Unexpected backup rules reference'
    rules = ET.fromstring(subprocess.check_output(
        [analyzer, 'resources', 'xml', '--file', match.group(1), apk]))
    for mode in ('cloud-backup','device-transfer'):
        excluded = {e.get('domain') for e in rules.findall(mode+'/exclude') if e.get('path') == '.'}
        assert excluded == {'root','file','sharedpref','database','external','device_root',
                            'device_file','device_sharedpref','device_database'}, mode
    with ZipFile(apk) as archive:
        for model in ('conv_model.fb', 'lstm_model.fb'):
            assert any(f.filename.endswith('/Latn_ctc/optical/'+model) and f.file_size > 0
                       for f in archive.infolist()), model
        for abi in ('arm64-v8a', 'armeabi-v7a', 'x86_64'):
            assert archive.getinfo(f'lib/{abi}/libmlkit_google_ocr_pipeline.so').file_size > 0
    print('PASS', variant, f'{version_name}+{version_code}', 'signature, permissions, service, backup and bundled OCR')


for variant in ('debug','release'):
    merged = build / f'intermediates/merged_manifest/{variant}/process{variant.title()}MainManifest/AndroidManifest.xml'
    check_manifest(ET.parse(merged).getroot(), variant == 'release')
    print('PASS merged', variant, 'manifest')
    check_apk(variant)
