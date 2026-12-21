#!/usr/bin/env python3
"""
Generates a clean, Apple Silicon-only (arm64), Swift 6 Xcode project (`MacRay.xcodeproj`)
with:
  - Target `MacRayCore` (static library, zero dynamic framework overhead)
  - Target `MacRay` (macOS .app bundle linking MacRayCore, Resources/Localizable.xcstrings, Info.plist)
  - Target `MacRayTests` (XCTest / Swift Testing bundle linking MacRayCore for fast headless `xcodebuild test`)
  - Shared Xcode scheme `MacRay.xcscheme`
"""
import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJ_DIR = os.path.join(ROOT, "MacRay.xcodeproj")
SCHEME_DIR = os.path.join(PROJ_DIR, "xcshareddata", "xcschemes")
os.makedirs(SCHEME_DIR, exist_ok=True)


def uid(name: str) -> str:
    return hashlib.sha1(name.encode("utf-8")).hexdigest()[:24].upper()


CORE_SOURCES = sorted([
    "Sources/MacRayCore/Config/AppDonationConfig.swift",
    "Sources/MacRayCore/Config/AppUpdateConfig.swift",
    "Sources/MacRayCore/Localization/MacRayLocalizer.swift",
    "Sources/MacRayCore/Localization/LocalizedStringCatalog.swift",
    "Sources/MacRayCore/Models/MacRaySettings.swift",
    "Sources/MacRayCore/Services/ClipboardService.swift",
    "Sources/MacRayCore/Services/DictionaryStore.swift",
    "Sources/MacRayCore/Services/ErrorLogService.swift",
    "Sources/MacRayCore/Services/EventTapService.swift",
    "Sources/MacRayCore/Services/GeminiTranslationService.swift",
    "Sources/MacRayCore/Services/InlineSelectionReplacer.swift",
    "Sources/MacRayCore/Services/KeyboardLayoutMapper.swift",
    "Sources/MacRayCore/Services/KeychainStore.swift",
    "Sources/MacRayCore/Services/OpenAICompatibleTranslationService.swift",
    "Sources/MacRayCore/Services/PerAppLayoutService.swift",
    "Sources/MacRayCore/Services/PermissionsService.swift",
    "Sources/MacRayCore/Services/SecureInputGuard.swift",
    "Sources/MacRayCore/Services/SelfUpdateInstaller.swift",
    "Sources/MacRayCore/Services/SettingsStore.swift",
    "Sources/MacRayCore/Services/TextTransformEngine.swift",
    "Sources/MacRayCore/Services/TranslationHistoryStore.swift",
    "Sources/MacRayCore/Services/TranslationRouterService.swift",
    "Sources/MacRayCore/Services/TranslatorLanguageLogic.swift",
    "Sources/MacRayCore/Services/TranslatorSpellHelper.swift",
    "Sources/MacRayCore/Services/UpdateService.swift",
])

APP_SOURCES = sorted([
    "Sources/MacRayApp/MacRayApp.swift",
    "Sources/MacRayApp/State/MacRayAppState.swift",
    "Sources/MacRayApp/UI/FloatingOverlays.swift",
    "Sources/MacRayApp/UI/HapticFeedback.swift",
    "Sources/MacRayApp/UI/InlineSelectionBarPanel.swift",
    "Sources/MacRayApp/UI/LiquidGlassComponents.swift",
    "Sources/MacRayApp/UI/LiquidGlassDesignSystem.swift",
    "Sources/MacRayApp/UI/MacRayButtonStyles.swift",
    "Sources/MacRayApp/UI/MenuBarPopoverView.swift",
    "Sources/MacRayApp/UI/SettingsSectionsViews.swift",
    "Sources/MacRayApp/UI/SpellCheckingTextView.swift",
    "Sources/MacRayApp/UI/ThemeShellViews.swift",
])

TEST_SOURCES = sorted([
    "Tests/MacRayTests/MacRayCoreTests.swift",
])

RESOURCES = [
    "Resources/Assets.xcassets",
    "Resources/Localizable.xcstrings",
]

