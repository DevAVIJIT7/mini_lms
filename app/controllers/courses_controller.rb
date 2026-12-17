class CoursesController < ApplicationController
  def index
    @courses = Course.published.order(:title)

    @cart_course_ids = current_cart.cart_items.pluck(:course_id)
    @enrolled_course_ids = current_user.enrollments.active.pluck(:course_id)
  end

  def show
    @course = Course.published.find(params[:id])
  end
end
