module Admin
  class CoursesController < ApplicationController
    before_action :require_login
    before_action :set_course, only: %i[edit update]

    def index
      @courses = Course.order(created_at: :desc)
    end

    def new
      @course = Course.new(currency: "inr")
    end

    def create
      @course = Course.new(course_params)

      Course.transaction do
        @course.save!
        attach_assets!(@course)
      end

      redirect_to admin_courses_path,
                  notice: "Course created successfully."
    rescue ActiveRecord::RecordInvalid
      render :new, status: :unprocessable_entity
    end

    def update
      Course.transaction do
        @course.update!(course_params)
        attach_assets!(@course)
      end

      redirect_to edit_admin_course_path(@course),
                  notice: "Course updated successfully."
    rescue ActiveRecord::RecordInvalid
      render :edit, status: :unprocessable_entity
    end

    def edit
    end

    private

    def set_course
      @course = Course.find(params[:id])
    end

    def course_params
      params.require(:course).permit(
        :title,
        :description,
        :price_cents,
        :currency,
        :published,
        asset_ids: []
      )
    end

    def attach_assets!(course)
      ids = asset_ids

      return if ids.empty?

      raise ActiveRecord::RecordInvalid, course unless ids.uniq.size == ids.size

      assets = current_user.assets
                          .where(id: ids)
                          .where(
                            status: "uploaded",
                            purpose: "thumbnail",
                            attachable_id: nil,
                            attachable_type: nil
                          )
                          .lock
                          .to_a

      raise ActiveRecord::RecordInvalid, course unless assets.size == ids.size

      assets.each do |asset|
        asset.update!(attachable: course)
      end
    end

    def asset_ids
      Array(params.dig(:course, :asset_ids)).reject(&:blank?)
    end
  end
end