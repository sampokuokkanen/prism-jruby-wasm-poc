# Prism.parse on JRuby (wasm PoC)

Proof of concept: `require "prism"` and `Prism.parse` on JRuby, by running
libprism compiled to WebAssembly (full-fields build from the `@ruby/prism`
2.1.0 npm package) on the JVM with [Endive](https://github.com/endive-run/endive).

- `lib/prism.rb`, `lib/prism/**`: Prism's pure-Ruby side, from CRuby's default gem.
- `lib/prism/wasm.rb`: backend mirroring the C extension API (`Prism::BACKEND = :WASM`).
- `lib/prism/prism.wasm`: libprism wasm (from `@ruby/prism` 2.1.0).

Needs JRuby 10.1 or later, which bundles the Endive runtime. No other jars are
needed. The wasm runs in Endive's interpreter.

```
jruby t1.rb
```

## Results

- `Prism.dump` was byte-identical to CRuby with prism 2.1.0 on 400 stdlib files
  (`dumpsum.rb stdlib-files.txt <lib dir>`; the list is the first 400 files of
  Ruby 4.0.7's lib directory). Checked with the earlier Chicory version;
  not yet re-checked with Endive.
- 3.8 MB of source (`stdlib-files.txt`): ~25 s with Endive's interpreter. The
  earlier Chicory version, compiling the wasm at runtime, took ~1.8 s, ~1.1 s
  of it in the Ruby-side decoding. JRuby's built-in parser takes ~0.01 s.
