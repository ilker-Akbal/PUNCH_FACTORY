# Link the native bridge and Google packages directly in the exported Godot app.
require 'xcodeproj'
require 'json'
require 'fileutils'
root = File.expand_path('../..', __dir__)
native = File.join(root, 'native/ios')
config = JSON.parse(File.read(File.join(native, 'application.json')))
base, headers = ARGV
project = Xcodeproj::Project.open(File.join(base, 'PunchFactory.xcodeproj'))
target = project.targets.find { |t| t.name == 'PunchFactory' } or abort 'Missing app target'
source = File.join(base, 'PunchFactory')
bridge = File.join(native, 'godot-storekit2')
group = project.main_group.new_group('PunchFactoryMobile', 'PunchFactory')
%w[register_types.mm godot-storekit2.mm GodotStoreKit2Swift.swift register_types.h godot-storekit2.h].each do |name|
  FileUtils.cp(File.join(bridge, name), source)
  ref = group.new_file(name)
  target.source_build_phase.add_file_reference(ref) if name.end_with?('.mm', '.swift')
end
dummy = File.join(source, 'dummy.cpp')
code = File.read(dummy)
%w[initialize deinitialize].each do |method|
  hook = "void godot_apple_embedded_plugins_#{method}() {"
  abort "Missing #{hook}" unless code.include?(hook)
  call = method == 'initialize' ? 'register' : 'unregister'
  code.sub!(hook, hook + "\n\t#{call}_godot_storekit2_types();")
end
File.write(dummy, "#include \"register_types.h\"\n" + code)
{
  'GoogleMobileAds' => ['google-mobile-ads', config.fetch('google_mobile_ads')],
  'GoogleUserMessagingPlatform' => ['google-user-messaging-platform', config.fetch('ump')]
}.each do |product, (name, version)|
  package = project.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference)
  package.repositoryURL = "https://github.com/googleads/swift-package-manager-#{name}.git"
  package.requirement = {'kind'=>'exactVersion', 'version'=>version}
  project.root_object.package_references << package
  dependency = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  dependency.product_name = product
  dependency.package = package
  target.package_product_dependencies << dependency
  entry = project.new(Xcodeproj::Project::Object::PBXBuildFile)
  entry.product_ref = dependency
  target.frameworks_build_phase.files << entry
end
target.build_configurations.each do |c|
  settings = c.build_settings
  settings.delete('VALID_ARCHS')
  settings['SWIFT_VERSION'] = '5.0'
  settings['SWIFT_OBJC_INTERFACE_HEADER_NAME'] = 'godot_storekit2-Swift.h'
  settings['SWIFT_INSTALL_OBJC_HEADER'] = 'YES'
  settings['CLANG_CXX_LANGUAGE_STANDARD'] = 'gnu++17'
  settings['CLANG_ENABLE_OBJC_ARC'] = 'YES'
  settings['GCC_ENABLE_CPP_EXCEPTIONS'] = 'NO'
  settings['HEADER_SEARCH_PATHS'] = ['$(inherited)', %Q{"#{headers}/platform/ios"}, %Q{"#{headers}"}]
  settings['GCC_PREPROCESSOR_DEFINITIONS'] = %w[$(inherited) IOS_ENABLED APPLE_EMBEDDED_ENABLED UNIX_ENABLED COREAUDIO_ENABLED GLES3_ENABLED GLES_SILENCE_DEPRECATION NDEBUG]
  settings['OTHER_LDFLAGS'] = ['$(inherited)', '-ObjC', '-framework', 'StoreKit']
  settings['TARGETED_DEVICE_FAMILY'] = '1,2'
  settings['IPHONEOS_DEPLOYMENT_TARGET'] = config.fetch('minimum_ios')
  settings['INFOPLIST_KEY_CFBundleDisplayName'] = 'PUNCH FACTORY'
  settings['DEVELOPMENT_TEAM'] = config.fetch('team_id')
end
plist_path = File.join(source, 'PunchFactory-Info.plist')
plist = Xcodeproj::Plist.read_from_path(plist_path)
plist['GADApplicationIdentifier'] = config.fetch('test_gad_app_id')
plist['GADDelayAppMeasurementInit'] = true
plist['CFBundleDevelopmentRegion'] = 'tr'
plist['CFBundleLocalizations'] = %w[tr en]
plist['CFBundleDisplayName'] = 'PUNCH FACTORY'
%w[NSCameraUsageDescription NSPhotoLibraryUsageDescription NSMicrophoneUsageDescription].each do |name|
  plist.delete(name) if plist[name].to_s.empty?
end
Xcodeproj::Plist.write_to_path(plist, plist_path)
project.save
