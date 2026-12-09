# Prism.parse on JRuby (wasm PoC)

Proof of concept: `require "prism"` and `Prism.parse` on JRuby, by running
libprism 2.1.0 compiled to WebAssembly on the JVM with [Endive](https://github.com/bytecodealliance/endive).

- `lib/prism.rb`, `lib/prism/**`: Prism's pure-Ruby side, from CRuby's default gem.
- `lib/prism/wasm.rb`: backend mirroring the C extension API (`Prism::BACKEND = :WASM`).
- `lib/prism/prism.wasm`: libprism wasm, built from the prism 2.1.0 gem's sources with
  wasi-sdk 33 and the flags of ruby/prism's `java-wasm` target (ruby/prism#4533), but
  with all fields serialized, like the C extension:
  ```
  cd "$(ruby -e 'gem "prism", "2.1.0"; print Gem.loaded_specs["prism"].full_gem_path')"
  $WASI_SDK_PATH/bin/clang -Iinclude -DPRISM_EXCLUDE_PRETTYPRINT -DPRISM_EXPORT_SYMBOLS \
    -D_WASI_EMULATED_MMAN -lwasi-emulated-mman -g0 -Os -std=c99 -Wall -Werror -Wextra \
    -Wpedantic -Wundef -Wconversion -Wno-missing-braces -fvisibility=hidden \
    -Wimplicit-fallthrough -Wl,--export-all -Wl,--no-entry -mexec-model=reactor \
    -o prism.wasm $(find src -name '*.c' | sort)
  ```
- `lib/prism/prism-wasm.jar`: `prism.wasm` compiled ahead of time with Endive
  (`mvn -f java/pom.xml package`): to native code for 64-bit Linux, macOS and Windows
  (Endive's experimental Redline compiler, as in JRuby's own copy of prism.wasm), and
  to JVM classes for other platforms.

Needs JRuby 10.1 or later, which bundles the Endive runtime (1.2.0 in JRuby 10.1.4).
The compiled classes run on JRuby's copy of the runtime, so `java/pom.xml` depends
on that version. It compiles with Endive 1.3.0 for `methodSplitting`; the output
only calls runtime APIs that 1.2.0 has. `PRISM_WASM_BYTECODE=1` skips the native code. Without
the jar, or with `PRISM_WASM_INTERPRET=1`, Endive interprets `prism.wasm` instead.
All three give the same output.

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
- `Prism.lex`, `Prism.parse_lex` and `Prism::StringQuery` match CRuby on the same files
  (`lexsum.rb`, run the same way), so IRB 1.19, which lexes with prism for
  colorizing and indentation, runs on JRuby with this backend. Not supported yet:
  the `raise_error:` option, which raises `ArgumentError`.
- `Prism.dump` on 3.8 MB of source (`stdlib-files.txt`, `jruby bench.rb`), warm:

  | | `-Os` (this build) | `-Oz` (the npm package) |
  |---|---|---|
  | Native code | 0.11 s | 0.15 s |
  | JVM bytecode | 0.41 s | 0.32 s |
  | JVM bytecode without `methodSplitting` | | 1.6 s |
  | Endive's interpreter | ~20 s | ~25 s |
  | JRuby's own prism.wasm, native (fewer fields) | 0.12 s | |

  `Prism.load` takes 0.3 s more, so `Prism.parse` takes 0.4 s. From a cold start,
  the `dumpsum.rb` check above takes 0.55 s with native code and 2.1 s with bytecode.
- HotSpot never JIT-compiles a method over 8000 bytes of bytecode. Prism's four
  biggest functions compile to 8 to 64 KB methods. Without `methodSplitting` they
  run in the JVM interpreter, which is where 80% of the time goes.
