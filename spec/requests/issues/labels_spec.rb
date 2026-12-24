require "rails_helper"

RSpec.describe Issues::LabelsController do
  def row_texts
    page.all("[data-role=label]").map { it.text.squish }
  end

  def crumbs
    page.all("div.text-md a").map { [it.text, it[:href]] }
  end

  def checked_colors
    page.all("input[type=radio][name='label[color]']")
      .select { it.checked? }.map { it[:value] }
  end

  def json_format
    {as: :json, headers: {"Accept" => "text/html"}}
  end

  def pill_classes(text)
    page.find("[data-role=label] span.rounded-full", text:)[:class].split
  end

  invalid_colors = [
    ["an empty string", {form: ""}],
    ["whitespace", {form: " "}],
    ["null", {json: nil}],
    ["an unknown name", {form: "slate"}],
    ["another case", {form: "Blue"}],
    ["an array", {form: ["blue"]}],
    ["an object", {form: {a: "blue"}}],
    ["a number", {json: 3}],
    ["a boolean", {json: false}]
  ]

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

    it "shows each label as a medium pill in its color" do
      user = create(:user)
      create(:issues_label, user:, name: "A gray")
      create(:issues_label, user:, name: "B red", color: "red")
      create(:issues_label, user:, name: "C teal", color: "teal")
      login_as(user)

      get(labels_path)

      expect(pill_classes("A gray")).to include("bg-surface-strong", "px-3")
      expect(pill_classes("B red"))
        .to include("bg-red-100", "text-red-800", "px-3", "py-1", "text-sm")
      expect(pill_classes("C teal")).to include("bg-teal-100")
    end

    it "keeps a name of 50 characters with no spaces inside its row" do
      user = create(:user)
      create(:issues_label, user:, name: "a" * 50, color: "blue")
      login_as(user)

      get(labels_path)

      row = page.find("[data-role=label]")
      expect(row.find("span.grow")[:class].split)
        .to include("min-w-0", "break-words")
      expect(pill_classes("a" * 50)).to include("max-w-full", "break-words")
    end

    it "shows an empty state with a link to create a label" do
      login_as(create(:user))

      get(labels_path)

      expect(page).to have_content("No labels yet")
      expect(page).to have_no_css("[data-role=label]")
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
      expect(pill_classes("<b>\"x\"&")).to include("rounded-full")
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

    it "selects Gray on the new form" do
      login_as(create(:user))

      get(new_label_path)

      expect(checked_colors).to eq(["gray"])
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

    it "saves each of the eighteen colors and shows its pill" do
      user = create(:user)
      login_as(user)

      colors = Issues::Label.colors.keys
      colors.each do |color|
        post(labels_path, params: {label: {name: color, color:}})
      end
      get(labels_path)

      expect(user.issues_labels.pluck(:name, :color)).to match_array(
        colors.map { [it, it] }
      )
      expect(pill_classes("amber")).to include("bg-amber-100")
      expect(pill_classes("rose")).to include("text-rose-800")
      expect(pill_classes("gray")).to include("bg-surface-strong")
    end

    it "gives gray to a label created without a color key" do
      user = create(:user)
      login_as(user)

      post(labels_path, params: {label: {name: "Bug"}})

      expect(response).to redirect_to(labels_path)
      expect(user.issues_labels.pluck(:color)).to eq(["gray"])
    end

    invalid_colors.each do |description, value|
      it "refuses #{description} as the color" do
        user = create(:user)
        login_as(user)
        label = {name: "Bug", color: value.values.first}
        format = value.key?(:json) ? json_format : {}

        post(labels_path, params: {label:}, **format)

        expect(response).to have_http_status(:unprocessable_content)
        expect(page).to have_css(
          "[role=radiogroup] span.error",
          text: "Choose a valid color."
        )
        expect(page).to have_field("Name", with: "Bug")
        expect(checked_colors).to be_empty
        expect(user.issues_labels.count).to eq(0)
      end
    end

    it "keeps the color and the name after a bad name" do
      user = create(:user)
      login_as(user)

      post(labels_path, params: {label: {name: "", color: "red"}})
      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("can't be blank")
      expect(checked_colors).to eq(["red"])
      post(labels_path, params: {label: {name: "Bug", color: "red"}})

      expect(user.issues_labels.pluck(:name, :color)).to eq([%w[Bug red]])
    end

    it "fails again when the form is sent with no option chosen" do
      user = create(:user)
      login_as(user)
      post(labels_path, params: {label: {name: "Bug", color: "slate"}})

      post(labels_path, params: {label: {name: "Bug", color: ""}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css(
        "[role=radiogroup] span.error",
        text: "Choose a valid color."
      )
      expect(user.issues_labels.count).to eq(0)
    end

    it "saves the label when a valid color follows a refused one" do
      user = create(:user)
      login_as(user)
      post(labels_path, params: {label: {name: "Bug", color: "slate"}})

      post(labels_path, params: {label: {name: "Bug", color: "blue"}})

      expect(user.issues_labels.pluck(:name, :color)).to eq([%w[Bug blue]])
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

    it "selects the saved color and escapes the name" do
      label = create(:issues_label, name: "<b>&", color: "teal")
      login_as(label.user)

      get(edit_label_path(label))

      expect(checked_colors).to eq(["teal"])
      expect(page).to have_no_content("<b>&")
    end

    it "selects Gray for a gray label" do
      label = create(:issues_label)
      login_as(label.user)

      get(edit_label_path(label))

      expect(checked_colors).to eq(["gray"])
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

    it "keeps the color when the update omits it, even with a new name" do
      label = create(:issues_label, name: "Bug", color: "red")
      login_as(label.user)

      patch(label_path(label), params: {label: {name: "Defect"}})

      expect(response).to redirect_to(labels_path)
      expect(label.reload.attributes.slice("name", "color"))
        .to eq({"name" => "Defect", "color" => "red"})
    end

    it "changes the name and the color together" do
      label = create(:issues_label, name: "Bug", color: "red")
      login_as(label.user)

      patch(
        label_path(label),
        params: {label: {name: "Defect", color: "blue"}}
      )
      get(labels_path)

      expect(label.reload.attributes.slice("name", "color"))
        .to eq({"name" => "Defect", "color" => "blue"})
      expect(pill_classes("Defect")).to include("bg-blue-100")
    end

    it "changes an original color to a new color" do
      label = create(:issues_label, name: "Bug", color: "red")
      login_as(label.user)

      patch(label_path(label), params: {label: {name: "Bug", color: "amber"}})
      get(edit_label_path(label))
      checked = checked_colors
      get(labels_path)

      expect(label.reload.color).to eq("amber")
      expect(checked).to eq(["amber"])
      expect(pill_classes("Bug")).to include("bg-amber-100", "text-amber-800")
    end

    it "changes a new color back to an original color" do
      label = create(:issues_label, name: "Bug", color: "amber")
      login_as(label.user)

      patch(label_path(label), params: {label: {name: "Bug", color: "blue"}})

      expect(label.reload.color).to eq("blue")
    end

    it "resets a purple label to the default gray" do
      user = create(:user)
      purple = create(:issues_label, user:, name: "Purple", color: "purple")
      login_as(user)

      patch(
        label_path(purple),
        params: {label: {name: "Purple", color: "gray"}}
      )
      get(labels_path)

      expect(purple.reload.color).to eq("gray")
      expect(pill_classes("Purple")).to include("bg-surface-strong")
      expect(pill_classes("Purple")).not_to include("bg-purple-100")
    end

    it "shows the new color on every issue and card that uses the label" do
      label = create(:issues_label, name: "Bug", color: "gray")
      first = create(:issue, user: label.user)
      second = create(:issue, user: label.user)
      create(:issues_issue_label, issue: first, label:)
      create(:issues_issue_label, issue: second, label:)
      login_as(label.user)
      pill = "ul[aria-label='Labels'] span.rounded-full"

      patch(label_path(label), params: {label: {name: "Bug", color: "amber"}})
      get(issue_path(first))
      first_issue = page.find(pill)[:class]
      get(issue_path(second))
      second_issue = page.find(pill)[:class]
      get(project_path(first.project))
      card = page.find("[data-role=issue] #{pill}")[:class]

      expect(first.project).not_to eq(second.project)
      expect([first_issue, second_issue, card])
        .to all(include("bg-amber-100"))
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

    invalid_colors.each do |description, value|
      it "refuses #{description} as the color and keeps what was saved" do
        label = create(:issues_label, name: "Bug", color: "red")
        bystander = create(:issues_label, user: label.user, color: "blue")
        login_as(label.user)
        params = {label: {name: "Defect", color: value.values.first}}
        format = value.key?(:json) ? json_format : {}

        patch(label_path(label), params:, **format)

        expect(response).to have_http_status(:unprocessable_content)
        expect(page).to have_css(
          "[role=radiogroup] span.error",
          text: "Choose a valid color."
        )
        expect(checked_colors).to be_empty
        expect(label.reload.attributes.slice("name", "color"))
          .to eq({"name" => "Bug", "color" => "red"})
        expect(bystander.reload.color).to eq("blue")
      end
    end

    it "keeps both saved values after a duplicate name, then saves both" do
      label = create(:issues_label, name: "Bug", color: "red")
      create(:issues_label, user: label.user, name: "UI")
      login_as(label.user)

      patch(label_path(label), params: {label: {name: "ui", color: "teal"}})
      expect(response).to have_http_status(:unprocessable_content)
      expect(checked_colors).to eq(["teal"])
      expect(label.reload.attributes.slice("name", "color"))
        .to eq({"name" => "Bug", "color" => "red"})
      patch(label_path(label), params: {label: {name: "Fix", color: "teal"}})

      expect(label.reload.attributes.slice("name", "color"))
        .to eq({"name" => "Fix", "color" => "teal"})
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
