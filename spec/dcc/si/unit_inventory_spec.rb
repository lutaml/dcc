# frozen_string_literal: true

require "spec_helper"
require "rake"
require "yaml"

load File.expand_path("../../../lib/tasks/dsi_unit_inventory.rake", __dir__)

RSpec.describe DsiUnitInventory do # rubocop:disable RSpec/SpecFilePathFormat
  let(:checked_in) { YAML.safe_load_file(described_class::OUTPUT) }

  it "matches the units used by the fixtures (run `rake dsi_unit_inventory`)" do
    expect(checked_in).to eq(YAML.safe_load(described_class.to_yaml))
  end

  it "lists the headline unit tokens" do
    expect(checked_in.keys).to include(
      "\\ohm", "\\kilo\\ohm", "\\per\\kelvin", "\\degreeCelsius", "\\percent"
    )
  end
end
