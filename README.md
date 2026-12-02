# Prism.parse on JRuby (wasm PoC)

Proof of concept: `require "prism"` and `Prism.parse` on JRuby, by running
libprism compiled to WebAssembly (full-fields build from the `@ruby/prism`
2.1.0 npm package) on the JVM with [Chicory](https://github.com/dylibso/chicory).

- `lib/prism.rb`, `lib/prism/**`: Prism's pure-Ruby side, from CRuby's default gem.
- `lib/prism/wasm.rb`: backend mirroring the C extension API (`Prism::BACKEND = :WASM`).
- `lib/prism/prism.wasm`: libprism wasm (from `@ruby/prism` 2.1.0).

Chicory 1.7.5 jars (and ASM 9.9.1 for the runtime compiler) are loaded from
`~/.m2` (override with `PRISM_CHICORY_DIR`; `PRISM_WASM_INTERPRET=1` uses the interpreter).

```
jruby t1.rb
```

## Results

- `Prism.dump` is byte-identical to CRuby on 400 stdlib files (`dumpsum.rb`).
- 3.8 MB of source: ~1.8 s with runtime-compiled wasm, ~1.1 s Ruby-side decode when warm
  (JRuby's built-in parser: ~0.01 s).
