module InvestmentComparison
  class Calculator
    MILESTONES = [ 5, 10, 15, 20, 25 ].freeze

    def initialize(params)
      @params = params
      @timeframe = params[:timeframe].to_i
    end

    def call
      scenarios = [
        PropertyScenario.new(@params).calculate,
        NabEbScenario.new(@params).calculate,
        HybridScenario.new(@params).calculate,
        MultiPropertyScenario.new(@params).calculate,
        DirectEtfScenario.new(@params).calculate,
        InvestmentBondScenario.new(@params).calculate
      ]

      {
        scenarios: scenarios,
        chart_data: build_chart_data(scenarios),
        milestones: build_milestones(scenarios),
        salary_projection: build_salary_projection(scenarios),
        bond_vs_etf: build_bond_vs_etf(scenarios)
      }
    end

    private

    # Salary, tax and net income by year, with each scenario's tax offset
    # (negative gearing / franking credits) at that year's rate alongside.
    def build_salary_projection(scenarios)
      projection = SalaryProjection.new(@params)
      {
        projecting: projection.projecting?,
        rows: projection.rows.map do |row|
          row.merge(offsets: scenarios.map do |scenario|
            { name: scenario[:name], color: scenario[:color],
              tax_benefit: scenario[:yearly_data][row[:year] - 1][:tax_benefit] }
          end)
        end
      }
    end

    # What the bond's tax wrapper is worth: after-tax equity against the same
    # ETFs held directly, at every year.
    def build_bond_vs_etf(scenarios)
      bond = scenarios.find { |s| s[:name] == "Investment Bond" }
      etf = scenarios.find { |s| s[:name] == "Direct ETFs" }
      bond[:yearly_data].zip(etf[:yearly_data]).map do |b, e|
        { year: b[:year], bond_equity: b[:equity], etf_equity: e[:equity],
          difference: b[:equity] - e[:equity],
          bond_tax: b[:liquidation_tax] + b[:internal_tax], etf_tax: e[:liquidation_tax] }
      end
    end

    def build_chart_data(scenarios)
      scenarios.map do |scenario|
        {
          name: scenario[:name],
          color: scenario[:color],
          data: scenario[:yearly_data].each_with_object({}) do |snapshot, hash|
            hash["Year #{snapshot[:year]}"] = snapshot[:equity]
          end
        }
      end
    end

    def build_milestones(scenarios)
      active_milestones = MILESTONES.select { |m| m <= @timeframe }
      active_milestones.map do |year|
        milestone = { year: year, scenarios: [] }
        scenarios.each do |scenario|
          data = scenario[:yearly_data].find { |s| s[:year] == year }
          next unless data
          milestone[:scenarios] << {
            name: scenario[:name],
            color: scenario[:color],
            equity: data[:equity],
            asset_value: data[:asset_value],
            loan_balance: data[:loan_balance],
            cumulative_invested: data[:cumulative_invested]
          }
        end
        milestone
      end
    end
  end
end
