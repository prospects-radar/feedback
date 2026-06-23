# frozen_string_literal: true

module Feedback
  # Engine-local base job. Inherits ActiveJob::Base directly so the portable
  # engine never depends on the host's tenant-aware ApplicationJob.
  class ApplicationJob < ActiveJob::Base
  end
end
