module InvestmentComparison
  # Australian investment (insurance) bond: a tax-paid wrapper around a managed
  # fund. Earnings are taxed inside the bond at up to the 30% company rate, so
  # you never declare them personally. Withdraw after 10 years and the proceeds
  # are tax-free; withdraw sooner and part of the growth is assessable, with a
  # 30% tax offset for the tax the bond already paid.
  #
  # The 125% rule: contributions in a year that exceed 125% of the previous
  # year's start a new 10-year clock. Steady monthly savings never trip it, and
  # the opening lump sum is year one's contribution, so none of this is modelled.
  class InvestmentBondScenario < BaseScenario
    BOND_TAX_OFFSET = 0.30

    def initialize(params)
      super
      @capital_return = params[:etf_return_rate].to_f / 100.0
      @dividend_yield = params[:etf_dividend_yield].to_f / 100.0
      @fee_rate = params[:bond_fee_rate].to_f / 100.0
      @internal_tax_rate = params[:bond_tax_rate].to_f / 100.0
    end

    def calculate
      balance = @initial_capital
      contributed = @initial_capital
      annual_savings = @monthly_savings * 12
      yearly_data = []

      (1..@timeframe).each do |year|
        # Contributions are spread through the year, so earn half a year.
        base = balance + annual_savings / 2.0
        dividends = base * @dividend_yield
        franking_credits = dividends * FRANKED_SHARE * (FRANKING_RATE / (1 - FRANKING_RATE))
        fees = base * @fee_rate
        earnings = base * @capital_return + dividends - fees
        # Growth is taxed as it accrues (no CGT discount); franking credits
        # the bond receives offset its tax.
        taxable = earnings + franking_credits
        internal_tax = [taxable * @internal_tax_rate - franking_credits, 0.0].max

        balance += annual_savings + earnings - internal_tax
        contributed += annual_savings

        growth = [balance - contributed, 0.0].max
        assessable = growth * assessable_fraction(year)
        withdrawal_tax = assessable * [tax_rate_at_year(year) - BOND_TAX_OFFSET, 0.0].max

        yearly_data << format_snapshot(
          year: year,
          asset_value: balance,
          loan_balance: 0.0,
          equity: balance - withdrawal_tax,
          annual_income: 0.0,
          annual_costs: 0.0,
          tax_benefit: 0.0,
          cumulative_invested: contributed
        ).merge(liquidation_tax: withdrawal_tax.round(0), internal_tax: internal_tax.round(0),
                fees: fees.round(0))
      end

      {
        name: "Investment Bond",
        color: "#8b5cf6",
        yearly_data: yearly_data,
        upfront: @initial_capital.round(0),
        notes: [
          "Equity is after tax: earnings are taxed inside the bond at #{(@internal_tax_rate * 100).round(1)}% as they accrue " \
          "(franking credits offset it, #{(FRANKED_SHARE * 100).round}% of dividends assumed franked) and fees of " \
          "#{(@fee_rate * 100).round(2)}% are deducted, then any tax due if you withdrew that year.",
          "Withdrawals are tax-free once you are past the 10-year anniversary (shown from year 11). In years 9 and 10 " \
          "two-thirds and one-third of the growth is assessable; in years 1-8 all of it is, with a 30% offset."
        ]
      }
    end

    private

    # Share of growth that is assessable if withdrawn in the given year.
    def assessable_fraction(year)
      if year <= 8 then 1.0
      elsif year == 9 then 2.0 / 3.0
      elsif year == 10 then 1.0 / 3.0
      else 0.0
      end
    end
  end
end
