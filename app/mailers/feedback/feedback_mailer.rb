# frozen_string_literal: true

module Feedback
  # Emails the original reporter when someone comments on their GitHub issue.
  # Inherits ActionMailer::Base directly (the engine has no ApplicationMailer);
  # the host app supplies delivery config and the default `from` address.
  class FeedbackMailer < ActionMailer::Base
    def issue_reply(to:, issue_title:, issue_url:, author:, body:)
      @issue_title = issue_title
      @issue_url = issue_url
      @author = author.presence || "The team"
      @body = body.to_s

      mail(to: to, subject: "New reply on your feedback: #{issue_title}")
    end
  end
end
