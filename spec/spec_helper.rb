# frozen_string_literal: true

require "active_support/all"
require "active_model"
require "active_job"
require "webmock/rspec"

require "feedback"

# The engine always runs inside a Rails host; standalone specs only need a
# logger and an environment. Defined after `require "feedback"` so
# lib/feedback.rb's `defined?(Rails)` guard still skips loading the engine.
module Rails
  def self.logger
    @logger ||= Logger.new(IO::NULL)
  end

  # EnvironmentInquirer rather than a plain string: the code under test asks
  # `Rails.env.local?` to decide whether a missing GitHub token is a warning or
  # a failure, and only the inquirer answers that.
  def self.env
    @env ||= ActiveSupport::EnvironmentInquirer.new("test")
  end
end

# The engine's app/ directory is autoloaded by the host Rails app; outside a
# Rails process we load it explicitly.
gem_root = File.expand_path("..", __dir__)
require "#{gem_root}/app/models/feedback/report"
require "#{gem_root}/app/jobs/feedback/application_job"
require "#{gem_root}/app/services/feedback/github_app_token"
require "#{gem_root}/app/services/feedback/github_issue_service"
require "#{gem_root}/app/services/feedback/webhook_processor"
require "#{gem_root}/app/jobs/feedback/create_github_issue_job"

Time.zone = "UTC"
ActiveJob::Base.logger = Logger.new(IO::NULL)
ActiveJob::Base.queue_adapter = :test

RSpec.configure do |config|
  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end
  config.disable_monkey_patching!
  config.order = :random
  config.after { Feedback.reset_configuration! }
end
