module InvestmentComparison
  # The same ETF portfolio and contributions as the investment bond, but held
  # in your own name: dividends are taxed at your marginal rate each year
  # (franking credits offset it) and selling triggers capital gains tax with
  # the 50% discount. This is the baseline that shows what the bond's tax
  # treatment is worth.
  class DirectEtfScenario < BaseScenario
    CGT_DISCOUNT = 0.5

    def initialize(params)
      super
      @capital_return = params[:etf_return_rate].to_f / 100.0
      @dividend_yield = params[:etf_dividend_yield].to_f / 100.0
    end

    def calculate
      value = @initial_capital
      cost_base = @initial_capital
      contributed = @initial_capital
      annual_savings = @monthly_savings * 12
      yearly_data = []

      (1..@timeframe).each do |year|
        base = value + annual_savings / 2.0
        capital_growth = base * @capital_return
        dividends = base * @dividend_yield
        franking_credits = dividends * FRANKED_SHARE * (FRANKING_RATE / (1 - FRANKING_RATE))
        dividend_tax = (dividends + franking_credits) * tax_rate_at_year(year)
        # Franking credits are refundable, so low earners can end up ahead.
        reinvested = dividends - dividend_tax + franking_credits

        value += annual_savings + capital_growth + reinvested
        cost_base += annual_savings + reinvested
        contributed += annual_savings

        gain = [value - cost_base, 0.0].max
        cgt = @salary_projection.tax_on_extra_income(year, gain * CGT_DISCOUNT)

        yearly_data << format_snapshot(
          year: year,
          asset_value: value,
          loan_balance: 0.0,
          equity: value - cgt,
          annual_income: dividends,
          annual_costs: dividend_tax,
          tax_benefit: franking_credits,
          cumulative_invested: contributed
        ).merge(liquidation_tax: cgt.round(0))
      end

      {
        name: "Direct ETFs",
        color: "#06b6d4",
        yearly_data: yearly_data,
        upfront: @initial_capital.round(0),
        notes: [
          "Equity is after tax: it deducts the capital gains tax (50% discount) you would owe if you sold that year. " \
          "Dividends are reinvested after tax; franking credits assume #{(FRANKED_SHARE * 100).round}% of dividends are franked."
        ]
      }
    end
  end
end
