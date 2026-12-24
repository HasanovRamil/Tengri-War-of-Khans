@tool
extends EditorPlugin
## Takes out of the Android build the permissions that a plugin's AAR asks for and the game does not use.
## The notification plugin (addons/NotificationSchedulerPlugin) declares exact alarms and "ignore battery
## optimisations"; our reminders are not to the minute and need neither (Google Play reviews both). The
## manifest Godot writes for a Gradle build (src/release|debug/AndroidManifest.xml) wins over the AAR's
## when Gradle merges them, so tools:node="remove" here drops the line. Editor only, not in the game pack.

const REMOVE := [
	"android.permission.SCHEDULE_EXACT_ALARM",
	"android.permission.USE_EXACT_ALARM",
	"android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS",
]

var _export: TengriAndroidExport


func _enter_tree() -> void:
	_export = TengriAndroidExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


class TengriAndroidExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "TengriAndroid"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_manifest_element_contents(platform: EditorExportPlatform, debug: bool) -> String:
		var out := ""
		for p in REMOVE:
			out += '    <uses-permission android:name="%s" tools:node="remove" />\n' % p
		return out
