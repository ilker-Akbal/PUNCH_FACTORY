# Link the native bridge and Google packages directly in the exported Godot app.
require 'xcodeproj'
require 'json'
require 'fileutils'
root = File.expand_path('../..', __dir__)
native = File.join(root, 'native/ios')
config = JSON.parse(File.read(File.join(native, 'application.json')))
base, headers = ARGV
store_options = ARGV.drop(2)
abort 'Invalid iOS channel' unless [[], ['--smoke'], ['--store-distribution']].include?(store_options)
project = Xcodeproj::Project.open(File.join(base, 'PunchFactory.xcodeproj'))
target = project.targets.find { |t| t.name == 'PunchFactory' } or abort 'Missing app target'
abort 'Unexpected product type' unless target.product_type == 'com.apple.product-type.application'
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
  'FirebaseAuth' => ['firebase/firebase-ios-sdk', config.fetch('firebase')],
  'GoogleSignIn' => ['google/GoogleSignIn-iOS', config.fetch('google_signin')],
  'GoogleMobileAds' => ['google-mobile-ads', config.fetch('google_mobile_ads')],
  'GoogleUserMessagingPlatform' => ['google-user-messaging-platform', config.fetch('ump')]
}.each do |product, (name, version)|
  package = project.new(Xcodeproj::Project::Object::XCRemoteSwiftPackageReference)
  repo = name.include?('/') ? name : "googleads/swift-package-manager-#{name}"
  package.repositoryURL = "https://github.com/#{repo}.git"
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
entitlements='PunchFactory/PunchFactory52.entitlements'
ent_path=File.join(base, entitlements)
Xcodeproj::Plist.write_to_path({'com.apple.developer.applesignin'=>config.fetch('apple_signin')},ent_path)
target.build_configurations.each do |c|
  settings = c.build_settings
  settings.delete('VALID_ARCHS')
  settings['SWIFT_VERSION'] = '5.0'
  if store_options == ['--store-distribution']
    settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS[sdk=iphoneos*]'] = '$(inherited) PF_IOS_PRODUCTION'
    if c.name == 'Release'
      # Bind the profile to this app, never to SwiftPM resource bundles.
      settings.delete_if { |key, _| key.match?(/\A(?:PROVISIONING_PROFILE(?:_SPECIFIER)?|CODE_SIGN_IDENTITY|CODE_SIGN_STYLE)(?:\[|\z)/) }
      settings['CODE_SIGN_STYLE'] = 'Manual'
      settings['CODE_SIGN_IDENTITY[sdk=iphoneos*]'] = 'Apple Distribution'
      settings['PROVISIONING_PROFILE_SPECIFIER[sdk=iphoneos*]'] = '$(PF_APP_PROFILE)'
    end
  end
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
  settings['CODE_SIGN_ENTITLEMENTS'] = entitlements
end
plist_path = File.join(source, 'PunchFactory-Info.plist')
plist = Xcodeproj::Plist.read_from_path(plist_path)
plist['CFBundleVersion'] = '$(CURRENT_PROJECT_VERSION)'
plist['CFBundleShortVersionString'] = '$(MARKETING_VERSION)'
app_id = config.fetch('test_gad_app_id')
if store_options == ['--store-distribution']
  app_id = JSON.parse(File.read(File.join(root, 'server/worker/placements.json'))).fetch('ios').fetch('app_id')
  abort 'Unexpected GAD app' if app_id == config.fetch('test_gad_app_id')
end
plist['GADApplicationIdentifier'] = app_id
plist['GADDelayAppMeasurementInit'] = true
plist['FirebaseAppDelegateProxyEnabled'] = false
plist['FirebaseAutomaticScreenReportingEnabled'] = false
plist['FIREBASE_ANALYTICS_COLLECTION_DEACTIVATED'] = true
plist['FirebaseDataCollectionDefaultEnabled'] = false
plist['SKAdNetworkItems'] = JSON.parse(File.read(File.join(native,'skadnetwork.json'))).fetch('ids').map { |id| {'SKAdNetworkIdentifier'=>id} }
file=ENV['PF_IOS_FIREBASE_PLIST']
if file && !file.empty?
  data=Xcodeproj::Plist.read_from_path(file)
  client=data.fetch('CLIENT_ID')
  reversed=client.split('.').reverse.join('.')
  abort 'Wrong iOS client' unless data['BUNDLE_ID']==config.fetch('bundle_id') && data['PROJECT_ID']=='punch-factory' && data['GCM_SENDER_ID'].to_s=='414480143028' && client.start_with?('414480143028-') && client.end_with?('.apps.googleusercontent.com') && reversed==data['REVERSED_CLIENT_ID'] && data['GOOGLE_APP_ID'].start_with?('1:414480143028:ios:')
  FileUtils.cp(file,File.join(source,'GoogleService-Info.plist'))
  target.resources_build_phase.add_file_reference(group.new_file('GoogleService-Info.plist'))
  plist['PFGoogleRedirectScheme'] = reversed
  plist['CFBundleURLTypes'] ||= []
  plist['CFBundleURLTypes'] << {'CFBundleURLSchemes'=>[reversed]}
end
plist['CFBundleDevelopmentRegion'] = 'tr'
plist['CFBundleLocalizations'] = %w[tr en]
plist['CFBundleDisplayName'] = 'PUNCH FACTORY'
%w[NSCameraUsageDescription NSPhotoLibraryUsageDescription NSMicrophoneUsageDescription].each do |name|
  plist.delete(name) if plist[name].to_s.empty?
end
Xcodeproj::Plist.write_to_path(plist, plist_path)
# Merge only our app target. Godot owns the existing required reasons and
# embedded frameworks keep their original privacy declarations.
manifests = Dir.glob(File.join(base, '**', 'PrivacyInfo.xcprivacy')).reject do |path|
  path.match?(/\.(?:bundle|framework|xcframework|app)\//)
end
abort 'Cannot identify Godot app privacy manifest' unless manifests.length == 1
manifest = Xcodeproj::Plist.read_from_path(manifests.first)
app_privacy = Xcodeproj::Plist.read_from_path(File.join(native,'PrivacyInfo.xcprivacy'))
abort 'Unexpected app tracking declaration' if manifest['NSPrivacyTracking'] == true
%w[NSPrivacyCollectedDataTypes NSPrivacyAccessedAPITypes].each do |group|
  name = group.delete_suffix('s')
  rows = manifest[group] ||= []
  app_privacy.fetch(group).each do |row|
    existing = rows.find { |stored| stored.fetch(name) == row.fetch(name) }
    if existing.nil?
      rows << row
    elsif name == 'NSPrivacyAccessedAPIType'
      existing['NSPrivacyAccessedAPITypeReasons'] |= row.fetch('NSPrivacyAccessedAPITypeReasons')
    elsif existing != row
      abort 'Conflicting app privacy declarations'
    end
  end
end
Xcodeproj::Plist.write_to_path(manifest, manifests.first)
project.save