AUX_FILES = [
    "Resources/Info.plist",
    "Resources/MacRay.entitlements",
]

# Verify all paths exist
for p in CORE_SOURCES + APP_SOURCES + TEST_SOURCES + RESOURCES + AUX_FILES:
    full = os.path.join(ROOT, p)
    assert os.path.exists(full), f"Missing file: {full}"

# Build file references and build files
file_refs = {}
build_files = {}

for path in CORE_SOURCES + APP_SOURCES + TEST_SOURCES + RESOURCES + AUX_FILES:
    file_refs[path] = uid("fileref:" + path)

for path in CORE_SOURCES:
    build_files[("core", path)] = uid("buildfile:core:" + path)
for path in APP_SOURCES:
    build_files[("app", path)] = uid("buildfile:app:" + path)
for path in RESOURCES:
    build_files[("app_res", path)] = uid("buildfile:app_res:" + path)
for path in TEST_SOURCES:
    build_files[("test", path)] = uid("buildfile:test:" + path)

# Product file refs
CORE_PRODUCT_REF = uid("product:libMacRayDesktopKit.a")
APP_PRODUCT_REF = uid("product:MacRay.app")
TEST_PRODUCT_REF = uid("product:MacRayTests.xctest")

# Local Swift Package ../MacRayCore
SPM_PKG_REF = uid("spm:local:MacRayCore")
SPM_PKG_PROD_DEP = uid("spm:prod:MacRayCore")
LINK_SPM_FOR_APP = uid("link:spm:MacRayCore:app")
LINK_SPM_FOR_TESTS = uid("link:spm:MacRayCore:tests")

# Link build files for MacRayDesktopKit.a
LINK_CORE_FOR_APP = uid("link:core:app")
LINK_CORE_FOR_TESTS = uid("link:core:tests")

# Targets
CORE_TARGET = uid("target:MacRayDesktopKit")
APP_TARGET = uid("target:MacRay")
TEST_TARGET = uid("target:MacRayTests")

# Dependencies
DEP_APP_CORE = uid("dep:app->core")
PROXY_APP_CORE = uid("proxy:app->core")
DEP_TEST_CORE = uid("dep:test->core")
PROXY_TEST_CORE = uid("proxy:test->core")
DEP_TEST_APP = uid("dep:test->app")
PROXY_TEST_APP = uid("proxy:test->app")

# Build phases
CORE_SOURCES_PHASE = uid("phase:core:sources")
APP_SOURCES_PHASE = uid("phase:app:sources")
APP_FRAMEWORKS_PHASE = uid("phase:app:frameworks")
APP_RESOURCES_PHASE = uid("phase:app:resources")
TEST_SOURCES_PHASE = uid("phase:test:sources")
TEST_FRAMEWORKS_PHASE = uid("phase:test:frameworks")

# Groups
ROOT_GROUP = uid("group:root")
PRODUCTS_GROUP = uid("group:products")
CORE_GROUP = uid("group:core")
APP_GROUP = uid("group:app")
TEST_GROUP = uid("group:tests")
RES_GROUP = uid("group:resources")

# Configs
PROJECT_ID = uid("project:MacRay")
PROJ_CONF_LIST = uid("conflist:project")
PROJ_DEBUG = uid("conf:project:debug")
PROJ_RELEASE = uid("conf:project:release")

CORE_CONF_LIST = uid("conflist:core")
CORE_DEBUG = uid("conf:core:debug")
CORE_RELEASE = uid("conf:core:release")

APP_CONF_LIST = uid("conflist:app")
APP_DEBUG = uid("conf:app:debug")
APP_RELEASE = uid("conf:app:release")

TEST_CONF_LIST = uid("conflist:test")
TEST_DEBUG = uid("conf:test:debug")
TEST_RELEASE = uid("conf:test:release")


