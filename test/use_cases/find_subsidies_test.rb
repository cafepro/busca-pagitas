require "test_helper"

class UseCases::FindSubsidiesTest < ActiveSupport::TestCase
  class FakeBdnsPort
    def initialize(response) = @response = response
    def subsidies_by_sector(province_name:, municipality_name: nil) = @response
  end

  class ExplodingBdnsPort
    def subsidies_by_sector(province_name:, municipality_name: nil) = raise "Connection error"
  end

  def make_subsidy(id: "1")
    Domain::Subsidy.new(id: id, title: "Ayuda rehabilitación", organism: "CCAA",
                        amount: "1000€", deadline: "2025-12-31",
                        url: "https://example.com/1", region: "Asturias")
  end

  test "returns subsidies from the BDNS port" do
    subsidies = [ make_subsidy ]
    use_case  = UseCases::FindSubsidies.new(bdns_port: FakeBdnsPort.new(subsidies))
    assert_equal subsidies, use_case.call(province_name: "ASTURIAS")
  end

  test "returns empty array when BDNS port raises an error" do
    use_case = UseCases::FindSubsidies.new(bdns_port: ExplodingBdnsPort.new)
    assert_equal [], use_case.call(province_name: "ASTURIAS")
  end

  test "returns empty array when port returns empty" do
    use_case = UseCases::FindSubsidies.new(bdns_port: FakeBdnsPort.new([]))
    assert_equal [], use_case.call(province_name: "ASTURIAS")
  end
end
