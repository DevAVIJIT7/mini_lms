class CreateCourses < ActiveRecord::Migration[8.1]
  def change
    create_table :courses do |t|
      t.string :title, null: false
      t.text :description
      t.integer :price_cents, null: false
      t.string :currency, null: false, default: "inr"
      t.boolean :published, null: false, default: false

      t.timestamps
    end

    add_check_constraint :courses,
                         "price_cents > 0",
                         name: "courses_price_positive"
  end
end
