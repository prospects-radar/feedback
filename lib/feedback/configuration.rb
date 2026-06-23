# frozen_string_literal: true

module Feedback
  # Host-agnostic configuration. Defaults to the same GITHUB_REPO / GITHUB_TOKEN
  # convention already used by config/initializers/cucumber_runner.rb.
  class Configuration
    attr_writer :github_repo, :label_prefix

    def github_repo
      @github_repo ||= env["GITHUB_REPO"]
    end

    def label_prefix
      @label_prefix
    end

    def github_token
      env["GITHUB_TOKEN"] || credentials_token
    end

    def enabled?
      github_repo.present? && github_token.present?
    end

    private

    def env
      ENV
    end

    def credentials_token
      Rails.application.credentials.dig(:github, :token)
    rescue StandardError
      nil
    end
  end
end
