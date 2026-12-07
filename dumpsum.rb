$LOAD_PATH.unshift File.expand_path("lib", __dir__) if RUBY_ENGINE == "jruby"
require "prism"; require "digest"
t = Process.clock_gettime(Process::CLOCK_MONOTONIC); bytes = 0
# Usage: dumpsum.rb FILE_LIST [DIR]. Paths in FILE_LIST are relative to DIR,
# which defaults to CRuby's lib directory (pass it explicitly on JRuby).
dir = ARGV[1] || RbConfig::CONFIG["rubylibdir"]
File.readlines(ARGV[0], chomp: true).each do |f|
  src = File.binread(File.join(dir, f)); bytes += src.bytesize
  puts "#{Digest::SHA256.hexdigest(Prism.dump(src, filepath: f))} #{f}"
end
warn "#{RUBY_ENGINE} #{bytes / 1024} KiB in #{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - t).round(2)}s"
