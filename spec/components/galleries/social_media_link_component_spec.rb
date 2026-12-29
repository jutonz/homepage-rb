require "rails_helper"

RSpec.describe Galleries::SocialMediaLinkComponent, type: :component do
  include Rails.application.routes.url_helpers

  it "for url link, renders a link to the url" do
    link = create(:galleries_social_media_link, :url)

    component = described_class.new(link:)
    render_inline(component)

    expect(page).to have_link(link.username)
  end

  it "for a stored non-http url, renders text without an anchor" do
    link = create(:galleries_social_media_link, :url)
    link.update_column(:username, "javascript:alert(1)")

    render_inline(described_class.new(link:))

    expect(page).to have_text("javascript:alert(1)")
    expect(page).not_to have_css("a[href^='javascript']")
    expect(page).to have_link("Edit")
    expect(page).to have_button("Delete")
  end

  it "has a link to edit" do
    link = create(:galleries_social_media_link, :url)
    gallery = link.gallery
    tag = link.tag

    component = described_class.new(link:)
    render_inline(component)

    expect(page).to have_link("Edit") do |el|
      expect(el.native["href"]).to eql(
        edit_gallery_tag_social_media_link_path(gallery, tag, link)
      )
    end
  end
end
