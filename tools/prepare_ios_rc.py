"""Prepare pinned Xcode package references; deliberately does not claim an iOS build."""
from pathlib import Path
import re
ROOT=Path(__file__).resolve().parents[1]
p=ROOT/'native/ios/godot-storekit2.xcodeproj/project.pbxproj'
s=p.read_text(encoding='utf-8')
# The upstream library's personal signing team is not this game's identity.
# The static plugin archives are unsigned; app signing comes only from explicit
# PF_IOS_TEAM / PF_IOS_BUNDLE values in configure_ios_export.py.
s=re.sub(r'\bDEVELOPMENT_TEAM\s*=\s*[^;]*;', 'DEVELOPMENT_TEAM = "";', s)
if 'FA0000000000000000000001' not in s:
    entries='''
/* Begin PBXBuildFile section */
        PF0000000000000000000001 = {isa = PBXBuildFile; productRef = PF0000000000000000000003; };
        PF0000000000000000000002 = {isa = PBXBuildFile; productRef = PF0000000000000000000004; };
/* End PBXBuildFile section */
/* Begin XCSwiftPackageProductDependency section */
        PF0000000000000000000003 = {isa = XCSwiftPackageProductDependency; package = PF0000000000000000000005; productName = GoogleMobileAds; };
        PF0000000000000000000004 = {isa = XCSwiftPackageProductDependency; package = PF0000000000000000000006; productName = GoogleUserMessagingPlatform; };
/* End XCSwiftPackageProductDependency section */
/* Begin XCRemoteSwiftPackageReference section */
        PF0000000000000000000005 = {isa = XCRemoteSwiftPackageReference; repositoryURL = "https://github.com/googleads/swift-package-manager-google-mobile-ads.git"; requirement = {kind = exactVersion; version = 13.13.0; }; };
        PF0000000000000000000006 = {isa = XCRemoteSwiftPackageReference; repositoryURL = "https://github.com/googleads/swift-package-manager-google-user-messaging-platform.git"; requirement = {kind = exactVersion; version = 3.1.0; }; };
/* End XCRemoteSwiftPackageReference section */
'''
    # Xcode identifiers conventionally use hexadecimal; use a fixed valid prefix.
    entries=entries.replace('PF','FA')
    s=s.replace('objects = {','objects = {'+entries,1)
    start=s.index('/* Begin PBXFrameworksBuildPhase section */');end=s.index('/* End PBXFrameworksBuildPhase section */')
    block=s[start:end].replace('files = (','files = (FA0000000000000000000001, FA0000000000000000000002,',1)
    s=s[:start]+block+s[end:]
    s=s.replace('packageProductDependencies = (','packageProductDependencies = (FA0000000000000000000003, FA0000000000000000000004,',1)
    s=s.replace('isa = PBXProject;','isa = PBXProject;\n packageReferences = (FA0000000000000000000005, FA0000000000000000000006);',1)
    p.write_text(s,encoding='utf-8')
p.write_text(s,encoding='utf-8')
print('Xcode source and exact SDK references prepared; macOS/Xcode build remains unverified.')
