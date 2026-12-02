$LOAD_PATH.unshift File.expand_path("lib", __dir__)
require "prism"
srcs = File.readlines(ARGV[0], chomp: true).map { File.binread(_1) }
dumps = srcs.map { Prism.dump(_1) }
3.times { srcs.each_with_index { |s, i| Prism.load(s, dumps[i]) } }
