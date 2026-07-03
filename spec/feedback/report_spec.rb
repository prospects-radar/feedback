# frozen_string_literal: true

require "spec_helper"

RSpec.describe Feedback::Report do
  it "requires title, description, and a known report_type" do
    report = described_class.new
    expect(report).not_to be_valid
    expect(report.errors.attribute_names).to include(:title, :description, :report_type)
  end

  it "rejects an unknown report_type" do
    report = described_class.new(title: "x", description: "y", report_type: "bogus")
    expect(report).not_to be_valid
    expect(report.errors.attribute_names).to include(:report_type)
  end

  it "is valid with required fields and a known type" do
    report = described_class.new(title: "Broken", description: "It broke", report_type: "error")
    expect(report).to be_valid
  end

  it "defaults anonymous to false" do
    expect(described_class.new.anonymous).to be(false)
  end

  it "exposes job_attributes as a symbol-keyed hash" do
    report = described_class.new(title: "T", description: "D", report_type: "suggestion",
                                 page_url: "https://app/x", user_agent: "UA",
                                 screenshot: "data:image/jpeg;base64,AAA",
                                 reported_by_email: "a@b.c", reported_by_id: "7")
    expect(report.job_attributes).to eq(
      title: "T", description: "D", report_type: "suggestion",
      page_url: "https://app/x", user_agent: "UA",
      screenshot: "data:image/jpeg;base64,AAA",
      reported_by_email: "a@b.c", reported_by_id: "7"
    )
  end
end
