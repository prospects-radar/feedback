# frozen_string_literal: true

require "spec_helper"

RSpec.describe Feedback::Configuration do
  it "reads the repo from GITHUB_REPO" do
    config = described_class.new
    allow(config).to receive(:env).and_return("GITHUB_REPO" => "acme/radar")
    expect(config.github_repo).to eq("acme/radar")
  end

  it "is enabled only when repo and token are present" do
    config = described_class.new
    allow(config).to receive(:github_repo).and_return("acme/radar")
    allow(config).to receive(:github_token).and_return("tok")
    expect(config.enabled?).to be(true)

    allow(config).to receive(:github_token).and_return(nil)
    expect(config.enabled?).to be(false)
  end

  it "exposes a global configuration accessor" do
    expect(Feedback.configuration).to be_a(described_class)
  end

  it "reads the webhook secret from FEEDBACK_WEBHOOK_SECRET" do
    config = described_class.new
    allow(config).to receive(:env).and_return("FEEDBACK_WEBHOOK_SECRET" => "shh")
    expect(config.webhook_secret).to eq("shh")
  end

  describe "GitHub App identity" do
    it "is configured only when id, installation id and key are all present" do
      config = described_class.new
      allow(config).to receive(:env).and_return({})
      config.github_app_id = "1"
      config.github_app_installation_id = "2"
      expect(config.github_app_configured?).to be(false)
      config.github_app_private_key = "PEM"
      expect(config.github_app_configured?).to be(true)
    end

    it "normalizes escaped newlines in a private key from env" do
      config = described_class.new
      allow(config).to receive(:env).and_return("GITHUB_APP_PRIVATE_KEY" => 'a\nb')
      expect(config.github_app_private_key).to eq("a\nb")
    end

    it "prefers the App installation token over a static PAT" do
      config = described_class.new
      allow(config).to receive(:env).and_return("GITHUB_TOKEN" => "pat")
      allow(config).to receive(:github_app_configured?).and_return(true)
      minter = instance_double(Feedback::GithubAppToken, fetch: "ghs_app")
      allow(Feedback::GithubAppToken).to receive(:new).and_return(minter)
      expect(config.github_token).to eq("ghs_app")
    end

    it "falls back to the PAT when minting the App token fails" do
      config = described_class.new
      allow(config).to receive(:env).and_return("GITHUB_TOKEN" => "pat")
      allow(config).to receive(:github_app_configured?).and_return(true)
      minter = instance_double(Feedback::GithubAppToken)
      allow(minter).to receive(:fetch).and_raise(Feedback::GithubAppToken::Error, "boom")
      allow(Feedback::GithubAppToken).to receive(:new).and_return(minter)
      expect(config.github_token).to eq("pat")
    end
  end
end
