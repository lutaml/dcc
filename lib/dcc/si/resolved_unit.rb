# frozen_string_literal: true

module Dcc
  module Si
    # A D-SI unit expression grounded in unitsdb records. Produced by
    # `Dcc::Si::UnitResolver#resolve`.
    #
    # - `dimension`: SI base dimension exponents, non-zero entries only, in
    #   ISO 80000 order and keyed by symbol (`{ L: 2, M: 1, T: -3, I: -2 }`).
    #   Exponents are Integers, or Rationals for fractional powers.
    # - `factor`: exact Rational from this unit to its SI coherent unit
    #   (`\kilo\ohm` => 1000).
    # - `scale`: the unitsdb scale id (`"continuous_ratio"`,
    #   `"continuous_interval"`, `"logarithmic_field"`, ...).
    # - `offset`: Rational zero-point offset of an interval scale, else nil.
    #   As in unitsdb's canonical conversion: SI = value * factor + offset.
    # - `quantity_kinds`: unitsdb quantity short names. Empty for compound
    #   expressions, which unitsdb does not tie to a quantity kind.
    # - `components`: one `Component` per factor of the expression.
    ResolvedUnit = Data.define(:expression, :dimension, :factor, :scale,
                               :offset, :quantity_kinds, :components) do
      def initialize(offset: nil, quantity_kinds: [], **)
        super
      end

      def resolved? = true

      def dimensionless? = dimension.empty?

      # Every unitsdb id the expression uses, units and prefixes.
      def unitsdb_ids
        components.flat_map { |c| [c.prefix_id, c.unit_id] }.compact.uniq
      end

      # `"L^2 M T^-3 I^-2"`; `"1"` when dimensionless.
      def dimension_string
        return "1" if dimensionless?

        dimension.map { |sym, exp| exp == 1 ? sym.to_s : "#{sym}^#{exp}" }
          .join(" ")
      end
    end

    class ResolvedUnit
      DIMENSION_ORDER = %i[L M T I Θ N J].freeze

      # One factor of the expression: unitsdb unit id, optional prefix id and
      # the exponent it carries (negated for a `\per` term).
      Component = Data.define(:token, :unit_id, :prefix_id, :power)
    end

    # A D-SI expression the resolver could not ground. `token` is the part
    # of the expression at fault (the whole expression for a parse failure);
    # `reason` is one of `REASONS`.
    Refusal = Data.define(:expression, :token, :reason, :message) do
      def initialize(reason:, **)
        unless Refusal::REASONS.include?(reason)
          raise ArgumentError, "unknown refusal reason #{reason.inspect}"
        end

        super
      end

      def resolved? = false

      def to_s = "#{token}: #{message}"
    end

    class Refusal
      REASONS = %i[
        unparseable
        unknown_unit
        unknown_prefix
        no_dimension
        no_conversion
        inexact_factor
        non_ratio_scale_in_compound
      ].freeze
    end

    # A `|`-declared non-SI unit. It is kept as written and never mapped to
    # SI records; `declaration` is the text after the `|`.
    DeclaredNonSi = Data.define(:expression) do
      def resolved? = false

      def declaration = expression.delete_prefix("|")
    end
  end
end
