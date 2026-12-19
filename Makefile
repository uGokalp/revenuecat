.PHONY: help clean clean-godot setup-godot build-godot-headers setup-apple setup-apple-ui build-apple build-apple-ui build-android build-android-ui build-all package setup-sdk setup-sdk-ui restore-full-ios-sdk unsign-sdk check-versions sync-versions check-revenuecat-latest

# ============================================================================
# Directory Configuration (based on ROOT_DIR)
# ============================================================================
ROOT_DIR := $(shell pwd)

# Source directories
GODOT_DIR         = $(ROOT_DIR)/godot
SOURCE_DIR        = $(ROOT_DIR)/source
IOS_SOURCE_DIR    = $(SOURCE_DIR)/ios/revenue_cat
IOS_UI_SOURCE_DIR = $(SOURCE_DIR)/ios/revenue_cat_ui
ANDROID_SOURCE_DIR= $(SOURCE_DIR)/android/revenue_cat
ANDROID_UI_SOURCE_DIR= $(SOURCE_DIR)/android/revenue_cat_ui
ADDONS_DIR        = $(ROOT_DIR)/addons/godotx_revenue_cat

# Output directories
IOS_PLUGINS_DIR   = $(ROOT_DIR)/ios/plugins
ANDROID_OUTPUT_DIR= $(ROOT_DIR)/android

# Binary directories
REVENUECAT_SDK_DIR = $(ROOT_DIR)/source/ios/revenue_cat_sdk
REVENUECAT_UI_SDK_DIR = $(ROOT_DIR)/source/ios/revenue_cat_ui_sdk

# Temporary directories
TMP_DIR = /tmp

# ============================================================================
# Module Configuration
# ============================================================================
APPLE_MODULE      = revenue_cat
APPLE_MODULE_NAME = RevenueCat
APPLE_UI_MODULE   = revenue_cat_ui
APPLE_UI_MODULE_NAME = RevenueCatUI

ANDROID_MODULE    = revenue_cat
ANDROID_UI_MODULE = revenue_cat_ui

# ============================================================================
# Build Configuration
# ============================================================================
BUILD_CONFIGS    = Debug Release
APPLE_SDK_ARCHS  = iphoneos/arm64 iphonesimulator/arm64 iphonesimulator/x86_64

# ============================================================================
# Version Configuration
# ============================================================================
include versions.env
GODOT_REPO    = https://github.com/godotengine/godot.git
REVENUECAT_VERSION = $(REVENUECAT_IOS_VERSION)
REVENUECAT_UI_VERSION = $(REVENUECAT_IOS_UI_VERSION)

# ============================================================================
# Help
# ============================================================================

help:
	@echo "Godotx RevenueCat Build System"
	@echo "================================"
	@echo ""
	@echo "Available targets:"
	@echo "  setup-godot         - Clone/update Godot source (required for compilation)"
	@echo "  build-godot-headers - Generate Godot headers (required for iOS plugin compilation)"
	@echo "  setup-sdk           - Download RevenueCat core SDK"
	@echo "  setup-sdk-ui        - Download RevenueCatUI SDK"
	@echo "  restore-full-ios-sdk - Copy full RevenueCat xcframeworks into the iOS plugin folders"
	@echo "  unsign-sdk          - Remove signatures from RevenueCat SDK frameworks"
	@echo "  setup-apple         - Install Apple dependencies (CocoaPods + XcodeGen) for RevenueCat core"
	@echo "  setup-apple-ui      - Install Apple dependencies for the optional paywall UI plugin"
	@echo "  build-apple         - Build iOS RevenueCat core plugin (GodotxRevenueCat xcframework + .gdip)"
	@echo "  build-apple-ui      - Build iOS RevenueCat UI plugin (GodotxRevenueCatUI xcframework + .gdip)"
	@echo "  build-android       - Build Android RevenueCat core plugin (.aar)"
	@echo "  build-android-ui    - Build Android RevenueCat UI plugin (.aar)"
	@echo "  build-all           - Build core and optional UI for Apple + Android"
	@echo "  package             - Create distribution package (godotx_revenuecat.zip)"
	@echo "  check-versions      - Fail if pins disagree with versions.env"
	@echo "  sync-versions       - Write versions.env into plugin.cfg, README, project.godot"
	@echo "  check-revenuecat-latest - Report when official RevenueCat releases are newer"
	@echo "  clean               - Clean build artifacts"
	@echo "  clean-godot         - Remove Godot source"