def file_type_for(path: str) -> str:
    if path.endswith(".swift"):
        return "sourcecode.swift"
    if path.endswith(".xcassets"):
        return "folder.assetcatalog"
    if path.endswith(".xcstrings"):
        return "text.json.xcstrings"
    if path.endswith(".plist"):
        return "text.plist.xml"
    if path.endswith(".entitlements"):
        return "text.plist.entitlements"
    return "text"


lines = []
lines.append("// !$*UTF8*$!")
lines.append("{")
lines.append("\tarchiveVersion = 1;")
lines.append("\tclasses = {};")
lines.append("\tobjectVersion = 56;")
lines.append("\tobjects = {")

# PBXBuildFile
lines.append("/* Begin PBXBuildFile section */")
for (kind, path), bf_id in build_files.items():
    lines.append(f"\t\t{bf_id} /* {os.path.basename(path)} */ = {{isa = PBXBuildFile; fileRef = {file_refs[path]} /* {path} */; }};")
lines.append(f"\t\t{LINK_CORE_FOR_APP} /* libMacRayDesktopKit.a in Frameworks */ = {{isa = PBXBuildFile; fileRef = {CORE_PRODUCT_REF} /* libMacRayDesktopKit.a */; }};")
lines.append(f"\t\t{LINK_CORE_FOR_TESTS} /* libMacRayDesktopKit.a in Frameworks */ = {{isa = PBXBuildFile; fileRef = {CORE_PRODUCT_REF} /* libMacRayDesktopKit.a */; }};")
lines.append(f"\t\t{LINK_SPM_FOR_APP} /* MacRayCore in Frameworks */ = {{isa = PBXBuildFile; productRef = {SPM_PKG_PROD_DEP} /* MacRayCore */; }};")
lines.append(f"\t\t{LINK_SPM_FOR_TESTS} /* MacRayCore in Frameworks */ = {{isa = PBXBuildFile; productRef = {SPM_PKG_PROD_DEP} /* MacRayCore */; }};")
lines.append("/* End PBXBuildFile section */")

# PBXContainerItemProxy
lines.append("/* Begin PBXContainerItemProxy section */")
for proxy_id, remote_id, remote_name in [
    (PROXY_APP_CORE, CORE_TARGET, "MacRayDesktopKit"),
    (PROXY_TEST_CORE, CORE_TARGET, "MacRayDesktopKit"),
    (PROXY_TEST_APP, APP_TARGET, "MacRay"),
]:
    lines.append(f"\t\t{proxy_id} /* PBXContainerItemProxy */ = {{")
    lines.append("\t\t\tisa = PBXContainerItemProxy;")
    lines.append(f"\t\t\tcontainerPortal = {PROJECT_ID} /* Project object */;")
    lines.append("\t\t\tproxyType = 1;")
    lines.append(f"\t\t\tremoteGlobalIDString = {remote_id};")
    lines.append(f"\t\t\tremoteInfo = {remote_name};")
    lines.append("\t\t};")
lines.append("/* End PBXContainerItemProxy section */")

# PBXFileReference
lines.append("/* Begin PBXFileReference section */")
for path, ref_id in file_refs.items():
    ft = file_type_for(path)
    lines.append(f'\t\t{ref_id} /* {os.path.basename(path)} */ = {{isa = PBXFileReference; lastKnownFileType = {ft}; name = "{os.path.basename(path)}"; path = "{path}"; sourceTree = "<group>"; }};')
lines.append(f'\t\t{CORE_PRODUCT_REF} /* libMacRayDesktopKit.a */ = {{isa = PBXFileReference; explicitFileType = archive.ar; includeInIndex = 0; path = libMacRayDesktopKit.a; sourceTree = BUILT_PRODUCTS_DIR; }};')
lines.append(f'\t\t{APP_PRODUCT_REF} /* MacRay.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = MacRay.app; sourceTree = BUILT_PRODUCTS_DIR; }};')
lines.append(f'\t\t{TEST_PRODUCT_REF} /* MacRayTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = MacRayTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};')
lines.append("/* End PBXFileReference section */")

