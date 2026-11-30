#!/usr/bin/env python3
"""Generate AniOS.xcodeproj from the source tree.

The project is intentionally generated: file references, groups and build
phases are derived from disk, so adding a Swift file never requires editing
project.pbxproj by hand. Run from anywhere:

    python3 AniOS/tools/generate_xcodeproj.py
"""

import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJECT_DIR = os.path.join(ROOT, "AniOS.xcodeproj")
APP_NAME = "AniOS"
APP_SOURCE_DIR = "AniOS"
TEST_SOURCE_DIR = "AniOSTests"
BUNDLE_ID = "com.anipm.anios"
BETA_BUNDLE_ID = "com.anipm.anios.beta"
BETA_DISPLAY_NAME = "AniOS Beta"
STABLE_MARKETING_VERSION = "2.2"
STABLE_BUILD_NUMBER = "4"
BETA_MARKETING_VERSION = "2.1"
BETA_BUILD_NUMBER = "3"
DEPLOYMENT_TARGET = "17.0"


def oid(key: str) -> str:
    return hashlib.md5(key.encode("utf-8")).hexdigest()[:24].upper()


def swift_files(directory: str):
    found = []
    base = os.path.join(ROOT, directory)
    for current, _dirs, files in os.walk(base):
        for name in sorted(files):
            # Skip macOS AppleDouble metadata (._foo.swift) on non-native volumes.
            if name.endswith(".swift") and not name.startswith("._"):
                full = os.path.join(current, name)
                found.append(os.path.relpath(full, ROOT).replace(os.sep, "/"))
    return sorted(found)


APP_FILES = swift_files(APP_SOURCE_DIR)
TEST_FILES = swift_files(TEST_SOURCE_DIR)
ASSETS = f"{APP_SOURCE_DIR}/Resources/Assets.xcassets"

APP_TARGET = oid("target:app")
TEST_TARGET = oid("target:tests")
PROJECT = oid("project")
MAIN_GROUP = oid("group:main")
PRODUCTS_GROUP = oid("group:products")
APP_PRODUCT = oid("product:app")
TEST_PRODUCT = oid("product:tests")

APP_SOURCES_PHASE = oid("phase:sources:app")
APP_FRAMEWORKS_PHASE = oid("phase:frameworks:app")
APP_RESOURCES_PHASE = oid("phase:resources:app")
TEST_SOURCES_PHASE = oid("phase:sources:tests")
TEST_FRAMEWORKS_PHASE = oid("phase:frameworks:tests")

APP_CONFIG_LIST = oid("configlist:app")
TEST_CONFIG_LIST = oid("configlist:tests")
PROJECT_CONFIG_LIST = oid("configlist:project")


def file_ref(path: str) -> str:
    return oid("file:" + path)


def build_file(path: str, target: str) -> str:
    return oid("build:" + target + ":" + path)


# ---------------------------------------------------------------- groups

GROUP_FILES: dict[str, list[str]] = {}
GROUP_DIRS: dict[str, set[str]] = {}
GROUP_IDS: dict[str, str] = {}


def group_id(path: str) -> str:
    if path not in GROUP_IDS:
        GROUP_IDS[path] = MAIN_GROUP if path == "" else oid("group:" + path)
    return GROUP_IDS[path]


for path in APP_FILES + TEST_FILES + [ASSETS]:
    directory = os.path.dirname(path)
    GROUP_FILES.setdefault(directory, []).append(path)
    while directory:
        parent = os.path.dirname(directory)
        GROUP_DIRS.setdefault(parent, set()).add(directory)
        directory = parent
group_id("")


