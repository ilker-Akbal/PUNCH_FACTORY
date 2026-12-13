"""Static package verification; runs SDK metadata tools, never Godot or ADB."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
VERSION = "0.6.0"
SDK = Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk/build-tools/36.1.0"
JAVA = Path(r"C:\Program Files\Eclipse Adoptium\jdk-17.0.21.10002-hotspot\bin\java.exe")


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def pck_entries(path: Path) -> tuple[dict, dict[str, bytes]]:
    content = path.read_bytes()
    magic, fmt, major, minor, patch, flags = struct.unpack_from("<6I", content)
    assert magic == 0x43504447 and fmt == 4
    base, directory = struct.unpack_from("<2Q", content, 24)
    count = struct.unpack_from("<I", content, directory)[0]
    position = directory + 4
    entries = {}
    for _ in range(count):
        length = struct.unpack_from("<I", content, position)[0]
        position += 4
        name = content[position:position + length].rstrip(b"\0").decode("utf-8")
        position += length
        offset, size = struct.unpack_from("<2Q", content, position)
        position += 16
        expected = content[position:position + 16]
        position += 16
        entry_flags = struct.unpack_from("<I", content, position)[0]
        position += 4
        assert not entry_flags, (name, entry_flags)
        start = offset + base if flags & 2 else offset
        data = content[start:start + size]
        assert len(data) == size and hashlib.md5(data).digest() == expected, name
        assert name not in entries, name
        entries[name] = data
    return {"format":fmt, "engine":[major, minor, patch], "entries_verified":count}, entries


def run_tool(arguments: list[str]) -> str:
    result = subprocess.run(arguments, capture_output=True, text=True, encoding="utf-8", errors="replace", check=True)
    return result.stdout


def main() -> None:
    report: dict = {"version":VERSION, "scope":"Static package identities, SDK metadata/signatures, compiled Windows/APK parity and raw source data equality. Windows runtime smoke is recorded separately; no GUI/device/FPS claim."}
    manifest = json.loads((ROOT / "build/package-manifest.json").read_text(encoding="utf-8-sig"))
    assert manifest["version"] == VERSION and manifest["target"] == "All" and manifest["save_schema"] == 4
    files = []
    for entry in manifest["files"]:
        path = Path(entry["Path"])
        data = path.read_bytes()
        assert len(data) == entry["Bytes"] and digest(data) == entry["SHA256"].lower(), path
        files.append({"path":str(path.relative_to(ROOT)), "bytes":len(data), "sha256":digest(data), "matches_manifest":True})
    assert len(files) == 5
    report["manifest_files"] = files
    pck_path = ROOT / "build/windows/PunchFactory.pck"
    pck_info, packed = pck_entries(pck_path)
    report["pck"] = pck_info
    zip_path = ROOT / f"build/PunchFactory-Windows-x64-{VERSION}.zip"
    with zipfile.ZipFile(zip_path) as archive:
        required = ["PunchFactory.exe", "PunchFactory.pck", "README.txt", "LICENSES.md", "THIRD_PARTY_NOTICES.txt"]
        for name in required:
            assert archive.read(name) == (ROOT / "build/windows" / name).read_bytes(), name
        assert VERSION in archive.read("README.txt").decode("utf-8")
        report["windows_zip"] = {"contents":archive.namelist(), "all_required_files_equal_export":True}
    apk_path = ROOT / "build/android/PunchFactory-debug.apk"
    source_files = []
    compiled = []
    source_assets = []
    scenes = []
    with zipfile.ZipFile(apk_path) as archive:
        names = set(archive.namelist())
        abis = sorted({name.split("/")[1] for name in names if name.startswith("lib/")})
        assert abis == ["arm64-v8a", "x86_64"]
        for source in sorted((ROOT / "data").glob("*.json")):
            relative = source.relative_to(ROOT).as_posix()
            data = source.read_bytes()
            parsed = json.loads(data.decode("utf-8-sig"))
            assert packed[relative] == data == archive.read("assets/" + relative), relative
            source_files.append({"path":relative, "bytes":len(data), "sha256":digest(data), "source_windows_android_equal":True})
            if relative == "data/levels.json":
                assert len(parsed) == 200
                assert parsed[:150] == json.loads((ROOT / "tests/fixtures/v0.5.0/source/data/levels.json").read_text(encoding="utf-8"))
            if relative == "data/mode_templates.json":
                assert len(parsed) >= 24
        for source in sorted((ROOT / "assets").iterdir()):
            if source.suffix not in (".svg", ".txt"): continue
            relative = source.relative_to(ROOT).as_posix()
            data = source.read_bytes()
            data.decode("utf-8-sig")
            assert packed[relative] == data == archive.read("assets/" + relative), relative
            source_assets.append({"path":relative, "sha256":digest(data), "source_windows_android_equal":True})
        for source in sorted((ROOT / "scenes").rglob("*.tscn")):
            relative = source.relative_to(ROOT).as_posix()
            data = source.read_bytes()
            data.decode("utf-8-sig")
            remap = relative + ".remap"
            exported = re.search(r'path="res://([^\"]+)"', packed[remap].decode("utf-8")).group(1)
            assert packed[exported] == archive.read("assets/" + exported), relative
            assert source.stat().st_mtime_ns <= pck_path.stat().st_mtime_ns, relative
            scenes.append({"source":relative, "source_sha256":digest(data), "compiled_sha256":digest(packed[exported]), "windows_android_compiled_equal":True, "source_precedes_package":True})
        for source in sorted((ROOT / "scripts").rglob("*.gd")):
            relative = source.relative_to(ROOT).as_posix()
            source_bytes = source.read_bytes()
            source_bytes.decode("utf-8-sig")
            remap = relative + ".remap"
            bytecode = relative[:-3] + ".gdc"
            assert bytecode in packed and remap in packed, relative
            assert packed[bytecode] == archive.read("assets/" + bytecode), relative
            assert bytecode in packed[remap].decode("utf-8"), relative
            assert packed[remap] == archive.read("assets/" + remap), relative
            assert source.stat().st_mtime_ns <= pck_path.stat().st_mtime_ns, relative
            compiled.append({"source":relative, "source_sha256":digest(source_bytes), "compiled_sha256":digest(packed[bytecode]), "windows_android_compiled_equal":True, "source_precedes_package":True})
        report["apk_abis"] = abis
        report["runtime_source_json"] = source_files
        report["runtime_source_assets"] = source_assets
        report["runtime_compiled_scenes"] = scenes
        report["runtime_compiled_scripts"] = compiled
        excluded = [name for name in packed if name.startswith(("tools/", "tests/", "docs/", "build/", ".local/"))]
        assert not excluded, excluded
        assert not any(name.startswith(("assets/tools/", "assets/tests/", "assets/docs/", "assets/build/", "assets/.local/")) for name in names)
        report["development_files_excluded"] = True
    project = packed["project.binary"]
    for value in [VERSION, "PUNCH FACTORY", "gl_compatibility"]:
        assert value.encode("utf-8") in project
    report["embedded_project"] = {"version":VERSION, "name":"PUNCH FACTORY", "renderer":"gl_compatibility"}
    report["project_source_sha256"] = digest((ROOT / "project.godot").read_bytes())
    badging = run_tool([str(SDK / "aapt.exe"), "dump", "badging", str(apk_path)])
    assert "name='com.ilkerakbal.punchfactory' versionCode='6' versionName='0.6.0'" in badging
    assert "application-debuggable" in badging
    report["apk_metadata"] = {"package":"com.ilkerakbal.punchfactory", "version_code":6, "version_name":VERSION, "debuggable":True, "sdk_badging":badging}
    perf_path=ROOT / "build/android/PunchFactory-perf.apk"
    perf_badging=run_tool([str(SDK / "aapt.exe"), "dump", "badging", str(perf_path)])
    assert "application-debuggable" not in perf_badging
    assert "versionCode='6' versionName='0.6.0'" in perf_badging
    perf_export=json.loads(perf_path.with_suffix('.json').read_text())
    assert perf_export['export_type']=='release' and perf_export['apk_sha256']==digest(perf_path.read_bytes())
    for relative,expected in perf_export['runtime_sources'].items():
        assert digest((ROOT/relative).read_bytes())==expected,relative
    with zipfile.ZipFile(perf_path) as archive:
        perf_abis=sorted({name.split('/')[1] for name in archive.namelist() if name.startswith('lib/')})
        assert perf_abis==['arm64-v8a','x86_64']
        for source in (ROOT/'data').glob('*.json'):
            assert archive.read('assets/data/'+source.name)==source.read_bytes(),source.name
        assert digest(archive.read('assets/benchmark_profile.json'))==perf_export['profile_sha256']
    isolated=Path(perf_export['isolated_copy'])
    assert digest((isolated/'benchmark_probe.gd').read_bytes())==perf_export['probe_sha256']
    assert digest((isolated/'phase6_perf_trace.gd').read_bytes())==perf_export['trace_sha256']
    report['performance_apk']={'export_type':'release','debuggable':False,'test_signing':True,'metadata':perf_export}
    assert not any('benchmark_probe' in name or 'benchmark_profile' in name for name in packed)
    audio=[]
    with zipfile.ZipFile(apk_path) as archive:
        for source in sorted((ROOT/'assets/audio').glob('*.wav')):
            relative=source.relative_to(ROOT).as_posix()
            imported=packed[relative+'.import'].decode('utf-8')
            resource=re.search(r'path="res://([^\"]+)"',imported).group(1)
            assert packed[resource]==archive.read('assets/'+resource)
            assert packed[resource]==(ROOT/resource).read_bytes()
            assert source.stat().st_mtime_ns<=pck_path.stat().st_mtime_ns
            audio.append({'source':relative,'source_sha256':digest(source.read_bytes()),'compiled_equal':True})
    assert len(audio)==12
    report['audio_assets']=audio
    certificates = []
    for apk in [ROOT / "build/archive/0.5.0/PunchFactory-debug.apk", apk_path, perf_path]:
        output = run_tool([str(JAVA), "-jar", str(SDK / "lib/apksigner.jar"), "verify", "--print-certs", str(apk)])
        certificate = re.search(r"certificate SHA-256 digest: ([0-9a-f]+)", output).group(1)
        certificates.append(certificate)
    assert len(set(certificates))==1
    report["signing"] = {"current_apk_verifies":True, "performance_apk_verifies":True, "actual_0_5_0_apk_verifies":True, "same_certificate":True, "certificate_sha256":certificates[1]}
    smoke_log = ROOT / "build/logs/windows-package-smoke.log"
    smoke_text = smoke_log.read_text(encoding="utf-8-sig")
    assert not re.search(r"SCRIPT ERROR|ERROR:|Parse Error|Failed to load script", smoke_text)
    assert smoke_log.stat().st_mtime_ns >= zip_path.stat().st_mtime_ns
    roots = sorted((ROOT / ".local/windows-smoke").glob("*"), key=lambda path:path.stat().st_mtime_ns)
    latest = roots[-1]
    assert (latest / "PunchFactory.pck").read_bytes() == pck_path.read_bytes()
    report["windows_headless_smoke"] = {"passed":True, "command":"tools/windows-smoke.ps1", "exit_code":0, "log":str(smoke_log.relative_to(ROOT)), "log_sha256":digest(smoke_log.read_bytes()), "isolated_directory":str(latest.relative_to(ROOT)), "scope":"Release EXE extracted from current ZIP; hidden headless process and isolated APPDATA; no Windows GUI/input test"}
    report["pass"] = True
    output = ROOT / f"build/test-results/package-verification-{VERSION}.json"
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"PACKAGE VERIFICATION PASS: {len(packed)} PCK entries, {len(source_files)} source-equal JSON files, {len(compiled)} compiled script counterparts, manifest/ZIP/APK signature and Windows headless smoke")


if __name__ == "__main__":
    main()
