S = File.binread(ARGV[0]).b
N = S.bytesize
def sum_lit(s, n);  i = 0; sum = 0; while i < n; sum += 7; i += 1; end; sum; end
def sum_var(s, n);  v = 7; i = 0; sum = 0; while i < n; sum += v; i += 1; end; sum; end
def sum_i(s, n);    i = 0; sum = 0; while i < n; sum += i; i += 1; end; sum; end
def gb_lt(s, n);    i = 0; c = 0; while i < n; c += 1 if s.getbyte(i) < 128; i += 1; end; c; end
def gb_sum(s, n);   i = 0; sum = 0; while i < n; sum += s.getbyte(i); i += 1; end; sum; end
def ord_sum(s, n);  i = 0; sum = 0; while i < n; sum += 7.ord; i += 1; end; sum; end
def run(m)
  3000.times { send(m, S, N) }
  reps = 5000
  t = Process.clock_gettime(Process::CLOCK_MONOTONIC); reps.times { send(m, S, N) }
  printf "%-9s %5.2f ns/iter\n", m, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t) * 1e9 / (N * reps)
end
%i[sum_lit sum_var sum_i ord_sum gb_lt gb_sum].each { run(_1) }
