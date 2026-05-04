module TestKit
  class AssertionFailed < StandardError; end

  class Test
    @subclasses = []
    class << self
      attr_reader :subclasses
      def inherited(sub)
        @subclasses ||= []
        @subclasses << sub
      end
    end

    def initialize
      @passed = 0
      @failed = []
      @errored = []
    end

    attr_reader :passed, :failed, :errored

    def setup; end
    def teardown; end

    def assert(value, msg = nil)
      raise AssertionFailed, (msg || "expected truthy, got #{value.inspect}") unless value
    end

    def assert_equal(expected, actual, msg = nil)
      return if expected == actual
      raise AssertionFailed, (msg || "expected #{expected.inspect}, got #{actual.inspect}")
    end

    def assert_not_equal(expected, actual, msg = nil)
      return if expected != actual
      raise AssertionFailed, (msg || "expected NOT #{expected.inspect}, got #{actual.inspect}")
    end

    def assert_nil(actual, msg = nil)
      return if actual.nil?
      raise AssertionFailed, (msg || "expected nil, got #{actual.inspect}")
    end

    def assert_raise(klass)
      yield
      raise AssertionFailed, "expected #{klass} to be raised, but nothing was raised"
    rescue AssertionFailed
      raise
    rescue => e
      return if e.is_a?(klass)
      raise AssertionFailed, "expected #{klass}, got #{e.class}: #{e.message}"
    end

    def list_tests
      methods.select { |m| m.to_s.start_with?("test_") }
    end

    def run_all
      list_tests.each do |m|
        begin
          setup
          send(m)
          @passed += 1
        rescue AssertionFailed => e
          @failed << { method: m, message: e.message }
        rescue => e
          @errored << { method: m, message: "#{e.class}: #{e.message}" }
        ensure
          begin
            teardown
          rescue => e
            @errored << { method: m, message: "teardown failed: #{e.class}: #{e.message}" }
          end
        end
      end
      self
    end
  end

  class Runner
    def self.log(report_to, s)
      if report_to.nil?
        JS.global.aireplLog(s)
      else
        report_to.puts(s)
      end
    end

    def self.run(report_to: nil)
      results = Test.subclasses.map { |c| [c.to_s, c.new.run_all] }
      total_pass = 0; total_fail = 0; total_err = 0
      results.each do |name, t|
        log(report_to, "#{name}: pass=#{t.passed} fail=#{t.failed.size} error=#{t.errored.size}")
        t.failed.each { |f| log(report_to, "  FAIL #{f[:method]}: #{f[:message]}") }
        t.errored.each { |e| log(report_to, "  ERROR #{e[:method]}: #{e[:message]}") }
        total_pass += t.passed; total_fail += t.failed.size; total_err += t.errored.size
      end
      log(report_to, "TOTAL: pass=#{total_pass} fail=#{total_fail} error=#{total_err}")
      total_fail + total_err
    end
  end
end
