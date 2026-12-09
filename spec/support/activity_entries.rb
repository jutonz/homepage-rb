module ActivityEntries
  def entries(issue)
    issue.activity_entries.order(:id).map do
      [it.kind, it.from_value, it.to_value]
    end
  end
end
