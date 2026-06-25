class UsersController < ApplicationController
  layout false

  def index
    @users = User.search(params[:q]).limit(20)
  end
end
