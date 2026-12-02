$LOAD_PATH.unshift File.expand_path("lib", __dir__)
require "prism"
p [Prism::BACKEND, Prism::VERSION]
src = "def f(a, b = 1) = a\n\n# c\nx = [1].map { |y| y + f(2) }\nputs x\n"
r = Prism.parse(src)
p r.success?, r.comments.map { _1.location.start_line }
r.value.statements.body.each { |n| p [n.type, n.location.start_line, n.location.end_line] }
d = r.value.statements.body[0]
p d.name, d.parameters.requireds.map(&:name), d.parameters.optionals.map(&:name), d.equal_loc&.start_line
p Prism.parse("def (").errors.map(&:message).first
r2 = Prism.parse_file(__FILE__)
p r2.value.statements.body.size, r2.source.lines.size
