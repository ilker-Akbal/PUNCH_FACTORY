"""Classify a failed unsigned build without exporting paths, messages or source."""
import json
from pathlib import Path
import re
import sys

# Only fixed values from this file and bounded integers may leave the runner.
FILES = ("GodotStoreKit2Swift.swift", "godot-storekit2.mm", "godot-storekit2.h",
         "register_types.mm", "register_types.h", "godot_storekit2-Swift.h",
         "dummy.cpp", "Package.swift", "PunchFactory.xcodeproj")
SYMBOLS = (
    "customRewardString", "customRewardText", "serverSideVerificationOptions",
    "ServerSideVerificationOptions", "GoogleMobileAds", "UserMessagingPlatform",
    "FirebaseCore", "FirebaseAuth", "GoogleSignIn", "AuthenticationServices",
    "StoreKit", "RewardedAd", "InterstitialAd", "BannerView", "GIDSignIn",
    "PunchFactoryProxy", "GDTApplicationDelegate", "FirebaseOptions",
    "ageRestrictedTreatment", "currentOrientationAnchoredAdaptiveBanner",
    "publisherPrivacyPersonalizationState", "FullScreenContentDelegate",
)
KINDS = (
    ("renamed", ("has been renamed", "renamed to")),
    ("missing-member", ("has no member", "unknown property", "no visible @interface")),
    ("module", ("no such module", "required module", "module not found", "unable to find module")),
    ("package-resolution", ("resolve package", "package dependenc", "version solving", "package graph")),
    ("architecture", ("building for", "architecture", "incompatible target")),
    ("link", ("linker command failed", "symbol(s) not found", "undefined symbol", "library not found", "framework not found")),
    ("missing-file", ("file not found", "no such file or directory", "input file cannot be found")),
    ("unavailable", ("unavailable", "only available", "not available")),
    ("ambiguous", ("ambiguous", "ambiguit")),
    ("actor-isolation", ("actor-isolated", "main actor", "sendable")),
    ("type", ("cannot convert", "cannot assign", "incompatible type", "type mismatch")),
    ("identifier", ("cannot find", "undeclared identifier", "unknown type name")),
    ("protocol", ("does not conform", "protocol requirement")),
    ("arguments", ("extra argument", "missing argument", "argument label", "no exact matches")),
    ("disk", ("no space left on device",)),
)
ANSI = re.compile(r"\x1b\[[0-9;]*m")
ERROR = re.compile(r"(?:^|\s)(?:fatal )?error:\s*", re.I)
PLACE = re.compile(r"(?:^|[/\\ ])(" + "|".join(map(re.escape, FILES))
                   + r")(?::([0-9]{1,6})(?::([0-9]{1,5}))?)?:?\s*$")
SYMBOL = re.compile(r"\b(?:" + "|".join(map(re.escape, SYMBOLS)) + r")\b")


def summarize(lines, kind, status):
    if kind not in ("simulator", "device") or not 1 <= status <= 255:
        raise ValueError("Invalid Xcode failure context")
    issues = []
    for raw in lines:
        text = ANSI.sub("", raw[:16384].decode("utf-8", errors="replace")).strip()
        error = ERROR.search(text)
        if not error and not text.lower().startswith(("undefined symbols for architecture", "ld: ")):
            continue
        message = text[error.end():] if error else text
        lower = message.lower()
        if not error and (lower.startswith("ld: warning:") or "warning:" in lower):
            continue
        category = next((key for key, words in KINDS if any(w in lower for w in words)), "other")
        item = {"category": category}
        if error:
            place = PLACE.search(text[:error.start()])
            if place:
                item["source"] = place[1]
                if place[2]:
                    item["line"] = int(place[2])
                if place[3]:
                    item["column"] = int(place[3])
        matched = list(dict.fromkeys(SYMBOL.findall(message)))[:3]
        if matched:
            item["symbols"] = matched
        if item not in issues:
            issues.append(item)
        if len(issues) == 12:
            break
    return {"kind": kind, "xcode_exit": status, "diagnostics": issues}


def main():
    kind, code = sys.argv[1:]
    report = summarize(sys.stdin.buffer, kind, int(code))
    payload = json.dumps(report, ensure_ascii=True)
    print("Xcode failure summary " + payload, flush=True)
    path = Path("build/ios/evidence") / f"xcode-{kind}.json"
    path.write_text(payload + "\n", encoding="utf-8")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError):
        sys.exit("Could not save Xcode failure summary")
