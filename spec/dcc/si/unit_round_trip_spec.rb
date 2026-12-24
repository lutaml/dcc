# frozen_string_literal: true

require "spec_helper"
require "nokogiri"

# Unit strings must survive a parse -> serialize round trip untouched
# (lutaml/dcc#32), and the D-SI parse tree and resolved tokens must still
# spell the expression that was written.
module UnitRoundTripHelpers
  UNIT_ELEMENTS = %w[
    unit unitXMLList listUnit unitPhase unitPhaseXMLList listUnitPhase
    nonSIUnit
  ].freeze
  XML_LISTS = %w[unitXMLList unitPhaseXMLList].freeze
  XPATH = UNIT_ELEMENTS.map { |name| "local-name()='#{name}'" }.join(" or ")
  # Grammar words that join units but are not units or prefixes.
  STRUCTURAL = %w[\\per \\squared \\cubed \\tothe].freeze
  COMMAND = /\\[A-Za-z]+/

  module_function

  def unit_nodes(xml)
    Nokogiri::XML(xml).xpath("//*[#{XPATH}]")
  end

  # The verbatim text of every unit element, in document order.
  def unit_strings(xml)
    unit_nodes(xml).map(&:text)
  end

  # Unit strings grouped by the element path they sit at, each group in
  # document order. A serializer may reorder elements of different paths.
  def unit_strings_by_path(xml)
    unit_nodes(xml).group_by { |n| n.path.gsub(/\[\d+\]/, "") }
      .transform_values { |nodes| nodes.map(&:text) }
  end

  # One unit expression per entry: XML lists hold several, separated by
  # whitespace; other elements hold exactly one.
  def expressions(xml)
    unit_nodes(xml).flat_map do |node|
      text = node.text.strip
      next text.split(/[ \t\r\n]+/) if XML_LISTS.include?(node.name)

      text.empty? ? [] : [text]
    end
  end

  # Every Parsanol slice in a parse tree, in source order.
  def slices(tree)
    leaves = tree.is_a?(Hash) ? tree.values : Array(tree)
    leaves.flat_map { |v| v.respond_to?(:offset) ? [v] : slices(v) }
      .sort_by(&:offset)
  end

  # The D-SI elements of a test file as [written, source] unit strings,
  # each element parsed into its model and serialized on its own. Elements
  # without a model (realList, complexList) are skipped.
  def dsi_round_trips(xml)
    classes = dsi_classes
    Nokogiri::XML(xml).xpath("//*[local-name()='testData']/*").filter_map do |n|
      classes[n.name]&.then do |klass|
        [unit_strings(klass.from_xml(n.to_xml).to_xml), unit_strings(n.to_xml)]
      end
    end
  end

  # D-SI v2 model classes by the element name they read.
  def dsi_classes
    names = Dcc::Si::V2::ELEMENT_CLASSES
    names.map { |n| Dcc::Si::V2.const_get(n) }
      .to_h { |k| [k.mappings_for(:xml).root_element, k] }
  end

  # The unit and prefix commands written in an expression, in order.
  def commands(expression)
    expression.scan(COMMAND) - STRUCTURAL
  end

  # Where the parse tree of a D-SI expression disagrees with its source:
  # a slice that is not the text at its offset, or unit and prefix tokens
  # that differ from the commands written.
  def tree_drift(expression, tree)
    found = slices(tree)
    drift = misplaced(expression, found).map do |s|
      "#{s} is not at #{s.offset}"
    end
    tokens = found.map(&:to_s).grep(COMMAND) - STRUCTURAL
    return drift if tokens == commands(expression)

    drift << "tree #{tokens} != source #{commands(expression)}"
  end

  def misplaced(expression, found)
    found.reject { |s| expression[s.offset, s.to_s.length] == s.to_s }
  end

  # Where the resolved components disagree with the commands written.
  def component_drift(expression, resolved)
    tokens = resolved.components.map(&:token)
    return [] if tokens.join == commands(expression).join

    ["components #{tokens} != source #{commands(expression)}"]
  end

  # All drift of one expression. A `|` declaration and an unparseable
  # expression have no tree to compare.
  def expression_drift(expression)
    tree = Dcc::Si::UnitResolver.artifact.parse("expression", expression)
    return [] if tree.is_a?(Hash)

    resolved = Dcc::Si::UnitResolver.resolve(expression)
    drift = tree_drift(expression, tree)
    drift += component_drift(expression, resolved) if resolved.resolved?
    drift
  rescue Parsanol::ParseFailed
    []
  end