# PBXFrameworksBuildPhase
lines.append("/* Begin PBXFrameworksBuildPhase section */")
lines.append(f"\t\t{APP_FRAMEWORKS_PHASE} /* Frameworks */ = {{")
lines.append("\t\t\tisa = PBXFrameworksBuildPhase;")
lines.append("\t\t\tbuildActionMask = 2147483647;")
lines.append("\t\t\tfiles = (")
lines.append(f"\t\t\t\t{LINK_CORE_FOR_APP} /* libMacRayDesktopKit.a in Frameworks */,")
lines.append(f"\t\t\t\t{LINK_SPM_FOR_APP} /* MacRayCore in Frameworks */,")
lines.append("\t\t\t);")
lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
lines.append("\t\t};")
lines.append(f"\t\t{TEST_FRAMEWORKS_PHASE} /* Frameworks */ = {{")
lines.append("\t\t\tisa = PBXFrameworksBuildPhase;")
lines.append("\t\t\tbuildActionMask = 2147483647;")
lines.append("\t\t\tfiles = (")
lines.append(f"\t\t\t\t{LINK_CORE_FOR_TESTS} /* libMacRayDesktopKit.a in Frameworks */,")
lines.append(f"\t\t\t\t{LINK_SPM_FOR_TESTS} /* MacRayCore in Frameworks */,")
lines.append("\t\t\t);")
lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
lines.append("\t\t};")
lines.append("/* End PBXFrameworksBuildPhase section */")

# PBXGroup
lines.append("/* Begin PBXGroup section */")
lines.append(f"\t\t{ROOT_GROUP} = {{")
lines.append("\t\t\tisa = PBXGroup;")
lines.append("\t\t\tchildren = (")
lines.append(f"\t\t\t\t{CORE_GROUP} /* MacRayCore */,")
lines.append(f"\t\t\t\t{APP_GROUP} /* MacRayApp */,")
lines.append(f"\t\t\t\t{RES_GROUP} /* Resources */,")
lines.append(f"\t\t\t\t{TEST_GROUP} /* MacRayTests */,")
lines.append(f"\t\t\t\t{PRODUCTS_GROUP} /* Products */,")
lines.append("\t\t\t);")
lines.append('\t\t\tsourceTree = "<group>";')
lines.append("\t\t};")

for grp_id, grp_name, paths in [
    (CORE_GROUP, "MacRayCore", CORE_SOURCES),
    (APP_GROUP, "MacRayApp", APP_SOURCES),
    (RES_GROUP, "Resources", RESOURCES + AUX_FILES),
    (TEST_GROUP, "MacRayTests", TEST_SOURCES),
]:
    lines.append(f"\t\t{grp_id} /* {grp_name} */ = {{")
    lines.append("\t\t\tisa = PBXGroup;")
    lines.append("\t\t\tchildren = (")
    for p in paths:
        lines.append(f"\t\t\t\t{file_refs[p]} /* {os.path.basename(p)} */,")
    lines.append("\t\t\t);")
    lines.append(f'\t\t\tname = "{grp_name}";')
    lines.append('\t\t\tsourceTree = "<group>";')
    lines.append("\t\t};")

lines.append(f"\t\t{PRODUCTS_GROUP} /* Products */ = {{")
lines.append("\t\t\tisa = PBXGroup;")
lines.append("\t\t\tchildren = (")
lines.append(f"\t\t\t\t{CORE_PRODUCT_REF} /* libMacRayDesktopKit.a */,")
lines.append(f"\t\t\t\t{APP_PRODUCT_REF} /* MacRay.app */,")
lines.append(f"\t\t\t\t{TEST_PRODUCT_REF} /* MacRayTests.xctest */,")
lines.append("\t\t\t);")
lines.append("\t\t\tname = Products;")
lines.append('\t\t\tsourceTree = "<group>";')
lines.append("\t\t};")
lines.append("/* End PBXGroup section */")

