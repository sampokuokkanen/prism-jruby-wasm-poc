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
  pl = [pl.value[0].inspect.bytesize, pl.value[1].map { |t, s| [t.type, t.location.start_offset, s] }, pl.errors.size]
  puts "#{rel} #{Digest::SHA256.hexdigest(Marshal.dump([lex, pl]))}"
end
puts words.map { |w| [Prism::StringQuery.local?(w), Prism::StringQuery.constant?(w), Prism::StringQuery.method_name?(w)] }.inspect
puts Prism.lex_compat("a = 1\nfoo(a)").value.inspect
