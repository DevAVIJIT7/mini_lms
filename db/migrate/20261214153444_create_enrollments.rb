class CreateEnrollments < ActiveRecord::Migration[8.1]
  def change
    create_table :enrollments do |t|
      t.references :user, null: false, foreign_key: true
      t.references :course, null: false, foreign_key: true

      t.references :order_item,
                   null: false,
                   foreign_key: true,
                   index: false

      t.string :status, null: false, default: "active"

      t.timestamps
    end

    add_index :enrollments, [ :user_id, :course_id ],
              unique: true

    add_index :enrollments, :order_item_id,
              unique: true

    add_check_constraint :enrollments,
                         "status IN ('active', 'revoked')",
                         name: "enrollments_valid_status"
  end
end