# PBXNativeTarget
lines.append("/* Begin PBXNativeTarget section */")
# MacRayDesktopKit
lines.append(f"\t\t{CORE_TARGET} /* MacRayDesktopKit */ = {{")
lines.append("\t\t\tisa = PBXNativeTarget;")
lines.append(f"\t\t\tbuildConfigurationList = {CORE_CONF_LIST};")
lines.append("\t\t\tbuildPhases = (")
lines.append(f"\t\t\t\t{CORE_SOURCES_PHASE} /* Sources */,")
lines.append("\t\t\t);")
lines.append("\t\t\tbuildRules = ();")
lines.append("\t\t\tdependencies = ();")
lines.append(f"\t\t\tpackageProductDependencies = ({SPM_PKG_PROD_DEP} /* MacRayCore */,);")
lines.append("\t\t\tname = MacRayDesktopKit;")
lines.append("\t\t\tproductName = MacRayDesktopKit;")
lines.append(f"\t\t\tproductReference = {CORE_PRODUCT_REF} /* libMacRayDesktopKit.a */;")
lines.append('\t\t\tproductType = "com.apple.product-type.library.static";')
lines.append("\t\t};")
# MacRay App
lines.append(f"\t\t{APP_TARGET} /* MacRay */ = {{")
lines.append("\t\t\tisa = PBXNativeTarget;")
lines.append(f"\t\t\tbuildConfigurationList = {APP_CONF_LIST};")
lines.append("\t\t\tbuildPhases = (")
lines.append(f"\t\t\t\t{APP_SOURCES_PHASE} /* Sources */,")
lines.append(f"\t\t\t\t{APP_FRAMEWORKS_PHASE} /* Frameworks */,")
lines.append(f"\t\t\t\t{APP_RESOURCES_PHASE} /* Resources */,")
lines.append("\t\t\t);")
lines.append("\t\t\tbuildRules = ();")
lines.append("\t\t\tdependencies = (")
lines.append(f"\t\t\t\t{DEP_APP_CORE} /* PBXTargetDependency */,")
lines.append("\t\t\t);")
lines.append(f"\t\t\tpackageProductDependencies = ({SPM_PKG_PROD_DEP} /* MacRayCore */,);")
lines.append("\t\t\tname = MacRay;")
lines.append("\t\t\tproductName = MacRay;")
lines.append(f"\t\t\tproductReference = {APP_PRODUCT_REF} /* MacRay.app */;")
lines.append('\t\t\tproductType = "com.apple.product-type.application";')
lines.append("\t\t};")
# MacRayTests
lines.append(f"\t\t{TEST_TARGET} /* MacRayTests */ = {{")
lines.append("\t\t\tisa = PBXNativeTarget;")
lines.append(f"\t\t\tbuildConfigurationList = {TEST_CONF_LIST};")
lines.append("\t\t\tbuildPhases = (")
lines.append(f"\t\t\t\t{TEST_SOURCES_PHASE} /* Sources */,")
lines.append(f"\t\t\t\t{TEST_FRAMEWORKS_PHASE} /* Frameworks */,")
lines.append("\t\t\t);")
lines.append("\t\t\tbuildRules = ();")
lines.append("\t\t\tdependencies = (")
lines.append(f"\t\t\t\t{DEP_TEST_CORE} /* PBXTargetDependency */,")
lines.append(f"\t\t\t\t{DEP_TEST_APP} /* PBXTargetDependency */,")
lines.append("\t\t\t);")
lines.append(f"\t\t\tpackageProductDependencies = ({SPM_PKG_PROD_DEP} /* MacRayCore */,);")
lines.append("\t\t\tname = MacRayTests;")
lines.append("\t\t\tproductName = MacRayTests;")
lines.append(f"\t\t\tproductReference = {TEST_PRODUCT_REF} /* MacRayTests.xctest */;")
lines.append('\t\t\tproductType = "com.apple.product-type.bundle.unit-test";')
lines.append("\t\t};")
lines.append("/* End PBXNativeTarget section */")

