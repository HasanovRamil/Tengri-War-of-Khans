@tool
extends EditorPlugin
## Puts Firebase Cloud Messaging into the Play build (a Gradle build): scripts/push.gd calls the library through
## JavaClassWrapper. The project's identifiers are Android string resources that the library reads by itself
## (scripts/ci/android-firebase.py writes them into the build template). Nothing runs before the player allows
## notifications: the automatic token is off, and so is the export of delivery data. Editor only.

var _export: TengriPushExport


func _enter_tree() -> void:
	_export = TengriPushExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


class TengriPushExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "TengriPush"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		# Maven libraries only go into a Gradle build
		if not bool(get_option("gradle_build/use_gradle_build")):
			return PackedStringArray()
		return PackedStringArray(["com.google.firebase:firebase-messaging:25.0.2"])

	func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
		if not bool(get_option("gradle_build/use_gradle_build")):
			return ""
		return """
        <meta-data android:name="firebase_messaging_auto_init_enabled" android:value="false" />
        <meta-data android:name="delivery_metrics_exported_to_big_query_enabled" android:value="false" />
        <meta-data android:name="com.google.firebase.messaging.default_notification_icon" android:resource="@drawable/ic_default_notification" />
        <meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="tengri_news" />
"""
