# typed: strict

module Todo
  class RoomsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def index
      authorize Todo::Room
      @rooms = T.let(
        Todo::RoomPolicy.scope_for(current_user),
        T.nilable(ActiveRecord::Relation)
      )
    end

    sig { void }
    def new
      @room = T.let(
        authorize(current_user.todo_rooms.new),
        T.nilable(Todo::Room)
      )
    end

    sig { void }
    def create
      room = authorize(current_user.todo_rooms.new(room_params))
      @room = T.let(room, T.nilable(Todo::Room))

      if room.save
        redirect_to(todo_rooms_path, notice: "Created room")
      else
        render :new, status: :unprocessable_content
      end
    end

    sig { void }
    def show
      @room = authorize(find_room)
    end

    sig { void }
    def edit
      @room = authorize(find_room)
    end

    sig { void }
    def update
      room = authorize(find_room)
      @room = room

      if room.update(room_params)
        redirect_to(todo_room_path(room), notice: "Updated room")
      else
        render :edit, status: :unprocessable_content
      end
    end

    sig { void }
    def destroy
      authorize(find_room).destroy
      redirect_to(todo_rooms_path, notice: "Deleted room")
    end

    private

    sig { returns(ActionController::Parameters) }
    def room_params
      params.require(:todo_room).permit(:name)
    end

    sig { params(includes: T::Array[Symbol]).returns(Todo::Room) }
    def find_room(includes: [])
      query = Todo::RoomPolicy.scope_for(current_user)
      query = query.includes(includes) if includes.present?
      query.find(params[:id])
    end
  end
end
