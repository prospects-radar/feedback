# frozen_string_literal: true

require "spec_helper"

RSpec.describe Feedback::GithubAppToken do
  let(:private_key) { OpenSSL::PKey::RSA.new(2048) }
  let(:installation_id) { "12345" }

  let(:configuration) do
    instance_double(
      Feedback::Configuration,
      github_app_id: "111",
      github_app_installation_id: installation_id,
      github_app_private_key: private_key.to_pem
    )
  end

  let(:token_url) do
    "https://api.github.com/app/installations/#{installation_id}/access_tokens"
  end

  def stub_mint(token:, expires_at:)
    stub_request(:post, token_url)
      .to_return(status: 201,
                 body: { token: token, expires_at: expires_at.iso8601 }.to_json,
                 headers: { "Content-Type" => "application/json" })
  end

  it "exchanges a signed JWT for an installation token", :aggregate_failures do
    request = stub_mint(token: "ghs_installation", expires_at: Time.current + 3600)

    expect(described_class.new(configuration).fetch).to eq("ghs_installation")
    expect(request).to have_been_requested
    expect(request.with { |req| req.headers["Authorization"].start_with?("Bearer ") }).to have_been_requested
  end

  it "signs the JWT with RS256 and the App id as issuer" do
    stub_mint(token: "t", expires_at: Time.current + 3600)
    captured = nil
    stub_request(:post, token_url)
      .with { |req| captured = req.headers["Authorization"].sub("Bearer ", ""); true }
      .to_return(status: 201, body: { token: "t", expires_at: (Time.current + 3600).iso8601 }.to_json,
                 headers: { "Content-Type" => "application/json" })

    described_class.new(configuration).fetch
    payload, header = JWT.decode(captured, private_key.public_key, true, algorithm: "RS256")
    expect(header["alg"]).to eq("RS256")
    expect(payload["iss"]).to eq("111")
  end

  it "caches the token and does not re-mint while it is still valid" do
    request = stub_mint(token: "cached", expires_at: Time.current + 3600)
    minter = described_class.new(configuration)

    2.times { expect(minter.fetch).to eq("cached") }
    expect(request).to have_been_requested.once
  end

  it "re-mints when the cached token is within the expiry skew", :aggregate_failures do
    minter = described_class.new(configuration)
    stub_mint(token: "soon", expires_at: Time.current + 60) # inside EXPIRY_SKEW
    expect(minter.fetch).to eq("soon")

    stub_mint(token: "fresh", expires_at: Time.current + 3600)
    expect(minter.fetch).to eq("fresh")
    expect(a_request(:post, token_url)).to have_been_made.twice
  end

  it "raises Error on a non-success response" do
    stub_request(:post, token_url).to_return(status: 401, body: { message: "bad creds" }.to_json)
    expect { described_class.new(configuration).fetch }
      .to raise_error(Feedback::GithubAppToken::Error, /bad creds/)
  end
end
