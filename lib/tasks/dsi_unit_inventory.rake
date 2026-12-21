# frozen_string_literal: true

require "nokogiri"
require "yaml"

# Inventory of every D-SI unit expression used by the fixtures
# (lutaml/dcc#32). Run `rake dsi_unit_inventory` to regenerate
# data/dsi_unit_inventory.yml.
module DsiUnitInventory
  OUTPUT = File.expand_path("../../data/dsi_unit_inventory.yml", __dir__)
  FIXTURES = File.expand_path("../../spec/fixtures", __dir__)
  SAMPLE = File.expand_path("../../sample_dcc.xml", __dir__)

  UNIT_ELEMENTS = %w[
    unit unitXMLList listUnit unitPhase unitPhaseXMLList listUnitPhase
    nonSIUnit
  ].freeze

  XML_LIST_ELEMENTS = %w[unitXMLList unitPhaseXMLList].freeze

  module_function

  def build
    sources = Hash.new { |h, k| h[k] = [] }

    source_files.each do |path|
      expressions(path).each { |expression| sources[expression] << path }
    end

    sources.sort.to_h { |expression, paths| [expression, tally(paths)] }
  end

  # The fixtures plus the tracked root sample, the only tracked file with
  # \kilo\ohm and \per\kelvin. Named explicitly, not globbed.
  def source_files
    Dir.glob(File.join(FIXTURES, "**/*.xml")) << SAMPLE
  end

  def tally(paths)
    { "files" => paths.uniq.size, "occurrences" => paths.size }
  end

  def expressions(path)
    doc = Nokogiri::XML(File.read(path))
    doc.xpath("//*").flat_map do |node|
      next [] unless UNIT_ELEMENTS.include?(node.name)

      tokens(node)
    end
  rescue Nokogiri::XML::SyntaxError
    []
  end

  # XML list elements hold several whitespace-separated unit expressions;
  # the other elements hold exactly one, which may itself contain spaces
  # (e.g. "kilowatt hour").
  def tokens(node)
    text = node.text.strip
    return text.split(/[ \t\r\n]+/) if XML_LIST_ELEMENTS.include?(node.name)

    text.empty? ? [] : [text]
  end

  def to_yaml(inventory = build)
    YAML.dump(inventory)
  end

  # Coverage of the inventory (lutaml/dcc#32): every token is parsed and
  # resolved against unitsdb, and recorded as resolved, declared (a `|`
  # non-SI unit, kept as written) or an erratum (with the reason it could
  # not be grounded). Run `rake dsi_unit_coverage` to regenerate
  # data/dsi_unit_coverage.yml. Needs the unitsml gem.
  module Coverage
    OUTPUT = File.expand_path("../../data/dsi_unit_coverage.yml", __dir__)

    module_function

    def build(tokens = DsiUnitInventory.build.keys)
      require File.expand_path("../dcc", __dir__)
      tokens.to_h { |token| [token, entry(token)] }
    end

    def entry(token)
      result = Dcc::Si::UnitResolver.resolve(token)
      case result
      when Dcc::Si::ResolvedUnit then resolved(result)
      when Dcc::Si::DeclaredNonSi then { "status" => "declared" }
      else
        { "status" => "erratum", "reason" => result.reason.to_s,
          "detail" => result.to_s }
      end
    end

    def resolved(unit)
      { "status" => "resolved", "unitsdb_ids" => unit.unitsdb_ids,
        "dimension" => unit.dimension_string, "factor" => unit.factor.to_s,
        "scale" => unit.scale }
    end

    def to_yaml(coverage = build)
      YAML.dump(coverage)
    end
  end
end

desc "Regenerate data/dsi_unit_inventory.yml from spec/fixtures"
task :dsi_unit_inventory do
  File.write(DsiUnitInventory::OUTPUT, DsiUnitInventory.to_yaml)
end

desc "Regenerate data/dsi_unit_coverage.yml from data/dsi_unit_inventory.yml"
task :dsi_unit_coverage do
  File.write(DsiUnitInventory::Coverage::OUTPUT,
             DsiUnitInventory::Coverage.to_yaml)
end