def group_block(path: str, label: str) -> str:
    children = []
    for child_dir in sorted(GROUP_DIRS.get(path, set())):
        children.append(f"\t\t\t\t{group_id(child_dir)} /* {os.path.basename(child_dir)} */,")
    for child_file in sorted(GROUP_FILES.get(path, [])):
        children.append(f"\t\t\t\t{file_ref(child_file)} /* {os.path.basename(child_file)} */,")
    child_lines = "\n".join(children)
    if path == "":
        child_lines = (
            f"\t\t\t\t{group_id(APP_SOURCE_DIR)} /* {APP_SOURCE_DIR} */,\n"
            f"\t\t\t\t{group_id(TEST_SOURCE_DIR)} /* {TEST_SOURCE_DIR} */,\n"
            f"\t\t\t\t{PRODUCTS_GROUP} /* Products */,"
        )
        return (
            f"\t\t{MAIN_GROUP} = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
            f"{child_lines}\n\t\t\t);\n\t\t\tsourceTree = \"<group>\";\n\t\t}};"
        )
    return (
        f"\t\t{group_id(path)} /* {label} */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
        f"{child_lines}\n\t\t\t);\n\t\t\tpath = {os.path.basename(path)};\n"
        f"\t\t\tsourceTree = \"<group>\";\n\t\t}};"
    )


# ---------------------------------------------------------------- emit

build_files = []
file_refs = []

for path in APP_FILES:
    build_files.append(
        f"\t\t{build_file(path, 'app')} /* {os.path.basename(path)} in Sources */ = "
        f"{{isa = PBXBuildFile; fileRef = {file_ref(path)} /* {os.path.basename(path)} */; }};"
    )
    file_refs.append(
        f"\t\t{file_ref(path)} /* {os.path.basename(path)} */ = {{isa = PBXFileReference; "
        f"lastKnownFileType = sourcecode.swift; path = {os.path.basename(path)}; sourceTree = \"<group>\"; }};"
    )

for path in TEST_FILES:
    build_files.append(
        f"\t\t{build_file(path, 'tests')} /* {os.path.basename(path)} in Sources */ = "
        f"{{isa = PBXBuildFile; fileRef = {file_ref(path)} /* {os.path.basename(path)} */; }};"
    )
    file_refs.append(
        f"\t\t{file_ref(path)} /* {os.path.basename(path)} */ = {{isa = PBXFileReference; "
        f"lastKnownFileType = sourcecode.swift; path = {os.path.basename(path)}; sourceTree = \"<group>\"; }};"
    )

assets_ref = (
    f"\t\t{file_ref(ASSETS)} /* Assets.xcassets */ = {{isa = PBXFileReference; "
    f"lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = \"<group>\"; }};"
)
build_files.append(
    f"\t\t{build_file(ASSETS, 'app')} /* Assets.xcassets in Resources */ = "
    f"{{isa = PBXBuildFile; fileRef = {file_ref(ASSETS)} /* Assets.xcassets */; }};"
)

app_sources = "\n".join(
    f"\t\t\t\t{build_file(p, 'app')} /* {os.path.basename(p)} in Sources */," for p in APP_FILES
)
app_resources = f"\t\t\t\t{build_file(ASSETS, 'app')} /* Assets.xcassets in Resources */,"
test_sources = "\n".join(
    f"\t\t\t\t{build_file(p, 'tests')} /* {os.path.basename(p)} in Sources */," for p in TEST_FILES
)

all_group_paths = sorted(path for path in (set(GROUP_DIRS) | set(GROUP_FILES)) if path)
groups = "\n".join(
    group_block(path, os.path.basename(path) or "main")
    for path in [""] + all_group_paths
)

project = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{os.linesep.join(sorted(build_files))}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
		{oid("proxy")} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {PROJECT} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {APP_TARGET};
			remoteInfo = {APP_NAME};
		}};
/* End PBXContainerItemProxy section */

