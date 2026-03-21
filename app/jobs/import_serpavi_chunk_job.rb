# frozen_string_literal: true

# Imports a slice of the SERPAVI sheet, then enqueues the next slice until EOF.
# Keeps each job short for CPU/memory; upserts are idempotent on retry.
class ImportSerpaviChunkJob < ApplicationJob
  queue_as :maintenance

  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(start_row:, max_municipality_rows: nil)
    max = max_municipality_rows || default_chunk_size
    result = PriceData::SerpaviImporter.new.import_chunk!(
      start_row:               start_row,
      max_municipality_rows:   max
    )

    Rails.logger.info(
      "[ImportSerpaviChunkJob] start_row=#{start_row} imported=#{result[:imported]} errors=#{result[:errors]} " \
      "next=#{result[:next_start_row].inspect}"
    )

    return if result[:next_start_row].nil?

    self.class.perform_later(start_row: result[:next_start_row], max_municipality_rows: max)
  end

  private

  def default_chunk_size
    Integer(ENV.fetch("SERPAVI_IMPORT_MUNICIPALITIES_PER_JOB", "35"))
  end
end
