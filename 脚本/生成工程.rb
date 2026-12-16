#!/usr/bin/env ruby
# frozen_string_literal: true

require 'fileutils'
require 'xcodeproj'

ROOT = File.expand_path('..', __dir__)
PROJECT_PATH = File.join(ROOT, 'AIMemo.xcodeproj')

CORE_FILES = [
  '核心/数据模型/备忘录.swift',
  '核心/数据模型/待办事项.swift',
  '核心/数据模型/标签.swift',
  '核心/数据模型/附件.swift',
  '核心/设计系统/设计令牌.swift',
  '核心/设计系统/通用组件.swift',
  '核心/数据存储/数据容器.swift',
  '核心/数据存储/备忘录仓库.swift',
  '核心/云同步/同步协议.swift',
  '核心/云同步/本地同步服务.swift',
  '核心/云同步/云同步服务.swift',
  '核心/云同步/同步监视器.swift',
  '核心/工具/日期格式化.swift',
  '核心/工具/日志.swift',
  '核心/智能整理/智能整理协议.swift',
  '核心/智能整理/基础整理服务.swift',
  '核心/智能整理/系统模型整理服务.swift',
  '核心/智能整理/语音转写服务.swift',
  '核心/智能整理/能力检测.swift',
  '应用源码/构建配置.swift',
  '应用源码/路由.swift',
  '应用源码/依赖容器.swift',
  '应用源码/应用入口.swift',
  '功能/备忘录列表/备忘录列表模型.swift',
  '功能/备忘录列表/备忘录列表页.swift',
  '功能/备忘录列表/备忘录卡片.swift',
  '功能/备忘录列表/同步状态视图.swift',
  '功能/备忘录编辑/备忘录编辑模型.swift',
  '功能/备忘录编辑/备忘录编辑页.swift',
  '功能/备忘录编辑/语音录音视图.swift',
  '功能/备忘录详情/备忘录详情模型.swift',
  '功能/备忘录详情/备忘录详情页.swift',
  '功能/搜索/搜索模型.swift',
  '功能/搜索/搜索页.swift',
  '功能/设置/设置模型.swift',
  '功能/设置/设置页.swift'
].freeze

TEST_FILES = [
  '测试/单元测试/AIMemoCoreTests.swift'
].freeze

UI_TEST_FILES = [
  '测试/界面测试/AIMemoUITests.swift'
].freeze

RESOURCE_FILES = [
  '资源/资源.xcassets',
  '资源/Localizable.xcstrings',
  '资源/PrivacyInfo.xcprivacy'
].freeze

def ensure_group(project, relative_dir)
  current = project.main_group
  relative_dir.split('/').each do |component|
    existing = current.children.find do |child|
      child.isa == 'PBXGroup' && (child.display_name == component || child.name == component || child.path == component)
    end
    current = existing || current.new_group(component, component)
  end
  current
end

FileUtils.rm_rf(PROJECT_PATH)
project = Xcodeproj::Project.new(PROJECT_PATH)
project.root_object.attributes['LastSwiftUpdateCheck'] = '1600'
project.root_object.attributes['LastUpgradeCheck'] = '1600'
project.root_object.attributes['ORGANIZATIONNAME'] = 'lambret'

project.build_configurations.each do |config|
  config.build_settings.merge!(
    'CLANG_ENABLE_MODULES' => 'YES',
    'SWIFT_VERSION' => '5.0',
    'IPHONEOS_DEPLOYMENT_TARGET' => '17.0',
    'SDKROOT' => 'iphoneos',
    'SWIFT_STRICT_CONCURRENCY' => 'minimal',
    'ENABLE_USER_SCRIPT_SANDBOXING' => 'YES'
  )
  if config.name == 'Debug'
    config.build_settings['ENABLE_TESTABILITY'] = 'YES'
    config.build_settings['SWIFT_OPTIMIZATION_LEVEL'] = '-Onone'
    config.build_settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG'
  else
    config.build_settings['SWIFT_OPTIMIZATION_LEVEL'] = '-O'
  end
end

app_target = project.new_target(:application, 'AIMemo', :ios, '17.0')
test_target = project.new_target(:unit_test_bundle, 'AIMemoTests', :ios, '17.0')
ui_test_target = project.new_target(:ui_test_bundle, 'AIMemoUITests', :ios, '17.0')
test_target.add_dependency(app_target)
ui_test_target.add_dependency(app_target)

# Swift auto-links system frameworks through imports; avoid pinning a local SDK path in the project.
app_target.frameworks_build_phase.clear_build_files
test_target.frameworks_build_phase.clear_build_files
ui_test_target.frameworks_build_phase.clear_build_files
project.frameworks_group.clear

