namespace :after_party do
  desc "Deployment task: backfill_social_link_classifications"
  task backfill_social_link_classifications: :environment do
    puts "Running deploy task 'backfill_social_link_classifications'"

    Galleries::SocialMediaLink.includes(:tag).find_each do |link|
      Galleries::SocialLinksCreator.classify_from_link(link.tag, link)
    end

    # Update task as completed.  If you remove the line below, the task will
    # run with every deploy (or every time you call after_party:run).
    AfterParty::TaskRecord
      .create(version: AfterParty::TaskRecorder.new(__FILE__).timestamp)
  end
end
