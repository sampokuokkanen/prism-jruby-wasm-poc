# Usage: jruby bench.rb FILE_LIST (absolute paths, one per line)
$LOAD_PATH.unshift File.expand_path("lib", __dir__)
require "prism"
srcs = File.readlines(ARGV[0], chomp: true).map { File.binread(_1) }
kb = srcs.sum(&:bytesize) / 1024
# JRuby's own copy of prism.wasm (semantics-only fields), for comparison
jp = Java::OrgJrubyInternalPrismWasm::Prism.new
opts = Prism.send(:dump_options, {}).to_java_bytes
clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
5.times do |round|
  t = clock.(); dumps = srcs.map { Prism.dump(_1) }; a = clock.() - t
  t = clock.(); srcs.each_with_index { |s, i| Prism.load(s, dumps[i]) }; b = clock.() - t
  t = clock.(); srcs.each { |s| jp.parse(s.to_java_bytes, opts) }; c = clock.() - t
  puts "round #{round}: #{kb} KiB  Prism.dump #{a.round(2)}s  Prism.load #{b.round(2)}s  JRuby's prism.wasm #{c.round(2)}s"
end
