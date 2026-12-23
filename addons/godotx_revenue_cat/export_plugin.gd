@tool
extends EditorPlugin

const PLUGIN_NAME = "Godotx RevenueCat"

var android_export_plugin: AndroidExportPlugin


func _enter_tree() -> void:
	android_export_plugin = AndroidExportPlugin.new()
	
	add_export_plugin(android_export_plugin)


func _exit_tree() -> void:
	if android_export_plugin:
		remove_export_plugin(android_export_plugin)
		android_export_plugin = null


# ============================================================================
# Android Export Plugin
# ============================================================================
class AndroidExportPlugin extends EditorExportPlugin:
	const VERSIONS_PATH = "res://addons/godotx_revenue_cat/versions.env"

	func _versions() -> Dictionary:
		var values := {}
		if not FileAccess.file_exists(VERSIONS_PATH):
			push_error("[RevenueCat] Missing " + VERSIONS_PATH)
			return values
		var file := FileAccess.open(VERSIONS_PATH, FileAccess.READ)
		if file == null:
			push_error("[RevenueCat] Could not read " + VERSIONS_PATH)
			return values
		while not file.eof_reached():
			var line := file.get_line().strip_edges()
			if line.is_empty() or line.begins_with("#"):
				continue
			var split_at := line.find("=")
			if split_at <= 0:
				continue
			values[line.substr(0, split_at).strip_edges()] = line.substr(split_at + 1).strip_edges()
		return values

	func _revenuecat_android_version() -> String:
		var versions := _versions()
		if versions.has("REVENUECAT_ANDROID_VERSION"):
			return str(versions["REVENUECAT_ANDROID_VERSION"])
		push_error("[RevenueCat] REVENUECAT_ANDROID_VERSION missing from versions.env")
		return ""

	func _revenuecat_android_ui_version() -> String:
		var versions := _versions()
		if versions.has("REVENUECAT_ANDROID_UI_VERSION"):
			return str(versions["REVENUECAT_ANDROID_UI_VERSION"])
		push_error("[RevenueCat] REVENUECAT_ANDROID_UI_VERSION missing from versions.env")
		return ""

	func _get_name() -> String:
		return PLUGIN_NAME
	
	
	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid
	
	
	func _get_export_options(platform: EditorExportPlatform) -> Array[Dictionary]:
		var options: Array[Dictionary] = []
		
		if platform.get_os_name() != "Android":
			return options
		
		# Enable RevenueCat
		options.append({
			"option": {
				"name": "revenue_cat/enable_revenue_cat",
				"type": TYPE_BOOL
			},
			"default_value": true
		})
		
		# RevenueCat version
		options.append({
			"option": {
				"name": "revenue_cat/revenue_cat_version",
				"type": TYPE_STRING
			},
			"default_value": _revenuecat_android_version()
		})

		# Optional native paywall UI. Default export stays core-only.
		options.append({
			"option": {
				"name": "revenue_cat/enable_revenue_cat_ui",
				"type": TYPE_BOOL
			},
			"default_value": false
		})

		# RevenueCat UI version
		options.append({
			"option": {
				"name": "revenue_cat/revenue_cat_ui_version",
				"type": TYPE_STRING
			},
			"default_value": _revenuecat_android_ui_version()
		})
		
		return options
	
	
	func _get_android_dependencies(platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		var dependencies: PackedStringArray = []
		
		if get_option("revenue_cat/enable_revenue_cat"):
			# core
			var version = get_option("revenue_cat/revenue_cat_version")
			dependencies.append("com.revenuecat.purchases:purchases:" + version)
			print("[RevenueCat] Adding RevenueCat dependency (v%s)" % version)

			if get_option("revenue_cat/enable_revenue_cat_ui"):
				var version_ui = get_option("revenue_cat/revenue_cat_ui_version")
				dependencies.append("com.revenuecat.purchases:purchases-ui:" + version_ui)
				print("[RevenueCat] Adding RevenueCat UI dependency (v%s)" % version_ui)

		
		return dependencies


	func _get_android_libraries(platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		var libraries: PackedStringArray = []
		var build_type: String = "debug" if debug else "release"
		
		# List of modules to check (in order)
		var modules: Array[String] = []
		
		if get_option("revenue_cat/enable_revenue_cat"):
			modules.append("revenue_cat")
			if get_option("revenue_cat/enable_revenue_cat_ui"):
				modules.append("revenue_cat_ui")
		
		# Search for AARs in each module's directory
		for module in modules:
			var module_path: String = "res://android/" + module + "/"
			var aar_file_name: String = module + "." + build_type + ".aar"
			var aar_full_path: String = module_path + aar_file_name
			
			if FileAccess.file_exists(aar_full_path):
				# Add relative path from android/ directory
				var rel_path: String = "../android/" + module + "/" + aar_file_name
				libraries.append(rel_path)
				print("[RevenueCat] Adding Android library (%s): %s" % [build_type, aar_file_name])
			else:
				push_warning("[RevenueCat] AAR not found: " + aar_full_path)
		
		if libraries.is_empty():
			push_warning("[RevenueCat] No Android libraries found")
		else:
			print("[RevenueCat] Total Android libraries found: " + str(libraries.size()))
		
		return libraries
