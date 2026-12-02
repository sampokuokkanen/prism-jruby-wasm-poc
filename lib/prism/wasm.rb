# frozen_string_literal: true
# :markup: markdown
# typed: ignore

# Mirrors the API of the C extension by running libprism compiled to
# WebAssembly on the JVM with Chicory. Used on JRuby.

require "java"
require "monitor"

module Prism # :nodoc:
  module LibRubyParser # :nodoc:
    # PoC: Chicory jars and prism.wasm come from local paths. A real build
    # would ship them inside the gem (or use the copies JRuby bundles).
    CHICORY = ENV.fetch("PRISM_CHICORY_DIR", File.expand_path("~/.m2/repository/com/dylibso/chicory"))
    %w[wasm runtime wasi log].each { |name| require "#{CHICORY}/#{name}/1.7.5/#{name}-1.7.5.jar" }
    WASM_PATH = ENV.fetch("PRISM_WASM", File.expand_path("prism.wasm", __dir__))

    java_import "com.dylibso.chicory.wasm.Parser"
    java_import "com.dylibso.chicory.runtime.Instance"
    java_import "com.dylibso.chicory.runtime.ImportValues"
    java_import "com.dylibso.chicory.wasi.WasiPreview1"
    java_import "com.dylibso.chicory.wasi.WasiOptions"

    # Chicory's runtime compiler turns the wasm into JVM bytecode (needs ASM).
    COMPILE = ENV["PRISM_WASM_INTERPRET"].nil?
    if COMPILE
      require "#{CHICORY}/compiler/1.7.5/compiler-1.7.5.jar"
      asm = File.expand_path("~/.m2/repository/org/ow2/asm")
      %w[asm asm-commons asm-tree asm-analysis asm-util].each { |n| require "#{asm}/#{n}/9.9.1/#{n}-9.9.1.jar" }
      java_import "com.dylibso.chicory.compiler.MachineFactoryCompiler"
    end

    MONITOR = Monitor.new

    class << self
      def instance
        @instance ||= begin
          wasi = WasiPreview1.builder.with_options(WasiOptions.builder.build).build
          imports = ImportValues.builder.add_function(*wasi.to_host_functions).build
          builder = Instance.builder(Parser.parse(java.io.File.new(WASM_PATH)))
            .with_import_values(imports).with_start(false)
          builder.with_machine_factory { |i| MachineFactoryCompiler.compile(i) } if COMPILE
          inst = builder.build
          inst.export("_initialize").apply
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

      # Runs pm_serialize_parse in the wasm instance and returns the
      # serialized bytes as a binary String.
      def serialize_parse(source, options)
        MONITOR.synchronize do
          buffer = call("pm_buffer_new")
          source_ptr = malloc_bytes(source.b)
          options_ptr = malloc_bytes(options)
          begin
            call("pm_serialize_parse", buffer, source_ptr, source.bytesize, options_ptr)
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

    # PoC: lex, lex_file, parse_lex and parse_lex_file need
    # pm_serialize_lex / pm_serialize_parse_lex, which this prism.wasm
    # doesn't export.

    private

    def read_file(filepath, options)
      filepath = File.path(filepath)
      options[:filepath] = filepath
      raise Errno::EISDIR, filepath if File.directory?(filepath)
      File.binread(filepath)
    end

    def dump_common(source, options) # :nodoc:
      raise ArgumentError, "PoC: raise_error is not supported yet" if options.delete(:raise_error)
      dumped = LibRubyParser.serialize_parse(source, dump_options(options))
      dumped.freeze if options.fetch(:freeze, false)
      dumped
    end

    def parse_common(code, options) # :nodoc:
      Serialize.load_parse(code, dump_common(code, options), options.fetch(:freeze, false))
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
end
