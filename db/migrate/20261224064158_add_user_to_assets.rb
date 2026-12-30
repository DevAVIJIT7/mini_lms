class AddUserToAssets < ActiveRecord::Migration[8.1]
  def change
    add_reference :assets, :user, foreign_key: true
  end
end