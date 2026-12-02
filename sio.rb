require "stringio"
class FastStringIO
  attr_accessor :pos
  def initialize(s) = (@string = s; @pos = 0)
  def getbyte
    byte = @string.getbyte(@pos)
    @pos += 1
    byte
  end
end
S = (File.binread(ARGV[0]) * 20).b
N = S.bytesize
def bench(label)
  best = 5.times.map { t = Process.clock_gettime(Process::CLOCK_MONOTONIC); yield; Process.clock_gettime(Process::CLOCK_MONOTONIC) - t }.min
  printf "%-22s %6.1f ns/byte\n", label, best * 1e9 / N
end
bench("StringIO#getbyte")    { io = StringIO.new(S); sum = 0; while (b = io.getbyte); sum += b; end }
bench("FastStringIO#getbyte") { io = FastStringIO.new(S); sum = 0; while (b = io.getbyte); sum += b; end }
bench("String#getbyte(i)")   { i = 0; sum = 0; while (b = S.getbyte(i)); sum += b; i += 1; end }
bench("String#byteslice(i,4)") { i = 0; while i < N; S.byteslice(i, 4); i += 4; end; }
