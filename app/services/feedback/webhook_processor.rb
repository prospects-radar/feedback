# frozen_string_literal: true

require "openssl"
require "json"

module Feedback
  # Turns an inbound GitHub webhook delivery into (optionally) one reply email
  # to the original reporter. All decision logic lives here so it is unit
  # testable without an ActionController/ActionMailer stack; the controller is a
  # thin HTTP shell that constructs this and maps the returned symbol to a code.
  #
  # The reporter's email is not stored on our side: it rides in an HTML-comment
  # marker inside the issue body (see CreateGithubIssueJob#reporter_marker) and
  # is read back out here. So GitHub does hold the address — it is inside the
  # issue — which is why the organisation is on a paid plan, where the GitHub
  # DPA and its standard contractual clauses apply. Drop back to free and this
  # marker becomes an unlawful transfer; see docs/gdpr/M4-sub-processor-list.md
  # § 4.3 for the pseudonymous-token alternative if that ever happens.
  class WebhookProcessor
    REPORTER_MARKER = /<!--\s*feedback:reporter=(.+?)\s*-->/
    EMAIL = /\A[^@\s]+@[^@\s]+\z/

    # @param event    [String]  X-GitHub-Event header
    # @param raw_body [String]  exact request body (needed for HMAC)
    # @param signature[String]  X-Hub-Signature-256 header
    # @param mailer    the mailer class (injected for tests); defaults to FeedbackMailer
    def initialize(event:, raw_body:, signature:, mailer: nil)
      @event = event
      @raw_body = raw_body.to_s
      @signature = signature.to_s
      @mailer = mailer
    end

    # Returns a symbol describing the outcome. Never raises on bad input.
    def call
      return :invalid_signature unless valid_signature?
      return :ignored_event unless @event == "issue_comment"

      payload = parse
      return :bad_payload unless payload
      return :ignored_action unless payload["action"] == "created"

      comment = payload["comment"] || {}
      return :bot_comment if bot?(comment)

      email = reporter_email(payload.dig("issue", "body"))
      return :no_reporter if email.blank?

      deliver(email, payload["issue"] || {}, comment)
      :delivered
    end

    private

    def parse
      JSON.parse(@raw_body)
    rescue JSON::ParserError
      nil
    end

    # Timing-safe HMAC comparison. A blank configured secret rejects everything
    # rather than silently trusting unsigned traffic.
    def valid_signature?
      secret = Feedback.configuration.webhook_secret
      return false if secret.blank? || @signature.blank?

      expected = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", secret, @raw_body)
      secure_compare(expected, @signature)
    end

    def secure_compare(a, b)
      return false unless a.bytesize == b.bytesize

      res = 0
      a.bytes.zip(b.bytes) { |x, y| res |= x ^ y }
      res.zero?
    end

    # Loop guard: never email a reply for a comment our own bot just posted.
    # GitHub App comments carry user.type == "Bot"; when posting via a PAT the
    # author is a "User", so also match the configured bot login when present.
    def bot?(comment)
      user = comment["user"] || {}
      return true if user["type"] == "Bot"

      login = Feedback.configuration.bot_login
      login.present? && user["login"].to_s.casecmp?(login.to_s)
    end

    def reporter_email(issue_body)
      email = issue_body.to_s[REPORTER_MARKER, 1].to_s.strip
      email =~ EMAIL ? email : nil
    end

    def deliver(email, issue, comment)
      mailer.issue_reply(
        to: email,
        issue_title: issue["title"],
        issue_url: issue["html_url"],
        author: comment.dig("user", "login"),
        body: comment["body"]
      ).deliver_later
    end

    def mailer
      @mailer ||= FeedbackMailer
    end
  end
end
