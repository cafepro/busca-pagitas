# frozen_string_literal: true

# Downloads the SERPAVI XLSX (if needed) and enqueues the first chunked import job.
# Use via +ImportSerpaviJob.perform_later+ or +rake price_data:enqueue_import_serpavi+.
class ImportSerpaviJob < ApplicationJob
  queue_as :maintenance

  retry_on StandardError, wait: :polynomially_longer, attempts: 3

  def perform
    importer = PriceData::SerpaviImporter.new
    importer.download!
    unless importer.file_present?
      Rails.logger.error("[ImportSerpaviJob] SERPAVI file still missing after download; aborting chain.")
      return
    end

    max = municipalities_per_job
    ImportSerpaviChunkJob.perform_later(start_row: 2, max_municipality_rows: max)
    Rails.logger.info("[ImportSerpaviJob] Enqueued ImportSerpaviChunkJob start_row=2 max_municipality_rows=#{max}")
  end

  private

  def municipalities_per_job
    Integer(ENV.fetch("SERPAVI_IMPORT_MUNICIPALITIES_PER_JOB", "35"))
  end
end
