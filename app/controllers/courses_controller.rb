class CoursesController < ApplicationController
  before_action :require_login
  before_action :set_course, only: %i[edit update show]

  def index
    @courses = Course.published.order(:title)

    @cart_course_ids = current_cart.cart_items.pluck(:course_id)
    @enrolled_course_ids = current_user.enrollments.active.pluck(:course_id)
  end

  def show
    @course = Course.published.find(params[:id])
  end

  def new
    @course = Course.new(currency: "inr")
  end

  def create
    @course = Course.new(course_params)

    if @course.save
      redirect_to edit_course_path(@course),
                  notice: "Course created successfully."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @course.update(course_params)
      redirect_to edit_course_path(@course),
                  notice: "Course updated successfully."
    else
      render :edit, status: :unprocessable_entity
    end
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
      :published
    )
  end
end
