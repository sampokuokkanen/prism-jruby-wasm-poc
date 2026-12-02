S = File.binread(ARGV[0]).b
N = S.bytesize
def empty(s, n);   i = 0; while i < n; i += 1; end; i; end
def sum_only(s, n); i = 0; sum = 0; while i < n; sum += 1; i += 1; end; sum; end
def gb(s, n);      i = 0; while i < n; s.getbyte(i); i += 1; end; i; end
def gb_sum(s, n);  i = 0; sum = 0; while i < n; sum += s.getbyte(i); i += 1; end; sum; end
def gb_nil(s, n);  i = 0; sum = 0; while (b = s.getbyte(i)); sum += b; i += 1; end; sum; end
def bsize(s, n);   i = 0; while i < n; s.bytesize; i += 1; end; i; end
def run(m)
  3000.times { send(m, S, N) }
  reps = 5000
  t = Process.clock_gettime(Process::CLOCK_MONOTONIC); reps.times { send(m, S, N) }
  printf "%-9s %5.2f ns/iter\n", m, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t) * 1e9 / (N * reps)
end
%i[empty sum_only bsize gb gb_sum gb_nil].each { run(_1) }
