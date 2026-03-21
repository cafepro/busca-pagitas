# frozen_string_literal: true

require "test_helper"

class ImportSerpaviJobTest < ActiveJob::TestCase
  test "enqueues ImportSerpaviChunkJob when file is present after download" do
    importer = Object.new
    def importer.download! = nil
    def importer.file_present? = true

    PriceData::SerpaviImporter.stub(:new, ->(*) { importer }) do
      assert_enqueued_with(job: ImportSerpaviChunkJob) do
        ImportSerpaviJob.perform_now
      end
    end
  end

  test "does not enqueue chunk job when file is missing" do
    importer = Object.new
    def importer.download! = nil
    def importer.file_present? = false

    PriceData::SerpaviImporter.stub(:new, ->(*) { importer }) do
      assert_no_enqueued_jobs only: ImportSerpaviChunkJob do
        ImportSerpaviJob.perform_now
      end
    end
  end
end
