class AllowPeopleToShareAName < ActiveRecord::Migration[8.0]
  def change
    remove_index :political_entities, :name, unique: true
    add_index :political_entities, :name
  end
end
