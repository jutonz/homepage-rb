# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_24_120000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "vector"

  # Custom types defined in this database.
  # Note that some types may not work with other database engines. Be careful if changing database.
  create_enum "galleries_remote_video_download_status", ["pending", "downloading", "completed", "failed"]
  create_enum "galleries_tag_classification", ["none", "subject", "system", "artist"]
  create_enum "issue_activity_kind", ["status_changed", "pr_url_changed", "link_added", "link_removed", "parent_changed", "created"]
  create_enum "issue_link_type", ["Blocks", "Related", "Duplicate"]
  create_enum "issue_status", ["Backlog", "Ready", "In Progress", "In Review", "Done", "Cancelled"]
  create_enum "label_color", ["gray", "blue", "green", "red", "purple", "teal", "orange", "amber", "yellow", "lime", "emerald", "cyan", "sky", "indigo", "violet", "fuchsia", "pink", "rose"]
  create_enum "theme", ["light", "dark", "system_default"]

  create_table "action_text_rich_texts", force: :cascade do |t|
    t.text "body"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.datetime "updated_at", null: false
    t.index ["record_type", "record_id", "name"], name: "index_action_text_rich_texts_uniqueness", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "api_tokens", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.string "token", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["token"], name: "index_api_tokens_on_token", unique: true
    t.index ["user_id", "name"], name: "index_api_tokens_on_user_id_and_name", unique: true
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
  end

  create_table "galleries", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "hidden_at"
    t.integer "images_count", default: 0, null: false
    t.string "name", null: false
    t.integer "tags_count", default: 0, null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["name"], name: "index_galleries_on_name", unique: true
    t.index ["user_id"], name: "index_galleries_on_user_id"
  end

  create_table "galleries_auto_add_tags", force: :cascade do |t|
    t.bigint "auto_add_tag_id", null: false
    t.datetime "created_at", null: false
    t.bigint "tag_id", null: false
    t.datetime "updated_at", null: false
    t.index ["auto_add_tag_id"], name: "index_galleries_auto_add_tags_on_auto_add_tag_id"
    t.index ["tag_id", "auto_add_tag_id"], name: "index_galleries_auto_add_tags_on_tag_id_and_auto_add_tag_id", unique: true
    t.index ["tag_id"], name: "index_galleries_auto_add_tags_on_tag_id"
  end

  create_table "galleries_book_images", force: :cascade do |t|
    t.bigint "book_id", null: false
    t.bigint "image_id", null: false
    t.integer "order", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id", "image_id"], name: "index_galleries_book_images_on_book_id_and_image_id", unique: true
    t.index ["book_id"], name: "index_galleries_book_images_on_book_id"
    t.index ["image_id"], name: "index_galleries_book_images_on_image_id"
  end

  create_table "galleries_books", force: :cascade do |t|
    t.bigint "gallery_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "gallery_id, lower((name)::text)", name: "index_galleries_books_on_gallery_id_and_lower_name", unique: true
  end

  create_table "galleries_image_tags", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "image_id", null: false
    t.bigint "tag_id", null: false
    t.datetime "updated_at", null: false
    t.index ["image_id", "created_at"], name: "index_galleries_image_tags_on_image_id_and_created_at"
    t.index ["image_id"], name: "index_galleries_image_tags_on_image_id"
    t.index ["tag_id", "image_id"], name: "index_galleries_image_tags_on_tag_id_and_image_id", unique: true
    t.index ["tag_id"], name: "index_galleries_image_tags_on_tag_id"
  end

  create_table "galleries_images", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "gallery_id", null: false
    t.vector "perceptual_hash", limit: 64
    t.datetime "updated_at", null: false
    t.datetime "processed_at"
    t.string "source_url"
    t.index ["gallery_id"], name: "index_galleries_images_on_gallery_id"
  end

  create_table "galleries_remote_video_downloads", force: :cascade do |t|
    t.bigint "gallery_id", null: false
    t.bigint "image_id"
    t.string "url", null: false
    t.enum "status", default: "pending", null: false, enum_type: "galleries_remote_video_download_status"
    t.text "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "download_started_at"
    t.index ["gallery_id", "url"], name: "index_galleries_rvd_on_gallery_id_and_url", unique: true
    t.index ["gallery_id"], name: "index_galleries_remote_video_downloads_on_gallery_id"
    t.index ["image_id"], name: "index_galleries_remote_video_downloads_on_image_id"
  end

  create_table "galleries_social_media_links", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "platform", null: false
    t.bigint "tag_id", null: false
    t.datetime "updated_at", null: false
    t.string "username", null: false
    t.index ["platform", "username"], name: "index_galleries_social_media_links_on_platform_and_username", unique: true
    t.index ["tag_id"], name: "index_galleries_social_media_links_on_tag_id"
  end

  create_table "galleries_tags", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "gallery_id", null: false
    t.integer "image_tags_count", default: 0, null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.enum "classification", default: "none", null: false, enum_type: "galleries_tag_classification"
    t.index ["gallery_id", "name"], name: "index_galleries_tags_on_gallery_id_and_name", unique: true
    t.index ["gallery_id"], name: "index_galleries_tags_on_gallery_id"
    t.index ["user_id"], name: "index_galleries_tags_on_user_id"
  end

  create_table "issues", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "title", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.enum "status", default: "Backlog", null: false, enum_type: "issue_status"
    t.bigint "project_id", null: false
    t.string "pr_url"
    t.integer "number", null: false
    t.integer "position", null: false
    t.text "description", default: "", null: false
    t.bigint "parent_id"
    t.index ["parent_id"], name: "index_issues_on_parent_id"
    t.index ["project_id", "id"], name: "index_issues_on_project_id_and_id", unique: true
    t.index ["project_id", "number"], name: "index_issues_on_project_id_and_number", unique: true
    t.index ["project_id"], name: "index_issues_on_project_id"
    t.index ["user_id"], name: "index_issues_on_user_id"
    t.check_constraint "parent_id <> id", name: "issues_parent_not_self"
    t.unique_constraint ["project_id", "position"], deferrable: :immediate, name: "issues_project_id_position_unique"
  end

  create_table "issues_activity_entries", force: :cascade do |t|
    t.bigint "issue_id", null: false
    t.enum "kind", null: false, enum_type: "issue_activity_kind"
    t.string "from_value"
    t.string "to_value"
    t.string "link_reading"
    t.bigint "other_issue_id"
    t.string "other_issue_identifier"
    t.string "api_token_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["issue_id"], name: "index_issues_activity_entries_on_issue_id"
    t.index ["other_issue_id"], name: "index_issues_activity_entries_on_other_issue_id"
  end

  create_table "issues_comments", force: :cascade do |t|
    t.bigint "issue_id", null: false
    t.text "body", null: false
    t.string "api_token_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["issue_id"], name: "index_issues_comments_on_issue_id"
  end

  create_table "issues_issue_labels", force: :cascade do |t|
    t.bigint "issue_id", null: false
    t.bigint "label_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["issue_id", "label_id"], name: "index_issues_issue_labels_on_issue_id_and_label_id", unique: true
    t.index ["label_id"], name: "index_issues_issue_labels_on_label_id"
  end

  create_table "issues_labels", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.enum "color", default: "gray", null: false, enum_type: "label_color"
    t.index "user_id, lower((name)::text)", name: "index_issues_labels_on_user_id_and_lower_name", unique: true
  end

  create_table "issues_links", force: :cascade do |t|
    t.bigint "source_issue_id", null: false
    t.bigint "target_issue_id", null: false
    t.enum "link_type", null: false, enum_type: "issue_link_type"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "LEAST(source_issue_id, target_issue_id), GREATEST(source_issue_id, target_issue_id), link_type", name: "index_issues_links_on_pair_and_link_type", unique: true
    t.index ["source_issue_id"], name: "index_issues_links_on_source_issue_id"
    t.index ["target_issue_id"], name: "index_issues_links_on_target_issue_id"
  end

  create_table "issues_projects", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.string "key", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "last_issue_number", default: 0, null: false
    t.index "user_id, lower((key)::text)", name: "index_issues_projects_on_user_id_and_lower_key", unique: true
    t.index "user_id, lower((name)::text)", name: "index_issues_projects_on_user_id_and_lower_name", unique: true
  end

  create_table "plants_inbox_images", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.datetime "taken_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_plants_inbox_images_on_user_id"
  end

  create_table "plants_plant_images", force: :cascade do |t|
    t.bigint "plant_id", null: false
    t.datetime "taken_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["plant_id"], name: "index_plants_plant_images_on_plant_id"
  end

  create_table "plants_plants", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "purchased_at"
    t.string "purchased_from"
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "key_image_id"
    t.datetime "died_at"
    t.index ["key_image_id"], name: "index_plants_plants_on_key_image_id"
    t.index ["user_id"], name: "index_plants_plants_on_user_id"
  end

  create_table "recipe_group_user_groups", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "recipe_group_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_group_id", null: false
    t.index ["recipe_group_id", "user_group_id"], name: "idx_on_recipe_group_id_user_group_id_80860d9213", unique: true
    t.index ["recipe_group_id"], name: "index_recipe_group_user_groups_on_recipe_group_id"
    t.index ["user_group_id"], name: "index_recipe_group_user_groups_on_user_group_id"
  end

  create_table "recipe_groups", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.string "name", null: false
    t.bigint "owner_id", null: false
    t.integer "recipes_count", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["owner_id"], name: "index_recipe_groups_on_owner_id"
  end

  create_table "recipes_ingredients", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["user_id", "name"], name: "index_recipes_ingredients_on_user_id_and_name", unique: true
    t.index ["user_id"], name: "index_recipes_ingredients_on_user_id"
  end

  create_table "recipes_recipe_ingredients", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "denominator"
    t.bigint "ingredient_id", null: false
    t.text "notes"
    t.integer "numerator"
    t.decimal "quantity", precision: 8, scale: 2
    t.bigint "recipe_id", null: false
    t.bigint "unit_id", null: false
    t.datetime "updated_at", null: false
    t.index ["ingredient_id"], name: "index_recipes_recipe_ingredients_on_ingredient_id"
    t.index ["recipe_id", "ingredient_id"], name: "idx_on_recipe_id_ingredient_id_b1a1ea5019", unique: true
    t.index ["recipe_id"], name: "index_recipes_recipe_ingredients_on_recipe_id"
    t.index ["unit_id"], name: "index_recipes_recipe_ingredients_on_unit_id"
  end

  create_table "recipes_recipes", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.string "name", null: false
    t.bigint "recipe_group_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["recipe_group_id"], name: "index_recipes_recipes_on_recipe_group_id"
    t.index ["user_id"], name: "index_recipes_recipes_on_user_id"
  end

  create_table "recipes_units", force: :cascade do |t|
    t.string "abbreviation", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.string "unit_type", null: false
    t.datetime "updated_at", null: false
    t.index ["abbreviation"], name: "index_recipes_units_on_abbreviation", unique: true
    t.index ["name"], name: "index_recipes_units_on_name", unique: true
    t.index ["unit_type"], name: "index_recipes_units_on_unit_type"
  end

  create_table "shared_bills_bills", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "period_end", null: false
    t.datetime "period_start", null: false
    t.bigint "shared_bill_id", null: false
    t.datetime "updated_at", null: false
    t.index ["shared_bill_id"], name: "index_shared_bills_bills_on_shared_bill_id"
  end

  create_table "shared_bills_payor_bills", force: :cascade do |t|
    t.integer "amount_cents", null: false
    t.bigint "bill_id", null: false
    t.datetime "created_at", null: false
    t.boolean "paid", default: false, null: false
    t.bigint "payor_id", null: false
    t.datetime "updated_at", null: false
    t.index ["bill_id", "payor_id"], name: "index_shared_bills_payor_bills_on_bill_id_and_payor_id", unique: true
    t.index ["bill_id"], name: "index_shared_bills_payor_bills_on_bill_id"
    t.index ["payor_id"], name: "index_shared_bills_payor_bills_on_payor_id"
  end

  create_table "shared_bills_payors", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "shared_bill_id", null: false
    t.datetime "updated_at", null: false
    t.index ["shared_bill_id"], name: "index_shared_bills_payors_on_shared_bill_id"
  end

  create_table "shared_bills_shared_bills", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["user_id"], name: "index_shared_bills_shared_bills_on_user_id"
  end

  create_table "task_occurrences", force: :cascade do |t|
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "scheduled_at", null: false
    t.string "status"
    t.bigint "todo_task_id", null: false
    t.string "todoist_task_id", null: false
    t.datetime "updated_at", null: false
    t.index ["todo_task_id"], name: "index_task_occurrences_on_todo_task_id"
    t.index ["todoist_task_id"], name: "index_task_occurrences_on_todoist_task_id", unique: true
  end

  create_table "task_records", id: false, force: :cascade do |t|
    t.string "version", null: false
  end

  create_table "todo_room_tasks", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "room_id", null: false
    t.bigint "task_id", null: false
    t.datetime "updated_at", null: false
    t.index ["room_id"], name: "index_todo_room_tasks_on_room_id"
    t.index ["task_id"], name: "index_todo_room_tasks_on_task_id"
  end

  create_table "todo_rooms", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["user_id"], name: "index_todo_rooms_on_user_id"
  end

  create_table "todo_task_occurrences", force: :cascade do |t|
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "scheduled_at", null: false
    t.bigint "todo_task_id", null: false
    t.string "todoist_task_id", null: false
    t.datetime "updated_at", null: false
    t.index ["todo_task_id"], name: "index_todo_task_occurrences_on_todo_task_id"
    t.index ["todoist_task_id"], name: "index_todo_task_occurrences_on_todoist_task_id", unique: true
  end

  create_table "todo_tasks", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["user_id"], name: "index_todo_tasks_on_user_id"
  end

  create_table "user_group_invitations", force: :cascade do |t|
    t.datetime "accepted_at"
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.datetime "expires_at", null: false
    t.bigint "invited_by_id", null: false
    t.string "token", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_group_id", null: false
    t.index ["accepted_at"], name: "index_user_group_invitations_on_accepted_at"
    t.index ["email", "user_group_id"], name: "index_user_group_invitations_on_email_and_user_group_id", unique: true
    t.index ["email"], name: "index_user_group_invitations_on_email"
    t.index ["expires_at"], name: "index_user_group_invitations_on_expires_at"
    t.index ["invited_by_id"], name: "index_user_group_invitations_on_invited_by_id"
    t.index ["token"], name: "index_user_group_invitations_on_token", unique: true
    t.index ["user_group_id"], name: "index_user_group_invitations_on_user_group_id"
  end

  create_table "user_group_memberships", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_group_id", null: false
    t.bigint "user_id", null: false
    t.index ["user_group_id"], name: "index_user_group_memberships_on_user_group_id"
    t.index ["user_id", "user_group_id"], name: "index_user_group_memberships_on_user_id_and_user_group_id", unique: true
    t.index ["user_id"], name: "index_user_group_memberships_on_user_id"
  end

  create_table "user_groups", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "owner_id", null: false
    t.datetime "updated_at", null: false
    t.integer "users_count", default: 0, null: false
    t.index ["owner_id"], name: "index_user_groups_on_owner_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "access_token", null: false
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.string "foreign_id", null: false
    t.string "refresh_token", null: false
    t.datetime "updated_at", null: false
    t.enum "theme", default: "system_default", null: false, enum_type: "theme"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["foreign_id"], name: "index_users_on_foreign_id", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "galleries", "users"
  add_foreign_key "galleries_auto_add_tags", "galleries_tags", column: "auto_add_tag_id"
  add_foreign_key "galleries_auto_add_tags", "galleries_tags", column: "tag_id"
  add_foreign_key "galleries_book_images", "galleries_books", column: "book_id"
  add_foreign_key "galleries_book_images", "galleries_images", column: "image_id"
  add_foreign_key "galleries_books", "galleries"
  add_foreign_key "galleries_image_tags", "galleries_images", column: "image_id"
  add_foreign_key "galleries_image_tags", "galleries_tags", column: "tag_id"
  add_foreign_key "galleries_images", "galleries"
  add_foreign_key "galleries_remote_video_downloads", "galleries"
  add_foreign_key "galleries_remote_video_downloads", "galleries_images", column: "image_id", on_delete: :nullify
  add_foreign_key "galleries_social_media_links", "galleries_tags", column: "tag_id"
  add_foreign_key "galleries_tags", "galleries"
  add_foreign_key "galleries_tags", "users"
  add_foreign_key "issues", "issues", column: "parent_id", on_delete: :nullify
  add_foreign_key "issues", "issues", column: ["project_id", "parent_id"], primary_key: ["project_id", "id"], name: "fk_issues_parent_same_project"
  add_foreign_key "issues", "issues_projects", column: "project_id"
  add_foreign_key "issues", "users"
  add_foreign_key "issues_activity_entries", "issues", column: "other_issue_id", on_delete: :nullify
  add_foreign_key "issues_activity_entries", "issues", on_delete: :cascade
  add_foreign_key "issues_comments", "issues", on_delete: :cascade
  add_foreign_key "issues_issue_labels", "issues", on_delete: :cascade
  add_foreign_key "issues_issue_labels", "issues_labels", column: "label_id", on_delete: :cascade
  add_foreign_key "issues_labels", "users"
  add_foreign_key "issues_links", "issues", column: "source_issue_id", on_delete: :cascade
  add_foreign_key "issues_links", "issues", column: "target_issue_id", on_delete: :cascade
  add_foreign_key "issues_projects", "users"
  add_foreign_key "plants_inbox_images", "users"
  add_foreign_key "plants_plant_images", "plants_plants", column: "plant_id"
  add_foreign_key "plants_plants", "plants_plant_images", column: "key_image_id"
  add_foreign_key "plants_plants", "users"
  add_foreign_key "recipe_group_user_groups", "recipe_groups"
  add_foreign_key "recipe_group_user_groups", "user_groups"
  add_foreign_key "recipe_groups", "users", column: "owner_id"
  add_foreign_key "recipes_ingredients", "users"
  add_foreign_key "recipes_recipe_ingredients", "recipes_ingredients", column: "ingredient_id"
  add_foreign_key "recipes_recipe_ingredients", "recipes_recipes", column: "recipe_id"
  add_foreign_key "recipes_recipe_ingredients", "recipes_units", column: "unit_id"
  add_foreign_key "recipes_recipes", "recipe_groups"
  add_foreign_key "recipes_recipes", "users"
  add_foreign_key "shared_bills_bills", "shared_bills_shared_bills", column: "shared_bill_id"
  add_foreign_key "shared_bills_payor_bills", "shared_bills_bills", column: "bill_id"
  add_foreign_key "shared_bills_payor_bills", "shared_bills_payors", column: "payor_id"
  add_foreign_key "shared_bills_payors", "shared_bills_shared_bills", column: "shared_bill_id"
  add_foreign_key "shared_bills_shared_bills", "users"
  add_foreign_key "task_occurrences", "todo_tasks"
  add_foreign_key "todo_room_tasks", "todo_rooms", column: "room_id"
  add_foreign_key "todo_room_tasks", "todo_tasks", column: "task_id"
  add_foreign_key "todo_task_occurrences", "todo_tasks"
  add_foreign_key "todo_tasks", "users"
  add_foreign_key "user_group_invitations", "user_groups"
  add_foreign_key "user_group_invitations", "users", column: "invited_by_id"
  add_foreign_key "user_group_memberships", "user_groups"
  add_foreign_key "user_group_memberships", "users"
  add_foreign_key "user_groups", "users", column: "owner_id"
end
