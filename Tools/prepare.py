"""Build the bundled scores/audio and write the dependency-free Xcode project."""
import hashlib
import json
import math
import struct
import wave
from array import array
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "Media"
RATE = 44100
TIMBRES = ("high", "mid", "low")
SONGS = (
    ("chu", 96, 92, ((1, 0, 1, 2), (1, 1, 0, 2), (2, 1, 0, 1), (0, 1, 2, 2))),
    ("jade", 108, 106, ((0, 1, 0, 2), (0, 0, 1, 2), (1, 2, 1, 0), (1, 0, 2, 1))),
    ("ritual", 84, 185, ((2, 1, 2, 0), (1, 0, 1, 2), (2, 0, 0, 1), (1, 2, 0, 2))),
)


def bell(frequency):
    """Synthesize an offline bronze-like strike with decaying partials."""
    partials = ((1, 0.50, 4.0), (2.01, 0.17, 6), (2.76, 0.10, 9),
                (3.85, 0.085, 14), (5.43, 0.055, 20), (8.16, 0.04, 34))
    return [
        min(1, t * 350) * min(1, (0.88 - t) * 30) *
        sum(level * math.exp(-decay * t) * math.sin(math.tau * ratio * frequency * t)
            for ratio, level, decay in partials)
        for t in (i / RATE for i in range(int(0.88 * RATE)))
    ]


def wave_file(name, samples):
    pcm = array("h", (round(max(-1, min(1, value)) * 32767) for value in samples))
    if struct.pack("=h", 1) != struct.pack("<h", 1):
        pcm.byteswap()
    with wave.open(str(ASSETS / (name + ".wav")), "wb") as output:
        output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(pcm.tobytes())


