require "test_helper"

class InvestmentComparison::SalaryProjectionTest < ActiveSupport::TestCase
  def projection(overrides = {})
    InvestmentComparison::SalaryProjection.new(
      { salary: 100_000, salary_growth_rate: 10.0, tax_rate: 32.0, timeframe: 5 }.merge(overrides)
    )
  end

  test "year one is today's salary and growth compounds after" do
    assert_in_delta 100_000, projection.salary(1), 0.01
    assert_in_delta 110_000, projection.salary(2), 0.01
    assert_in_delta 121_000, projection.salary(3), 0.01
  end

  test "marginal rate follows the bracket as salary grows" do
    assert_in_delta 0.32, projection.marginal_rate(1), 1e-9   # 30% + 2% Medicare
    assert_in_delta 0.32, projection.marginal_rate(3), 1e-9   # $121k
    assert_in_delta 0.39, projection.marginal_rate(5), 1e-9   # $146k, 37% + 2%
  end

  test "flat rate is used when projection is off" do
    flat = projection(project_salary_tax: false)
    assert_in_delta 0.32, flat.marginal_rate(5), 1e-9
    assert_in_delta 1_000.0, flat.tax_on_extra_income(5, 3_125), 1e-6
  end

  test "extra income is taxed by stacking it on the salary" do
    # $20k on top of $100k stays in the 30% bracket plus 2% Medicare
    assert_in_delta 6_400, projection.tax_on_extra_income(1, 20_000), 0.01
    # $20k on top of $130k crosses into the 37% bracket
    flat_equivalent = 20_000 * 0.32
    assert_operator projection(salary: 130_000).tax_on_extra_income(1, 20_000), :>, flat_equivalent
  end

  test "rows cover each year of the timeframe" do
    rows = projection.rows
    assert_equal (1..5).to_a, rows.map { |r| r[:year] }
    assert_equal 100_000, rows.first[:salary]
    assert_operator rows.last[:net_income], :>, rows.first[:net_income]
  end
end
