require "rails_helper"

RSpec.describe Galleries::SocialMediaLinksController do
  describe "new" do
    it "requires authentication" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)

      get(new_gallery_tag_social_media_link_path(gallery, tag))

      expect(response).to redirect_to(new_session_path)
    end

    it "returns 404 when accessing new form for tag not owned by current user" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      other_user = create(:user)
      login_as(other_user)

      get(new_gallery_tag_social_media_link_path(gallery, tag))

      expect(response).to have_http_status(:not_found)
    end

    it "renders the form for the owner of the tag" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      login_as(user)

      get(new_gallery_tag_social_media_link_path(gallery, tag))

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(
        gallery_tag_social_media_links_path(gallery, tag)
      )
    end
  end

  describe "create" do
    it "requires authentication" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      params = {social_media_link: {platform: "instagram", username: "test"}}

      post(gallery_tag_social_media_links_path(gallery, tag), params:)

      expect(response).to redirect_to(new_session_path)
    end

    it "returns 404 when creating link for tag not owned by current user" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      other_user = create(:user)
      login_as(other_user)
      params = {social_media_link: {platform: "instagram", username: "test"}}

      post(gallery_tag_social_media_links_path(gallery, tag), params:)

      expect(response).to have_http_status(:not_found)
    end

    it "classifies the tag as subject when an instagram link is created" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      login_as(user)

      post(
        gallery_tag_social_media_links_path(gallery, tag),
        params: {social_media_link: {platform: "instagram", username: "test"}}
      )

      expect(tag.reload.classification).to eq("subject")
    end

    it "classifies the tag as subject when a tiktok link is created" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      login_as(user)

      post(
        gallery_tag_social_media_links_path(gallery, tag),
        params: {social_media_link: {platform: "tiktok", username: "test"}}
      )

      expect(tag.reload.classification).to eq("subject")
    end

    it "classifies the tag as subject when a reddit link is created" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      login_as(user)

      post(
        gallery_tag_social_media_links_path(gallery, tag),
        params: {social_media_link: {platform: "reddit", username: "test"}}
      )

      expect(tag.reload.classification).to eq("subject")
    end

    it "does not classify the tag as subject for a url link" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      login_as(user)

      post(
        gallery_tag_social_media_links_path(gallery, tag),
        params: {
          social_media_link: {platform: "url", username: "https://a.example"}
        }
      )

      expect(tag.social_media_links.count).to eq(1)
      expect(tag.reload.classification).to eq("none")
    end

    it "keeps an artist tag as artist when a tiktok link is created" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(
        :galleries_tag,
        gallery:,
        user:,
        classification: "artist"
      )
      login_as(user)

      post(
        gallery_tag_social_media_links_path(gallery, tag),
        params: {social_media_link: {platform: "tiktok", username: "test"}}
      )

      expect(tag.social_media_links.count).to eq(1)
      expect(tag.reload.classification).to eq("artist")
    end

    it "redirects to the tag after creating a link" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      login_as(user)

      post(
        gallery_tag_social_media_links_path(gallery, tag),
        params: {social_media_link: {platform: "reddit", username: "test"}}
      )

      expect(response).to redirect_to(gallery_tag_path(gallery, tag))
      expect(flash[:notice]).to eq("Created social media link!")
    end

    it "re-renders the form when the link is invalid" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      login_as(user)

      post(
        gallery_tag_social_media_links_path(gallery, tag),
        params: {social_media_link: {platform: "reddit", username: ""}}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(
        gallery_tag_social_media_links_path(gallery, tag)
      )
      expect(tag.social_media_links.count).to eq(0)
    end

    it "treats a null username as invalid" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      login_as(user)

      post(
        gallery_tag_social_media_links_path(gallery, tag),
        params: {social_media_link: {platform: "reddit", username: nil}}
      )

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "edit" do
    it "requires authentication" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      link = create(:galleries_social_media_link, tag:)

      get(edit_gallery_tag_social_media_link_path(gallery, tag, link))

      expect(response).to redirect_to(new_session_path)
    end

    it "returns 404 when editing link for tag not owned by current user" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      link = create(:galleries_social_media_link, tag:)
      other_user = create(:user)
      login_as(other_user)

      get(edit_gallery_tag_social_media_link_path(gallery, tag, link))

      expect(response).to have_http_status(:not_found)
    end

    it "renders the form for the owner of the tag" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      link = create(:galleries_social_media_link, tag:)
      login_as(user)

      get(edit_gallery_tag_social_media_link_path(gallery, tag, link))

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(
        gallery_tag_social_media_link_path(gallery, tag, link)
      )
    end
  end

  describe "update" do
    it "requires authentication" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      link = create(:galleries_social_media_link, tag:)
      params = {social_media_link: {username: "updated"}}

      put(gallery_tag_social_media_link_path(gallery, tag, link), params:)

      expect(response).to redirect_to(new_session_path)
    end

    it "returns 404 when updating link for tag not owned by current user" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      link = create(:galleries_social_media_link, tag:)
      other_user = create(:user)
      login_as(other_user)
      params = {social_media_link: {username: "updated"}}

      put(gallery_tag_social_media_link_path(gallery, tag, link), params:)

      expect(response).to have_http_status(:not_found)
    end

    it "updates the link and redirects to the tag" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      link = create(:galleries_social_media_link, tag:)
      login_as(user)

      put(
        gallery_tag_social_media_link_path(gallery, tag, link),
        params: {social_media_link: {username: "updated"}}
      )

      expect(response).to redirect_to(gallery_tag_path(gallery, tag))
      expect(flash[:notice]).to eq("Updated social media link!")
      expect(link.reload.username).to eq("updated")
    end

    it "re-renders the form when the update is invalid" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      link = create(:galleries_social_media_link, tag:)
      login_as(user)

      put(
        gallery_tag_social_media_link_path(gallery, tag, link),
        params: {social_media_link: {username: ""}}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(
        gallery_tag_social_media_link_path(gallery, tag, link)
      )
      expect(link.reload.username).not_to eq("")
    end
  end

  describe "destroy" do
    it "requires authentication" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      link = create(:galleries_social_media_link, tag:)

      delete(gallery_tag_social_media_link_path(gallery, tag, link))

      expect(response).to redirect_to(new_session_path)
    end

    it "returns 404 when destroying link for tag not owned by current user" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      link = create(:galleries_social_media_link, tag:)
      other_user = create(:user)
      login_as(other_user)

      delete(gallery_tag_social_media_link_path(gallery, tag, link))

      expect(response).to have_http_status(:not_found)
    end

    it "deletes the link and redirects to the tag" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, gallery:, user:)
      link = create(:galleries_social_media_link, tag:)
      login_as(user)

      delete(gallery_tag_social_media_link_path(gallery, tag, link))

      expect(response).to redirect_to(gallery_tag_path(gallery, tag))
      expect(flash[:notice]).to eq(
        "Social media link was successfully deleted."
      )
      expect(Galleries::SocialMediaLink.exists?(link.id)).to be(false)
    end
  end
end
