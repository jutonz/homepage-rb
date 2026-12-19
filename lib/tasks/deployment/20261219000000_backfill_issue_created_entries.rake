namespace :after_party do
  desc "Deployment task: backfill_issue_created_entries"
  task backfill_issue_created_entries: :environment do
    puts "Running deploy task 'backfill_issue_created_entries'"

    count = Issues::ActivityRecorder.new.backfill_created
    puts "Wrote #{count} created entries"

    AfterParty::TaskRecord
      .create(version: AfterParty::TaskRecorder.new(__FILE__).timestamp)
  end
end
