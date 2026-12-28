require 'xcodeproj'
require 'json'
require 'fileutils'
name='SweetBrainStory'
project=Xcodeproj::Project.new(name+'.xcodeproj')
target=project.new_target(:application,name,:ios,'16.0')
game=project.main_group.new_group('Game','Game')
Dir['Game/*.swift'].sort.each do |path|
  target.source_build_phase.add_file_reference(game.new_file(File.basename(path)))
end
art=project.main_group.new_file('Art')
art.last_known_file_type='folder'
target.resources_build_phase.add_file_reference(art)
icons='Assets.xcassets/AppIcon.appiconset'
FileUtils.mkdir_p(icons)
FileUtils.cp('Art/AppIcon.png',icons+'/Icon.png')
info={'version'=>1,'author'=>'xcode'}
File.write('Assets.xcassets/Contents.json',JSON.generate({'info'=>info}))
File.write(icons+'/Contents.json',JSON.generate({'info'=>info,'images'=>[
  {'idiom'=>'universal','size'=>'1024x1024','platform'=>'ios','filename'=>'Icon.png'}]}))
target.resources_build_phase.add_file_reference(project.main_group.new_file('Assets.xcassets'))
project.main_group.new_file('Info.plist')
target.build_configurations.each do |config|
  config.build_settings.merge!({
   'PRODUCT_BUNDLE_IDENTIFIER'=>'com.nuizoro.sweetbrainstory',
   'PRODUCT_NAME'=>name,'SWIFT_VERSION'=>'5.0','TARGETED_DEVICE_FAMILY'=>'1,2',
   'IPHONEOS_DEPLOYMENT_TARGET'=>'16.0','ENABLE_USER_SCRIPT_SANDBOXING'=>'YES',
   'CODE_SIGN_STYLE'=>'Automatic','ASSETCATALOG_COMPILER_APPICON_NAME'=>'AppIcon',
   'INFOPLIST_FILE'=>'Info.plist','GENERATE_INFOPLIST_FILE'=>'NO',
   'SUPPORTED_PLATFORMS'=>'iphoneos iphonesimulator','SUPPORTS_MACCATALYST'=>'NO',
   'SWIFT_OPTIMIZATION_LEVEL'=>config.name=='Release' ? '-O':'-Onone',
   'MARKETING_VERSION'=>'0.1.0','CURRENT_PROJECT_VERSION'=>'1'
  })
end
project.save
scheme=Xcodeproj::XCScheme.new
scheme.configure_with_targets(target,nil,launch_target:true)
scheme.save_as(project.path,name,true)
