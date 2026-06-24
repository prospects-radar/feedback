# frozen_string_literal: true

require "jwt"
require "net/http"
require "uri"
require "json"
require "openssl"
require "time"

module Feedback
  # Mints and caches a GitHub App installation access token so feedback issues
  # are attributed to the App identity (e.g. "prospectsradar[bot]") rather than
  # a personal account. Flow: sign a short-lived RS256 JWT with the App private
  # key, exchange it for an installation token, cache until shortly before it
  # expires. Installation tokens live ~1h; the early-refresh skew keeps a leaked
  # token's window small while avoiding a mint on every issue.
  #
  # The resulting token is used with the same `Authorization: token <t>` header
  # as a PAT, so GithubIssueService needs no changes.
  class GithubAppToken
    class Error < StandardError; end

    # Refresh this many seconds before the real expiry to absorb clock skew and
    # in-flight requests.
    EXPIRY_SKEW = 300
    # GitHub rejects JWTs with exp more than 10 min out; stay well under.
    JWT_TTL = 540
    # Backdate iat to tolerate the App server clock running slightly fast.
    JWT_BACKDATE = 60

    def initialize(configuration)
      @configuration = configuration
    end

    # Returns a valid installation token, minting a new one when the cache is
    # empty or close to expiry.
    def fetch
      return @token if @token && @expires_at && @expires_at > Time.now.utc + EXPIRY_SKEW

      mint!
      @token
    end

    private

    def mint!
      uri = URI("https://api.github.com/app/installations/#{@configuration.github_app_installation_id}/access_tokens")
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true

      req = Net::HTTP::Post.new(uri.path)
      req["Authorization"] = "Bearer #{build_jwt}"
      req["Accept"] = "application/vnd.github+json"

      response = http.request(req)
      unless response.is_a?(Net::HTTPSuccess)
        message = (JSON.parse(response.body)["message"] rescue nil) || "GitHub App token error"
        raise Error, "#{message} (HTTP #{response.code})"
      end

      data = JSON.parse(response.body)
      @token = data["token"]
      @expires_at = Time.parse(data["expires_at"]).utc
    end

    def build_jwt
      now = Time.now.to_i
      payload = {
        iat: now - JWT_BACKDATE,
        exp: now + JWT_TTL,
        iss: @configuration.github_app_id.to_s
      }
      key = OpenSSL::PKey::RSA.new(@configuration.github_app_private_key)
      JWT.encode(payload, key, "RS256")
    end
  end
end
