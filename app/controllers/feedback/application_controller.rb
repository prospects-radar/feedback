# frozen_string_literal: true

module Feedback
  class ApplicationController < ActionController::Base
    protect_from_forgery with: :exception
  end
end
