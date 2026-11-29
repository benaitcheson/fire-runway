module InvestmentComparison
  # Projects salary year by year and the tax that goes with it, so the
  # scenarios can value deductions (negative gearing, interest) and franking
  # credits at the marginal rate you will actually be on in that year rather
  # than one flat rate.
  #
  # Tax brackets are held at their current (FY 2025-26) values — they are not
  # indexed, so a growing salary drifts into higher brackets (bracket creep).
  # With project_salary_tax off, every year uses the flat tax_rate input.
  class SalaryProjection
    def initialize(params)
      @salary = params[:salary].to_f
      @growth = params[:salary_growth_rate].to_f / 100.0
      @flat_rate = params[:tax_rate].to_f / 100.0
      @project = params.fetch(:project_salary_tax, true) ? true : false
      @timeframe = params[:timeframe].to_i
    end

    def projecting?
      @project
    end

    # Year 1 is today's salary; growth applies from year 2.
    def salary(year)
      @salary * (1 + @growth)**(year - 1)
    end

    # Decimal marginal rate (incl. Medicare levy) used for tax effects in year.
    def marginal_rate(year)
      return @flat_rate unless @project

      percent = Tax::AustralianResident.marginal_rate(salary(year))
      percent ? percent / 100.0 : @flat_rate
    end

    def tax_payable(year)
      Tax::AustralianResident.income_tax_and_levy(salary(year))
    end

    def net_income(year)
      salary(year) - tax_payable(year)
    end

    # Extra tax from stacking extra taxable income (e.g. a discounted capital
    # gain) on top of that year's salary.
    def tax_on_extra_income(year, extra)
      extra = [extra.to_f, 0.0].max
      return extra * @flat_rate unless @project

      Tax::AustralianResident.income_tax_and_levy(salary(year) + extra) - tax_payable(year)
    end

    def rows
      (1..@timeframe).map do |year|
        {
          year: year,
          salary: salary(year).round(0),
          marginal_rate: (marginal_rate(year) * 100).round(1),
          tax: tax_payable(year).round(0),
          net_income: net_income(year).round(0)
        }
      end
    end
  end
end
