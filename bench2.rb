$LOAD_PATH.unshift File.expand_path("lib", __dir__)
require "prism"
srcs = File.readlines(ARGV[0], chomp: true).map { File.binread(_1) }
dumps = srcs.map { Prism.dump(_1) }
6.times do |round|
  t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  srcs.each_with_index { |s, i| Prism.load(s, dumps[i]) }
  puts "load round #{round}: #{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - t).round(2)}s" if round.even? || round == 5
end
