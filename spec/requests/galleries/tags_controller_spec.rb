require "rails_helper"

RSpec.describe Galleries::TagsController do
  describe "index" do
    it "shows tags for the gallery" do
      user = create(:user)
      gallery, other_gallery = create_pair(:gallery, user:)
      tag = create(:galleries_tag, gallery:)
      other_tag = create(:galleries_tag, gallery: other_gallery)
      login_as(user)

      get(gallery_tags_path(gallery))

      expect(page).to have_tag(tag)
      expect(page).not_to have_tag(other_tag)
    end

    it "does not N+1 query when rendering tags", :bullet do
      user = create(:user)
      gallery = create(:gallery, user:)
      create_pair(:galleries_tag, gallery:)
      login_as(user)

      get(gallery_tags_path(gallery))

      expect(response).to have_http_status(:ok)
    end

    it "orders tags by name" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag_b = create(:galleries_tag, gallery:, name: "Tag B")
      tag_a = create(:galleries_tag, gallery:, name: "Tag A")
      login_as(user)

      get(gallery_tags_path(gallery))

      tag_links = page.all("[data-role=tag]")
      expect(tag_links[0].text).to include(tag_a.name)
      expect(tag_links[1].text).to include(tag_b.name)
    end

    it "includes a count of the number of tags" do
      user = create(:user)
      gallery = create(:gallery, user:)
      create_pair(:galleries_tag, gallery:)
      login_as(user)

      get(gallery_tags_path(gallery))

      expect(page).to have_text("2 tags")
    end

    it "shows classification badge for subject tags" do
      user = create(:user)
      gallery = create(:gallery, user:)
      create(
        :galleries_tag,
        gallery:,
        name: "Alice",
        classification: :subject
      )
      login_as(user)

      get(gallery_tags_path(gallery))

      expect(page).to have_text("subject")
    end

    it "does not show classification badge for none tags" do
      user = create(:user)
      gallery = create(:gallery, user:)
      create(:galleries_tag, gallery:, name: "Landscape")
      login_as(user)

      get(gallery_tags_path(gallery))

      tag_card = page.find("[data-role=tag]")
      expect(tag_card).not_to have_text("none")
    end

    it "tints the card background by classification" do
      user = create(:user)
      gallery = create(:gallery, user:)
      create(
        :galleries_tag,
        gallery:,
        name: "Alice",
        classification: :subject
      )
      login_as(user)

      get(gallery_tags_path(gallery))

      expect(page).to have_css("[data-role=tag].bg-purple-50")
    end

    it "returns 404 when accessing tags for gallery not owned by current user" do
      gallery = create(:gallery)
      create(:galleries_tag, gallery:)
      other_user = create(:user)
      login_as(other_user)

      get(gallery_tags_path(gallery))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      gallery = create(:gallery)

      get(gallery_tags_path(gallery))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "new" do
    it "has crumbs" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)

      get(new_gallery_tag_path(gallery))

      expect(page).to have_link("Home", href: home_path)
      expect(page).to have_link("Galleries", href: galleries_path)
      expect(page).to have_link(gallery.name, href: gallery_path(gallery))
      expect(page).to have_link("Tags", href: gallery_tags_path(gallery))
    end

    it "lists classifications alphabetically" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)

      get(new_gallery_tag_path(gallery))

      options = page.all("select[name='tag[classification]'] option")
      expect(options.map(&:text)).to eq(%w[artist none subject system])
    end

    it "returns 404 when accessing new tag form for gallery not owned by current user" do
      gallery = create(:gallery)
      other_user = create(:user)
      login_as(other_user)

      get(new_gallery_tag_path(gallery))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      gallery = create(:gallery)

      get(new_gallery_tag_path(gallery))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "create" do
    it "redirects" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)
      params = {tag: {name: "hello"}}

      post(gallery_tags_path(gallery), params:)

      tag = Galleries::Tag.last
      expect(tag.name).to eql("hello")
      expect(response).to redirect_to(gallery_tag_path(gallery, tag))
    end

    it "adds the new tag to the image that add_to_image_id names" do
      user = create(:user)
      gallery = create(:gallery, user:)
      image = create(:galleries_image, gallery:)
      login_as(user)
      params = {tag: {name: "hello"}}

      post(gallery_tags_path(gallery, add_to_image_id: image.id), params:)

      tag = Galleries::Tag.last
      expect(image.reload.tags).to include(tag)
      expect(response).to redirect_to(gallery_image_path(gallery, image))
    end

    it "creates a tag with a classification" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)
      params = {tag: {name: "Alice", classification: "subject"}}

      post(gallery_tags_path(gallery), params:)

      tag = Galleries::Tag.last
      expect(tag.classification).to eql("subject")
    end

    it "creates a tag with system classification" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)
      params = {tag: {name: "system tag", classification: "system"}}

      post(gallery_tags_path(gallery), params:)

      tag = Galleries::Tag.last
      expect(tag.classification).to eql("system")
    end

    it "rejects an invalid classification" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)
      params = {tag: {name: "hello", classification: "bogus"}}

      post(gallery_tags_path(gallery), params:)

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 404 when creating tag in gallery not owned by current user" do
      gallery = create(:gallery)
      other_user = create(:user)
      login_as(other_user)
      params = {tag: {name: "hello"}}

      post(gallery_tags_path(gallery), params:)

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      gallery = create(:gallery)
      params = {tag: {name: "hello"}}

      post(gallery_tags_path(gallery), params:)

      expect(response).to redirect_to(new_session_path)
    end

    it "calls SocialLinksCreator for IG: prefixed tags" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)
      allow(Galleries::SocialLinksCreator).to receive(:call)

      post(gallery_tags_path(gallery), params: {tag: {name: "IG:someuser"}})

      tag = Galleries::Tag.last
      expect(Galleries::SocialLinksCreator).to have_received(:call).with(tag)
    end

    it "classifies IG: prefixed tags as subject on create" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)

      params = {tag: {name: "IG:alice", classification: "none"}}

      post(gallery_tags_path(gallery), params:)

      tag = Galleries::Tag.last
      expect(tag.classification).to eq("subject")
      expect(tag.social_media_links.first).to have_attributes(
        platform: "instagram",
        username: "alice"
      )
    end

    it "classifies TT: prefixed tags as subject on create" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)
      params = {tag: {name: "TT:alice", classification: "none"}}

      post(gallery_tags_path(gallery), params:)

      tag = Galleries::Tag.last
      expect(tag.classification).to eq("subject")
      expect(tag.social_media_links.first).to have_attributes(
        platform: "tiktok",
        username: "alice"
      )
    end

    it "classifies RD: prefixed tags as subject on create" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)
      params = {tag: {name: "RD:alice", classification: "none"}}

      post(gallery_tags_path(gallery), params:)

      tag = Galleries::Tag.last
      expect(tag.classification).to eq("subject")
      expect(tag.social_media_links.first).to have_attributes(
        platform: "reddit",
        username: "alice"
      )
    end

    it "keeps the chosen classification of a TT: prefixed tag" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)
      params = {tag: {name: "TT:alice", classification: "artist"}}

      post(gallery_tags_path(gallery), params:)

      tag = Galleries::Tag.last
      expect(tag.classification).to eq("artist")
      expect(tag.social_media_links.first).to have_attributes(
        platform: "tiktok",
        username: "alice"
      )
    end

    it "does not classify non-IG: prefixed tags as subject" do
      user = create(:user)
      gallery = create(:gallery, user:)
      login_as(user)

      post(gallery_tags_path(gallery), params: {tag: {name: "RegularTag"}})

      expect(Galleries::Tag.last.classification).to eq("none")
    end
  end

  describe "show" do
    it "has crumbs" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:)
      login_as(user)

      get(gallery_tag_path(gallery, tag))

      expect(page).to have_link("Home", href: home_path)
      expect(page).to have_link("Galleries", href: galleries_path)
      expect(page).to have_link(gallery.name, href: gallery_path(gallery))
      expect(page).to have_link("Tags", href: gallery_tags_path(gallery))
    end

    it "displays the classification for classified tags" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(
        :galleries_tag,
        gallery:,
        classification: :subject
      )
      login_as(user)

      get(gallery_tag_path(gallery, tag))

      expect(page).to have_css(
        "[data-role=classification]",
        text: "subject"
      )
    end

    it "does not display classification for unclassified tags" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:)
      login_as(user)

      get(gallery_tag_path(gallery, tag))

      expect(page).not_to have_css("[data-role=classification]")
    end

    it "shows related tags when co-occurring tags exist" do
      user = create(:user)
      gallery = create(:gallery, user:)
      source = create(:galleries_tag, gallery:)
      partner = create(:galleries_tag, gallery:, name: "Sunset")
      image = create(:galleries_image, gallery:)
      image.add_tag(source, partner)
      login_as(user)

      get(gallery_tag_path(gallery, source))

      expect(page).to have_css(
        "[data-role=related-tags] h3",
        text: "Related tags"
      )
      expect(page).to have_link(
        partner.reload.display_name,
        href: gallery_tag_path(gallery, partner)
      )
      expect(page).to have_css(
        "[data-role=related-tag-count]",
        text: "(1)"
      )
    end

    it "omits the related tags section when none exist" do
      user = create(:user)
      gallery = create(:gallery, user:)
      source = create(:galleries_tag, gallery:)
      login_as(user)

      get(gallery_tag_path(gallery, source))

      expect(page).not_to have_css("[data-role=related-tags]")
    end

    it "returns 404 when viewing tag from gallery not owned by current user" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      other_user = create(:user)
      login_as(other_user)

      get(gallery_tag_path(gallery, tag))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)

      get(gallery_tag_path(gallery, tag))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "update" do
    it "redirects" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, name: "before")
      login_as(user)
      params = {tag: {name: "after"}}

      put(gallery_tag_path(gallery, tag), params:)

      expect(response).to redirect_to(gallery_tag_path(gallery, tag))
      expect(tag.reload.name).to eql("after")
    end

    it "does not link or classify a tag renamed to a prefixed name" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, name: "alice")
      login_as(user)
      params = {tag: {name: "TT:alice"}}

      put(gallery_tag_path(gallery, tag), params:)

      expect(tag.reload.name).to eql("TT:alice")
      expect(tag.classification).to eql("none")
      expect(tag.social_media_links.count).to eq(0)
    end

    it "updates a tag's classification" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:)
      login_as(user)
      params = {tag: {classification: "subject"}}

      put(gallery_tag_path(gallery, tag), params:)

      expect(tag.reload.classification).to eql("subject")
    end

    it "updates a tag to system classification" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:)
      login_as(user)
      params = {tag: {classification: "system"}}

      put(gallery_tag_path(gallery, tag), params:)

      expect(tag.reload.classification).to eql("system")
    end

    it "returns 404 when updating tag from gallery not owned by current user" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      other_user = create(:user)
      login_as(other_user)
      params = {tag: {name: "updated"}}

      put(gallery_tag_path(gallery, tag), params:)

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      params = {tag: {name: "updated"}}

      put(gallery_tag_path(gallery, tag), params:)

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "edit" do
    it "has crumbs" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:)
      login_as(user)

      get(edit_gallery_tag_path(gallery, tag))

      expect(page).to have_link("Home", href: home_path)
      expect(page).to have_link("Galleries", href: galleries_path)
      expect(page).to have_link(gallery.name, href: gallery_path(gallery))
      expect(page).to have_link("Tags", href: gallery_tags_path(gallery))
    end

    it "returns 404 when editing tag from gallery not owned by current user" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      other_user = create(:user)
      login_as(other_user)

      get(edit_gallery_tag_path(gallery, tag))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)

      get(edit_gallery_tag_path(gallery, tag))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "destroy" do
    it "returns 404 when destroying tag from gallery not owned by current user" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      other_user = create(:user)
      login_as(other_user)

      delete(gallery_tag_path(gallery, tag))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)

      delete(gallery_tag_path(gallery, tag))

      expect(response).to redirect_to(new_session_path)
    end
  end

  def have_tag(tag)
    have_css("[data-role=tag]", text: tag.name)
  end
end
