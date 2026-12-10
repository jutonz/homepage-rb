# typed: strict

class TodosController < ApplicationController
  before_action :ensure_authenticated!
  skip_after_action :verify_authorized

  sig { void }
  def show
  end
end
