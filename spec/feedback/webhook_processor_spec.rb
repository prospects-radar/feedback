# frozen_string_literal: true

require "spec_helper"

RSpec.describe Feedback::WebhookProcessor do
  let(:secret) { "s3cr3t" }
  let(:mailer) { class_double("Feedback::FeedbackMailer") }
  let(:message) { instance_double("ActionMailer::MessageDelivery", deliver_later: true) }

  before { allow(Feedback.configuration).to receive(:webhook_secret).and_return(secret) }

  def sign(body)
    "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", secret, body)
  end

  def payload(action: "created", body: "text\n\n<!-- feedback:reporter=a@b.c -->",
              user_type: "User", login: "octocat", comment_body: "thanks!")
    {
      action: action,
      issue: { title: "Login broken", html_url: "https://gh/1", body: body },
      comment: { body: comment_body, user: { login: login, type: user_type } }
    }.to_json
  end

  def process(raw, event: "issue_comment", signature: nil)
    described_class.new(event: event, raw_body: raw,
                        signature: signature || sign(raw), mailer: mailer).call
  end

  it "emails the reporter parsed from the marker on a new comment" do
    expect(mailer).to receive(:issue_reply).with(
      to: "a@b.c", issue_title: "Login broken", issue_url: "https://gh/1",
      author: "octocat", body: "thanks!"
    ).and_return(message)

    expect(process(payload)).to eq(:delivered)
  end

  it "rejects a bad signature without parsing" do
    expect(mailer).not_to receive(:issue_reply)
    expect(process(payload, signature: "sha256=deadbeef")).to eq(:invalid_signature)
  end

  it "rejects when no secret is configured" do
    allow(Feedback.configuration).to receive(:webhook_secret).and_return(nil)
    expect(process(payload)).to eq(:invalid_signature)
  end

  it "ignores non issue_comment events" do
    expect(process(payload, event: "push")).to eq(:ignored_event)
  end

  it "ignores edited/deleted comment actions" do
    expect(process(payload(action: "edited"))).to eq(:ignored_action)
  end

  it "skips comments authored by a bot (loop guard)" do
    expect(mailer).not_to receive(:issue_reply)
    expect(process(payload(user_type: "Bot"))).to eq(:bot_comment)
  end

  it "skips comments from the configured bot login even as a User" do
    allow(Feedback.configuration).to receive(:bot_login).and_return("Octocat")
    expect(process(payload(login: "octocat"))).to eq(:bot_comment)
  end

  it "does nothing for an anonymous issue with no marker" do
    expect(process(payload(body: "just a description"))).to eq(:no_reporter)
  end

  it "ignores a marker that is not a valid email" do
    expect(process(payload(body: "x <!-- feedback:reporter=not-an-email -->"))).to eq(:no_reporter)
  end

  it "returns :bad_payload on malformed JSON" do
    expect(process("{not json")).to eq(:bad_payload)
  end
end
