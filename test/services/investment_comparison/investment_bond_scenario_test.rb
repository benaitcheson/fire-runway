require "test_helper"

class InvestmentComparison::InvestmentBondScenarioTest < ActiveSupport::TestCase
  def params(overrides = {})
    { initial_capital: 100_000, monthly_savings: 1_000, salary: 150_000, salary_growth_rate: 0.0,
      tax_rate: 39.0, timeframe: 15, etf_return_rate: 7.0, etf_dividend_yield: 3.0,
      bond_tax_rate: 30.0, bond_fee_rate: 1.0,
      property_price: 700_000, property_interest_rate: 6.5, property_rental_yield: 3.0,
      property_growth_rate: 5.0, nab_loan_amount: 100_000, nab_interest_rate: 7.0,
      nab_small_loan_premium: 2.0, nab_loan_term: 10, hybrid_property_year: 3,
      hybrid_nab_loan_amount: 100_000, max_properties: 3 }.merge(overrides)
  end

  def bond(overrides = {}) = InvestmentComparison::InvestmentBondScenario.new(params(overrides)).calculate
  def etf(overrides = {}) = InvestmentComparison::DirectEtfScenario.new(params(overrides)).calculate
  def year(result, n) = result[:yearly_data].find { |r| r[:year] == n }

  test "growth is taxed and charged inside the bond" do
    first = year(bond, 1)
    # base 106,000: 7% growth + 3% dividends - 1% fees = 9,540 earnings.
    # Franking credits are 0.3 * 3,180 = 954, so tax = 30% * (9,540 + 954) - 954
    assert_in_delta 0.30 * (9_540 + 954) - 954, first[:internal_tax], 1
    assert_in_delta 1_060, first[:fees], 1
    assert_in_delta 100_000 + 12_000 + 9_540 - first[:internal_tax], first[:asset_value], 1
  end

  test "withdrawals are taxed in the first 8 years, tapering, then free after year 10" do
    result = bond
    assert_operator year(result, 5)[:liquidation_tax], :>, 0
    assert_operator year(result, 9)[:liquidation_tax], :<, year(result, 8)[:liquidation_tax] * 1.6 # growth keeps rising
    assert_operator year(result, 10)[:liquidation_tax], :>, 0
    assert_equal 0, year(result, 11)[:liquidation_tax]
    assert_equal year(result, 11)[:asset_value], year(result, 11)[:equity]
  end

  test "the 30 percent offset means no extra tax for someone on 30 percent or less" do
    low = bond(salary: 40_000, tax_rate: 18.0)
    assert_equal 0, year(low, 3)[:liquidation_tax]
  end

  test "bond beats direct ETFs for a top-bracket earner on an income-heavy portfolio" do
    rich = { salary: 250_000, tax_rate: 47.0, etf_return_rate: 2.0, etf_dividend_yield: 6.0, bond_fee_rate: 0.5 }
    assert_operator year(bond(rich), 15)[:equity], :>, year(etf(rich), 15)[:equity]
  end

  test "direct ETFs win for a mid-bracket earner on a growth portfolio at the 30 percent bond rate" do
    # Deferred, discounted capital gains beat paying 30% on growth every year.
    assert_operator year(etf, 15)[:equity], :>, year(bond, 15)[:equity]
  end

  test "bond loses to direct ETFs for a low earner" do
    low = { salary: 30_000, tax_rate: 18.0 }
    assert_operator year(etf(low), 15)[:equity], :>, year(bond(low), 15)[:equity]
  end

  test "direct ETFs deduct capital gains tax with the discount" do
    result = etf
    row = year(result, 15)
    assert_operator row[:liquidation_tax], :>, 0
    assert_operator row[:equity], :<, row[:asset_value]
    assert_operator row[:tax_benefit], :>, 0 # franking credits
  end

  test "calculator includes both scenarios, the projection and the comparison" do
    results = InvestmentComparison::Calculator.new(params(salary_growth_rate: 5.0)).call
    names = results[:scenarios].map { |s| s[:name] }
    assert_includes names, "Investment Bond"
    assert_includes names, "Direct ETFs"
    assert_equal 15, results[:salary_projection][:rows].size
    assert_equal 15, results[:bond_vs_etf].size
    assert_equal names.size, results[:salary_projection][:rows].first[:offsets].size
  end

  test "projected salary raises the negative gearing offset as the rate climbs" do
    p = params(salary: 120_000, salary_growth_rate: 8.0, property_price: 700_000,
               property_interest_rate: 6.5, property_rental_yield: 3.0, property_growth_rate: 5.0)
    projecting = InvestmentComparison::PropertyScenario.new(p).calculate
    flat = InvestmentComparison::PropertyScenario.new(p.merge(project_salary_tax: false, tax_rate: 32.0)).calculate
    assert_equal year(flat, 1)[:tax_benefit], year(projecting, 1)[:tax_benefit]
    assert_operator year(projecting, 10)[:tax_benefit], :>, year(flat, 10)[:tax_benefit]
  end
end
