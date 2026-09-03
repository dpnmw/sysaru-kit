# frozen_string_literal: true

# The call to action is a text banner, never a link: the broadcast page is
# captured as video, so nothing on it can be clicked. The URL was only ever
# a gate on whether the banner rendered, which made it a required field that
# viewers could never act on. Dropping the row keeps the table matching the
# model's DEFAULTS, which is what the admin writes against.
class RemoveSkCtaUrl < ActiveRecord::Migration[7.2]
  def up
    execute "DELETE FROM sk_configs WHERE config_type = 'features' AND config_key = 'cta_url'"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
