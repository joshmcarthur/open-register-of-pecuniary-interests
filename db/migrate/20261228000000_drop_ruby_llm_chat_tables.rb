class DropRubyLlmChatTables < ActiveRecord::Migration[8.0]
  def up
    # messages and tool_calls reference each other, so one key has to go first
    remove_foreign_key :tool_calls, :messages

    drop_table :messages
    drop_table :tool_calls
    drop_table :chats
    drop_table :models
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
