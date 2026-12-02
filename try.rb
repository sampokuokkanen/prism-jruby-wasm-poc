require 'java'
# Prism's pure Ruby side, from CRuby's default gem, minus the backend
$LOAD_PATH.unshift ARGV[0]
module Prism; BACKEND = :JRUBY; end
src = "def f(a, b = 1) = a\n\n# c\nx = [1].map { |y| y + f(2) }\n"
prism = Java::OrgJrubyInternalPrismWasm::Prism.new rescue Java::OrgRuby_langPrismWasm::Prism.new
opts = "".b  # options: empty metadata = defaults?
bytes = prism.parse(src.to_java_bytes, 0, src.bytesize, [0].pack("C*").to_java_bytes)
s = String.from_java_bytes(bytes)
p s[0, 16].bytes
