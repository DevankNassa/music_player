# Patched: upstream downloads its prebuilt library here. Ours has fixes that
# keep a song's other details when its tags are saved, so it's built from
# rust/ instead, and building without it stops here rather than quietly
# shipping the old one.
unless File.directory?(File.join(__dir__, 'Frameworks', 'audiotags.xcframework'))
  raise 'Run third_party/audiotags/build-ios.sh first (it needs a Mac with rustup).'
end

Pod::Spec.new do |s|
  s.name             = 'audiotags'
  s.version          = '1.4.5'
  s.summary          = 'A newFlutter plugin project.'
  s.description      = <<-DESC
A new Flutter plugin project.
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }
  s.source           = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '9.0'
  s.vendored_frameworks = 'Frameworks/**/*.xcframework'
  s.static_framework = true

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
