# frozen_string_literal: true

require "feedback/version"
require "feedback/configuration"
require "feedback/engine" if defined?(Rails)

module Feedback
  class << self
    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield configuration
    end

    def reset_configuration!
      @configuration = nil
    end
  end
end