# ============================================================================
# Version Checks
# ============================================================================

check-versions:
	@python3 $(ROOT_DIR)/scripts/versions.py check

sync-versions:
	@python3 $(ROOT_DIR)/scripts/versions.py sync

check-revenuecat-latest:
	@python3 $(ROOT_DIR)/scripts/versions.py latest

# ============================================================================
# Godot Setup Targets
# ============================================================================

setup-godot:
	@echo "====================================================================="
	@echo "Setting up Godot source code..."
	@echo "====================================================================="
	@echo ""
	@	if [ -d "$(GODOT_DIR)" ]; then \
		echo "→ Godot directory already exists"; \
		cd $(GODOT_DIR) && \
		current=$$(git describe --tags --exact-match 2>/dev/null || true); \
		if [ "$$current" = "$(GODOT_VERSION)" ]; then \
			echo "  ✓ Godot already at $(GODOT_VERSION)"; \
		else \
			echo "  • Fetching $(GODOT_VERSION)..." && \
			git fetch --depth 1 origin tag $(GODOT_VERSION) && \
			echo "  • Checking out $(GODOT_VERSION)..." && \
			git checkout $(GODOT_VERSION) && \
			echo "  ✓ Godot updated to $(GODOT_VERSION)"; \
		fi; \
		cd ..; \
	else \
		echo "→ Cloning Godot repository..."; \
		git clone --depth 1 --branch $(GODOT_VERSION) $(GODOT_REPO) $(GODOT_DIR) && \
		echo "  ✓ Godot $(GODOT_VERSION) cloned successfully"; \
	fi
	@echo ""
	@echo "====================================================================="
	@echo "✓ Godot source ready!"
	@echo "====================================================================="

build-godot-headers: setup-godot
	@echo "====================================================================="
	@echo "Building Godot headers..."
	@echo "====================================================================="
	@echo ""
	@if [ -f "$(GODOT_DIR)/bin/libgodot.ios.template_release.arm64.a" ] && [ -f "$(GODOT_DIR)/.godotx_headers_$(GODOT_VERSION)" ]; then \
		echo "→ Godot iOS headers already generated for $(GODOT_VERSION)"; \
	else \
		echo "→ Generating iOS headers with scons..."; \
		cd $(GODOT_DIR) && scons platform=ios target=template_release && touch .godotx_headers_$(GODOT_VERSION); \
	fi
	@echo ""
	@echo "====================================================================="
	@echo "✓ Godot headers generated!"
	@echo "====================================================================="

