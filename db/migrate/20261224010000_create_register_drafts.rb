class CreateRegisterDrafts < ActiveRecord::Migration[8.0]
  def change
    create_table :register_drafts do |t|
      t.references :jurisdiction, null: false, foreign_key: true
      t.string :name, null: false
      t.date :as_at, null: false
      t.string :page_url
      t.string :role, null: false
      t.string :status, null: false, default: "draft"
      t.json :entries, null: false
      t.json :decisions, null: false
      t.text :notes
      t.text :last_error
      t.datetime :published_at
      t.timestamps
    end

    create_table :register_draft_documents do |t|
      t.references :register_draft, null: false, foreign_key: true
      t.string :label, null: false
      t.string :kind, null: false
      t.string :url
      t.string :checksum, null: false
      t.json :readings, null: false
      t.timestamps
      t.index [ :register_draft_id, :label ], unique: true
    end

    add_column :sources, :as_at, :date
    add_column :jurisdictions, :register_url, :string
    add_column :jurisdictions, :register_notes, :text
  end
end
