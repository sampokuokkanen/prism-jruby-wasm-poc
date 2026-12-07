# Prism.parse on JRuby (wasm PoC)

Proof of concept: `require "prism"` and `Prism.parse` on JRuby, by running
libprism compiled to WebAssembly (full-fields build from the `@ruby/prism`
2.1.0 npm package) on the JVM with [Endive](https://github.com/bytecodealliance/endive).

- `lib/prism.rb`, `lib/prism/**`: Prism's pure-Ruby side, from CRuby's default gem.
- `lib/prism/wasm.rb`: backend mirroring the C extension API (`Prism::BACKEND = :WASM`).
- `lib/prism/prism.wasm`: libprism wasm (from `@ruby/prism` 2.1.0).
- `lib/prism/prism-wasm.jar`: `prism.wasm` compiled to JVM classes ahead of time with
  Endive (`mvn -f java/pom.xml package`).

Needs JRuby 10.1 or later, which bundles the Endive runtime (1.2.0 in JRuby 10.1.4).
`java/pom.xml` uses the same Endive version, since the compiled classes run on
JRuby's copy of the runtime. Without the jar, or with `PRISM_WASM_INTERPRET=1`,
Endive interprets `prism.wasm` instead.

```
jruby t1.rb
```

## Results

- `Prism.dump` is byte-identical to CRuby with prism 2.1.0 on 400 stdlib files,
  the first 400 of Ruby 4.0.7's lib directory (`stdlib-files.txt`):
  ```
  ruby -e 'gem "prism", "2.1.0"; load "dumpsum.rb"' stdlib-files.txt > cruby.sum
  jruby dumpsum.rb stdlib-files.txt "$(ruby -e 'print RbConfig::CONFIG["rubylibdir"]')" > jruby.sum
  cmp cruby.sum jruby.sum
  ```
- 3.8 MB of source (`stdlib-files.txt`), warm: `Prism.dump` ~1.6 s and
  `Prism.parse` ~2 s with the compiled jar; ~25 s with Endive's interpreter.
  JRuby's built-in parser takes ~0.01 s.
