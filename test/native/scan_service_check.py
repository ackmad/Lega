"""Check the foreground scan service manifest and privacy boundaries."""
from pathlib import Path
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[2]
manifest = root / "android/app/src/main/AndroidManifest.xml"
service = root / "android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories/ScanForegroundService.kt"
policy = root / "android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories/ScanNotificationPolicy.kt"
activity = root / "android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories/MainActivity.kt"
coordinator = root / "android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories/ScanCoordinator.kt"
merged_debug = root / "build/app/intermediates/merged_manifest/debug/processDebugMainManifest/AndroidManifest.xml"

android = "{http://schemas.android.com/apk/res/android}"
tools = "{http://schemas.android.com/tools}"
tree = ET.parse(manifest).getroot()
permissions = {node.attrib[android + "name"] for node in tree.findall("uses-permission")
               if node.attrib.get(tools + "node") != "remove"}
application = tree.find("application")
declaration = next(node for node in application.findall("service")
                   if node.attrib.get(android + "name") == ".ScanForegroundService")
assert declaration.attrib[android + "exported"] == "false"
assert declaration.attrib[android + "stopWithTask"] == "false"
assert declaration.attrib[android + "foregroundServiceType"] == "dataSync"
assert {
    "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_DATA_SYNC",
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.WAKE_LOCK",
} <= permissions

source = service.read_text()
policy_source = policy.read_text()
activity_source = activity.read_text()
coordinator_source = coordinator.read_text()
for required in (
    "ACTION_PAUSE", "ACTION_RESUME", "ACTION_CANCEL", "ACTION_OPEN_SCAN",
    "FOREGROUND_SERVICE_TYPE_DATA_SYNC", "PARTIAL_WAKE_LOCK", "onTimeout(",
    "NOTIFICATION_THROTTLE_MS", "FLAG_IMMUTABLE", "VISIBILITY_PRIVATE",
    "setPublicVersion", "Pemindaian terhenti",
    "START_STICKY", "onTaskRemoved(", "ACTION_SCREEN_OFF", "setAutoCancel(false)",
    "checkpoint.control(\"pause\")", "checkpoint.control(\"cancel\")",
    "coordinator.flushCheckpoint(source)", "coordinator.mediaProgress()",
):
    assert required in source, required
assert "mayStart" in policy_source
assert '"visualPairs"' in source.split("private val PROGRESS_FIELDS", 1)[1]
for required in (
    "requestScanNotificationAccess", "startBackgroundScan", "controlBackgroundScan",
    "getBackgroundScanState", "consumeScanLaunch", "acknowledgeScanLaunch",
):
    assert f'"{required}"' in activity_source, required
assert "onNewIntent" in activity_source
assert "NOTIFICATION_PERMISSION_REQUEST_CODE" in activity_source
assert "shouldShowRequestPermissionRationale" in activity_source
assert activity_source.count("ScanForegroundService.requestCheckpoint()") >= 2
assert 'ScanForegroundService.currentStatus()["active"]' in coordinator_source
assert "android.permission.INTERNET" not in permissions
assert "android.permission.MANAGE_EXTERNAL_STORAGE" not in permissions
assert "display_name" not in source.lower() and "relative_path" not in source.lower()
merged = ET.parse(merged_debug).getroot()
merged_permissions = {node.attrib[android + "name"] for node in merged.findall("uses-permission")}
assert "android.permission.INTERNET" not in merged_permissions
assert "android.permission.MANAGE_EXTERNAL_STORAGE" not in merged_permissions
merged_app = merged.find("application")
assert any(node.attrib.get(android + "name") ==
           "com.mycleaningmemories.my_cleaning_memories.ScanForegroundService" and
           node.attrib.get(android + "foregroundServiceType") == "dataSync"
           for node in merged_app.findall("service"))
print("PASS: dataSync declaration, API gate, controls, timeout and notification privacy")
