# frozen_string_literal: true

require "test_helper"

class ImportSerpaviChunkJobTest < ActiveJob::TestCase
  test "chains another chunk when importer returns next_start_row" do
    stub_importer = Object.new
    def stub_importer.import_chunk!(**)
      { imported: 10, errors: 0, next_start_row: 500 }
    end

    PriceData::SerpaviImporter.stub(:new, ->(*) { stub_importer }) do
      assert_enqueued_with(job: ImportSerpaviChunkJob) do
        ImportSerpaviChunkJob.perform_now(start_row: 2, max_municipality_rows: 40)
      end
    end
  end

  test "does not enqueue when import is complete" do
    stub_importer = Object.new
    def stub_importer.import_chunk!(**)
      { imported: 5, errors: 0, next_start_row: nil }
    end

    PriceData::SerpaviImporter.stub(:new, ->(*) { stub_importer }) do
      assert_no_enqueued_jobs only: ImportSerpaviChunkJob do
        ImportSerpaviChunkJob.perform_now(start_row: 2, max_municipality_rows: 40)
      end
    end
  end
end
