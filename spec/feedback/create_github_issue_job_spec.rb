# frozen_string_literal: true

require "spec_helper"

RSpec.describe Feedback::CreateGithubIssueJob do
  let(:service) { instance_double(Feedback::GithubIssueService) }

  before do
    allow(Feedback::GithubIssueService).to receive(:new).and_return(service)
    allow(Feedback.configuration).to receive(:enabled?).and_return(true)
  end

  it "prefixes the title with the type and passes the type as a label" do
    expect(service).to receive(:create_issue).with(
      hash_including(title: "[Error] Login broken", labels: [ "error" ])
    ).and_return({ number: 1, html_url: "u" })

    described_class.perform_now(title: "Login broken", description: "boom", report_type: "error")
  end

  it "includes the reporter email in the body when identified" do
    expect(service).to receive(:create_issue).with(
      hash_including(body: a_string_including("Reported by: a@b.c"))
    ).and_return({ number: 1, html_url: "u" })

    described_class.perform_now(title: "T", description: "D", report_type: "suggestion",
                                reported_by_email: "a@b.c", reported_by_id: "7")
  end

  it "appends a machine-readable reporter marker when identified" do
    expect(service).to receive(:create_issue).with(
      hash_including(body: a_string_including("<!-- feedback:reporter=a@b.c -->"))
    ).and_return({ number: 1, html_url: "u" })

    described_class.perform_now(title: "T", description: "D", report_type: "suggestion",
                                reported_by_email: "a@b.c", reported_by_id: "7")
  end

  it "omits the reporter marker for anonymous reports" do
    expect(service).to receive(:create_issue).with(
      hash_including(body: satisfy { |b| !b.include?("feedback:reporter=") })
    ).and_return({ number: 1, html_url: "u" })

    described_class.perform_now(title: "T", description: "D", report_type: "other")
  end

  it "marks the body anonymous when no reporter is given" do
    expect(service).to receive(:create_issue).with(
      hash_including(body: a_string_including("Reported anonymously"))
    ).and_return({ number: 1, html_url: "u" })

    described_class.perform_now(title: "T", description: "D", report_type: "other")
  end

  it "includes page_url, user_agent, and forwards the screenshot" do
    expect(service).to receive(:create_issue).with(
      hash_including(body: a_string_including("https://app/x").and(including("UA/1.0")),
                     screenshot: "data:image/jpeg;base64,QUJD")
    ).and_return({ number: 1, html_url: "u" })

    described_class.perform_now(title: "T", description: "D", report_type: "error",
                                page_url: "https://app/x", user_agent: "UA/1.0",
                                screenshot: "data:image/jpeg;base64,QUJD")
  end

  context "when GitHub is not configured" do
    before { allow(Feedback.configuration).to receive(:enabled?).and_return(false) }

    it "fails the job in a deployed environment rather than dropping the report" do
      allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production"))

      expect(Feedback::GithubIssueService).not_to receive(:new)
      expect { described_class.perform_now(title: "T", description: "D", report_type: "error") }
        .to raise_error(Feedback::GithubIssueService::NotConfiguredError, /cannot file report "T"/)
    end

    it "only warns locally, where there is no App to configure" do
      expect(Rails.logger).to receive(:warn).with(/GitHub not configured/)

      expect(Feedback::GithubIssueService).not_to receive(:new)
      expect { described_class.perform_now(title: "T", description: "D", report_type: "error") }
        .not_to raise_error
    end
  end

  it "retries on APIError" do
    expect(described_class.new).to be_a(ActiveJob::Base)
    expect(described_class.rescue_handlers.map(&:first)).to include("Feedback::GithubIssueService::APIError")
  end
end
