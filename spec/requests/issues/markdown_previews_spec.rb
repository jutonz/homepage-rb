require "rails_helper"

RSpec.describe Issues::MarkdownPreviewsController do
  it "redirects a signed-out visitor to sign in with no HTML" do
    post(markdown_preview_path, params: {markdown: "# Secret"})

    expect(response).to redirect_to(new_session_path)
    expect(response.body).not_to include("<h1")
  end

  it "renders the Markdown as the Issue page does, without a layout" do
    user = create(:user)
    login_as(user)

    post(markdown_preview_path, params: {markdown: "# Hi\n\n- [x] a"})

    expect(response).to have_http_status(:ok)
    expect(page).to have_css(".prose.prose-gray h1", text: "Hi")
    expect(page).to have_no_css(".border, .bg-surface")
    expect(response.body).not_to include("<html")
  end

  it "returns an empty body for blank Markdown" do
    login_as(create(:user))

    post(markdown_preview_path, params: {markdown: "  \n"})

    expect(response).to have_http_status(:ok)
    expect(response.body).to eq("")
  end

  it "returns an empty body when the markdown param is missing" do
    login_as(create(:user))

    post(markdown_preview_path)

    expect(response).to have_http_status(:ok)
    expect(response.body).to eq("")
  end
end
