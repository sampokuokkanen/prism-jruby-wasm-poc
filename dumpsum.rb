$LOAD_PATH.unshift File.expand_path("lib", __dir__) if RUBY_ENGINE == "jruby"
require "prism"; require "digest"
t = Process.clock_gettime(Process::CLOCK_MONOTONIC); bytes = 0
File.readlines(ARGV[0], chomp: true).each do |f|
  src = File.binread(f); bytes += src.bytesize
  puts "#{Digest::SHA256.hexdigest(Prism.dump(src, filepath: f))} #{f}"
end
warn "#{RUBY_ENGINE} #{bytes / 1024} KiB in #{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - t).round(2)}s"
