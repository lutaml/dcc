# frozen_string_literal: true

require "spec_helper"
require "nokogiri"

# Unit strings must survive a DCC parse -> serialize round trip untouched
# (lutaml/dcc#32), and resolving a unit expression must not rewrite it.
module UnitRoundTripHelpers
  UNIT_ELEMENTS = %w[
    unit unitXMLList listUnit unitPhase unitPhaseXMLList listUnitPhase
    nonSIUnit
  ].freeze
  XML_LISTS = %w[unitXMLList unitPhaseXMLList].freeze
  XPATH = UNIT_ELEMENTS.map { |name| "local-name()='#{name}'" }.join(" or ")

  module_function

  # The verbatim text of every unit element, in document order.
  def unit_strings(xml)
    Nokogiri::XML(xml).xpath("//*[#{XPATH}]").map(&:text)
  end

  # One unit expression per entry: XML lists hold several, separated by
  # whitespace; other elements hold exactly one.
  def expressions(xml)
    Nokogiri::XML(xml).xpath("//*[#{XPATH}]").flat_map do |node|
      text = node.text.strip
      next text.split(/[ \t\r\n]+/) if XML_LISTS.include?(node.name)

      text.empty? ? [] : [text]
    end
  end
end

RSpec.describe Dcc::Si::UnitResolver, ".resolve round-trip" do # rubocop:disable RSpec/SpecFilePathFormat
  dcc_fixtures = Dir[File.join(FIXTURES_DIR, "dcc_examples/*.xml")]
  dsi_fixtures = Dir[File.join(FIXTURES_DIR, "dsi_examples/**/*.xml")]

  describe "DCC fixtures: parse -> serialize" do
    # Serializing a v2 certificate needs every version's models registered.
    before(:all) { [2, 3].each { |v| Dcc.parser_for(v).load_all! } } # rubocop:disable RSpec/BeforeAfterAll

    dcc_fixtures.each do |path|
      relative = path.sub("#{FIXTURES_DIR}/", "")

      it "keeps every unit string of #{relative} byte for byte" do
        xml = File.read(path)
        serialized = Dcc.parse(xml).to_xml

        # The serializer may reorder sibling elements; no string may change.
        expect(UnitRoundTripHelpers.unit_strings(serialized).sort)
          .to eq(UnitRoundTripHelpers.unit_strings(xml).sort)
      end
    end
  end

  describe "parse -> resolve" do
    (dcc_fixtures + dsi_fixtures).each do |path|
      relative = path.sub("#{FIXTURES_DIR}/", "")

      it "leaves every expression of #{relative} as written" do
        written = UnitRoundTripHelpers.expressions(File.read(path))
        resolved = written.map { |e| described_class.resolve(e).expression }

        expect(resolved).to eq(written)
      end
    end
  end
end