/* Begin PBXFileReference section */
{os.linesep.join(sorted(file_refs))}
{assets_ref}
		{APP_PRODUCT} /* {APP_NAME}.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {APP_NAME}.app; sourceTree = BUILT_PRODUCTS_DIR; }};
		{TEST_PRODUCT} /* {APP_NAME}Tests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = {APP_NAME}Tests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{APP_FRAMEWORKS_PHASE} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{TEST_FRAMEWORKS_PHASE} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
{groups}
		{PRODUCTS_GROUP} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{APP_PRODUCT} /* {APP_NAME}.app */,
				{TEST_PRODUCT} /* {APP_NAME}Tests.xctest */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{APP_TARGET} /* {APP_NAME} */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {APP_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "{APP_NAME}" */;
			buildPhases = (
				{APP_SOURCES_PHASE} /* Sources */,
				{APP_FRAMEWORKS_PHASE} /* Frameworks */,
				{APP_RESOURCES_PHASE} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = {APP_NAME};
			productName = {APP_NAME};
			productReference = {APP_PRODUCT} /* {APP_NAME}.app */;
			productType = "com.apple.product-type.application";
		}};
		{TEST_TARGET} /* {APP_NAME}Tests */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {TEST_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "{APP_NAME}Tests" */;
			buildPhases = (
				{TEST_SOURCES_PHASE} /* Sources */,
				{TEST_FRAMEWORKS_PHASE} /* Frameworks */,
			);
			buildRules = (
			);
			dependencies = (
				{oid("dependency")} /* PBXTargetDependency */,
			);
			name = {APP_NAME}Tests;
			productName = {APP_NAME}Tests;
			productReference = {TEST_PRODUCT} /* {APP_NAME}Tests.xctest */;
			productType = "com.apple.product-type.bundle.unit-test";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{PROJECT} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 2600;
				LastUpgradeCheck = 2600;
				TargetAttributes = {{
					{APP_TARGET} = {{
						CreatedOnToolsVersion = 26.0;
					}};
					{TEST_TARGET} = {{
						CreatedOnToolsVersion = 26.0;
						TestTargetID = {APP_TARGET};
					}};
				}};
			}};
			buildConfigurationList = {PROJECT_CONFIG_LIST} /* Build configuration list for PBXProject "{APP_NAME}" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = {MAIN_GROUP};
			productRefGroup = {PRODUCTS_GROUP} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{APP_TARGET} /* {APP_NAME} */,
				{TEST_TARGET} /* {APP_NAME}Tests */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{APP_RESOURCES_PHASE} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{app_resources}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{APP_SOURCES_PHASE} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{app_sources}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{TEST_SOURCES_PHASE} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{test_sources}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
		{oid("dependency")} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {APP_TARGET} /* {APP_NAME} */;
			targetProxy = {oid("proxy")} /* PBXContainerItemProxy */;
		}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
		{oid("config:project:debug")} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_TESTABILITY = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_DYNAMIC_NO_PIC = NO;
				GCC_NO_COMMON_BLOCKS = YES;
				GCC_OPTIMIZATION_LEVEL = 0;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"DEBUG=1",
					"$(inherited)",
				);
				IPHONEOS_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_VERSION = 5.0;
			}};
			name = Debug;
		}};
		{oid("config:project:release")} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_NO_COMMON_BLOCKS = YES;
				IPHONEOS_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};
				MTL_ENABLE_DEBUG_INFO = NO;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_OPTIMIZATION_LEVEL = "-O";
				SWIFT_VERSION = 5.0;
				VALIDATE_PRODUCT = YES;
			}};
			name = Release;
		}};
		{oid("config:project:beta")} /* Release-Beta */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_NO_COMMON_BLOCKS = YES;
				IPHONEOS_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};
				MTL_ENABLE_DEBUG_INFO = NO;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_OPTIMIZATION_LEVEL = "-O";
				SWIFT_VERSION = 5.0;
				VALIDATE_PRODUCT = YES;
			}};
			name = Release-Beta;
		}};
		{oid("config:app:debug")} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				SDKROOT = auto;
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx";
				SUPPORTS_MACCATALYST = NO;
				SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = NO;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = {STABLE_BUILD_NUMBER};
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_CFBundleDisplayName = Ani;
				INFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.entertainment";
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				INFOPLIST_KEY_UIStatusBarStyle = UIStatusBarStyleDefault;
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				MARKETING_VERSION = {STABLE_MARKETING_VERSION};
				PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Debug;
		}};
		{oid("config:app:release")} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				SDKROOT = auto;
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx";
				SUPPORTS_MACCATALYST = NO;
				SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = NO;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = {STABLE_BUILD_NUMBER};
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_CFBundleDisplayName = Ani;
				INFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.entertainment";
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				INFOPLIST_KEY_UIStatusBarStyle = UIStatusBarStyleDefault;
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				MARKETING_VERSION = {STABLE_MARKETING_VERSION};
				PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Release;
		}};
		{oid("config:app:beta")} /* Release-Beta */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIconBeta;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				SDKROOT = auto;
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx";
				SUPPORTS_MACCATALYST = NO;
				SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = NO;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = {BETA_BUILD_NUMBER};
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_CFBundleDisplayName = "{BETA_DISPLAY_NAME}";
				INFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.entertainment";
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				INFOPLIST_KEY_UIStatusBarStyle = UIStatusBarStyleDefault;
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				MARKETING_VERSION = {BETA_MARKETING_VERSION};
				PRODUCT_BUNDLE_IDENTIFIER = {BETA_BUNDLE_ID};
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "BETA $(inherited)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Release-Beta;
		}};
		{oid("config:tests:debug")} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID}.tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = NO;
				TARGETED_DEVICE_FAMILY = "1,2";
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/{APP_NAME}.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/{APP_NAME}";
			}};
			name = Debug;
		}};
		{oid("config:tests:release")} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID}.tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = NO;
				TARGETED_DEVICE_FAMILY = "1,2";
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/{APP_NAME}.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/{APP_NAME}";
			}};
			name = Release;
		}};
		{oid("config:tests:beta")} /* Release-Beta */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = {BETA_BUNDLE_ID}.tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = NO;
				TARGETED_DEVICE_FAMILY = "1,2";
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/{APP_NAME}.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/{APP_NAME}";
			}};
			name = Release-Beta;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{APP_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "{APP_NAME}" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{oid("config:app:debug")} /* Debug */,
				{oid("config:app:release")} /* Release */,
				{oid("config:app:beta")} /* Release-Beta */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{TEST_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "{APP_NAME}Tests" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{oid("config:tests:debug")} /* Debug */,
				{oid("config:tests:release")} /* Release */,
				{oid("config:tests:beta")} /* Release-Beta */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{PROJECT_CONFIG_LIST} /* Build configuration list for PBXProject "{APP_NAME}" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{oid("config:project:debug")} /* Debug */,
				{oid("config:project:release")} /* Release */,
				{oid("config:project:beta")} /* Release-Beta */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */
	}};
	rootObject = {PROJECT} /* Project object */;
}}
"""

SCHEME = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "2600" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{APP_TARGET}"
               BuildableName = "{APP_NAME}.app"
               BlueprintName = "{APP_NAME}"
               ReferencedContainer = "container:{APP_NAME}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{TEST_TARGET}"
               BuildableName = "{APP_NAME}Tests.xctest"
               BlueprintName = "{APP_NAME}Tests"
               ReferencedContainer = "container:{APP_NAME}.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{APP_TARGET}"
            BuildableName = "{APP_NAME}.app"
            BlueprintName = "{APP_NAME}"
            ReferencedContainer = "container:{APP_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{APP_TARGET}"
            BuildableName = "{APP_NAME}.app"
            BlueprintName = "{APP_NAME}"
            ReferencedContainer = "container:{APP_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug"/>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES"/>
</Scheme>
"""


def main():
    os.makedirs(os.path.join(PROJECT_DIR, "xcshareddata", "xcschemes"), exist_ok=True)
    os.makedirs(os.path.join(PROJECT_DIR, "project.xcworkspace"), exist_ok=True)

    with open(os.path.join(PROJECT_DIR, "project.pbxproj"), "w", encoding="utf-8") as handle:
        handle.write(project)

    with open(os.path.join(PROJECT_DIR, "project.xcworkspace", "contents.xcworkspacedata"),
              "w", encoding="utf-8") as handle:
        handle.write(
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            '<Workspace version = "1.0">\n'
            '   <FileRef location = "self:">\n'
            "   </FileRef>\n"
            "</Workspace>\n"
        )

    with open(os.path.join(PROJECT_DIR, "xcshareddata", "xcschemes", f"{APP_NAME}.xcscheme"),
              "w", encoding="utf-8") as handle:
        handle.write(SCHEME)

    print(f"{len(APP_FILES)} app sources, {len(TEST_FILES)} test sources")
    print(f"wrote {os.path.relpath(PROJECT_DIR, ROOT)}")


if __name__ == "__main__":
    main()
