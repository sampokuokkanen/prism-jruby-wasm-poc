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
S = File.binread(ARGV[0]).b   # ~10 KB, one "file"
N = S.bytesize
def sio(s);  io = StringIO.new(s);     sum = 0; while (b = io.getbyte); sum += b; end; sum; end
def fast(s); io = FastStringIO.new(s); sum = 0; while (b = io.getbyte); sum += b; end; sum; end
def raw(s);  i = 0; sum = 0; while (b = s.getbyte(i)); sum += b; i += 1; end; sum; end
def run(label, m)
  2000.times { send(m, S) }                  # warm up / JIT
  reps = 4000
  t = Process.clock_gettime(Process::CLOCK_MONOTONIC); reps.times { send(m, S) }
  printf "%-22s %5.2f ns/byte\n", label, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t) * 1e9 / (N * reps)
end
run("StringIO#getbyte", :sio); run("FastStringIO#getbyte", :fast); run("String#getbyte(i)", :raw)
