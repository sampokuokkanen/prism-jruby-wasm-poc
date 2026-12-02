Dir[File.expand_path("~/.m2/repository/com/dylibso/chicory/{runtime,wasm,wasi,log}/1.7.5/*-1.7.5.jar")].each { require _1 }
m = Java::ComDylibsoChicoryWasm::Parser.parse(java.io.File.new("npm/package/src/prism.wasm"))
es = m.export_section
puts (0...es.export_count).map { es.get_export(_1) }.map { "#{_1.name}:#{_1.export_type}" }.join(" ")
is = m.import_section
puts (0...is.import_count).map { is.get_import(_1).name }.uniq.join(" ")