end

RSpec.describe Dcc::Si::UnitResolver, ".resolve round-trip" do # rubocop:disable RSpec/SpecFilePathFormat
  dcc_fixtures = Dir[File.join(FIXTURES_DIR, "dcc_examples/*.xml")]
  dsi_fixtures = Dir[File.join(FIXTURES_DIR, "dsi_examples/**/*.xml")]

  before(:all) do # rubocop:disable RSpec/BeforeAfterAll
    [2, 3].each { |v| Dcc.parser_for(v).load_all! }
    Dcc::Si::V2.load_all!
  end

  describe "DCC fixtures: parse -> serialize" do
    dcc_fixtures.each do |path|
      relative = path.sub("#{FIXTURES_DIR}/", "")

      it "keeps every unit string of #{relative} byte for byte" do
        xml = File.read(path)
        serialized = Dcc.parse(xml).to_xml

        expect(UnitRoundTripHelpers.unit_strings_by_path(serialized))
          .to eq(UnitRoundTripHelpers.unit_strings_by_path(xml))
      end
    end
  end

  describe "D-SI fixtures: parse -> serialize, element by element" do
    dsi_fixtures.each do |path|
      relative = path.sub("#{FIXTURES_DIR}/", "")

      it "keeps the unit strings of every element of #{relative}" do
        pairs = UnitRoundTripHelpers.dsi_round_trips(File.read(path))

        expect(pairs.map(&:first)).to eq(pairs.map(&:last))
      end
    end
  end

  describe "parse tree and resolved tokens" do
    (dcc_fixtures + dsi_fixtures).each do |path|
      relative = path.sub("#{FIXTURES_DIR}/", "")

      it "spell every expression of #{relative} as written" do
        drift = UnitRoundTripHelpers.expressions(File.read(path))
          .flat_map { |e| UnitRoundTripHelpers.expression_drift(e) }

        expect(drift).to be_empty
      end
    end

    describe "drift detection" do
      let(:expression) { "\\kilo\\metre\\per\\second\\squared" }
      let(:tree) { described_class.artifact.parse("expression", expression) }

      it "finds none in a faithful parse" do
        expect(UnitRoundTripHelpers.tree_drift(expression, tree)).to be_empty
      end

      it "finds a tree parsed from a different expression" do
        other = described_class.artifact.parse("expression", "\\kilo\\ohm")

        expect(UnitRoundTripHelpers.tree_drift(expression, other))
          .not_to be_empty
      end

      it "finds components that do not spell the expression" do
        resolved = described_class.resolve("\\kilo\\ohm")

        expect(UnitRoundTripHelpers.component_drift(expression, resolved))
          .not_to be_empty
      end

      it "finds none in components that spell it" do
        resolved = described_class.resolve(expression)

        expect(UnitRoundTripHelpers.component_drift(expression, resolved))
          .to be_empty
      end

      it "finds a unit string that a serializer changed" do
        before = "<a><unit>\\kilo\\ohm</unit></a>"
        after = "<a><unit>\\kilo\\ohm </unit></a>"

        expect(UnitRoundTripHelpers.unit_strings_by_path(after))
          .not_to eq(UnitRoundTripHelpers.unit_strings_by_path(before))
      end
    end
  end
end
