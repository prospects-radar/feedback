# frozen_string_literal: true

require "net/http"
require "uri"
require "json"
require "base64"

module Feedback
  # Creates GitHub issues over the REST API using raw Net::HTTP (no extra gem),
  # modeled on CucumberRunner::GithubIssueService. Screenshots are hosted as
  # draft-release assets because the issues API cannot attach binaries directly.
  class GithubIssueService
    class Error < StandardError; end
    class NotConfiguredError < Error; end
    class APIError < Error; end

    def create_issue(title:, body:, screenshot: nil, labels: [])
      raise NotConfiguredError, "GitHub token not configured" unless token
      raise NotConfiguredError, "GitHub repo not configured" unless repo

      issue_body = body.dup
      if screenshot.present?
        url = upload_screenshot_asset(screenshot)
        if url
          stamp = Time.current.strftime("%Y-%m-%d %H:%M:%S")
          issue_body += "\n\n**Screenshot** captured at #{stamp}\n\n![Screenshot](#{url})"
        end
      end

      usable_labels = labels.select { |name| ensure_label(name) }
      payload = { title: title, body: issue_body }
      payload[:labels] = usable_labels if usable_labels.any?

      response = request("POST", "https://api.github.com/repos/#{repo}/issues", payload)
      { number: response["number"], html_url: response["html_url"] }
    end

    # Returns the asset download URL, or nil on any failure (issue still created).
    def upload_screenshot_asset(screenshot_data_url)
      data = Base64.decode64(screenshot_data_url.split(",").last.to_s)
      tag = "feedback-screenshot-#{Time.current.to_i}"
      release = request("POST", "https://api.github.com/repos/#{repo}/releases",
                        { tag_name: tag, name: tag, draft: true })
      upload_url = release["upload_url"].sub(/\{.*\}\z/, "")
      upload_asset("#{upload_url}?name=screenshot.jpg", data)
      assets = request("GET", "https://api.github.com/repos/#{repo}/releases/#{release['id']}/assets")
      assets.first && assets.first["browser_download_url"]
    rescue StandardError => e
      Rails.logger.warn("[feedback] screenshot upload failed: #{e.class} #{e.message}")
      nil
    end

    private

    def repo
      Feedback.configuration.github_repo
    end

    def token
      Feedback.configuration.github_token
    end

    # Ensure the label exists; create it if missing. Return false if it can't be
    # guaranteed so the issue is created without a non-existent label (avoids 422).
    def ensure_label(name)
      request("GET", "https://api.github.com/repos/#{repo}/labels/#{name}")
      true
    rescue APIError
      begin
        request("POST", "https://api.github.com/repos/#{repo}/labels", { name: name, color: "ededed" })
        true
      rescue APIError
        false
      end
    end

    def request(method, url, body = nil)
      uri = URI(url)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      path = uri.path
      path += "?#{uri.query}" if uri.query

      req = case method
            when "POST" then Net::HTTP::Post.new(path)
            when "GET"  then Net::HTTP::Get.new(path)
            else raise ArgumentError, "Unsupported method #{method}"
            end
      req["Authorization"] = "token #{token}"
      req["Accept"] = "application/vnd.github.v3+json"
      req["Content-Type"] = "application/json"
      req.body = body.to_json if body

      response = http.request(req)
      unless response.is_a?(Net::HTTPSuccess)
        message = (JSON.parse(response.body)["message"] rescue nil) || "GitHub API error"
        raise APIError, "#{message} (HTTP #{response.code})"
      end
      response.body.present? ? JSON.parse(response.body) : {}
    end

    def upload_asset(asset_url, data)
      uri = URI(asset_url)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      req = Net::HTTP::Post.new("#{uri.path}?#{uri.query}")
      req["Authorization"] = "token #{token}"
      req["Content-Type"] = "application/octet-stream"
      req.body = data
      response = http.request(req)
      raise APIError, "asset upload failed (HTTP #{response.code})" unless response.is_a?(Net::HTTPSuccess)
    end
  end
end
