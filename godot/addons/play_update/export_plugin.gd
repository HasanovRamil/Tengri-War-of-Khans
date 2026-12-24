@tool
extends EditorPlugin
## Puts Google Play's in-app update library (com.google.android.play:app-update) into the Play build (a Gradle
## build). There is no Java code of ours: scripts/boot.gd calls the library through JavaClassWrapper to ask
## Play whether an update is out for this player, so the "Yeni versiya var" notice only shows for a build
## Play really offers. The debug APK (no Gradle build, installed by hand) does without it.

var export_plugin: PlayUpdateExportPlugin


func _enter_tree() -> void:
	export_plugin = PlayUpdateExportPlugin.new()
	add_export_plugin(export_plugin)


func _exit_tree() -> void:
	remove_export_plugin(export_plugin)
	export_plugin = null


class PlayUpdateExportPlugin extends EditorExportPlugin:
	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		# Maven libraries only go into a Gradle build
		if not bool(get_option("gradle_build/use_gradle_build")):
			return PackedStringArray()
		return PackedStringArray(["com.google.android.play:app-update:2.1.0"])

	func _get_name() -> String:
		return "PlayUpdate"
