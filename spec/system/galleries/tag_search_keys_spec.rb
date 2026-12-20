require "rails_helper"

RSpec.describe "Tag search keys", type: :system do
  def row = "[data-tag-search-target=result]"

  def active_row = "#{row}[data-active]"

  def expect_highlight(name)
    expect(page).to have_css(active_row, text: name, count: 1)
    expect(page).to have_css(active_row, count: 1)
  end

  def query_field(label = "Tag search query")
    find_field(label)
  end

  def query_focused?(label = "Tag search query")
    page.has_field?(label, focused: true)
  end

  def key(field, *keys) = field.send_keys(*keys)

  it "moves the highlight in an image's search and adds the " \
    "highlighted tag", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    image = create(:galleries_image, gallery:)
    red = create(:galleries_tag, gallery:, name: "tag-red")
    green = create(:galleries_tag, gallery:, name: "tag-green")
    create(:galleries_tag, gallery:, name: "tag-blue")
    create(:galleries_tag, gallery:, name: "tagx-gold")
    login_as(user)
    visit(gallery_image_path(gallery, image))
    query_field.fill_in(with: "tag")
    expect(page).to have_css(row, count: 4)
    expect_highlight("tag-red")
    record_keydowns

    press_ignored_combos("n")

    expect_highlight("tag-red")
    expect_ignored_keydowns("n")
    key(query_field, [:control, "n"])
    expect_highlight("tag-green")
    expect(keydowns_for("n").last).to eq(["n", "ctrl", true])
    press_ignored_combos("p")
    expect_highlight("tag-green")
    expect_ignored_keydowns("p")
    key(query_field, [:control, "p"])
    expect_highlight("tag-red")
    expect(keydowns_for("p").last).to eq(["p", "ctrl", true])
    key(query_field, [:control, "p"])
    expect_highlight("tag-red")
    key(query_field, :down)
    expect_highlight("tag-green")
    key(query_field, [:control, "j"])
    expect_highlight("tag-blue")
    key(query_field, :up)
    expect_highlight("tag-green")
    key(query_field, [:control, "k"])
    expect_highlight("tag-red")
    key(query_field, [:control, "n"], [:control, "n"], [:control, "n"])
    expect_highlight("tagx-gold")
    key(query_field, [:control, "n"])
    expect_highlight("tagx-gold")
    key(query_field, :down)
    expect_highlight("tagx-gold")
    expect(query_focused?).to be(true)
    expect(page).to have_current_path(gallery_image_path(gallery, image))

    key(query_field, [:control, "p"], [:control, "p"], [:control, "p"])
    expect_highlight("tag-red")
    key(query_field, [:control, "n"])
    expect_highlight("tag-green")
    query_field.fill_in(with: "tag-")
    expect(page).to have_css(row, count: 3)
    expect_highlight("tag-red")
    key(query_field, [:control, "n"])
    expect_highlight("tag-green")
    dispatch_ctrl_uppercase
    expect_highlight("tag-green")
    key(query_field, :enter)

    expect(page).to have_css("[data-role=tag]", text: green.name)
    expect(image.reload.tags).to contain_exactly(green)
    expect(page).to have_field("Tag search query", with: "")
    expect(page).to have_css(row, count: 2)
    expect_highlight("tag-red")
    query_field.click
    key(query_field, :enter)
    expect(page).to have_css("[data-role=tag]", text: red.name)
    expect(image.reload.tags).to contain_exactly(green, red)
    expect(page).to have_css(row, count: 1)
    expect_highlight("tag-blue")
  end

  it "keeps the highlight when another row is added by click", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    image = create(:galleries_image, gallery:)
    %w[tag-red tag-green tag-blue].each do |name|
      create(:galleries_tag, gallery:, name:)
    end
    login_as(user)
    visit(gallery_image_path(gallery, image))
    query_field.fill_in(with: "tag")
    expect_highlight("tag-red")
    key(query_field, [:control, "n"])
    expect_highlight("tag-green")

    find(row, text: "tag-blue").click_button("Add tag")

    expect(page).to have_css(row, count: 2)
    expect(page).to have_no_css(row, text: "tag-blue")
    expect_highlight("tag-green")
  end

  it "replaces the added row with the related tags box and moves the " \
    "highlight on", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    image = create(:galleries_image, gallery:)
    source = create(:galleries_tag, gallery:, name: "source")
    create(:galleries_tag, gallery:, name: "sourdough")
    partner = create(:galleries_tag, gallery:, name: "partner")
    create(:galleries_image, gallery:).add_tag(source, partner)
    login_as(user)
    visit(gallery_image_path(gallery, image))
    query_field.fill_in(with: "sou")
    expect(page).to have_css(row, count: 2)
    expect_highlight("source")

    key(query_field, :enter)

    expect(page).to have_css("[data-role=related-tags-box]")
    expect(image.reload.tags).to contain_exactly(source)
    expect(page).to have_css(row, count: 1)
    expect_highlight("sourdough")
  end

  it "moves nothing with no results and never presses Create tag", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    image = create(:galleries_image, gallery:)
    %w[tag-red tag-green].each do |name|
      create(:galleries_tag, gallery:, name:)
    end
    login_as(user)
    visit(gallery_image_path(gallery, image))
    expect(page).to have_css("[data-controller=tag-search]")
    record_keydowns

    key(query_field, [:control, "n"], :down, [:control, "p"], :enter)

    expect(page).to have_no_css(row)
    expect(keydowns_for("Enter")).to eq([["Enter", "", false]])
    expect(page_errors).to eq([])
    expect(keydowns_for("n", "p", "ArrowDown").map(&:last)).to eq(
      [true, true, true]
    )
    query_field.fill_in(with: "zzz")
    expect(page).to have_button("Create tag 'zzz'")
    key(query_field, [:control, "n"], :down, :up, [:control, "p"])
    key(query_field, :enter)
    expect(page).to have_no_css(row)
    expect(page).to have_no_css("[data-active]")
    expect(page).to have_field("Tag search query", with: "zzz")
    expect(gallery.tags.where(name: "zzz")).to be_empty
    expect(image.reload.tags).to be_empty
    query_field.fill_in(with: "tag-")
    expect(page).to have_css(row, count: 2)
    expect(page).to have_button("Create tag 'tag-'")
    key(query_field, [:control, "n"], [:control, "n"], [:control, "n"])
    expect_highlight("tag-green")
    key(query_field, :enter)
    expect(page).to have_css("[data-role=tag]", text: "tag-green")
    expect(gallery.tags.where(name: "tag-")).to be_empty
  end

  it "highlights and adds from the Tag filter's search field", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    red = create(:galleries_tag, gallery:, name: "tag-red")
    green = create(:galleries_tag, gallery:, name: "tag-green")
    create(:galleries_tag, gallery:, name: "tag-blue")
    create(:galleries_image, :with_real_file, gallery:).add_tag(red, green)
    login_as(user)
    visit(gallery_path(gallery))
    query_field.fill_in(with: "tag")
    expect(page).to have_css(row, count: 3)
    record_keydowns
    expect_highlight("tag-red")

    key(query_field, [:control, "n"])
    expect_highlight("tag-green")
    key(query_field, [:control, "j"])
    expect_highlight("tag-blue")
    key(query_field, :up)
    expect_highlight("tag-green")
    key(query_field, [:control, "p"])
    expect_highlight("tag-red")
    key(query_field, [:control, "n"])
    expect_highlight("tag-green")
    key(query_field, :enter)

    expect(page).to have_css(
      "[aria-label='Remove tag-green filter']"
    )
    expect(page).to have_current_path(/tag_ids/)
    expect(page).to have_field("Tag search query", with: "tag")
    expect(page).to have_css(row, count: 2)
    expect_highlight("tag-red")
    expect(page_errors).to eq([])
  end

  it "highlights and adds from the auto-add search", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    main_tag = create(:galleries_tag, gallery:, name: "main one")
    %w[tag-red tag-green].each do |name|
      create(:galleries_tag, gallery:, name:)
    end
    login_as(user)
    visit(new_gallery_tag_auto_add_tag_path(gallery, main_tag))
    query_field.fill_in(with: "tag")
    expect(page).to have_css(row, count: 2)
    expect_highlight("tag-red")

    key(query_field, [:control, "n"])
    expect_highlight("tag-green")
    key(query_field, :enter)

    expect(page).to have_current_path(gallery_tag_path(gallery, main_tag))
    expect(page).to have_content("Auto add tag was successfully created")
    expect(main_tag.reload.auto_add_tags.map(&:name)).to eq(["tag-green"])
  end

  it "highlights and adds from the bulk upload dialog", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    %w[ruby-rails ruby-gem ruby-hash].each do |name|
      create(:galleries_tag, gallery:, name:)
    end
    login_as(user)
    visit(new_gallery_bulk_upload_path(gallery))
    click_button("Add tags")

    within("dialog[open]") do
      query_field("Search tags to add").fill_in(with: "rub")
      expect(page).to have_css(row, count: 3)
      expect_highlight("ruby-rails")
      key(query_field("Search tags to add"), [:control, "n"])
      expect_highlight("ruby-gem")
      key(query_field("Search tags to add"), :down)
      expect_highlight("ruby-hash")
      key(query_field("Search tags to add"), [:control, "k"])
      expect_highlight("ruby-gem")
      key(query_field("Search tags to add"), :enter)

      expect(page).to have_field("Search tags to add", with: "")
      expect(page).to have_css(row, count: 2)
      expect_highlight("ruby-rails")
    end
    within("#bulk-upload-modal-selected-tags") do
      expect(page).to have_css("[data-role=tag]", text: "ruby-gem")
      expect(page).to have_no_css("[data-role=tag]", text: "ruby-rails")
    end
  end

  it "highlights and selects from the bulk add dialog", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    %w[nature-a nature-b].each do |name|
      create(:galleries_tag, gallery:, name:)
    end
    image = create(:galleries_image, :with_real_file, gallery:)
    login_as(user)
    visit(gallery_path(gallery, select: true))
    find("[data-image-id='#{image.id}']").click
    click_on("Add tag")

    within(find("dialog[open]")) do
      query_field("Search tags to add").fill_in(with: "nat")
      expect(page).to have_css(row, count: 2)
      expect_highlight("nature-a")
      key(query_field("Search tags to add"), [:control, "n"])
      expect_highlight("nature-b")
      key(query_field("Search tags to add"), :enter)

      expect(page).to have_text("Selected tag: nature-b")
      expect(page).to have_field("Search tags to add", with: "")
      expect(page).to have_css(row, count: 2)
      expect_highlight("nature-a")
    end
  end
end
