# frozen_string_literal: true

module Feedback
  class CreateGithubIssueJob < ApplicationJob
    queue_as :default

    retry_on Feedback::GithubIssueService::APIError, wait: :polynomially_longer, attempts: 5

    def perform(title:, description:, report_type:, page_url: nil, user_agent: nil,
                screenshot: nil, reported_by_email: nil, reported_by_id: nil)
      unless Feedback.configuration.enabled?
        Rails.logger.warn("[feedback] GitHub not configured; dropping report #{title.inspect}")
        return
      end

      GithubIssueService.new.create_issue(
        title: "[#{report_type.to_s.capitalize}] #{title}",
        body: build_body(description:, report_type:, page_url:, user_agent:,
                         reported_by_email:, reported_by_id:),
        screenshot: screenshot,
        labels: [report_type.to_s]
      )
    end

    private

    def build_body(description:, report_type:, page_url:, user_agent:,
                   reported_by_email:, reported_by_id:)
      reporter =
        if reported_by_email.present?
          "Reported by: #{reported_by_email} (user ##{reported_by_id})"
        else
          "Reported anonymously"
        end

      body = <<~BODY.strip
        #{description}

        ---
        - **Type:** #{report_type}
        - **Submitted at:** #{Time.current.iso8601}
        - **Page:** #{page_url.presence || 'n/a'}
        - **Browser:** #{user_agent.presence || 'n/a'}
        - #{reporter}
      BODY

      # Machine-readable reporter marker. Invisible in the rendered issue, but
      # the WebhookProcessor parses it to email replies back to the reporter
      # without GitHub ever knowing who they are. Kept separate from the human
      # "Reported by" line so a maintainer editing the body can't break routing.
      body += "\n\n#{reporter_marker(reported_by_email)}" if reported_by_email.present?
      body
    end

    def reporter_marker(email)
      "<!-- feedback:reporter=#{email} -->"
    end
  end
end
