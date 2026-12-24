module IssueRows
  def insert_issues(project, count, status:, prefix: "D", start: 0)
    base = project.issues.count
    rows = Array.new(count) do |i|
      {
        title: "#{prefix}#{i}", status:, user_id: project.user_id,
        project_id: project.id, number: base + i + 1, position: start + i
      }
    end
    Issue.insert_all!(rows.reverse)
    project.update_columns(last_issue_number: base + count)
  end
end