def make_media():
    samples = [bell(frequency) for frequency in (659.25, 440, 261.63)]
    metronome = bell(1046.5)[:int(RATE * 0.115)]
    for name, sample in zip(TIMBRES, samples):
        wave_file(name, sample)
    for song, bpm, duration, phrases in SONGS:
        soundtrack = array("f", [0]) * (duration * RATE)
        charts = {"ya": [], "song": [], "daya": []}

        def add_sound(time, sample, volume):
            start = round(time * RATE)
            for i in range(min(len(sample), len(soundtrack) - start)):
                soundtrack[start + i] += sample[i] * volume

        for count_in in range(4):
            add_sound(count_in * 60 / bpm, metronome, 0.30)
        beat = 0
        while (beat + 4) * 60 / bpm < duration - 0.32:
            time = (beat + 4) * 60 / bpm
            phrase = phrases[(beat // 4) % len(phrases)]
            track = phrase[beat % 4]
            add_sound(time, samples[track], 0.44 if beat % 4 == 0 else 0.34)
            note = {"time": round(time * 1000), "track": track, "type": "tap"}
            charts["song"].append(note)
            charts["daya"].append(note)
            if beat % 2 == 0 or time + 60 / bpm >= duration - 0.32:
                charts["ya"].append(note)
            upbeat = time + 30 / bpm
            if beat % 4 in (1, 3) and upbeat < duration - 0.24:
                reply = phrase[(beat + 1) % 4]
                add_sound(upbeat, samples[reply], 0.25)
                charts["daya"].append({"time": round(upbeat * 1000), "track": reply, "type": "tap"})
            beat += 1
        wave_file(song, soundtrack)
        for difficulty, notes in charts.items():
            name = song + "_" + difficulty
            chart = dict(id=name, songId=song, difficulty=difficulty, trackCount=len(TIMBRES), timbres=TIMBRES,
                         bpm=bpm, durationMs=duration * 1000, notes=notes)
            (ASSETS / (name + ".json")).write_text(json.dumps(chart, indent=2) + "\n", encoding="utf-8")


def write_project():
    objects = {}

    def add(key, isa, **fields):
        identifier = hashlib.sha256(key.encode()).hexdigest()[:24].upper()
        objects[identifier] = dict(isa=isa, **fields)
        return identifier

    swift = sorted((ROOT / "App").glob("*.swift"))
    media = sorted(ASSETS.iterdir())
    references = []
    sources, resources = [], []
    for file in swift + media:
        source = file.suffix == ".swift"
        kind = {".swift": "sourcecode.swift", ".wav": "audio.wav", ".mp3": "audio.mp3",
                ".m4a": "audio.m4a", ".json": "text.json", ".jpg": "image.jpeg"}[file.suffix]
        path = file.relative_to(ROOT).as_posix()
        reference = add(path, "PBXFileReference", lastKnownFileType=kind, path=path, sourceTree="<group>")
        references.append(reference)
        build = add("build:" + path, "PBXBuildFile", fileRef=reference)
        (sources if source else resources).append(build)
    product = add("product", "PBXFileReference", explicitFileType="wrapper.application",
                  path="ChimeRhythm.app", sourceTree="BUILT_PRODUCTS_DIR")
    products = add("products", "PBXGroup", children=[product], name="Products", sourceTree="<group>")
    main = add("main", "PBXGroup", children=references + [products], sourceTree="<group>")
    phases = [
        add("sources", "PBXSourcesBuildPhase", buildActionMask=2147483647, files=sources, runOnlyForDeploymentPostprocessing=0),
        add("frameworks", "PBXFrameworksBuildPhase", buildActionMask=2147483647, files=[], runOnlyForDeploymentPostprocessing=0),
        add("resources", "PBXResourcesBuildPhase", buildActionMask=2147483647, files=resources, runOnlyForDeploymentPostprocessing=0),
    ]

    def configs(key, settings):
        entries = []
        for name in ("Debug", "Release"):
            options = dict(settings)
            if name == "Debug":
                options.update(SWIFT_OPTIMIZATION_LEVEL="-Onone", DEBUG_INFORMATION_FORMAT="dwarf", ENABLE_TESTABILITY="YES")
            else:
                options.update(SWIFT_OPTIMIZATION_LEVEL="-O", DEBUG_INFORMATION_FORMAT="dwarf-with-dsym")
            entries.append(add(key + name, "XCBuildConfiguration", name=name, buildSettings=options))
        return add(key, "XCConfigurationList", buildConfigurations=entries,
                   defaultConfigurationIsVisible=0, defaultConfigurationName="Release")

    project_settings = dict(SDKROOT="iphoneos", IPHONEOS_DEPLOYMENT_TARGET="16.0", SWIFT_VERSION="5.0",
                            CLANG_ENABLE_MODULES="YES")
    target_settings = dict(PRODUCT_NAME="ChimeRhythm", PRODUCT_BUNDLE_IDENTIFIER="com.chimerhythm.course",
                           TARGETED_DEVICE_FAMILY="1", CODE_SIGN_STYLE="Automatic", GENERATE_INFOPLIST_FILE="YES",
                           INFOPLIST_KEY_CFBundleDisplayName="编钟音律",
                           INFOPLIST_KEY_UISupportedInterfaceOrientations="UIInterfaceOrientationPortrait",
                           INFOPLIST_KEY_UIApplicationSceneManifest_Generation="YES",
                           INFOPLIST_KEY_UILaunchScreen_Generation="YES",
                           MARKETING_VERSION="1.0", CURRENT_PROJECT_VERSION="1")
    target = add("target", "PBXNativeTarget", name="ChimeRhythm", productName="ChimeRhythm",
                 productReference=product, productType="com.apple.product-type.application",
                 buildConfigurationList=configs("targetConf", target_settings), buildPhases=phases,
                 buildRules=[], dependencies=[])
    project = add("project", "PBXProject", buildConfigurationList=configs("projectConf", project_settings),
                  compatibilityVersion="Xcode 14.0", developmentRegion="zh-Hans", knownRegions=["zh-Hans", "Base", "en"],
                  hasScannedForEncodings=0, mainGroup=main, productRefGroup=products,
                  projectDirPath="", projectRoot="", targets=[target])

    def plist(value, level=0):
        indent = "\t" * level
        if isinstance(value, dict):
            if not value:
                return "{}"
            items = [f'{indent}\t{key} = {plist(item, level + 1)};' for key, item in value.items()]
            return "{\n" + "\n".join(items) + "\n" + indent + "}"
        if isinstance(value, list):
            return "(" + ", ".join(plist(item, level) for item in value) + ")"
        return json.dumps(value, ensure_ascii=False)

    directory = ROOT / "ChimeRhythm.xcodeproj"
    directory.mkdir(exist_ok=True)
    body = dict(archiveVersion=1, classes={}, objectVersion=56, objects=objects, rootObject=project)
    (directory / "project.pbxproj").write_text("// !$*UTF8*$!\n" + plist(body) + "\n", encoding="utf-8")
    schemes = directory / "xcshareddata" / "xcschemes"
    schemes.mkdir(parents=True, exist_ok=True)
    reference = (f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" '
                 'BuildableName="ChimeRhythm.app" BlueprintName="ChimeRhythm" '
                 'ReferencedContainer="container:ChimeRhythm.xcodeproj"/>')
    scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries>
      <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
        {reference}
      </BuildActionEntry>
    </BuildActionEntries>
  </BuildAction>
  <TestAction buildConfiguration="Debug"/>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB">
    <BuildableProductRunnable runnableDebuggingMode="0">{reference}</BuildableProductRunnable>
  </LaunchAction>
  <ProfileAction buildConfiguration="Release">
    <BuildableProductRunnable runnableDebuggingMode="0">{reference}</BuildableProductRunnable>
  </ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
'''
    (schemes / "ChimeRhythm.xcscheme").write_text(scheme, encoding="utf-8")


if __name__ == "__main__":
    ASSETS.mkdir(exist_ok=True)
    make_media()
    write_project()
