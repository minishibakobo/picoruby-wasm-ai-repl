class ReplPersistenceTest < TestKit::Test
  def test_format_creates_run_separators
    runs = ["Lib.cube(0xff0000)", "Lib.sphere(0x00ff00)"]
    out = Repl::Persistence.format(runs)
    assert(out.include?("# ============ run 1 ============"))
    assert(out.include?("# ============ run 2 ============"))
    assert(out.include?("Lib.cube(0xff0000)"))
    assert(out.include?("Lib.sphere(0x00ff00)"))
  end

  def test_parse_splits_runs_by_separator
    text = "# ============ run 1 ============\nLib.cube(1)\n\n# ============ run 2 ============\nLib.cube(2)\n"
    runs = Repl::Persistence.parse(text)
    assert_equal(2, runs.length)
    assert(runs[0].include?("Lib.cube(1)"))
    assert(runs[1].include?("Lib.cube(2)"))
  end

  def test_parse_skips_pure_comment_chunks
    text = "# header line\n# only comments\n"
    runs = Repl::Persistence.parse(text)
    assert_equal(0, runs.length)
  end

  def test_parse_keeps_non_comment_lines
    text = "Lib.cube(1)\n# trailing comment\nLib.sphere(2)\n"
    runs = Repl::Persistence.parse(text)
    assert_equal(1, runs.length)
    assert(runs[0].include?("Lib.cube(1)"))
    assert(runs[0].include?("Lib.sphere(2)"))
  end
end
