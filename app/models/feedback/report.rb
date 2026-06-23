# frozen_string_literal: true

module Feedback
  # Non-persistent form object. There is no feedback table; this validates the
  # submission and shapes the payload handed to CreateGithubIssueJob.
  class Report
    include ActiveModel::Model
    include ActiveModel::Attributes

    REPORT_TYPES = %w[error suggestion question other].freeze

    attribute :title, :string
    attribute :description, :string
    attribute :report_type, :string
    attribute :anonymous, :boolean, default: false
    attribute :page_url, :string
    attribute :user_agent, :string
    attribute :screenshot, :string
    attribute :reported_by_email, :string
    attribute :reported_by_id, :string

    validates :title, :description, presence: true
    validates :report_type, inclusion: { in: REPORT_TYPES }

    def job_attributes
      {
        title: title,
        description: description,
        report_type: report_type,
        page_url: page_url,
        user_agent: user_agent,
        screenshot: screenshot,
        reported_by_email: reported_by_email,
        reported_by_id: reported_by_id
      }
    end
  end
end
