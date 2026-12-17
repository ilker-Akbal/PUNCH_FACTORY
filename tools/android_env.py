"""Process-local Android tools. Never create, clone or reset an emulator."""
import os
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
AVD = "PunchFactory_Phase1"
AVD_HOME = ROOT / ".local/avd"


def shared_sdk():
    sdk = Path(os.getenv("ANDROID_HOME") or os.getenv("ANDROID_SDK_ROOT") or
               Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk").resolve(strict=True)
    if os.getenv("ANDROID_SDK_ROOT") and sdk != Path(os.environ["ANDROID_SDK_ROOT"]).resolve():
        raise RuntimeError("ANDROID_HOME and ANDROID_SDK_ROOT disagree")
    if not (sdk / "platform-tools/adb.exe").is_file():
        raise RuntimeError("Shared SDK platform-tools missing")
    return sdk


def java():
    if os.getenv("JAVA_HOME"):
        return (Path(os.environ["JAVA_HOME"]) / "bin/java.exe").resolve(strict=True)
    binary = shutil.which("java")
    if not binary:
        raise RuntimeError("Shared JDK missing")
    return Path(binary).resolve(strict=True)


def configure():
    sdk = shared_sdk()
    gradle = Path(os.getenv("GRADLE_USER_HOME") or Path.home() / ".gradle")
    os.environ.update(ANDROID_HOME=str(sdk), ANDROID_SDK_ROOT=str(sdk),
                      JAVA_HOME=str(java().parent.parent), GRADLE_USER_HOME=str(gradle),
                      ANDROID_AVD_HOME=str(AVD_HOME))
