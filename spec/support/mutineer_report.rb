require "json"

module MutineerReport
  def report(survivors: [], no_coverage: [], no_verdict: [],
    unplaceable: [], ran_at_load: [])
    JSON.generate({
      schema_version: "1.9",
      summary: {total: 3, killed: 3 - survivors.size,
                survived: survivors.size, no_coverage: no_coverage.size,
                no_verdict: no_verdict.size},
      survivors:,
      no_coverage:,
      no_verdict:,
      unplaceable:,
      ran_at_load:
    })
  end

  def mutant(line:, operator:, subject: "User#name",
    file: "app/models/user.rb")
    {subject:, file:, line:, operator:, id: "abc123def456", token: "x"}
  end

  def unscored(status:, details: nil, file: "app/models/user.rb", line: 9,
    subject: "User#name", id: "abc123def456")
    {subject:, file:, line:, id:, status:, details:}
  end
end
