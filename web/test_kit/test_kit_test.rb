# Self-test for TestKit. Run by loading both files and calling TestKit::Runner.run.
# Expected: all test_* methods report PASS.

class SmokeTest < TestKit::Test
  def test_assert_truthy_passes
    assert(true)
  end

  def test_assert_equal_passes
    assert_equal(1, 1)
  end

  def test_assert_not_equal_passes
    assert_not_equal(1, 2)
  end

  def test_assert_nil_passes
    assert_nil(nil)
  end

  def test_assert_raise_with_matching_class
    assert_raise(StandardError) { raise StandardError, "boom" }
  end

  def test_setup_and_teardown_run
    # tracked via @ivar; setup sets it, teardown clears it
    assert_equal(:setup_ran, @ivar)
  end

  def setup
    @ivar = :setup_ran
  end

  def teardown
    @ivar = nil
  end
end
