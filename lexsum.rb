$LOAD_PATH.unshift File.expand_path("lib", __dir__) if RUBY_ENGINE == "jruby"
# Like dumpsum.rb, for Prism.lex, Prism.parse_lex and Prism::StringQuery
require "prism"; require "digest"
list, root = ARGV
root ||= RbConfig::CONFIG["rubylibdir"]
words = %w[foo foo? foo! Foo _x @a $b if self __FILE__ a= == [] +@ 1x ünï Ü]
File.readlines(list, chomp: true).each do |rel|
  path = File.join(root, rel); src = File.binread(path)
  lex = Prism.lex(src).value.map { |t, s| [t.type, t.location.start_offset, t.location.length, s] }
  pl = Prism.parse_lex(src)
  pl = [pl.value[0].inspect, pl.value[1].map { |t, s| [t.type, t.location.start_offset, s] }, pl.errors.size]
  puts "#{rel} #{Digest::SHA256.hexdigest(Marshal.dump([lex, pl]))}"
end
q = Prism::StringQuery
puts words.map { |w| [q.local?(w), q.constant?(w), q.method_name?(w), q.keyword?(w)] }.inspect
puts ["foo".encode("UTF-16LE"), "\xff".b, "\xff", nil, :foo].map { |w|
  q.local?(w) rescue $!.class
}.inspect
# The file paths, options and token encodings
first = File.join(root, File.readlines(list, chomp: true).first)
puts Prism.lex_file(first, encoding: "EUC-JP", version: "3.3").value.first(20).map { |t, s| [t.type, t.value, t.value.encoding, s] }.inspect
puts Prism.parse_lex_file(first, freeze: true, scopes: [[:a]]).then { |r| [Digest::SHA256.hexdigest(r.value[0].inspect), r.frozen?, r.value[1].size] }.inspect
puts [Prism.lex(nil), Prism.parse_lex(1)].inspect rescue puts $!.inspect
puts Prism.lex_compat("a = 1\nfoo(a)").value.inspect