setup-sdk:
	@echo "====================================================================="
	@echo "Setting up RevenueCat SDK..."
	@echo "====================================================================="
	@echo ""
	@if [ ! -d "$(REVENUECAT_SDK_DIR)" ]; then \
		echo "→ Downloading RevenueCat SDK..."; \
		rm -rf $(TMP_DIR)/RevenueCat.zip $(TMP_DIR)/revenuecat_temp; \
		curl -L -o $(TMP_DIR)/RevenueCat.zip https://github.com/RevenueCat/purchases-ios/releases/download/$(REVENUECAT_VERSION)/RevenueCat.xcframework.zip; \
		echo "→ Extracting RevenueCat SDK..."; \
		unzip -q $(TMP_DIR)/RevenueCat.zip -d $(TMP_DIR)/revenuecat_temp; \
		echo "→ Moving to ios/revenue_cat..."; \
		mkdir -p $(REVENUECAT_SDK_DIR); \
		mv $(TMP_DIR)/revenuecat_temp/* $(REVENUECAT_SDK_DIR)/; \
		touch $(REVENUECAT_SDK_DIR)/.gdignore; \
		rm -rf $(TMP_DIR)/RevenueCat.zip $(TMP_DIR)/revenuecat_temp; \
		echo "  ✓ RevenueCat SDK installed"; \
	else \
		echo "  ✓ RevenueCat SDK already present"; \
	fi

	@echo ""
	@echo "====================================================================="
	@echo "✓ RevenueCat core SDK ready!"
	@echo "====================================================================="

setup-sdk-ui:
	@echo "====================================================================="
	@echo "Setting up RevenueCatUI SDK..."
	@echo "====================================================================="
	@echo ""
	@if [ ! -d "$(REVENUECAT_UI_SDK_DIR)" ]; then \
		echo "→ Downloading RevenueCatUI..."; \
		rm -rf $(TMP_DIR)/RevenueCatUI.zip $(TMP_DIR)/revenuecatui_temp; \
		curl -L -o $(TMP_DIR)/RevenueCatUI.zip https://github.com/RevenueCat/purchases-ios/releases/download/$(REVENUECAT_UI_VERSION)/RevenueCatUI.xcframework.zip; \
		echo "→ Extracting RevenueCatUI..."; \
		unzip -q $(TMP_DIR)/RevenueCatUI.zip -d $(TMP_DIR)/revenuecatui_temp; \
		echo "→ Moving to source/ios/revenue_cat_ui_sdk..."; \
		mkdir -p $(REVENUECAT_UI_SDK_DIR); \
		mv $(TMP_DIR)/revenuecatui_temp/* $(REVENUECAT_UI_SDK_DIR)/; \
		touch $(REVENUECAT_UI_SDK_DIR)/.gdignore; \
		rm -rf $(TMP_DIR)/RevenueCatUI.zip $(TMP_DIR)/revenuecatui_temp; \
		echo "  ✓ RevenueCatUI installed"; \
	else \
		echo "  ✓ RevenueCatUI already present"; \
	fi
	@echo ""
	@echo "====================================================================="
	@echo "✓ RevenueCatUI SDK ready!"
	@echo "====================================================================="

restore-full-ios-sdk: setup-sdk
	@echo "====================================================================="
	@echo "Restoring full RevenueCat xcframeworks into the iOS plugin folders..."
	@echo "====================================================================="
	@mkdir -p $(IOS_PLUGINS_DIR)/$(APPLE_MODULE)
	@rm -rf $(IOS_PLUGINS_DIR)/$(APPLE_MODULE)/RevenueCat.xcframework
	@cp -a $(REVENUECAT_SDK_DIR)/RevenueCat.xcframework $(IOS_PLUGINS_DIR)/$(APPLE_MODULE)/
	@if [ -d "$(REVENUECAT_UI_SDK_DIR)/RevenueCatUI.xcframework" ]; then \
		mkdir -p $(IOS_PLUGINS_DIR)/$(APPLE_UI_MODULE); \
		rm -rf $(IOS_PLUGINS_DIR)/$(APPLE_UI_MODULE)/RevenueCatUI.xcframework; \
		cp -a $(REVENUECAT_UI_SDK_DIR)/RevenueCatUI.xcframework $(IOS_PLUGINS_DIR)/$(APPLE_UI_MODULE)/; \
	fi
	@echo "✓ Full iOS SDK slices restored"

unsign-sdk:
	@echo "====================================================================="
	@echo "Removing signatures from RevenueCat SDK frameworks..."
	@echo "====================================================================="
	@echo ""
	# remove pastas de assinatura dos bundles
	@find $(REVENUECAT_SDK_DIR) -name "_CodeSignature" -type d -exec rm -rf {} +
	@if [ -d "$(REVENUECAT_UI_SDK_DIR)" ]; then \
		find $(REVENUECAT_UI_SDK_DIR) -name "_CodeSignature" -type d -exec rm -rf {} +; \
	fi
	@echo "  ✓ All _CodeSignature folders removed"
	@echo ""
	@echo "====================================================================="
	@echo "✓ RevenueCat frameworks are now UNSIGNED (build-safe)"
	@echo "====================================================================="

# ============================================================================
# Apple (iOS) RevenueCat Targets
# ============================================================================

setup-apple: check-versions setup-godot
	@echo "====================================================================="
	@echo "Setting up Apple (iOS) dependencies for RevenueCat..."
	@echo "====================================================================="
	@echo ""
	@echo "→ Setting up $(APPLE_MODULE) (Godotx$(APPLE_MODULE_NAME))..."
	@(cd $(IOS_SOURCE_DIR) && \
		if [ -d build/Pods ] && [ -f build/Podfile.lock ] && cmp -s Podfile build/Podfile; then \
			echo "  • Reusing existing Xcode project and CocoaPods install..."; \
		else \
			echo "  • Creating build directory..." && \
			rm -rf build && mkdir -p build && \
			touch build/.gdignore && \
			echo "  • Generating Xcode project via XcodeGen..." && \
			xcodegen generate -s project.yml -p build/ && \
			echo "  • Installing CocoaPods..." && \
			cp Podfile build/ && \
			if [ "$(POD_REPO_UPDATE)" = "1" ]; then \
				pod install --repo-update --project-directory=build; \
			else \
				pod install --project-directory=build; \
			fi; \
		fi)
	@echo ""
	@echo "====================================================================="
	@echo "✓ Apple RevenueCat module setup complete!"
	@echo "====================================================================="

build-apple: check-versions setup-sdk setup-apple
	@echo "====================================================================="
	@echo "Building Apple (iOS) RevenueCat module..."
	@echo "====================================================================="
	@echo ""
	@echo "→ Building $(APPLE_MODULE) (Godotx$(APPLE_MODULE_NAME))..."
	@(cd $(IOS_SOURCE_DIR) && \
		rm -rf $(IOS_PLUGINS_DIR)/$(APPLE_MODULE) && \
		mkdir -p $(IOS_PLUGINS_DIR)/$(APPLE_MODULE) && \
		for config in $(BUILD_CONFIGS); do \
			config_lower=$$(echo $$config | tr '[:upper:]' '[:lower:]'); \
			echo "  • Building $$config configuration..."; \
			echo "    - Cleaning $$config..." && \
			xcodebuild clean -workspace build/Godotx$(APPLE_MODULE_NAME).xcworkspace \
				-scheme Godotx$(APPLE_MODULE_NAME) \
				-configuration $$config && \
			for sdk_arch in $(APPLE_SDK_ARCHS); do \
				sdk=$$(echo $$sdk_arch | cut -d/ -f1); \
				arch=$$(echo $$sdk_arch | cut -d/ -f2); \
				echo "    - Building $$config for $$sdk ($$arch)..." && \
				xcodebuild \
					-workspace build/Godotx$(APPLE_MODULE_NAME).xcworkspace \
					-scheme Godotx$(APPLE_MODULE_NAME) \
					-sdk $$sdk \
					-arch $$arch \
					-configuration $$config \
					SKIP_INSTALL=NO \
					BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
					CODE_SIGNING_ALLOWED=NO \
					CODE_SIGNING_REQUIRED=NO || exit 1; \
			done && \
			echo "    - Creating universal simulator library..." && \
			mkdir -p build/bin/$$config_lower-simulator && \
			lipo -create \
				build/bin/$$config_lower-iphonesimulator-arm64/libGodotx$(APPLE_MODULE_NAME).a \
				build/bin/$$config_lower-iphonesimulator-x86_64/libGodotx$(APPLE_MODULE_NAME).a \
				-output build/bin/$$config_lower-simulator/libGodotx$(APPLE_MODULE_NAME).a && \
			cp -r build/bin/$$config_lower-iphonesimulator-arm64/include build/bin/$$config_lower-simulator && \
			echo "    - Creating $$config XCFramework..." && \
			xcodebuild -create-xcframework \
				-library build/bin/$$config_lower-iphoneos-arm64/libGodotx$(APPLE_MODULE_NAME).a \
				-headers build/bin/$$config_lower-iphoneos-arm64/include \
				-library build/bin/$$config_lower-simulator/libGodotx$(APPLE_MODULE_NAME).a \
				-headers build/bin/$$config_lower-simulator/include \
				-output $(IOS_PLUGINS_DIR)/$(APPLE_MODULE)/Godotx$(APPLE_MODULE_NAME).$$config_lower.xcframework && \
			echo "    ✓ $$config build complete"; \
		done && \
		echo "    - Cleaning temporary build artifacts..." && \
		rm -rf bin && \
		echo "  • Copying .gdip file to output..." && \
		cp revenue_cat.gdip $(IOS_PLUGINS_DIR)/$(APPLE_MODULE)/ && \
		echo "  • Copying slim iOS RevenueCat SDK slices..." && \
		python3 $(ROOT_DIR)/scripts/slim_xcframework.py $(REVENUECAT_SDK_DIR)/RevenueCat.xcframework $(IOS_PLUGINS_DIR)/$(APPLE_MODULE)/RevenueCat.xcframework && \
		echo "  ✓ RevenueCat core module build complete (Debug + Release)" \
	)
	@echo ""
	@echo "====================================================================="
	@echo "✓ Apple RevenueCat core module built successfully!"
	@echo "====================================================================="

setup-apple-ui: check-versions setup-godot
	@echo "====================================================================="
	@echo "Setting up Apple (iOS) dependencies for RevenueCat UI..."
	@echo "====================================================================="
	@echo ""
	@echo "→ Setting up $(APPLE_UI_MODULE) (Godotx$(APPLE_UI_MODULE_NAME))..."
	@(cd $(IOS_UI_SOURCE_DIR) && \
		if [ -d build/Pods ] && [ -f build/Podfile.lock ] && cmp -s Podfile build/Podfile; then \
			echo "  • Reusing existing Xcode project and CocoaPods install..."; \
		else \
			echo "  • Creating build directory..." && \
			rm -rf build && mkdir -p build && \
			touch build/.gdignore && \
			echo "  • Generating Xcode project via XcodeGen..." && \
			xcodegen generate -s project.yml -p build/ && \
			echo "  • Installing CocoaPods..." && \
			cp Podfile build/ && \
			if [ "$(POD_REPO_UPDATE)" = "1" ]; then \
				pod install --repo-update --project-directory=build; \
			else \
				pod install --project-directory=build; \
			fi; \
		fi)
	@echo ""
	@echo "====================================================================="
	@echo "✓ Apple RevenueCat UI module setup complete!"
	@echo "====================================================================="

build-apple-ui: check-versions setup-sdk-ui setup-apple-ui
	@echo "====================================================================="
	@echo "Building Apple (iOS) RevenueCat UI module..."
	@echo "====================================================================="
	@echo ""
	@echo "→ Building $(APPLE_UI_MODULE) (Godotx$(APPLE_UI_MODULE_NAME))..."
	@(cd $(IOS_UI_SOURCE_DIR) && \
		rm -rf $(IOS_PLUGINS_DIR)/$(APPLE_UI_MODULE) && \
		mkdir -p $(IOS_PLUGINS_DIR)/$(APPLE_UI_MODULE) && \
		for config in $(BUILD_CONFIGS); do \
			config_lower=$$(echo $$config | tr '[:upper:]' '[:lower:]'); \
			echo "  • Building $$config configuration..."; \
			echo "    - Cleaning $$config..." && \
			xcodebuild clean -workspace build/Godotx$(APPLE_UI_MODULE_NAME).xcworkspace \
				-scheme Godotx$(APPLE_UI_MODULE_NAME) \
				-configuration $$config && \
			for sdk_arch in $(APPLE_SDK_ARCHS); do \
				sdk=$$(echo $$sdk_arch | cut -d/ -f1); \
				arch=$$(echo $$sdk_arch | cut -d/ -f2); \
				echo "    - Building $$config for $$sdk ($$arch)..." && \
				xcodebuild \
					-workspace build/Godotx$(APPLE_UI_MODULE_NAME).xcworkspace \
					-scheme Godotx$(APPLE_UI_MODULE_NAME) \
					-sdk $$sdk \
					-arch $$arch \
					-configuration $$config \
					SKIP_INSTALL=NO \
					BUILD_LIBRARY_FOR_DISTRIBUTION=YES \
					CODE_SIGNING_ALLOWED=NO \
					CODE_SIGNING_REQUIRED=NO || exit 1; \
			done && \
			echo "    - Creating universal simulator library..." && \
			mkdir -p build/bin/$$config_lower-simulator && \
			lipo -create \
				build/bin/$$config_lower-iphonesimulator-arm64/libGodotx$(APPLE_UI_MODULE_NAME).a \
				build/bin/$$config_lower-iphonesimulator-x86_64/libGodotx$(APPLE_UI_MODULE_NAME).a \
				-output build/bin/$$config_lower-simulator/libGodotx$(APPLE_UI_MODULE_NAME).a && \
			cp -r build/bin/$$config_lower-iphonesimulator-arm64/include build/bin/$$config_lower-simulator && \
			echo "    - Creating $$config XCFramework..." && \
			xcodebuild -create-xcframework \
				-library build/bin/$$config_lower-iphoneos-arm64/libGodotx$(APPLE_UI_MODULE_NAME).a \
				-headers build/bin/$$config_lower-iphoneos-arm64/include \
				-library build/bin/$$config_lower-simulator/libGodotx$(APPLE_UI_MODULE_NAME).a \
				-headers build/bin/$$config_lower-simulator/include \
				-output $(IOS_PLUGINS_DIR)/$(APPLE_UI_MODULE)/Godotx$(APPLE_UI_MODULE_NAME).$$config_lower.xcframework && \
			echo "    ✓ $$config build complete"; \
		done && \
		echo "    - Cleaning temporary build artifacts..." && \
		rm -rf bin && \
		echo "  • Copying .gdip file to output..." && \
		cp revenue_cat_ui.gdip $(IOS_PLUGINS_DIR)/$(APPLE_UI_MODULE)/ && \
		echo "  • Copying slim iOS RevenueCatUI SDK slices..." && \
		python3 $(ROOT_DIR)/scripts/slim_xcframework.py $(REVENUECAT_UI_SDK_DIR)/RevenueCatUI.xcframework $(IOS_PLUGINS_DIR)/$(APPLE_UI_MODULE)/RevenueCatUI.xcframework && \
		echo "  ✓ RevenueCat UI module build complete (Debug + Release)" \
	)
	@echo ""
	@echo "====================================================================="
	@echo "✓ Apple RevenueCat UI module built successfully!"
	@echo "====================================================================="


# ============================================================================
# Android RevenueCat Targets
# ============================================================================

build-android: check-versions
	@echo "====================================================================="
	@echo "Building Android RevenueCat module..."
	@echo "====================================================================="
	@echo ""
	@echo "→ Building $(ANDROID_MODULE)..."
	@(cd $(ANDROID_SOURCE_DIR) && \
		echo "  • Running Gradle assembleDebug..." && \
		./gradlew assembleDebug && \
		echo "  • Running Gradle assembleRelease..." && \
		./gradlew assembleRelease)
	@echo "  • Creating output directory..."
	@rm -rf $(ANDROID_OUTPUT_DIR)/$(ANDROID_MODULE)
	@mkdir -p $(ANDROID_OUTPUT_DIR)/$(ANDROID_MODULE)
	@echo "  • Copying Debug AAR..."
	@cp $(ANDROID_SOURCE_DIR)/build/outputs/aar/*-debug.aar $(ANDROID_OUTPUT_DIR)/$(ANDROID_MODULE)/$(ANDROID_MODULE).debug.aar   2>/dev/null || true
	@echo "  • Copying Release AAR..."
	@cp $(ANDROID_SOURCE_DIR)/build/outputs/aar/*-release.aar $(ANDROID_OUTPUT_DIR)/$(ANDROID_MODULE)/$(ANDROID_MODULE).release.aar 2>/dev/null || true
	@touch $(ANDROID_OUTPUT_DIR)/$(ANDROID_MODULE)/.gdignore
	@echo ""
	@echo "====================================================================="
	@echo "✓ Android RevenueCat module built successfully!"
	@echo "====================================================================="
	@echo ""
	@echo "Generated AARs:"
	@ls -lh $(ANDROID_OUTPUT_DIR)/$(ANDROID_MODULE)/*.aar 2>/dev/null || echo "  (No AARs found)"

build-android-ui: check-versions
	@echo "====================================================================="
	@echo "Building Android RevenueCat UI module..."
	@echo "====================================================================="
	@echo ""
	@echo "→ Building $(ANDROID_UI_MODULE)..."
	@(cd $(ANDROID_UI_SOURCE_DIR) && \
		echo "  • Running Gradle assembleDebug..." && \
		./gradlew assembleDebug && \
		echo "  • Running Gradle assembleRelease..." && \
		./gradlew assembleRelease)
	@echo "  • Creating output directory..."
	@rm -rf $(ANDROID_OUTPUT_DIR)/$(ANDROID_UI_MODULE)
	@mkdir -p $(ANDROID_OUTPUT_DIR)/$(ANDROID_UI_MODULE)
	@echo "  • Copying Debug AAR..."
	@cp $(ANDROID_UI_SOURCE_DIR)/build/outputs/aar/*-debug.aar $(ANDROID_OUTPUT_DIR)/$(ANDROID_UI_MODULE)/$(ANDROID_UI_MODULE).debug.aar   2>/dev/null || true
	@echo "  • Copying Release AAR..."
	@cp $(ANDROID_UI_SOURCE_DIR)/build/outputs/aar/*-release.aar $(ANDROID_OUTPUT_DIR)/$(ANDROID_UI_MODULE)/$(ANDROID_UI_MODULE).release.aar 2>/dev/null || true
	@touch $(ANDROID_OUTPUT_DIR)/$(ANDROID_UI_MODULE)/.gdignore
	@echo ""
	@echo "====================================================================="
	@echo "✓ Android RevenueCat UI module built successfully!"
	@echo "====================================================================="
	@echo ""
	@echo "Generated AARs:"
	@ls -lh $(ANDROID_OUTPUT_DIR)/$(ANDROID_UI_MODULE)/*.aar 2>/dev/null || echo "  (No AARs found)"

# ============================================================================
# Combined Targets
# ============================================================================

build-all: build-apple build-apple-ui build-android build-android-ui
	@echo ""
	@echo "====================================================================="
	@echo "✓✓✓ ALL REVENUECAT MODULES BUILT SUCCESSFULLY! ✓✓✓"
	@echo "====================================================================="

package:
	@echo "====================================================================="
	@echo "Creating package..."
	@echo "====================================================================="
	@echo ""
	@echo "→ Creating package directory..."
	@rm -rf godotx_revenue_cat
	@mkdir -p godotx_revenue_cat
	@echo "→ Copying addons..."
	@cp -a addons godotx_revenue_cat/
	@echo "→ Copying iOS plugin..."
	@cp -a ios godotx_revenue_cat/
	@echo "→ Copying Android plugin..."
	@mkdir -p godotx_revenue_cat/android
	@cp -a android/revenue_cat godotx_revenue_cat/android/
	@if [ -d android/revenue_cat_ui ]; then \
		cp -a android/revenue_cat_ui godotx_revenue_cat/android/; \
	fi
	@echo "→ Copying license and readme..."
	@cp -a LICENSE godotx_revenue_cat/addons/godotx_revenue_cat/
	@cp -a README.md godotx_revenue_cat/addons/godotx_revenue_cat/
	@echo "→ Creating zip archive..."
	@zip -ry godotx_revenue_cat.zip godotx_revenue_cat
	@echo ""
	@echo "====================================================================="
	@echo "✓ Package created: godotx_revenue_cat.zip"
	@echo "====================================================================="

# ============================================================================
# Clean Targets
# ============================================================================

clean:
	@echo "====================================================================="
	@echo "Cleaning build artifacts..."
	@echo "====================================================================="
	@echo ""
	@echo "→ Cleaning iOS RevenueCat..."
	@rm -rf $(IOS_PLUGINS_DIR)/$(APPLE_MODULE)
	@rm -rf $(IOS_PLUGINS_DIR)/$(APPLE_UI_MODULE)
	@rm -rf $(IOS_SOURCE_DIR)/build
	@rm -rf $(IOS_UI_SOURCE_DIR)/build
	@echo "→ Cleaning Android RevenueCat..."
	@rm -rf $(ANDROID_OUTPUT_DIR)/$(ANDROID_MODULE)
	@rm -rf $(ANDROID_OUTPUT_DIR)/$(ANDROID_UI_MODULE)
	@if [ -d "$(ANDROID_SOURCE_DIR)" ]; then \
		(cd $(ANDROID_SOURCE_DIR) && ./gradlew clean); \
	fi
	@if [ -d "$(ANDROID_UI_SOURCE_DIR)" ]; then \
		(cd $(ANDROID_UI_SOURCE_DIR) && ./gradlew clean); \
	fi
	@echo ""
	@echo "====================================================================="
	@echo "✓ Clean complete!"
	@echo "====================================================================="

clean-godot:
	@echo "====================================================================="
	@echo "Removing Godot source..."
	@echo "====================================================================="
	@echo ""
	@if [ -d "$(GODOT_DIR)" ]; then \
		echo "→ Removing Godot directory..."; \
		rm -rf $(GODOT_DIR); \
		echo "  ✓ Godot source removed"; \
	else \
		echo "  • Godot directory does not exist"; \
	fi
	@echo ""
	@echo "====================================================================="
	@echo "✓ Done!"
	@echo "====================================================================="
