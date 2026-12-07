# frozen_string_literal: true

require "spec_helper"
require "rake"
require "tempfile"
require "yaml"

load File.expand_path("../../../lib/tasks/dsi_unit_inventory.rake", __dir__)

RSpec.describe DsiUnitInventory do # rubocop:disable RSpec/SpecFilePathFormat
  let(:checked_in) { YAML.safe_load_file(described_class::OUTPUT) }

  it "matches the units used by the fixtures (run `rake dsi_unit_inventory`)" do
    expect(checked_in).to eq(YAML.safe_load(described_class.to_yaml))
  end

  describe ".expressions" do
    def expressions_of(xml)
      Tempfile.create(["units", ".xml"]) do |file|
        file.write(xml)
        file.flush
        described_class.expressions(file.path)
      end
    end

    let(:list_xml) do
      <<~XML
        <r xmlns:si="https://ptb.de/si">
          <si:unitXMLList>\\kilogram \\second
            \\ampere</si:unitXMLList>
          <si:unitPhaseXMLList>\\radian\t\\degree</si:unitPhaseXMLList>
        </r>
      XML
    end

    it "splits XML list elements on whitespace" do
      expect(expressions_of(list_xml)).to eq(
        ["\\kilogram", "\\second", "\\ampere", "\\radian", "\\degree"],
      )
    end

    it "keeps single-unit elements whole, including inner spaces" do
      xml = '<r xmlns:si="https://ptb.de/si">' \
            "<si:unit>kilowatt hour</si:unit></r>"

      expect(expressions_of(xml)).to eq(["kilowatt hour"])
    end
  end

  it "lists the headline unit tokens" do
    expect(checked_in.keys).to include(
      "\\ohm", "\\kilo\\ohm", "\\per\\kelvin", "\\degreeCelsius", "\\percent"
    )
  end
end
