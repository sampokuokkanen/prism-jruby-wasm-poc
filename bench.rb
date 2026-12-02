$LOAD_PATH.unshift File.expand_path("lib", __dir__)
require "prism"
srcs = File.readlines(ARGV[0], chomp: true).map { File.binread(_1) }
kb = srcs.sum(&:bytesize) / 1024
jp = Java::OrgJrubyInternalPrismWasm::Prism.new
3.times do |round|
  t = Process.clock_gettime(Process::CLOCK_MONOTONIC); srcs.each { Prism.dump(_1) }
  a = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t
  t = Process.clock_gettime(Process::CLOCK_MONOTONIC); srcs.each { |s| jp.parse(s.to_java_bytes, 0, s.bytesize, [0].pack("C").to_java_bytes) rescue nil }
  b = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t
  t = Process.clock_gettime(Process::CLOCK_MONOTONIC); srcs.each { Prism.parse(_1) }
  c = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t
  puts "round #{round}: #{kb} KiB  wasm dump #{a.round(2)}s  jruby bundled wasm #{b.round(2)}s  full Prism.parse #{c.round(2)}s"
end
