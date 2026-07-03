# frozen_string_literal: true

require "spec_helper"

RSpec.describe Feedback::GithubIssueService do
  let(:repo) { "acme/radar" }

  before do
    allow(Feedback.configuration).to receive(:github_repo).and_return(repo)
    allow(Feedback.configuration).to receive(:github_token).and_return("tok")
  end

  def stub_issue(body_matcher:)
    stub_request(:post, "https://api.github.com/repos/#{repo}/issues")
      .with(body: hash_including(body_matcher))
      .to_return(status: 201, body: { number: 42, html_url: "https://github.com/#{repo}/issues/42" }.to_json,
                 headers: { "Content-Type" => "application/json" })
  end

  it "raises NotConfiguredError when no token" do
    allow(Feedback.configuration).to receive(:github_token).and_return(nil)
    expect { described_class.new.create_issue(title: "t", body: "b") }
      .to raise_error(Feedback::GithubIssueService::NotConfiguredError)
  end

  it "creates a text-only issue and returns number + url" do
    issue = stub_issue(body_matcher: { "title" => "t", "body" => "b" })
    stub_request(:get, "https://api.github.com/repos/#{repo}/labels/error").to_return(status: 200, body: "{}")
    result = described_class.new.create_issue(title: "t", body: "b", labels: [ "error" ])
    expect(result).to include(number: 42, html_url: "https://github.com/#{repo}/issues/42")
    expect(issue).to have_been_requested
  end

  it "uploads the screenshot as a release asset and embeds its URL in the body" do
    allow(Feedback.configuration).to receive(:github_repo).and_return(repo)
    stub_request(:post, "https://api.github.com/repos/#{repo}/releases")
      .to_return(status: 201, body: { id: 9, upload_url: "https://uploads.github.com/repos/#{repo}/releases/9/assets{?name,label}" }.to_json,
                 headers: { "Content-Type" => "application/json" })
    stub_request(:post, %r{https://uploads\.github\.com/repos/#{repo}/releases/9/assets})
      .to_return(status: 201, body: "{}")
    stub_request(:get, "https://api.github.com/repos/#{repo}/releases/9/assets")
      .to_return(status: 200, body: [ { browser_download_url: "https://github.com/dl/s.jpg" } ].to_json,
                 headers: { "Content-Type" => "application/json" })
    stub_request(:get, "https://api.github.com/repos/#{repo}/labels/error").to_return(status: 200, body: "{}")
    issue = stub_request(:post, "https://api.github.com/repos/#{repo}/issues")
            .with(body: hash_including("body" => /!\[Screenshot\]\(https:\/\/github\.com\/dl\/s\.jpg\)/))
            .to_return(status: 201, body: { number: 7, html_url: "u" }.to_json,
                       headers: { "Content-Type" => "application/json" })

    described_class.new.create_issue(title: "t", body: "b",
                                     screenshot: "data:image/jpeg;base64,QUJD", labels: [ "error" ])
    expect(issue).to have_been_requested
  end

  it "still creates the issue when the screenshot upload fails" do
    stub_request(:post, "https://api.github.com/repos/#{repo}/releases").to_return(status: 500, body: "{}")
    stub_request(:get, "https://api.github.com/repos/#{repo}/labels/error").to_return(status: 200, body: "{}")
    issue = stub_request(:post, "https://api.github.com/repos/#{repo}/issues")
            .with(body: hash_including("title" => "t"))
            .to_return(status: 201, body: { number: 8, html_url: "u" }.to_json,
                       headers: { "Content-Type" => "application/json" })
    described_class.new.create_issue(title: "t", body: "b",
                                     screenshot: "data:image/jpeg;base64,QUJD", labels: [ "error" ])
    expect(issue).to have_been_requested
  end

  it "creates the issue without the label when the label does not exist" do
    stub_request(:get, "https://api.github.com/repos/#{repo}/labels/error").to_return(status: 404, body: "{}")
    stub_request(:post, "https://api.github.com/repos/#{repo}/labels").to_return(status: 500, body: "{}")
    issue = stub_request(:post, "https://api.github.com/repos/#{repo}/issues")
            .with(body: hash_including("title" => "t"))
            .to_return(status: 201, body: { number: 9, html_url: "u" }.to_json,
                       headers: { "Content-Type" => "application/json" })
    described_class.new.create_issue(title: "t", body: "b", labels: [ "error" ])
    expect(issue).to have_been_requested
  end

  it "raises APIError when issue creation fails" do
    stub_request(:get, "https://api.github.com/repos/#{repo}/labels/error").to_return(status: 200, body: "{}")
    stub_request(:post, "https://api.github.com/repos/#{repo}/issues").to_return(status: 422, body: { message: "bad" }.to_json)
    expect { described_class.new.create_issue(title: "t", body: "b", labels: [ "error" ]) }
      .to raise_error(Feedback::GithubIssueService::APIError)
  end
end
