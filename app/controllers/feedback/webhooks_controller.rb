# frozen_string_literal: true

module Feedback
  # Receives GitHub webhook deliveries and hands them to WebhookProcessor, which
  # emails issue-comment replies back to the original reporter. CSRF protection
  # is off (GitHub can't send a token); authenticity is the HMAC signature the
  # processor verifies. Always returns 200 for handled-but-ignored events so
  # GitHub doesn't flag the hook as failing and retry needlessly.
  class WebhooksController < ActionController::Base
    skip_forgery_protection

    def github
      outcome = WebhookProcessor.new(
        event: request.headers["X-GitHub-Event"],
        raw_body: request.body.read,
        signature: request.headers["X-Hub-Signature-256"]
      ).call

      head(outcome == :invalid_signature ? :unauthorized : :ok)
    end
  end
end
