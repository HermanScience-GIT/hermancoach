"""Generate the standalone, dependency-free Xcode prototype project."""
from hashlib import sha1
from pathlib import Path
import json
import shutil

root = Path(__file__).resolve().parents[1]
app_dir = root / "HermanCoach"
project = root / "HermanCoach.xcodeproj"
project.mkdir(exist_ok=True)

def ref(name):
    return sha1(name.encode()).hexdigest()[:24].upper()

objects = []
def obj(name, body):
    objects.append(f"\t\t{ref(name)} = {{ {body} }};")

def ids(names):
    return ", ".join(ref(name) for name in names) + ("," if names else "")

sources = sorted(app_dir.glob("*.swift"))
app_children, builds = [], []
for source in sources:
    file_id, build_id = "file-" + source.name, "build-" + source.name
    obj(file_id, f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{source.name}"; sourceTree = "<group>";')
    obj(build_id, f"isa = PBXBuildFile; fileRef = {ref(file_id)};")
    app_children.append(file_id)
    builds.append(build_id)

resources = ["Assets.xcassets", "Fonts", "scoring.js", "PrivacyInfo.xcprivacy"]
for filename, kind in [("Assets.xcassets", "folder.assetcatalog"), ("Fonts", "folder"), ("scoring.js", "sourcecode.javascript"), ("PrivacyInfo.xcprivacy", "text.xml"), ("Info.plist", "text.plist.xml")]:
    obj("file-" + filename, f'isa = PBXFileReference; lastKnownFileType = {kind}; path = "{filename}"; sourceTree = "<group>";')
    app_children.append("file-" + filename)
for resource in resources:
    obj("build-" + resource, f'isa = PBXBuildFile; fileRef = {ref("file-" + resource)};')

obj("app", 'isa = PBXFileReference; explicitFileType = wrapper.application; path = HermanCoach.app; sourceTree = BUILT_PRODUCTS_DIR;')
obj("test-product", 'isa = PBXFileReference; explicitFileType = wrapper.cfbundle; path = HermanCoachUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR;')
obj("test-file", 'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = PrototypeFlowTests.swift; sourceTree = "<group>";')
obj("test-build", f'isa = PBXBuildFile; fileRef = {ref("test-file")};')
obj("app-group", f'isa = PBXGroup; children = ({ids(app_children)}); path = HermanCoach; sourceTree = "<group>";')
obj("test-group", f'isa = PBXGroup; children = ({ids(["test-file"])}); path = HermanCoachUITests; sourceTree = "<group>";')
obj("products", f'isa = PBXGroup; children = ({ids(["app", "test-product"])}); name = Products; sourceTree = "<group>";')
obj("main", f'isa = PBXGroup; children = ({ids(["app-group", "test-group", "products"])}); sourceTree = "<group>";')
obj("sources", f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({ids(builds)}); runOnlyForDeploymentPostprocessing = 0;')
obj("frameworks", 'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
obj("resources", f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({ids(["build-" + r for r in resources])}); runOnlyForDeploymentPostprocessing = 0;')
obj("test-sources", f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({ids(["test-build"])}); runOnlyForDeploymentPostprocessing = 0;')
obj("test-frameworks", 'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
obj("test-resources", 'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
obj("target-proxy", f'isa = PBXContainerItemProxy; containerPortal = {ref("project")}; proxyType = 1; remoteGlobalIDString = {ref("target")}; remoteInfo = HermanCoach;')
obj("dependency", f'isa = PBXTargetDependency; target = {ref("target")}; targetProxy = {ref("target-proxy")};')
obj("target", f'isa = PBXNativeTarget; buildConfigurationList = {ref("target-configs")}; buildPhases = ({ids(["sources", "frameworks", "resources"])}); buildRules = (); dependencies = (); name = HermanCoach; productName = HermanCoach; productReference = {ref("app")}; productType = "com.apple.product-type.application";')
obj("test-target", f'isa = PBXNativeTarget; buildConfigurationList = {ref("test-configs")}; buildPhases = ({ids(["test-sources", "test-frameworks", "test-resources"])}); buildRules = (); dependencies = ({ids(["dependency"])}); name = HermanCoachUITests; productName = HermanCoachUITests; productReference = {ref("test-product")}; productType = "com.apple.product-type.bundle.ui-testing";')

for name in ["Debug", "Staging", "Release"]:
    debug = name != "Release"
    obj("project-" + name, f'''isa = XCBuildConfiguration; name = {name}; buildSettings = {{
        ALWAYS_SEARCH_USER_PATHS = NO; CLANG_ENABLE_MODULES = YES; CLANG_ENABLE_OBJC_ARC = YES;
        SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; SWIFT_VERSION = 5.0;
        SWIFT_OPTIMIZATION_LEVEL = "{'-Onone' if debug else '-O'}";
        ONLY_ACTIVE_ARCH = {'YES' if debug else 'NO'};
        DEBUG_INFORMATION_FORMAT = "{'dwarf' if debug else 'dwarf-with-dsym'}";
        SWIFT_ACTIVE_COMPILATION_CONDITIONS = "{'DEBUG' if debug else ''}";
        ENABLE_TESTABILITY = {'YES' if debug else 'NO'};
    }};''')
    obj("target-" + name, f'''isa = XCBuildConfiguration; name = {name}; buildSettings = {{
        CODE_SIGN_STYLE = Automatic; ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
        PRODUCT_BUNDLE_IDENTIFIER = {'com.hermanscience.coach.prototype' if debug else 'com.hermanscience.coach'}; PRODUCT_NAME = "$(TARGET_NAME)";
        MARKETING_VERSION = 0.2.0; CURRENT_PROJECT_VERSION = 2;
        COACH_API_BASE_URL = "{'https://hermancoach-staging-staging.up.railway.app' if debug else 'https://hermancoach.hermanscience.com'}";
        COACH_ENVIRONMENT = {'staging' if debug else 'production'};
        COACH_DISPLAY_NAME = "{'Herman Coach Test' if debug else 'Herman Coach'}";
        INFOPLIST_FILE = HermanCoach/Info.plist; GENERATE_INFOPLIST_FILE = NO;
        TARGETED_DEVICE_FAMILY = 1; SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
        SUPPORTS_MACCATALYST = NO;
        LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";
    }};''')
    obj("test-" + name, f'''isa = XCBuildConfiguration; name = {name}; buildSettings = {{
        CODE_SIGN_STYLE = Automatic; GENERATE_INFOPLIST_FILE = YES;
        PRODUCT_BUNDLE_IDENTIFIER = com.hermanscience.coach.prototype.uitests;
        PRODUCT_NAME = "$(TARGET_NAME)"; TEST_TARGET_NAME = HermanCoach;
        TARGETED_DEVICE_FAMILY = 1; SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
        LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks @loader_path/Frameworks";
    }};''')

for key in ["project", "target", "test"]:
    obj(key + "-configs", f'isa = XCConfigurationList; buildConfigurations = ({ids([key+"-Debug", key+"-Staging", key+"-Release"])}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
obj("project", f'''isa = PBXProject; attributes = {{ BuildIndependentTargetsInParallel = YES; LastSwiftUpdateCheck = 1600; LastUpgradeCheck = 1600;
    TargetAttributes = {{ {ref("target")} = {{ CreatedOnToolsVersion = 16.0; }}; {ref("test-target")} = {{ CreatedOnToolsVersion = 16.0; TestTargetID = {ref("target")}; }}; }}; }};
    buildConfigurationList = {ref("project-configs")}; compatibilityVersion = "Xcode 14.0";
    developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, Base,);
    mainGroup = {ref("main")}; productRefGroup = {ref("products")}; projectDirPath = ""; projectRoot = "";
    targets = ({ids(["target", "test-target"])});''')
(project / "project.pbxproj").write_text('// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {};\n\tobjectVersion = 56;\n\tobjects = {\n' + '\n'.join(objects) + f'\n\t}};\n\trootObject = {ref("project")};\n}}\n')

schemes = project / "xcshareddata/xcschemes"
schemes.mkdir(parents=True, exist_ok=True)
def buildref(target, name):
    return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ref(target)}" BuildableName="{name}" BlueprintName="{name.split(".")[0]}" ReferencedContainer="container:HermanCoach.xcodeproj"/>'
app_ref = buildref("target", "HermanCoach.app")
test_ref = buildref("test-target", "HermanCoachUITests.xctest")
(schemes / "HermanCoach.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
 <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
  <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app_ref}</BuildActionEntry>
 </BuildActionEntries></BuildAction>
 <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO" parallelizable="NO">{test_ref}</TestableReference></Testables></TestAction>
 <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></LaunchAction>
 <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" useCustomWorkingDirectory="NO"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></ProfileAction>
 <AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
(schemes / "HermanCoach-Staging.xcscheme").write_text((schemes / "HermanCoach.xcscheme").read_text().replace('buildConfiguration="Debug"', 'buildConfiguration="Staging"').replace('buildForArchiving="YES"', 'buildForArchiving="NO"'))

# The scoring implementation is copied verbatim; the app removes ES module export
# declarations in memory to load the same functions into JavaScriptCore.
shutil.copyfile(root.parent / "server/scoring.js", app_dir / "scoring.js")
print(f"Created HermanCoach.xcodeproj with {len(sources)} Swift source files and UI tests.")
