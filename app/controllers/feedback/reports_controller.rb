# frozen_string_literal: true

module Feedback
  class ReportsController < ApplicationController
    def new
      @report = Report.new
    end

    def create
      @report = Report.new(report_params)
      if @report.valid?
        CreateGithubIssueJob.perform_later(**@report.job_attributes)
        redirect_to new_report_path, notice: "Thanks — your feedback was sent."
      else
        render :new, status: :unprocessable_entity
      end
    end

    private

    def report_params
      params.require(:report).permit(:title, :description, :report_type,
                                     :page_url, :user_agent, :screenshot)
    end
  end
end
