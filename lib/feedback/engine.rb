# frozen_string_literal: true

module Feedback
  class Engine < ::Rails::Engine
    engine_name "feedback"
    isolate_namespace Feedback
  end
end
