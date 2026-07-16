# frozen_string_literal: true

module Feedback
  # Host-agnostic configuration. Defaults to the same GITHUB_REPO / GITHUB_TOKEN
  # convention already used by config/initializers/cucumber_runner.rb.
  #
  # Identity: issues are attributed to whoever owns the token. To post as a
  # GitHub App (e.g. "prospectsradar[bot]") instead of a personal account,
  # configure the App credentials below; #github_token then mints a short-lived
  # installation token and the App identity wins over any static PAT.
  class Configuration
    attr_writer :github_repo, :label_prefix, :webhook_secret, :bot_login,
                :github_app_id, :github_app_installation_id, :github_app_private_key

    def github_repo
      @github_repo ||= env["GITHUB_REPO"]
    end

    # Shared secret used to verify the X-Hub-Signature-256 HMAC on inbound
    # GitHub webhook deliveries. Blank secret => webhook rejects everything.
    def webhook_secret
      @webhook_secret ||= env["FEEDBACK_WEBHOOK_SECRET"]
    end

    # GitHub login of the identity that posts feedback issues. Used as a webhook
    # loop guard when posting via a PAT (author type is "User", not "Bot").
    # Optional; when posting as a GitHub App the type check already suffices.
    def bot_login
      @bot_login ||= env["FEEDBACK_BOT_LOGIN"]
    end

    def label_prefix
      @label_prefix
    end

    # Prefer the GitHub App identity when configured; fall back to a static PAT.
    def github_token
      app_installation_token || env["GITHUB_TOKEN"] || credentials_token
    end

    def github_app_id
      @github_app_id ||= env["GITHUB_APP_ID"] || credentials_app[:app_id]
    end

    def github_app_installation_id
      @github_app_installation_id ||=
        env["GITHUB_APP_INSTALLATION_ID"] || credentials_app[:app_installation_id]
    end

    # PEM private key. Env vars commonly store newlines escaped as "\n", and the
    # kamal secrets fetch -> extract -> shell -> docker pipeline can double-escape
    # them to "\\n". Collapse one-or-more backslashes before n to a real newline
    # so both survive (idempotent on already-real newlines); a single-pass
    # gsub('\n', "\n") leaves a stray backslash on double-escaped keys, which
    # makes OpenSSL reject the PEM ("Neither PUB key nor PRIV key").
    def github_app_private_key
      @github_app_private_key ||=
        (env["GITHUB_APP_PRIVATE_KEY"] || credentials_app[:app_private_key])&.gsub(/\\+n/, "\n")
    end

    def github_app_configured?
      github_app_id.present? && github_app_installation_id.present? && github_app_private_key.present?
    end

    def enabled?
      github_repo.present? && github_token.present?
    end

    private

    # Returns a cached installation token via the App credentials, or nil when
    # the App is not configured (so the PAT path stays untouched). Never raises:
    # a mint failure degrades to the PAT/credentials fallback.
    def app_installation_token
      return nil unless github_app_configured?

      (@app_token ||= GithubAppToken.new(self)).fetch
    rescue StandardError => e
      Rails.logger.warn("[feedback] GitHub App token mint failed: #{e.class} #{e.message}") if defined?(Rails)
      nil
    end

    def env
      ENV
    end

    def credentials_token
      Rails.application.credentials.dig(:github, :token)
    rescue StandardError
      nil
    end

    def credentials_app
      Rails.application.credentials.github || {}
    rescue StandardError
      {}
    end
  end
end
