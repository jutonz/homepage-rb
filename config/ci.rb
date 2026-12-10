# Run using bin/ci

CI.run do
  step "Standard", "bin/standardrb"
  step "ArchSpec", "bin/archspec check"
  step "Sorbet", "bin/srb tc"
  step "Sigil floor", "bin/sigil-floor"
  step "Tapioca DSL", "bin/tapioca dsl --verify --workers 1"
  step "Tapioca gem", "bin/tapioca gem --verify"

  step "importmap audit", "bin/importmap audit"
  step "brakeman", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
  step "ERB lint", "npx herb-lint"
  step "ERB format", "npx herb-format --check ."

  step "rspec", "bin/rspec spec cli/spec"

  # Optional: set a green GitHub commit status to unblock PR merge.
  # Requires the `gh` CLI and `gh extension install basecamp/gh-signoff`.
  # if success?
  #   step "Signoff: All systems go. Ready for merge and deploy.", "gh signoff"
  # else
  #   failure "Signoff: CI failed. Do not merge or deploy.", "Fix the issues and try again."
  # end
end
