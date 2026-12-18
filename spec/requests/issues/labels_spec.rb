require "rails_helper"

RSpec.describe Issues::LabelsController do
  def row_texts
    page.all("[data-role=label]").map { it.text.squish }
  end

  def crumbs
    page.all("div.text-md a").map { [it.text, it[:href]] }
  end

  describe "index" do
    it "redirects a signed-out visitor to sign in" do
      get(labels_path)

      expect(response).to redirect_to(new_session_path)
    end

    it "sends the Delete button as a DELETE" do
      user = create(:user)
      create(:issues_label, user:, name: "Bug")
      login_as(user)

      get(labels_path)

      form = page.find("form[action^='/labels/']")
      expect(form.find("input[name=_method]", visible: :all).value)
        .to eq("delete")
    end

    it "links back to Home in the crumbs" do
      login_as(create(:user))

      get(labels_path)

      expect(crumbs).to eq([["Home", home_path]])
    end

    it "lists only my labels in name order, ignoring case" do
      me, them = create_pair(:user)
      create(:issues_label, user: me, name: "Zed")
      create(:issues_label, user: me, name: "apple")
      create(:issues_label, user: me, name: "Banana")
      create(:issues_label, user: them, name: "Theirs")
      login_as(me)

      get(labels_path)

      expect(row_texts).to eq(
        ["apple Edit Delete", "Banana Edit Delete", "Zed Edit Delete"]
      )
      expect(page).not_to have_content("Theirs")
      expect(page).not_to have_content("No labels yet")
      expect(page).to have_link("New Label", href: new_label_path)
    end

    it "shows an empty state with a link to create a label" do
      login_as(create(:user))

      get(labels_path)

      expect(page).to have_content("No labels yet")
      expect(page).to have_link("Create a label", href: new_label_path)
    end

    it "asks to confirm a delete with the issue count" do
      user = create(:user)
      create(:issues_label, user:, name: "A none")
      one = create(:issues_label, user:, name: "B one")
      many = create(:issues_label, user:, name: "C many")
      create_list(:issue, 3, user:).each do |issue|
        create(:issues_issue_label, issue:, label: many)
      end
      create(:issues_issue_label, issue: create(:issue, user:), label: one)
      login_as(user)

      get(labels_path)

      confirms = page.all("form[action^='/labels/'] button").map do
        it["data-turbo-confirm"]
      end
      expect(confirms).to eq([
        "Delete the label \"A none\"? It is on 0 issues.",
        "Delete the label \"B one\"? It is on 1 issue.",
        "Delete the label \"C many\"? It is on 3 issues."
      ])
    end

    it "escapes a label name in the list and the confirmation" do
      user = create(:user)
      create(:issues_label, user:, name: "<b>\"x\"&")
      login_as(user)

      get(labels_path)

      expect(page).to have_css("[data-role=label]", text: "<b>\"x\"&")
      expect(page).not_to have_css("[data-role=label] b")
      expect(response.body).to include("&lt;b&gt;&quot;x&quot;&amp;")
      expect(page.find("form[action^='/labels/'] button")[
        "data-turbo-confirm"
      ]).to eq("Delete the label \"<b>\"x\"&\"? It is on 0 issues.")
    end
  end

  describe "new" do
    it "renders the form" do
      login_as(create(:user))

      get(new_label_path)

      expect(response).to be_successful
      expect(page).to have_css("h1", text: "New Label")
      expect(page).to have_field("Name")
    end

    it "links back to Home and Labels in the crumbs" do
      login_as(create(:user))

      get(new_label_path)

      expect(crumbs).to eq([["Home", home_path], ["Labels", labels_path]])
    end
  end

  describe "create" do
    it "redirects a signed-out visitor to sign in" do
      post(labels_path, params: {label: {name: "Bug"}})

      expect(response).to redirect_to(new_session_path)
      expect(Issues::Label.count).to eq(0)
    end

    it "creates a label with the case typed and the spaces stripped" do
      user = create(:user)
      login_as(user)

      post(labels_path, params: {label: {name: "  iOS  "}})

      expect(response).to redirect_to(labels_path)
      expect(user.issues_labels.pluck(:name)).to eq(["iOS"])
      follow_redirect!
      expect(page).to have_content("Label was successfully created.")
      expect(row_texts).to eq(["iOS Edit Delete"])
    end

    it "saves a name of 50 characters and a name with a comma" do
      user = create(:user)
      login_as(user)

      post(labels_path, params: {label: {name: "a" * 50}})
      post(labels_path, params: {label: {name: "Tech debt, UI"}})

      expect(user.issues_labels.pluck(:name)).to contain_exactly(
        "a" * 50, "Tech debt, UI"
      )
    end

    it "refuses a blank name and a name of only spaces" do
      user = create(:user)
      login_as(user)

      post(labels_path, params: {label: {name: ""}})
      blank = response.status
      post(labels_path, params: {label: {name: "   "}})

      expect([blank, response.status]).to eq([422, 422])
      expect(page).to have_content("can't be blank")
      expect(user.issues_labels.count).to eq(0)
    end

    it "refuses a name of 51 characters" do
      user = create(:user)
      login_as(user)

      post(labels_path, params: {label: {name: "a" * 51}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("is too long")
      expect(user.issues_labels.count).to eq(0)
    end

    it "refuses a name that differs only in case" do
      user = create(:user)
      create(:issues_label, user:, name: "Bug")
      login_as(user)

      post(labels_path, params: {label: {name: "BUG"}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("has already been taken")
      expect(user.issues_labels.pluck(:name)).to eq(["Bug"])
    end

    it "accepts a name that another user holds" do
      create(:issues_label, name: "Bug")
      user = create(:user)
      login_as(user)

      post(labels_path, params: {label: {name: "Bug"}})

      expect(response).to redirect_to(labels_path)
      expect(user.issues_labels.pluck(:name)).to eq(["Bug"])
    end
  end

  describe "edit" do
    it "renders the form for my label" do
      label = create(:issues_label, name: "Bug")
      login_as(label.user)

      get(edit_label_path(label))

      expect(page).to have_field("Name", with: "Bug")
    end

    it "links back to Home and Labels in the crumbs" do
      label = create(:issues_label)
      login_as(label.user)

      get(edit_label_path(label))

      expect(crumbs).to eq([["Home", home_path], ["Labels", labels_path]])
    end

    it "returns not found for another user's label" do
      label = create(:issues_label)
      login_as(create(:user))

      get(edit_label_path(label))

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "update" do
    it "renames my label and returns to the list" do
      label = create(:issues_label, name: "Bug")
      bystander = create(:issues_label, user: label.user, name: "UI")
      login_as(label.user)

      patch(label_path(label), params: {label: {name: " Defect "}})

      expect(response).to redirect_to(labels_path)
      expect(label.reload.name).to eq("Defect")
      expect(bystander.reload.name).to eq("UI")
      follow_redirect!
      expect(page).to have_content("Label was successfully updated.")
    end

    it "accepts a change of only the case" do
      label = create(:issues_label, name: "ios")
      login_as(label.user)

      patch(label_path(label), params: {label: {name: "iOS"}})

      expect(response).to redirect_to(labels_path)
      expect(label.reload.name).to eq("iOS")
    end

    it "refuses a rename to a name that differs only in case" do
      label = create(:issues_label, name: "Bug")
      create(:issues_label, user: label.user, name: "UI")
      login_as(label.user)

      patch(label_path(label), params: {label: {name: "ui"}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("has already been taken")
      expect(label.reload.name).to eq("Bug")
    end

    it "shows the new name on the pages of its issues" do
      label = create(:issues_label, name: "Bug")
      issue = create(:issue, user: label.user)
      create(:issues_issue_label, issue:, label:)
      login_as(label.user)

      patch(label_path(label), params: {label: {name: "Defect"}})
      get(issue_path(issue))

      expect(page).to have_css("ul[aria-label='Labels']", text: "Defect")
    end

    it "returns not found for another user's label and keeps it" do
      label = create(:issues_label, name: "Bug")
      login_as(create(:user))

      patch(label_path(label), params: {label: {name: "Taken"}})

      expect(response).to have_http_status(:not_found)
      expect(label.reload.name).to eq("Bug")
    end
  end

  describe "destroy" do
    it "deletes my label, keeps its issues, and leaves other labels" do
      label = create(:issues_label)
      other = create(:issues_label, user: label.user, name: "Other")
      issue = create(:issue, user: label.user)
      create(:issues_issue_label, issue:, label:)
      create(:issues_issue_label, issue:, label: other)
      login_as(label.user)

      delete(label_path(label))

      expect(response).to redirect_to(labels_path)
      expect(response).to have_http_status(:see_other)
      expect(Issues::Label.exists?(label.id)).to be(false)
      expect(Issue.exists?(issue.id)).to be(true)
      expect(issue.reload.labels).to eq([other])
      follow_redirect!
      expect(page).to have_content("Label was successfully deleted.")
      get(issue_path(issue))
      expect(page).not_to have_content(label.name)
    end

    it "returns not found for another user's label and keeps it" do
      label = create(:issues_label)
      login_as(create(:user))

      delete(label_path(label))

      expect(response).to have_http_status(:not_found)
      expect(Issues::Label.exists?(label.id)).to be(true)
    end
  end

  describe "page title" do
    it "stays Homepage on the Labels list" do
      login_as(create(:user))

      get(labels_path)

      expect(response).to have_http_status(:ok)
      expect(page.title).to eq("Homepage")
    end

    it "stays Homepage on New Label" do
      login_as(create(:user))

      get(new_label_path)

      expect(response).to have_http_status(:ok)
      expect(page.title).to eq("Homepage")
    end

    it "stays Homepage on Edit Label" do
      label = create(:issues_label)
      login_as(label.user)

      get(edit_label_path(label))

      expect(response).to have_http_status(:ok)
      expect(page.title).to eq("Homepage")
    end
  end
end
