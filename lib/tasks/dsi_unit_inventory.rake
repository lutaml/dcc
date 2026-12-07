# frozen_string_literal: true

require "nokogiri"
require "yaml"

# Inventory of every D-SI unit expression used by the fixtures
# (lutaml/dcc#32). Run `rake dsi_unit_inventory` to regenerate
# data/dsi_unit_inventory.yml.
module DsiUnitInventory
  OUTPUT = File.expand_path("../../data/dsi_unit_inventory.yml", __dir__)
  FIXTURES = File.expand_path("../../spec/fixtures", __dir__)
  ROOT = File.expand_path("../..", __dir__)

  UNIT_ELEMENTS = %w[
    unit unitXMLList listUnit unitPhase unitPhaseXMLList listUnitPhase
    nonSIUnit
  ].freeze

  module_function

  def build
    sources = Hash.new { |h, k| h[k] = [] }

    Dir.glob(File.join(FIXTURES, "**/*.xml")).each do |path|
      expressions(path).each { |expression| sources[expression] << path }
    end

    sources.sort.to_h { |expression, paths| [expression, tally(paths)] }
  end

  def tally(paths)
    { "files" => paths.uniq.size, "occurrences" => paths.size }
  end

  def expressions(path)
    doc = Nokogiri::XML(File.read(path))
    doc.xpath("//*").filter_map do |node|
      next unless UNIT_ELEMENTS.include?(node.name)

      text = node.text.strip
      text unless text.empty?
    end
  rescue Nokogiri::XML::SyntaxError
    []
  end

  def to_yaml(inventory = build)
    YAML.dump(inventory)
  end
end

desc "Regenerate data/dsi_unit_inventory.yml from spec/fixtures"
task :dsi_unit_inventory do
  File.write(DsiUnitInventory::OUTPUT, DsiUnitInventory.to_yaml)
end
