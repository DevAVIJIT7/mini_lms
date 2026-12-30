class MakeAssetAttachableOptional < ActiveRecord::Migration[8.1]
  def change
    change_column_null :assets, :attachable_type, true
    change_column_null :assets, :attachable_id, true
  end
end