project.root_object.attributes['TargetAttributes'] = {
  app_target.uuid => { 'CreatedOnToolsVersion' => '16.0' },
  test_target.uuid => {
    'CreatedOnToolsVersion' => '16.0',
    'TestTargetID' => app_target.uuid
  },
  ui_test_target.uuid => {
    'CreatedOnToolsVersion' => '16.0',
    'TestTargetID' => app_target.uuid
  }
}

app_target.build_configurations.each do |config|
  config.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER' => 'com.lambret.AIMemo',
    'PRODUCT_NAME' => '$(TARGET_NAME)',
    'INFOPLIST_FILE' => '资源/Info.plist',
    'GENERATE_INFOPLIST_FILE' => 'NO',
    'MARKETING_VERSION' => '1.0.0',
    'CURRENT_PROJECT_VERSION' => '1',
    'TARGETED_DEVICE_FAMILY' => '1,2',
    'CODE_SIGN_STYLE' => 'Automatic',
    'DEVELOPMENT_TEAM' => '',
    'ENABLE_PREVIEWS' => 'YES',
    'SWIFT_VERSION' => '5.0',
    'IPHONEOS_DEPLOYMENT_TARGET' => '17.0',
    'SUPPORTED_PLATFORMS' => 'iphoneos iphonesimulator',
    'SUPPORTS_MACCATALYST' => 'NO',
    'ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME' => 'AccentColor',
    'SWIFT_STRICT_CONCURRENCY' => 'minimal',
    'LOCALIZATION_PREFERS_STRING_CATALOGS' => 'YES'
  )
end

test_target.build_configurations.each do |config|
  config.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER' => 'com.lambret.AIMemoTests',
    'PRODUCT_NAME' => '$(TARGET_NAME)',
    'GENERATE_INFOPLIST_FILE' => 'YES',
    'TARGETED_DEVICE_FAMILY' => '1,2',
    'IPHONEOS_DEPLOYMENT_TARGET' => '17.0',
    'SWIFT_VERSION' => '5.0',
    'CODE_SIGN_STYLE' => 'Automatic',
    'DEVELOPMENT_TEAM' => '',
    'SWIFT_STRICT_CONCURRENCY' => 'minimal',
    'TEST_HOST' => '$(BUILT_PRODUCTS_DIR)/AIMemo.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/AIMemo',
    'BUNDLE_LOADER' => '$(TEST_HOST)'
  )
end

ui_test_target.build_configurations.each do |config|
  config.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER' => 'com.lambret.AIMemoUITests',
    'PRODUCT_NAME' => '$(TARGET_NAME)',
    'GENERATE_INFOPLIST_FILE' => 'YES',
    'TARGETED_DEVICE_FAMILY' => '1,2',
    'IPHONEOS_DEPLOYMENT_TARGET' => '17.0',
    'SWIFT_VERSION' => '5.0',
    'CODE_SIGN_STYLE' => 'Automatic',
    'DEVELOPMENT_TEAM' => '',
    'SWIFT_STRICT_CONCURRENCY' => 'minimal',
    'TEST_TARGET_NAME' => 'AIMemo'
  )
end

CORE_FILES.each do |relative_path|
  absolute_path = File.join(ROOT, relative_path)
  raise "Missing core file: #{relative_path}" unless File.file?(absolute_path)

  group = ensure_group(project, File.dirname(relative_path))
  ref = group.new_reference(File.basename(relative_path))
  ref.name = File.basename(relative_path)
  app_target.source_build_phase.add_file_reference(ref)
end

{
  test_target => TEST_FILES,
  ui_test_target => UI_TEST_FILES
}.each do |target, files|
  files.each do |relative_path|
    absolute_path = File.join(ROOT, relative_path)
    raise "Missing test file: #{relative_path}" unless File.file?(absolute_path)

    group = ensure_group(project, File.dirname(relative_path))
    ref = group.new_reference(File.basename(relative_path))
    ref.name = File.basename(relative_path)
    target.source_build_phase.add_file_reference(ref)
  end
end

RESOURCE_FILES.each do |relative_path|
  absolute_path = File.join(ROOT, relative_path)
  raise "Missing resource: #{relative_path}" unless File.exist?(absolute_path)

  group = ensure_group(project, File.dirname(relative_path))
  ref = group.new_reference(File.basename(relative_path))
  ref.name = File.basename(relative_path)
  app_target.resources_build_phase.add_file_reference(ref)
end

info_group = ensure_group(project, '资源')
info_ref = info_group.new_reference('Info.plist')
info_ref.name = 'Info.plist'

project.save

scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(app_target)
scheme.add_test_target(test_target)
scheme.add_test_target(ui_test_target)
scheme.set_launch_target(app_target)
scheme.test_action.code_coverage_enabled = true
scheme.save_as(PROJECT_PATH, 'AIMemo', true)

puts "Generated #{PROJECT_PATH} with #{CORE_FILES.count} app sources, #{TEST_FILES.count} unit test sources, #{UI_TEST_FILES.count} UI test sources, #{RESOURCE_FILES.count} resources."