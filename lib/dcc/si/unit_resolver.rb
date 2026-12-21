# frozen_string_literal: true

require_relative "resolved_unit"

module Dcc
  module Si
    # Grounds a D-SI unit expression (`\kilo\ohm`, `\metre\per\second\squared`,
    # `|custom`) in unitsdb: dimension vector, exact factor, scale and
    # quantity kinds. See `ResolvedUnit`, `Refusal` and `DeclaredNonSi`.
    #
    # The expression is parsed with the `dsi` grammar that ships in the
    # asciiunits gem, and each unit and prefix leaf is looked up in the
    # unitsdb database that unitsml loads. unitsml is not a dcc runtime
    # dependency: it is required on first use, and a missing gem raises
    # `Dcc::MissingDependencyError`. No D-SI names are written into unitsdb;
    # a unit token `\name` matches the unit whose SI Digital Framework
    # reference is `.../SI/units/name`, else the unit whose unitsdb short
    # name is `name`.
    #
    #   Dcc::Si::UnitResolver.resolve("\\kilo\\ohm").factor # => (1000/1)
    class UnitResolver
      FEATURE = "Dcc::Si::UnitResolver"
      SIDF_UNITS = "http://si-digital-framework.org/SI/units/"
      RATIO_SCALE = "continuous_ratio"
      # D-SI prefix spellings unitsdb records under another name.
      PREFIX_ALIASES = { "deca" => "deka" }.freeze

      # unitsdb dimension attribute => SI dimension symbol.
      DIMENSIONS = {
        length: :L, mass: :M, time: :T, electric_current: :I,
        thermodynamic_temperature: :Θ, amount_of_substance: :N,
        luminous_intensity: :J
      }.freeze

      class << self
        def resolve(expression)
          new.resolve(expression)
        end

        # Requires unitsml (and through it unitsdb, asciiunits, parsanol).
        def load_dependencies!
          require "unitsml"
          require "asciiunits"
          require "parsanol"
        rescue LoadError
          raise ::Dcc::MissingDependencyError.new(gem_name: "unitsml",
                                                  feature: FEATURE)
        end

        # The asciiunits `dsi` grammar artifact, loaded once.
        def artifact
          @artifact ||= load_artifact
        end

        def index
          @index ||= begin
            load_dependencies!
            Index.new(::Unitsml::Unitsdb.database)
          end
        end

        private

        def load_artifact
          load_dependencies!
          root = ::Asciiunits::REPO_ROOT
          path = File.join(root, "artifacts", "dsi.json")
          unless File.exist?(path)
            raise ::Dcc::MissingDependencyError.new(
              gem_name: "asciiunits (with the dsi grammar)", feature: FEATURE,
            )
          end

          tables = File.join(root, "tables")
          ::Parsanol::PARG::Artifact.load(path, tables_dir: tables)
        end
      end

      def resolve(expression)
        # Loaded before parse's rescue names ::Parsanol, so a missing gem
        # surfaces as MissingDependencyError, not NameError.
        artifact = self.class.artifact
        tree = parse(artifact, expression)
        return tree if tree.is_a?(Refusal)
        return DeclaredNonSi.new(expression: expression) if tree.is_a?(Hash)

        Resolution.new(expression, tree, self.class.index).call
      end

      private

      def parse(artifact, expression)
        artifact.parse("expression", expression)
      rescue ::Parsanol::ParseFailed => e
        Refusal.new(expression: expression, token: expression,
                    reason: :unparseable, message: e.message)
      end

      # Lookup tables over the unitsdb database, built once per process.
      class Index
        def initialize(database)
          @units = {}
          @short_units = {}
          @prefixes = {}
          @records = {}
          database.units.each { |unit| add_unit(unit) }
          database.prefixes.each { |prefix| add_prefix(prefix) }
          (database.quantities + database.dimensions).each { |r| add_record(r) }
        end

        def unit(name) = @units[name] || @short_units[name]

        def prefix(name) = @prefixes[PREFIX_ALIASES.fetch(name, name)]

        def record(reference) = reference && @records[reference.id]

        private

        def add_unit(unit)
          @short_units[unit.short] ||= unit
          Array(unit.references).each do |ref|
            next unless ref.uri&.start_with?(SIDF_UNITS)

            @units[ref.uri.delete_prefix(SIDF_UNITS)] ||= unit
          end
        end

        def add_prefix(prefix)
          [prefix.short, *Array(prefix.names).map(&:value)].each do |name|
            @prefixes[name] ||= prefix
          end
        end

        def add_record(record)
          Array(record.identifiers).each { |i| @records[i.id] ||= record }
        end
      end

      # Resolves one parsed expression: a list of `{term: {per?, factor:
      # {prefix?, unit, power?}}}` nodes.
      class Resolution
        Leaf = Struct.new(:token, :unit, :prefix, :power, keyword_init: true)

        def initialize(expression, terms, index)
          @expression = expression
          @terms = terms
          @index = index
        end

        def call
          leaves = @terms.map { |node| leaf(node[:term]) }
          dimension = Hash.new(0)
          factor = Rational(1)
          leaves.each do |leaf|
            add_dimension(dimension, leaf)
            factor *= leaf_factor(leaf)
          end
          build(leaves, dimension, factor)
        rescue RefusalRaised => e
          e.refusal
        end

        private

        # Carries a Refusal out of the leaf walk.
        class RefusalRaised < StandardError
          attr_reader :refusal

          def initialize(refusal)
            @refusal = refusal
            super(refusal.to_s)
          end
        end

        def refuse(token, reason, message)
          raise RefusalRaised, Refusal.new(expression: @expression,
                                           token: token, reason: reason,
                                           message: message)
        end

        def leaf(term)
          factor = term[:factor]
          power = exponent(factor[:power])
          Leaf.new(token: "#{factor[:prefix]}#{factor[:unit]}",
                   unit: unit_record(factor[:unit].to_s),
                   prefix: prefix_record(factor[:prefix]),
                   power: term[:per] ? -power : power)
        end

        def unit_record(token)
          @index.unit(token.delete_prefix("\\")) ||
            refuse(token, :unknown_unit, "no unitsdb unit for #{token}")
        end

        def prefix_record(slice)
          return unless slice

          token = slice.to_s
          @index.prefix(token.delete_prefix("\\")) ||
            refuse(token, :unknown_prefix, "no unitsdb prefix for #{token}")
        end

        def exponent(power)
          return 1 unless power
          return 2 if power[:squared]
          return 3 if power[:cubed]

          whole(Rational((power[:integer] || power[:decimal]).to_s))
        end

        # An Integer when the Rational is whole, so `-2` reads as `-2`.
        def whole(value)
          value.is_a?(Rational) && value.denominator == 1 ? value.to_i : value
        end

        def add_dimension(dimension, leaf)
          record = dimension_record(leaf)
          DIMENSIONS.each do |attribute, symbol|
            detail = record.public_send(attribute)
            dimension[symbol] += detail.power * leaf.power if detail&.power
          end
        end

        def dimension_record(leaf)
          quantity = @index.record(primary_quantity(leaf.unit))
          @index.record(quantity&.dimension_reference) ||
            refuse(leaf.token, :no_dimension,
                   "unitsdb gives #{leaf.unit.short} no dimension")
        end

        def primary_quantity(unit)
          refs = Array(unit.quantity_references)
          refs.find(&:primary) || refs.first
        end

        def leaf_factor(leaf)
          base = unit_factor(leaf) * prefix_factor(leaf.prefix)
          return base**leaf.power if leaf.power.is_a?(Integer) || base == 1

          refuse(leaf.token, :inexact_factor,
                 "#{base} to the power #{leaf.power} is not a rational number")
        end

        def unit_factor(leaf)
          factor = leaf.unit.canonical_conversion&.factor
          return Rational(factor.to_s) if factor

          refuse(leaf.token, :no_conversion,
                 "unitsdb gives #{leaf.unit.short} no conversion factor")
        end

        def prefix_factor(prefix)
          return 1 unless prefix

          Rational(prefix.base)**prefix.power
        end

        # A single unit to the first power keeps its own scale, offset and
        # quantity kinds; anything else is a compound.
        def build(leaves, dimension, factor)
          single = leaves.one? && leaves.first.power == 1
          ResolvedUnit.new(
            expression: @expression, dimension: ordered(dimension),
            factor: factor, components: leaves.map { |leaf| component(leaf) },
            **(single ? unit_details(leaves.first.unit) : compound(leaves))
          )
        end

        def unit_details(unit)
          { scale: scale_of(unit), offset: offset(unit),
            quantity_kinds: quantity_kinds(unit) }
        end

        # A product or power of interval or logarithmic units has no
        # defined meaning, so such a compound is refused.
        def compound(leaves)
          odd = leaves.find { |leaf| scale_of(leaf.unit)&.!=(RATIO_SCALE) }
          if odd
            refuse(odd.token, :non_ratio_scale_in_compound,
                   "#{odd.token} is on a #{scale_of(odd.unit)} scale")
          end
          ratio = leaves.all? { |leaf| scale_of(leaf.unit) == RATIO_SCALE }
          { scale: (RATIO_SCALE if ratio) }
        end

        def scale_of(unit) = unit.scale_reference&.id

        def ordered(dimension)
          ResolvedUnit::DIMENSION_ORDER.filter_map do |symbol|
            [symbol, whole(dimension[symbol])] unless dimension[symbol].zero?
          end.to_h
        end

        def offset(unit)
          value = unit.canonical_conversion&.offset
          value && Rational(value.to_s)
        end

        def quantity_kinds(unit)
          refs = Array(unit.quantity_references)
          (refs.select(&:primary) + refs.reject(&:primary))
            .filter_map { |ref| @index.record(ref)&.short }
        end

        def component(leaf)
          ResolvedUnit::Component.new(
            token: leaf.token, unit_id: unitsml_id(leaf.unit),
            prefix_id: leaf.prefix && unitsml_id(leaf.prefix),
            power: leaf.power
          )
        end

        def unitsml_id(record)
          ids = Array(record.identifiers)
          (ids.find { |i| i.type == "unitsml" } || ids.first).id
        end
      end
    end
  end
end
