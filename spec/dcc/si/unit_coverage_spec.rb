# frozen_string_literal: true

require "spec_helper"
require "rake"
require "yaml"

load File.expand_path("../../../lib/tasks/dsi_unit_inventory.rake", __dir__)

RSpec.describe DsiUnitInventory::Coverage do # rubocop:disable RSpec/SpecFilePathFormat
  let(:checked_in) { YAML.safe_load_file(described_class::OUTPUT) }
  let(:inventory) { YAML.safe_load_file(DsiUnitInventory::OUTPUT) }

  it "covers every token of the inventory, and nothing else" do
    expect(checked_in.keys).to match_array(inventory.keys)
  end

  it "matches a fresh run (run `rake dsi_unit_coverage`)" do
    expect(checked_in).to eq(YAML.safe_load(described_class.to_yaml))
  end

  it "gives every token a known status" do
    statuses = checked_in.values.map { |e| e["status"] }.uniq

    expect(statuses - %w[resolved declared erratum]).to be_empty
  end

  it "gives every erratum a reason" do
    errata = checked_in.values.select { |e| e["status"] == "erratum" }

    expect(errata).to all(include("reason", "detail"))
  end

  it "lists resolved tokens with their unitsdb ids" do
    expect(checked_in["\\kilo\\ohm"]).to include(
      "status" => "resolved", "unitsdb_ids" => ["p:kilo", "u:ohm"],
    )
  end

  describe ".build" do
    it "detects a token missing from the report" do
      fresh = described_class.build(["\\ohm", "\\kilo\\ohm"])

      expect(checked_in.keys - fresh.keys).not_to be_empty
    end

    it "records a nonsense token as an erratum with a reason" do
      expect(described_class.build(["\\notaunit"])["\\notaunit"])
        .to include("status" => "erratum", "reason" => a_kind_of(String))
    end

    it "records a | token as declared" do
      expect(described_class.build(["|custom"])["|custom"])
        .to eq("status" => "declared")
    end
  end
end
