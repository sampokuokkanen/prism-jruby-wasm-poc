# Lists the exports and imports of a wasm file. Uses the Endive bundled with JRuby 10.1+.
m = Java::RunEndiveWasm::Parser.parse(java.io.File.new(ARGV[0] || "lib/prism/prism.wasm"))
es = m.export_section
puts (0...es.export_count).map { es.get_export(_1) }.map { "#{_1.name}:#{_1.export_type}" }.join(" ")
is = m.import_section
puts (0...is.import_count).map { is.get_import(_1).name }.uniq.join(" ")
