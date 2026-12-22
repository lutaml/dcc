# frozen_string_literal: true

require "spec_helper"

RSpec.describe Dcc::Type::SiUnit do
  describe ".parse" do
    it "resolves \\kilo\\ohm to a ResolvedUnit", :aggregate_failures do
      result = described_class.parse("\\kilo\\ohm")

      expect(result).to be_a(Dcc::Si::ResolvedUnit)
      expect(result).to have_attributes(factor: Rational(1000),
                                        unitsdb_ids: ["p:kilo", "u:ohm"])
    end

    it "returns DeclaredNonSi for a |nonSI unit", :aggregate_failures do
      result = described_class.parse("|\\kilo\\metre")

      expect(result).to be_a(Dcc::Si::DeclaredNonSi)
      expect(result.declaration).to eq("\\kilo\\metre")
    end

    it "returns nil for nil and the empty string", :aggregate_failures do
      expect(described_class.parse(nil)).to be_nil
      expect(described_class.parse("")).to be_nil
    end
  end

  describe ".cast" do
    ["\\kilo\\ohm", "|\\kilo\\metre"].each do |expression|
      it "returns the original string for #{expression}", :aggregate_failures do
        value = expression.dup

        expect(described_class.cast(value)).to eq(expression)
        expect(described_class.cast(value)).to equal(value)
      end
    end
  end
end