# PBXProject
lines.append("/* Begin PBXProject section */")
lines.append(f"\t\t{PROJECT_ID} /* Project object */ = {{")
lines.append("\t\t\tisa = PBXProject;")
lines.append("\t\t\tattributes = {")
lines.append("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
lines.append("\t\t\t\tLastSwiftUpdateCheck = 2700;")
lines.append("\t\t\t\tLastUpgradeCheck = 2700;")
lines.append("\t\t\t};")
lines.append(f"\t\t\tbuildConfigurationList = {PROJ_CONF_LIST};")
lines.append('\t\t\tcompatibilityVersion = "Xcode 15.0";')
lines.append("\t\t\tdevelopmentRegion = en;")
lines.append("\t\t\thasScannedForEncodings = 0;")
lines.append("\t\t\tknownRegions = (en, ru, th, de, fr, es, \"zh-Hans\", ja, kk, uk, tr, pt, it, ko, pl, ar, Base);")
lines.append(f"\t\t\tmainGroup = {ROOT_GROUP};")
lines.append(f"\t\t\tproductRefGroup = {PRODUCTS_GROUP} /* Products */;")
lines.append('\t\t\tprojectDirPath = "";')
lines.append('\t\t\tprojectRoot = "";')
lines.append("\t\t\tpackageReferences = (")
lines.append(f"\t\t\t\t{SPM_PKG_REF} /* XCLocalSwiftPackageReference \"../MacRayCore\" */,")
lines.append("\t\t\t);")
lines.append("\t\t\ttargets = (")
lines.append(f"\t\t\t\t{CORE_TARGET} /* MacRayDesktopKit */,")
lines.append(f"\t\t\t\t{APP_TARGET} /* MacRay */,")
lines.append(f"\t\t\t\t{TEST_TARGET} /* MacRayTests */,")
lines.append("\t\t\t);")
lines.append("\t\t};")
lines.append("/* End PBXProject section */")

lines.append("/* Begin XCLocalSwiftPackageReference section */")
lines.append(f"\t\t{SPM_PKG_REF} /* XCLocalSwiftPackageReference \"../MacRayCore\" */ = {{")
lines.append("\t\t\tisa = XCLocalSwiftPackageReference;")
lines.append("\t\t\trelativePath = ../MacRayCore;")
lines.append("\t\t};")
lines.append("/* End XCLocalSwiftPackageReference section */")

lines.append("/* Begin XCSwiftPackageProductDependency section */")
lines.append(f"\t\t{SPM_PKG_PROD_DEP} /* MacRayCore */ = {{")
lines.append("\t\t\tisa = XCSwiftPackageProductDependency;")
lines.append(f"\t\t\tpackage = {SPM_PKG_REF} /* XCLocalSwiftPackageReference \"../MacRayCore\" */;")
lines.append("\t\t\tproductName = MacRayCore;")
lines.append("\t\t};")
lines.append("/* End XCSwiftPackageProductDependency section */")

# PBXResourcesBuildPhase
lines.append("/* Begin PBXResourcesBuildPhase section */")
lines.append(f"\t\t{APP_RESOURCES_PHASE} /* Resources */ = {{")
lines.append("\t\t\tisa = PBXResourcesBuildPhase;")
lines.append("\t\t\tbuildActionMask = 2147483647;")
lines.append("\t\t\tfiles = (")
for path in RESOURCES:
    lines.append(f"\t\t\t\t{build_files[('app_res', path)]} /* {os.path.basename(path)} */,")
lines.append("\t\t\t);")
lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
lines.append("\t\t};")
lines.append("/* End PBXResourcesBuildPhase section */")

# PBXSourcesBuildPhase
lines.append("/* Begin PBXSourcesBuildPhase section */")
for phase_id, kind, paths in [
    (CORE_SOURCES_PHASE, "core", CORE_SOURCES),
    (APP_SOURCES_PHASE, "app", APP_SOURCES),
    (TEST_SOURCES_PHASE, "test", TEST_SOURCES),
]:
    lines.append(f"\t\t{phase_id} /* Sources */ = {{")
    lines.append("\t\t\tisa = PBXSourcesBuildPhase;")
    lines.append("\t\t\tbuildActionMask = 2147483647;")
    lines.append("\t\t\tfiles = (")
    for p in paths:
        lines.append(f"\t\t\t\t{build_files[(kind, p)]} /* {os.path.basename(p)} */,")
    lines.append("\t\t\t);")
    lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    lines.append("\t\t};")
lines.append("/* End PBXSourcesBuildPhase section */")

# PBXTargetDependency
lines.append("/* Begin PBXTargetDependency section */")
for dep_id, target_id, proxy_id in [
    (DEP_APP_CORE, CORE_TARGET, PROXY_APP_CORE),
    (DEP_TEST_CORE, CORE_TARGET, PROXY_TEST_CORE),
    (DEP_TEST_APP, APP_TARGET, PROXY_TEST_APP),
]:
    lines.append(f"\t\t{dep_id} /* PBXTargetDependency */ = {{")
    lines.append("\t\t\tisa = PBXTargetDependency;")
    lines.append(f"\t\t\ttarget = {target_id};")
    lines.append(f"\t\t\ttargetProxy = {proxy_id};")
    lines.append("\t\t};")
lines.append("/* End PBXTargetDependency section */")

# XCBuildConfiguration
COMMON_PROJECT_SETTINGS = """\
				ARCHS = arm64;
				CLANG_ENABLE_MODULES = YES;
				CODE_SIGN_STYLE = Automatic;
				ENABLE_HARDENED_RUNTIME = YES;
				MACOSX_DEPLOYMENT_TARGET = 26.0;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = macosx;
				SWIFT_STRICT_CONCURRENCY = complete;
				SWIFT_VERSION = 6.0;"""

lines.append("/* Begin XCBuildConfiguration section */")
# Project Debug/Release
for conf_id, name, opt, debug_sym in [
    (PROJ_DEBUG, "Debug", "-Onone", "dwarf"),
    (PROJ_RELEASE, "Release", "-O", "dwarf-with-dsym"),
]:
    lines.append(f"\t\t{conf_id} /* {name} */ = {{")
    lines.append("\t\t\tisa = XCBuildConfiguration;")
    lines.append("\t\t\tbuildSettings = {")
    lines.append(COMMON_PROJECT_SETTINGS)
    lines.append(f"\t\t\t\tDEBUG_INFORMATION_FORMAT = \"{debug_sym}\";")
    lines.append(f"\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"{opt}\";")
    lines.append("\t\t\t};")
    lines.append(f"\t\t\tname = {name};")
    lines.append("\t\t};")

# Core Debug/Release
for conf_id, name in [(CORE_DEBUG, "Debug"), (CORE_RELEASE, "Release")]:
    lines.append(f"\t\t{conf_id} /* {name} */ = {{")
    lines.append("\t\t\tisa = XCBuildConfiguration;")
    lines.append("\t\t\tbuildSettings = {")
    lines.append("\t\t\t\tARCHS = arm64;")
    lines.append("\t\t\t\tEXECUTABLE_PREFIX = lib;")
    lines.append("\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";")
    lines.append("\t\t\t\tSKIP_INSTALL = YES;")
    lines.append("\t\t\t};")
    lines.append(f"\t\t\tname = {name};")
    lines.append("\t\t};")

# App Debug/Release
for conf_id, name in [(APP_DEBUG, "Debug"), (APP_RELEASE, "Release")]:
    lines.append(f"\t\t{conf_id} /* {name} */ = {{")
    lines.append("\t\t\tisa = XCBuildConfiguration;")
    lines.append("\t\t\tbuildSettings = {")
    lines.append("\t\t\t\tARCHS = arm64;")
    lines.append("\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;")
    lines.append("\t\t\t\tCODE_SIGN_ENTITLEMENTS = Resources/MacRay.entitlements;")
    lines.append("\t\t\t\tCODE_SIGN_IDENTITY = \"-\";")
    lines.append("\t\t\t\tCOMBINE_HIDPI_IMAGES = YES;")
    lines.append("\t\t\t\tCURRENT_PROJECT_VERSION = 49;")
    lines.append("\t\t\t\tINFOPLIST_FILE = Resources/Info.plist;")
    lines.append("\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (\"$(inherited)\", \"@executable_path/../Frameworks\");")
    lines.append("\t\t\t\tMARKETING_VERSION = 2.4.0;")
    lines.append("\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.kingkemal.macray;")
    lines.append("\t\t\t\tPRODUCT_NAME = MacRay;")
    lines.append("\t\t\t\tSTRING_CATALOG_GENERATE_SYMBOLS = NO;")
    lines.append("\t\t\t};")
    lines.append(f"\t\t\tname = {name};")
    lines.append("\t\t};")

# Test Debug/Release
for conf_id, name in [(TEST_DEBUG, "Debug"), (TEST_RELEASE, "Release")]:
    lines.append(f"\t\t{conf_id} /* {name} */ = {{")
    lines.append("\t\t\tisa = XCBuildConfiguration;")
    lines.append("\t\t\tbuildSettings = {")
    lines.append("\t\t\t\tARCHS = arm64;")
    lines.append("\t\t\t\tCODE_SIGN_IDENTITY = \"-\";")
    lines.append("\t\t\t\tGENERATE_INFOPLIST_FILE = YES;")
    lines.append("\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.kingkemal.macray.tests;")
    lines.append("\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";")
    lines.append("\t\t\t};")
    lines.append(f"\t\t\tname = {name};")
    lines.append("\t\t};")
lines.append("/* End XCBuildConfiguration section */")

# XCConfigurationList
lines.append("/* Begin XCConfigurationList section */")
for list_id, dbg, rel in [
    (PROJ_CONF_LIST, PROJ_DEBUG, PROJ_RELEASE),
    (CORE_CONF_LIST, CORE_DEBUG, CORE_RELEASE),
    (APP_CONF_LIST, APP_DEBUG, APP_RELEASE),
    (TEST_CONF_LIST, TEST_DEBUG, TEST_RELEASE),
]:
    lines.append(f"\t\t{list_id} = {{")
    lines.append("\t\t\tisa = XCConfigurationList;")
    lines.append("\t\t\tbuildConfigurations = (")
    lines.append(f"\t\t\t\t{dbg} /* Debug */,")
    lines.append(f"\t\t\t\t{rel} /* Release */,")
    lines.append("\t\t\t);")
    lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
    lines.append("\t\t\tdefaultConfigurationName = Release;")
    lines.append("\t\t};")
lines.append("/* End XCConfigurationList section */")

lines.append("\t};")
lines.append(f"\trootObject = {PROJECT_ID} /* Project object */;")
lines.append("}")

pbx_path = os.path.join(PROJ_DIR, "project.pbxproj")
with open(pbx_path, "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")

# Shared Scheme: MacRay.xcscheme
scheme_xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "2700" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{APP_TARGET}" BuildableName = "MacRay.app" BlueprintName = "MacRay" ReferencedContainer = "container:MacRay.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "NO" buildForProfiling = "NO" buildForArchiving = "NO" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{TEST_TARGET}" BuildableName = "MacRayTests.xctest" BlueprintName = "MacRayTests" ReferencedContainer = "container:MacRay.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference skipped = "NO">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{TEST_TARGET}" BuildableName = "MacRayTests.xctest" BlueprintName = "MacRayTests" ReferencedContainer = "container:MacRay.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{APP_TARGET}" BuildableName = "MacRay.app" BlueprintName = "MacRay" ReferencedContainer = "container:MacRay.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{APP_TARGET}" BuildableName = "MacRay.app" BlueprintName = "MacRay" ReferencedContainer = "container:MacRay.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""

with open(os.path.join(SCHEME_DIR, "MacRay.xcscheme"), "w", encoding="utf-8") as f:
    f.write(scheme_xml)

print("Generated MacRay.xcodeproj and MacRay.xcscheme successfully.")
