require "rails_helper"
require "rake"

RSpec.describe "after_party:backfill_social_link_classifications" do
  it "classifies none tags that have an instagram, reddit or tiktok link" do
    tiktok = create(:galleries_tag)
    create(:galleries_social_media_link, tag: tiktok, platform: "tiktok")
    reddit = create(:galleries_tag)
    create(:galleries_social_media_link, tag: reddit, platform: "reddit")
    instagram = create(:galleries_tag)
    create(:galleries_social_media_link, tag: instagram)
    artist = create(:galleries_tag, classification: "artist")
    create(:galleries_social_media_link, tag: artist, platform: "tiktok")
    site = create(:galleries_tag)
    create(:galleries_social_media_link, :url, tag: site)
    unlinked = create(:galleries_tag, name: "TT:x")
    Rails.application.load_tasks

    task = Rake::Task["after_party:backfill_social_link_classifications"]

    expect { task.invoke }.to output(
      /Running deploy task 'backfill_social_link_classifications'/
    ).to_stdout

    expect(tiktok.reload.classification).to eq("subject")
    expect(reddit.reload.classification).to eq("subject")
    expect(instagram.reload.classification).to eq("subject")
    expect(artist.reload.classification).to eq("artist")
    expect(site.reload.classification).to eq("none")
    expect(unlinked.reload.classification).to eq("none")
    expect(AfterParty::TaskRecord.pluck(:version)).to include("20261213000000")
  end
end
