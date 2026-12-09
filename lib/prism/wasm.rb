# frozen_string_literal: true
# :markup: markdown
# typed: ignore

# Mirrors the API of the C extension by running libprism compiled to
# WebAssembly on the JVM with Endive. Used on JRuby.

require "java"
require "monitor"

module Prism # :nodoc:
  module LibRubyParser # :nodoc:
    # Endive (run.endive) is bundled with JRuby 10.1+. prism-wasm.jar holds prism.wasm compiled
    # ahead of time (java/pom.xml), to native code for 64-bit Linux, macOS and Windows and to
    # JVM classes for everything else. Without the jar, Endive interprets prism.wasm.
    WASM_PATH = ENV.fetch("PRISM_WASM", File.expand_path("prism.wasm", __dir__))
    JAR_PATH = File.expand_path("prism-wasm.jar", __dir__)
    COMPILED = File.exist?(JAR_PATH) && !ENV["PRISM_WASM_INTERPRET"]
    # Set PRISM_WASM_BYTECODE=1 to skip the native code
    BYTECODE_ONLY = !!ENV["PRISM_WASM_BYTECODE"]

    java_import "run.endive.wasm.Parser"
    java_import "run.endive.runtime.Instance"
    java_import "run.endive.runtime.ImportValues"
    java_import "run.endive.runtime.ByteArrayMemory"
    java_import "run.endive.wasi.WasiPreview1"
    java_import "run.endive.wasi.WasiOptions"

    if COMPILED
      require JAR_PATH
      java_import "io.github.sampokuokkanen.prism.wasm.PrismWasm"
    end

    MONITOR = Monitor.new

    class << self
      def instance
        @instance ||= begin
          wasi = WasiPreview1.builder.with_options(WasiOptions.builder.build).build
          imports = ImportValues.builder.add_function(*wasi.to_host_functions).build
          # The module is a WASI reactor: Endive runs its _initialize export on build
          builder =
            if COMPILED && !BYTECODE_ONLY && PrismWasm.native_provider.present?
              # Native code for this platform, run by the redline runner bundled in JRuby
              PrismWasm.builder
            elsif COMPILED
              # About 4x slower than native. The jar is built with methodSplitting, or prism's
              # biggest functions would be too big for HotSpot to JIT-compile.
              # Compiled code is faster on byte[] memory, as in ruby/prism's java/wasm
              Instance.builder(PrismWasm.load).with_machine_factory(PrismWasm.new.machine_factory)
                .with_memory_factory { |limits| ByteArrayMemory.new(limits) }
            else
              Instance.builder(Parser.parse(java.io.File.new(WASM_PATH)))
            end
          inst = builder.with_import_values(imports).with_start(false).with_initialize(true).build
          @fn = Hash.new { |h, k| h[k] = inst.export(k) }
          inst
        end
      end

      def call(name, *args)
        instance
        @fn[name].apply(*args.map { |a| a.to_java(:long) })&.first
      end

      def memory
        instance.memory
      end

      def malloc_bytes(string)
        # + 1 to never get an address of 0, which pm_parser_init() asserts
        ptr = call("malloc", string.bytesize + 1)
        memory.write(ptr, string.to_java_bytes) unless string.empty?
        memory.write_byte(ptr + string.bytesize, 0)
        ptr
      end

      # Runs pm_serialize_parse, pm_serialize_lex or pm_serialize_parse_lex in
      # the wasm instance and returns the serialized bytes as a binary String.
      def serialize(function, source, options)
        check_string(source)
        MONITOR.synchronize do
          buffer = call("pm_buffer_new")
          source_ptr = malloc_bytes(source.b)
          options_ptr = malloc_bytes(options)
          begin
            call(function, buffer, source_ptr, source.bytesize, options_ptr)
            value = call("pm_buffer_value", buffer)
            length = call("pm_buffer_length", buffer)
            String.from_java_bytes(memory.read_bytes(value, length))
          ensure
            call("free", options_ptr)
            call("free", source_ptr)
            call("pm_buffer_free", buffer)
          end
        end
      end

      # Runs one of the pm_string_query_* functions. Returns -1 (error), 0
      # (false) or 1 (true), as pm_string_query_t.
      # Raises the TypeError the C extension raises for a non-String
      def check_string(value)
        return if value.is_a?(String)
        raise TypeError, "wrong argument type #{value.class} (expected String)"
      end

      def string_query(function, string, encoding_name)
        MONITOR.synchronize do
          string_ptr = malloc_bytes(string.b)
          encoding_ptr = malloc_bytes(encoding_name.b)
          begin
            [call(function, string_ptr, string.bytesize, encoding_ptr)].pack("l").unpack1("l")
          ensure
            call("free", encoding_ptr)
            call("free", string_ptr)
          end
        end
      end
    end
  end

  private_constant :LibRubyParser

  VERSION = %i[MAJOR_VERSION MINOR_VERSION PATCH_VERSION].map { Serialize.const_get(_1) }.join(".").freeze

  class << self
    def dump(source, **options)
      dump_common(source, options)
    end

    def dump_file(filepath, **options)
      dump_common(read_file(filepath, options), options)
    end

    def parse(code, **options)
      parse_common(code, options)
    end

    def parse_file(filepath, **options)
      parse_common(read_file(filepath, options), options)
    end

    def parse_stream(stream, **options)
      source = +""
      while (line = stream.gets)
        source << line
      end
      parse_common(source, options)
    end

    def parse_comments(code, **options)
      parse(code, **options).comments
    end

    def parse_file_comments(filepath, **options)
      parse_file(filepath, **options).comments
    end

    def parse_success?(code, **options)
      parse(code, **options).success?
    end

    def parse_failure?(code, **options)
      !parse_success?(code, **options)
    end

    def parse_file_success?(filepath, **options)
      parse_file(filepath, **options).success?
    end

    def parse_file_failure?(filepath, **options)
      !parse_file_success?(filepath, **options)
    end

    def profile(source, **options)
      dump(source, **options)
      nil
    end

    def profile_file(filepath, **options)
      dump_file(filepath, **options)
      nil
    end

    def lex(code, **options)
      lex_common(code, options)
    end

    def lex_file(filepath, **options)
      lex_common(read_file(filepath, options), options)
    end

    def parse_lex(code, **options)
      parse_lex_common(code, options)
    end

    def parse_lex_file(filepath, **options)
      parse_lex_common(read_file(filepath, options), options)
    end

    private

    def read_file(filepath, options)
      filepath = File.path(filepath)
      options[:filepath] = filepath
      raise Errno::EISDIR, filepath if File.directory?(filepath)
      File.binread(filepath)
    end

    def dump_common(source, options) # :nodoc:
      reject_raise_error(options)
      dumped = LibRubyParser.serialize("pm_serialize_parse", source, dump_options(options))
      dumped.freeze if options.fetch(:freeze, false)
      dumped
    end

    def reject_raise_error(options) # :nodoc:
      raise ArgumentError, "PoC: raise_error is not supported yet" if options.delete(:raise_error)
    end

    def parse_common(code, options) # :nodoc:
      Serialize.load_parse(code, dump_common(code, options), options.fetch(:freeze, false))
    end

    def lex_common(code, options) # :nodoc:
      reject_raise_error(options)
      serialized = LibRubyParser.serialize("pm_serialize_lex", code, dump_options(options))
      Serialize.load_lex(code, serialized, options.fetch(:freeze, false))
    end

    def parse_lex_common(code, options) # :nodoc:
      reject_raise_error(options)
      serialized = LibRubyParser.serialize("pm_serialize_parse_lex", code, dump_options(options))
      Serialize.load_parse_lex(code, serialized, options.fetch(:freeze, false))
    end

    # Options encoding, copied from prism/ffi.rb.
    def dump_options_command_line(options)
      command_line = options.fetch(:command_line, "")
      raise ArgumentError, "command_line must be a string" unless command_line.is_a?(String)

      command_line.each_char.inject(0) do |value, char|
        case char
        when "a" then value | 0b000001
        when "e" then value | 0b000010
        when "l" then value | 0b000100
        when "n" then value | 0b001000
        when "p" then value | 0b010000
        when "x" then value | 0b100000
        else raise ArgumentError, "invalid command_line option: #{char}"
        end
      end
    end

    # Return the value that should be dumped for the version option.
    def dump_options_version(version)
      case version
      when "current"
        version_string_to_number(RUBY_VERSION) || raise(CurrentVersionError, RUBY_VERSION)
      when "latest"
        0 # Handled in pm_parser_init
      when "nearest", nil
        dump = version_string_to_number(RUBY_VERSION)
        return dump if dump
        if RUBY_VERSION < "3.3"
          version_string_to_number("3.3")
        else
          0 # Handled in pm_parser_init
        end
      else
        version_string_to_number(version) || raise(ArgumentError, "invalid version: #{version}")
      end
    end

    # Converts a version string like "4.0.0" or "4.0" into a number.
    # Returns nil if the version is unknown.
    def version_string_to_number(version)
      case version
      when /\A3\.3(\.\d+)?\z/
        1
      when /\A3\.4(\.\d+)?\z/
        2
      when /\A3\.5(\.\d+)?\z/, /\A4\.0(\.\d+)?\z/
        3
      when /\A4\.1(\.\d+)?\z/
        4
      end
    end

    # The set of options that are understood by the parsing APIs. Note that
    # raise_error is not listed here because it is deleted from the options
    # hash by raise_error_format_type before the options are dumped.
    DUMP_OPTIONS_KEYS = [:attach_comments, :command_line, :encoding, :filepath, :freeze, :frozen_string_literal, :line, :main_script, :partial_script, :scopes, :version].freeze
    private_constant :DUMP_OPTIONS_KEYS

    # Convert the given options into a serialized options string.
    def dump_options(options)
      unknown_keys = options.keys - DUMP_OPTIONS_KEYS
      raise ArgumentError, "unknown keyword: #{unknown_keys.first}" unless unknown_keys.empty?

      template = +""
      values = []

      template << "L"
      if (filepath = options[:filepath])
        values.push(filepath.bytesize, filepath.b)
        template << "A*"
      else
        values << 0
      end

      template << "l"
      values << options.fetch(:line, 1)

      template << "L"
      if (encoding = options[:encoding])
        name = encoding.is_a?(Encoding) ? encoding.name : encoding
        values.push(name.bytesize, name.b)
        template << "A*"
      else
        values << 0
      end

      template << "C"
      values << (options.fetch(:frozen_string_literal, false) ? 1 : 0)

      template << "C"
      values << dump_options_command_line(options)

      template << "C"
      values << dump_options_version(options[:version])

      template << "C"
      values << (options[:encoding] == false ? 1 : 0)

      template << "C"
      values << (options.fetch(:main_script, false) ? 1 : 0)

      template << "C"
      values << (options.fetch(:partial_script, false) ? 1 : 0)

      template << "C"
      values << (options.fetch(:freeze, false) ? 1 : 0)

      template << "C"
      values << (options.fetch(:attach_comments, false) ? 1 : 0)

      template << "L"
      if (scopes = options[:scopes])
        values << scopes.length

        scopes.each do |scope|
          locals = nil
          forwarding = 0

          case scope
          when Array
            locals = scope
          when Scope
            locals = scope.locals

            scope.forwarding.each do |forward|
              case forward
              when :*     then forwarding |= 0x1
              when :**    then forwarding |= 0x2
              when :&     then forwarding |= 0x4
              when :"..." then forwarding |= 0x8
              else raise ArgumentError, "invalid forwarding value: #{forward}"
              end
            end
          else
            raise TypeError, "wrong argument type #{scope.class.inspect} (expected Array or Prism::Scope)"
          end

          template << "L"
          values << locals.length

          template << "C"
          values << forwarding

          locals.each do |local|
            name = local.name
            template << "L"
            values << name.bytesize

            template << "A*"
            values << name.b
          end
        end
      else
        values << 0
      end

      values.pack(template)
    end
  end

  # Class-level methods the C extension defines on StringQuery
  class StringQuery # :nodoc:
    class << self
      def local?(string)
        query("pm_string_query_local", string)
      end

      def constant?(string)
        query("pm_string_query_constant", string)
      end

      def method_name?(string)
        query("pm_string_query_method_name", string)
      end

      def keyword?(string)
        query("pm_string_query_keyword", string)
      end

      private

      def query(function, string)
        LibRubyParser.check_string(string)
        case LibRubyParser.string_query(function, string, string.encoding.name)
        when -1 then raise ArgumentError, "Invalid or non ascii-compatible encoding"
        when 0 then false
        when 1 then true
        end
      end
    end
  end
end
